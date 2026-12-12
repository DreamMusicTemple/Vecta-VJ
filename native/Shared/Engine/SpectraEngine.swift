import Foundation
@_implementationOnly import VectaCBridge

/// Swift handle on Vektur Spectra, the built-in synth (C++ engine in Shared/DSP/Spectra.cpp).
/// The standalone app owns its synth and renders it from an AVAudioSourceNode; the AUv3 borrows the one inside its
/// realtime kernel, which mixes it into the host track. Setters are safe from the main thread; `render` is for the
/// audio thread only.
public final class SpectraEngine: @unchecked Sendable {
    let ptr: OpaquePointer
    private let owned: Bool
    private let keepAlive: AnyObject?

    public init() { ptr = vs_create(); owned = true; keepAlive = nil }
    /// The synth inside an AUv3 kernel (lives as long as the kernel, which this keeps alive).
    init(kernel: PluginKernel) {
        ptr = vd_kernel_synth(kernel.ptr)!
        owned = false; keepAlive = kernel
    }
    /// Synth 2 or 3 inside this engine (same calls as synth 1; rendered and mixed by synth 1's render).
    private init(child p: OpaquePointer, parent: SpectraEngine) { ptr = p; owned = false; keepAlive = parent }
    public func child(_ i: Int) -> SpectraEngine? { vs_child(ptr, Int32(i)).map { SpectraEngine(child: $0, parent: self) } }
    deinit { if owned { vs_destroy(ptr) } }

    // ---- transport (call on synth 1): the drums and every synth's sequence start on the next beat, together
    public func reserveChannel(_ ch: Int) { vs_reserve_channel(ptr, Int32(ch)) }
    public func transport(_ play: Bool) { vs_transport(ptr, play ? 1 : 0) }
    public var transportRunning: Bool { vs_transport_running(ptr) != 0 }

    // ---- this synth's sequence
    /// Sends the whole sequence (main thread; the audio thread swaps it in at its next control tick).
    public func setSequence(_ q: NoteSeq) {
        guard let b = vsq_bank_new() else { return }
        for (i, p) in q.pats.enumerated() {
            var notes = p.notes.map { n -> VSQNote in var e = VSQNote(); e.start = n.s; e.len = n.l; e.note = UInt8(n.n); e.vel = UInt8(n.v); return e }
            if let fx = p.fx {
                var vals = SeqPattern.fxKeys.map { k in fx[k] ?? SpectraParams.byKey[k]?.def ?? 0 }
                notes.withUnsafeBufferPointer { nb in vals.withUnsafeMutableBufferPointer { vsq_bank_pattern(b, Int32(i), Int32(p.bars), nb.baseAddress, Int32(nb.count), $0.baseAddress) } }
            } else {
                notes.withUnsafeBufferPointer { vsq_bank_pattern(b, Int32(i), Int32(p.bars), $0.baseAddress, Int32($0.count), nil) }
            }
        }
        var ch = q.chain.map { Int32($0) }
        ch.withUnsafeMutableBufferPointer { vsq_bank_chain(b, $0.baseAddress, Int32($0.count), q.chainOn ? 1 : 0, Int32(q.sel)) }
        vsq_publish(ptr, b)
        vsq_set_on(ptr, q.on ? 1 : 0)
    }
    public func collectSequence() { vsq_collect(ptr) }
    public func sequenceRecord(_ on: Bool) { vsq_set_record(ptr, on ? 1 : 0) }
    /// A note recorded on the audio thread: (pattern, start, length, note, velocity).
    public func popRecordedNote() -> (Int, Float, Float, Int, Int)? {
        var p: Int32 = 0, st: Float = 0, ln: Float = 0, n: Int32 = 0, v: Int32 = 0
        return vsq_pop_record(ptr, &p, &st, &ln, &n, &v) != 0 ? (Int(p), st, ln, Int(n), Int(v)) : nil
    }
    /// (playing 0 / 0.5 waiting / 1, pattern, beat in pattern, pattern beats)
    public func sequenceState() -> (playing: Float, pattern: Int, beat: Float, beats: Float) {
        var t = [Float](repeating: 0, count: 4)
        t.withUnsafeMutableBufferPointer { vsq_get_state(ptr, $0.baseAddress, 4) }
        return (t[0], Int(t[1]), t[2], t[3])
    }
    // ---- perform lane (drum patterns)
    public func setLane(pattern: Int, strip: Int, _ values: [Float]) {
        values.withUnsafeBufferPointer { vdr_set_lane(ptr, Int32(pattern), Int32(strip), $0.baseAddress, Int32($0.count)) }
    }
    /// Beat inside the playing drum pattern (−1 stopped).
    public var drumPosition: Float { vdr_position(ptr) }

