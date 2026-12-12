import Foundation
import Darwin
@_implementationOnly import VectaCBridge

/// Receives Vektur VJ Send plug-ins: each Send (an insert on another channel of the host) writes its channel's audio
/// into one of 8 shared rings (DSP/vj_sends.h). Once per frame, for every Send number a layer listens to, the new
/// samples are analysed with an analyser of their own, so that layer's sources, effects and modulation follow that
/// channel. Tempo, beat and phase stay the set's own (one clock for the whole show).
///
/// Main thread, once per frame. Analysers are only created for Send numbers that a layer uses.
final class SendReceiver {
    static let count = Int(VJ_SEND_COUNT)
    private var shm: UnsafeMutablePointer<VJSendShm>?
    private var opened = false
    private var analyzers = [OpaquePointer?](repeating: nil, count: SendReceiver.count)
    private var analyzerRate = [Float](repeating: 0, count: SendReceiver.count)
    private var readPos = [UInt64](repeating: 0, count: SendReceiver.count)
    private var raw = [VCFeatures](repeating: VCFeatures(), count: SendReceiver.count)
    private var scratch = [Float](repeating: 0, count: 8192)
    private var lastGain: Float = -1, lastSens: Float = -1
    /// Last time each Send was heard (ns): it counts as live from its first block until 1 s of silence, so a host
    /// with large or uneven buffers doesn't make the ● indicators flicker.
    private var lastHeard = [UInt64](repeating: 0, count: SendReceiver.count)
    /// Which Sends are playing (wrote within the last 0.3 s), by index 0…7.
    private(set) var live = [Bool](repeating: false, count: SendReceiver.count)
    /// Latest analysis per Send index; nil while that Send is silent or absent.
    private(set) var analysed = [AudioFeatures?](repeating: nil, count: SendReceiver.count)
    /// MIDI the host routed to a Send, handed to the app once a frame (perform channel, synths, MIDI Learn).
    var onMIDI: ((UInt8, UInt8, UInt8) -> Void)?
    private var midiPos = [UInt32](repeating: 0, count: SendReceiver.count)
    private var midiBuf = [UInt32](repeating: 0, count: Int(VJ_SEND_MIDI))

    deinit {
        for a in analyzers { if let a { vc_analyzer_free(a) } }
        if let s = shm { vj_sends_close(s) }
    }

    private func mapping() -> UnsafeMutablePointer<VJSendShm>? {
        if opened { return shm }
        opened = true
        guard let dir = AppGroup.container else { return nil }
        AppGroup.ensureFolders()
        shm = dir.appendingPathComponent("vj-sends.shm").path.withCString { vj_sends_open($0) }
        if let s = shm { for i in 0..<SendReceiver.count { midiPos[i] = vj_send_midi_position(s, Int32(i)) } }   // old messages aren't replayed
        return shm
    }

    /// `wanted`: Send numbers (1…8) some layer listens to. `main`: this frame's own features (tempo clock fields).
    func tick(wanted: Set<Int>, dt: Float, main: AudioFeatures, gain: Float, sensitivity: Float) {
        guard let s = mapping() else { return }
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let syncSettings = gain != lastGain || sensitivity != lastSens
        lastGain = gain; lastSens = sensitivity
        if let h = onMIDI {
            for i in 0..<SendReceiver.count {
                let n = midiBuf.withUnsafeMutableBufferPointer { vj_send_midi_read(s, Int32(i), &midiPos[i], $0.baseAddress, UInt32($0.count)) }
                for k in 0..<Int(n) { let m = midiBuf[k]; h(UInt8(m & 0xFF), UInt8((m >> 8) & 0x7F), UInt8((m >> 16) & 0x7F)) }
            }
        }
        for i in 0..<SendReceiver.count {
            let hb = vj_send_heartbeat(s, Int32(i))
            if hb > 0 && now >= hb && now - hb < 300_000_000 { lastHeard[i] = hb }
            let isLive = lastHeard[i] > 0 && now - lastHeard[i] < 1_000_000_000
            live[i] = isLive
            guard wanted.contains(i + 1) else {
                if let a = analyzers[i] { vc_analyzer_free(a); analyzers[i] = nil; analyzerRate[i] = 0 }   // free unused analysers
                analysed[i] = nil
                continue
            }
            guard isLive else { analysed[i] = nil; continue }
            var fresh = false
            if analyzers[i] == nil { analyzers[i] = vc_analyzer_new(48_000); fresh = true }
            guard let a = analyzers[i] else { continue }
            let sr = vj_send_sample_rate(s, Int32(i))
            if sr > 1000 && sr != analyzerRate[i] { vc_analyzer_set_sample_rate(a, sr); analyzerRate[i] = sr }
            if syncSettings || fresh { vc_analyzer_set_gain(a, gain); vc_analyzer_set_sensitivity(a, sensitivity) }
            scratch.withUnsafeMutableBufferPointer { buf in
                var guardCount = 0
                while guardCount < 4 {
                    guardCount += 1
                    let n = vj_send_read(s, Int32(i), &readPos[i], buf.baseAddress!, UInt32(buf.count))
                    if n == 0 { break }
                    vc_analyzer_push(a, buf.baseAddress!, n)
                    if n < UInt32(buf.count) { break }
                }
            }
            vc_analyzer_process(a, dt, &raw[i])
            var f = AudioCore.convert(raw[i])
            // one clock for the whole set: the Send gives the sound, the set gives tempo, beat and phase
            f.beat = main.beat; f.lfo = main.lfo; f.lfo2 = main.lfo2; f.lfo3 = main.lfo3; f.lfo4 = main.lfo4; f.strip1 = main.strip1; f.strip2 = main.strip2; f.strip3 = main.strip3; f.bpm = main.bpm; f.phase = main.phase; f.beatCount = main.beatCount
            f.custom = main.custom; f.synth = main.synth; f.link = main.link
            var sum: Float = 0, w: Float = 0
            for (k, v) in f.spectrum.enumerated() { sum += v; w += v * Float(k) }
            f.centroid = sum > 0.0001 ? min(1, w / sum / Float(max(1, f.spectrum.count - 1))) : 0
            f.flux = f.onset
            analysed[i] = f
        }
    }

    /// Features for a layer listening to Send `number` (1…8): its analysis, or silence (with the set's clock) when
    /// that Send is not playing.
    func features(send number: Int, main: AudioFeatures) -> AudioFeatures {
        let i = number - 1
        if i >= 0, i < SendReceiver.count, let f = analysed[i] { return f }
        var q = main
        q.low = 0; q.mid = 0; q.high = 0; q.level = 0; q.onset = 0; q.pitchHz = 0; q.pitchConf = 0; q.pitchN = 0
        q.centroid = 0; q.flux = 0
        q.spectrum = [Float](repeating: 0, count: main.spectrum.count)
        q.waveform = [Float](repeating: 0.5, count: main.waveform.count)
        return q
    }
}