    /// Only while nothing renders (before the source node is attached).
    public func prepare(sampleRate: Double, maxFrames: UInt32) { vs_prepare(ptr, sampleRate, maxFrames) }
    public func set(_ key: String, _ value: Float) {
        let id = SpectraParams.id(key)
        if id >= 0 { vs_set_param(ptr, id, value) }
    }
    public func apply(_ s: SynthState) {
        for p in SpectraParams.all { vs_set_param(ptr, p.id, s.p[p.key] ?? p.def) }
        vs_set_enabled(ptr, s.on ? 1 : 0)
    }
    /// A/B/C/D morph pad corner 0…3: a stored sound (sparse, by key — missing keys use their defaults), or nil to empty it.
    public func setSnapshot(_ slot: Int, _ snap: SynthSnapshot?) {
        guard let snap else { vs_set_snapshot(ptr, Int32(slot), nil, 0); return }
        var v = SpectraParams.all.map { snap.p[$0.key] ?? $0.def }
        v.withUnsafeMutableBufferPointer { vs_set_snapshot(ptr, Int32(slot), $0.baseAddress, Int32($0.count)) }
    }
    // ---- Vektur Pulse: the drum machine inside the same engine object (Drums.h)
    public var drumsEnabled: Bool { get { vdr_enabled(ptr) != 0 } set { vdr_set_enabled(ptr, newValue ? 1 : 0) } }
    public func setDrum(_ key: String, _ v: Float) { if let p = DrumParams.byKey[key] { vdr_set_param(ptr, p.id, v) } }
    public func applyDrums(_ d: DrumState) { for p in DrumParams.all { vdr_set_param(ptr, p.id, d.p[p.key] ?? p.def) } }
    public func setDrumPattern(_ i: Int, _ pt: DrumPattern) {
        vdr_set_bars(ptr, Int32(i), Int32(pt.bars))
        for k in 0..<3 { setLane(pattern: i, strip: k, pt.lane?.strips[k] ?? []) }
        for (t, tr) in pt.tr.enumerated() {
            vdr_set_track(ptr, Int32(i), Int32(t), Int32(tr.len), Int32(tr.div))
            for (k, st) in tr.s.enumerated() {
                vdr_set_step_fx(ptr, Int32(i), Int32(t), Int32(k), st?.crush ?? 0, st?.dly ?? 0, st?.rev ?? 0, st?.prob ?? 1)
                vdr_set_step(ptr, Int32(i), Int32(t), Int32(k), st == nil ? 0 : 1, st?.vel ?? 0.8, st?.pan ?? 0, Float(st?.pitch ?? 0), Int32(st?.rat ?? 1))
            }
        }
    }
    public func setDrumStep(_ p: Int, _ t: Int, _ k: Int, _ st: DrumStep?) {
        vdr_set_step_fx(ptr, Int32(p), Int32(t), Int32(k), st?.crush ?? 0, st?.dly ?? 0, st?.rev ?? 0, st?.prob ?? 1)
        vdr_set_step(ptr, Int32(p), Int32(t), Int32(k), st == nil ? 0 : 1, st?.vel ?? 0.8, st?.pan ?? 0, Float(st?.pitch ?? 0), Int32(st?.rat ?? 1))
    }
    /// A track's imported sample (mono, any rate; capped at 30 s), or nil to go back to the drum model.
    public func setDrumSample(_ t: Int, _ mono: [Float]?, rate: Double) {
        if let m = mono, m.count >= 2 { m.withUnsafeBufferPointer { _ = vdr_set_sample(ptr, Int32(t), $0.baseAddress, Int32($0.count), rate) } }
        else { _ = vdr_set_sample(ptr, Int32(t), nil, 0, 0) }
    }
    /// Once per frame: frees sample buffers the audio thread has finished with.
    public func collectDrumSamples() { vdr_collect(ptr) }
    public func setDrumChain(_ c: [Int], on: Bool) { var a = c.map { Int32($0) }; a.withUnsafeMutableBufferPointer { vdr_set_chain(ptr, $0.baseAddress, Int32($0.count), on ? 1 : 0) } }
    public func selectDrumPattern(_ p: Int) { vdr_select(ptr, Int32(p)) }
    public func drumPlay(_ on: Bool) { vdr_play(ptr, on ? 1 : 0) }
    public func drumRecord(_ on: Bool) { vdr_set_record(ptr, on ? 1 : 0) }
    public func drumTelemetry() -> [Float] {
        var t = [Float](repeating: 0, count: 4 + 3 * DrumParams.tracks)
        t.withUnsafeMutableBufferPointer { vdr_get_telemetry(ptr, $0.baseAddress, Int32($0.count)) }
        return t
    }
    /// Steps written by recording on the audio thread: (pattern, track, step, velocity).
    public func popDrumRecord() -> (Int, Int, Int, Float)? {
        var p: Int32 = 0, t: Int32 = 0, s: Int32 = 0, v: Float = 0
        return vdr_pop_record(ptr, &p, &t, &s, &v) != 0 ? (Int(p), Int(t), Int(s), v) : nil
    }
    /// An MPC pad on the screen: velocity 0…1 plays it (recorded while REC is on, sent to MIDI out), 0 releases it.
    public func drumPad(_ t: Int, velocity: Float) { vdr_pad(ptr, Int32(t), velocity) }
    /// Touch strip i (0…2): position 0…1 and touched; `mask`: its performance effects (TouchStrips.fx bits).
    public func setStrip(_ i: Int, value: Float, touched: Bool) { vdr_set_strip(ptr, Int32(i), value, touched ? 1 : 0) }
    public func setStripFx(_ i: Int, mask: Int) { vdr_set_strip_fx(ptr, Int32(i), Int32(mask)) }
    /// MIDI out of pad and sequencer hits (standalone app; the plug-in sends them from its render block): status, data1, data2.
    public func popMidiOut() -> (UInt8, UInt8, UInt8)? {
        var m: UInt32 = 0, f: UInt32 = 0
        guard vdr_pop_midi_out(ptr, &m, &f) != 0 else { return nil }
        return (UInt8(m & 0xFF), UInt8((m >> 8) & 0xFF), UInt8((m >> 16) & 0xFF))
    }
    /// Each track's sample playhead, 0…1 of the whole sample (−1 while silent).
    public func samplePositions() -> [Float] {
        var t = [Float](repeating: -1, count: DrumParams.tracks)
        t.withUnsafeMutableBufferPointer { vdr_get_sample_positions(ptr, $0.baseAddress, Int32($0.count)) }
        return t
    }
    public var enabled: Bool {
        get { vs_enabled(ptr) != 0 }
        set { vs_set_enabled(ptr, newValue ? 1 : 0) }
    }
    /// MIDI from the main thread (on-screen keyboard, pads, panel): queued for the audio thread.
    public func midi(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) { vs_push_midi(ptr, status, d1, d2) }
    /// Hardware MIDI on the CoreMIDI input thread (standalone app): the engine's second queue, so a note reaches the
    /// next audio callback without waiting for the main thread. Returns true when the message was for the synth or
    /// the drum machine (a note on their channel) and needs nothing else; bend, mod wheel, sustain and all-notes-off
    /// are played too but return false, because MIDI Learn on the main thread still wants to see them.
    public func inputThreadMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) -> Bool {
        guard vs_active(ptr) != 0, status < 0xF0 else { return false }
        if vs_wants_note(ptr, status) != 0 { vs_push_midi_input(ptr, status, d1, d2); return true }
        let type = status & 0xF0
        if vs_enabled(ptr) != 0 && (type == 0xE0 || (type == 0xB0 && (d1 == 1 || d1 == 64 || d1 == 120 || d1 == 123))) {
            vs_push_midi_input(ptr, status, d1, d2)
        }
        return false
    }
    /// Is this a note-on / note-off for the synth (on, and on its MIDI channel)?
    public func wantsNote(_ status: UInt8) -> Bool { vs_wants_note(ptr, status) != 0 }
    public func panic() { vs_panic(ptr) }
    public func setTempo(_ bpm: Float, beat: Double) { vs_set_tempo(ptr, bpm, beat) }
    public func setAudioFeatures(level: Float, bass: Float, mid: Float, high: Float, transient: Float) {
        vs_set_audio_features(ptr, level, bass, mid, high, transient)
    }
    public var activeVoices: Int { Int(vs_active_voices(ptr)) }
    public func takePeak() -> Float { vs_peak(ptr) }
    /// Live signals for the Visual Link (VS_TEL_* order, all 0…1 except the two note counters).
    /// Notes this synth has started so far (a counter): its clips launch on each new one.
    public var noteOnCount: Float {
        var t = [Float](repeating: 0, count: Int(VS_TEL_COUNT))
        t.withUnsafeMutableBufferPointer { vs_get_telemetry(ptr, $0.baseAddress, Int32($0.count)) }
        return t[Int(VS_TEL_NOTE_ONS)]
    }
    public func telemetry() -> [Float] {
        var t = [Float](repeating: 0, count: Int(VS_TEL_COUNT))
        t.withUnsafeMutableBufferPointer { vs_get_telemetry(ptr, $0.baseAddress, Int32($0.count)) }
        return t
    }
    /// [RT] audio thread only.
    public func render(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, frames: Int) { vs_render(ptr, l, r, UInt32(frames)) }
}
