import AVFoundation
import VectaVJKit

/// Audio input for the standalone app. Everything ends up as mono samples in the
/// lock-free ring that the Rust analyzer drains each frame.
final class StandaloneAudio {
    let ring = AudioRing()
    var onSampleRate: ((Double) -> Void)?
    var bpm: Double { get { synth.bpm } set { synth.bpm = newValue } }
    var hearDemo = true { didSet { demoNode?.volume = hearDemo ? 0.8 : 0 } }

    /// Replaced only when the media services reset (every audio object is invalid then).
    private var engine = AVAudioEngine()
    private var demoNode: AVAudioSourceNode?
    private var player: AVAudioPlayerNode?
    private var tapped: AVAudioNode?
    private let synth = DemoBeat()
    private var mono = [Float](repeating: 0, count: 16384)
    private var file: AVAudioFile?
    /// Imported-track player hooks (installed by AppModel; always called on the main thread).
    var trackAttach: ((AVAudioEngine) -> AVAudioPlayerNode?)?
    var trackDetach: (() -> Void)?
    var trackSampleRate: (() -> Double?)?
    private var trackActive = false
    private var current: AudioInputChoice = .off
    private var currentFile: URL?
    /// Status line after the audio restarted by itself (interruption over, route or device change, media reset).
    var onStatus: ((String) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var configObserver: NSObjectProtocol?
    private var interrupted = false

    init() {
        let nc = NotificationCenter.default, s = AVAudioSession.sharedInstance()
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: s, queue: .main) { [weak self] n in
            self?.interruption(n)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: s, queue: .main) { [weak self] n in
            self?.routeChange(n)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: s, queue: .main) { [weak self] _ in
            self?.mediaReset()
        })
        observeEngine()
    }

    // ---- Vektur Spectra (built-in synth): a stereo source node on the same engine, heard and analysed with the input
    var spectra: SpectraEngine?
    /// The synth's own ring for the analyzer (one producer per ring); AudioCore sums it with `ring`, sample-aligned.
    let synthRing = AudioRing()
    private var synthNode: AVAudioSourceNode?
    private let synthMono = UnsafeMutablePointer<Float>.allocate(capacity: 4096)
    /// Set by AppModel when the synth is switched on or off.
    var synthOn = false { didSet { if synthOn != oldValue { updateSynth() } } }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
        synthMono.deallocate()
    }

    // ---- lifecycle: the engine stops on an interruption (a call, Siri, another app taking the audio), when the
    // hardware changes (headphones, an interface, a new sample rate) and when the media services reset. Each case
    // rebuilds what was running — same input, synth and drums back on — at whatever sample rate the hardware now has.
    private var wantsAudio: Bool { current != .off || synthOn }

    private func observeEngine() {
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, !self.interrupted, self.wantsAudio else { return }
            self.rebuild()
        }
    }

    private func interruption(_ n: Notification) {
        guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            interrupted = true   // the system has stopped the engine
        case .ended:
            interrupted = false
            let opts = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            if opts.contains(.shouldResume) && wantsAudio { rebuild() }
            else if wantsAudio { onStatus?("Audio was interrupted. Choose the input again to resume.") }
        @unknown default:
            break
        }
    }

    private func routeChange(_ n: Notification) {
        guard !interrupted, wantsAudio else { return }
        // A configuration change usually follows and rebuilds; if the engine stopped without one, restart here.
        if !engine.isRunning { rebuild() }
    }

    private func mediaReset() {
        // Every AVAudio object is gone: start over with a new engine.
        tapped = nil; mixerTapped = false; demoNode = nil; player = nil; synthNode = nil
        if trackActive { trackActive = false; trackDetach?() }
        engine = AVAudioEngine()
        observeEngine()
        interrupted = false
        if wantsAudio { rebuild() }
    }

    /// Video export: the live engine stops (the exporter renders the synths itself); `restart()` brings it back.
    func pauseForExport() { engine.stop() }

    /// PANIC!: the engine is stopped, reset and started again with the same input and the synth node (a fresh one,
    /// prepared at the current hardware rate). Also clears a stuck "interrupted" state, since the user asked for sound.
    func restart() {
        interrupted = false
        engine.stop()
        engine.reset()
        try? AVAudioSession.sharedInstance().setActive(true)
        if wantsAudio { rebuild() }
    }

    /// Stops everything and starts the same input (and the synth node, at the current hardware rate) again.
    private func rebuild() {
        let choice = current, url = currentFile
        let hadRecordTap = recordSink != nil
        stop()
        if let n = synthNode { engine.detach(n); synthNode = nil }   // re-created (and the synth re-prepared) at the new rate
        if choice != .off, choice != .bridge, choice != .host {
            let status = start(choice, file: url)
            onStatus?(status)
        } else if synthOn {
            updateSynth()
        }
        if hadRecordTap { updateRecordTap() }
    }

    /// Asks for 48 kHz and a short hardware buffer: 128 frames (2.7 ms) while the synth or the drum machine plays, so
    /// keys and pads feel immediate; 256 frames otherwise (analysis only), which costs less battery. The hardware may
    /// grant something else (Bluetooth, some interfaces); everything follows the rate it actually runs at.
    private func applyBufferPreference() {
        let s = AVAudioSession.sharedInstance()
        try? s.setPreferredSampleRate(preferredRate)
        let frames = synthOn ? latency.playFrames : (batterySaver ? max(1024, latency.idleFrames) : latency.idleFrames)
        try? s.setPreferredIOBufferDuration(Double(frames) / preferredRate)
    }

    // ---- Settings: audio engine sample rate, latency, battery saving
    var preferredRate: Double = 48_000
    var latency: AudioLatency = .balanced
    var batterySaver = false
    /// New settings: the buffer applies at once; a new sample rate restarts the engine (the synth node is made again).
    func applySettings(rate: Double, latency: AudioLatency, batterySaver: Bool) {
        let rateChanged = rate != preferredRate
        preferredRate = rate; self.latency = latency; self.batterySaver = batterySaver
        if rateChanged && (engine.isRunning || wantsAudio) { restart() }
        else if engine.isRunning { applyBufferPreference() }
    }
    /// What the hardware actually runs at, for Settings ("48 kHz · 128 frames (2.7 ms)").
    var engineInfo: String {
        let s = AVAudioSession.sharedInstance()
        let sr = s.sampleRate, frames = Int((s.ioBufferDuration * sr).rounded())
        let khz = sr.truncatingRemainder(dividingBy: 1000) == 0 ? String(format: "%.0f", sr / 1000) : String(format: "%.1f", sr / 1000)
        return "Running at \(khz) kHz · \(frames) frames (\(String(format: "%.1f", s.ioBufferDuration * 1000)) ms)" + (engine.isRunning ? "" : " · audio engine idle")
    }

    /// Background audio off: stop when the app goes to the background, start again when it comes back.
    private var pausedForBackground = false
    func enterBackground(keepRunning: Bool) {
        guard !keepRunning, engine.isRunning else { return }
        pausedForBackground = true
        engine.pause()
    }
    func enterForeground() {
        guard pausedForBackground else { return }
        pausedForBackground = false
        try? AVAudioSession.sharedInstance().setActive(true)
        if wantsAudio { restart() }
    }

    /// Attaches the synth node once (prepared before it can render) and keeps the engine running while the synth is on,
    /// even with no input chosen. With the synth off and no input, the engine stops to save power.
    private var synthRate: Double = 0
    private func updateSynth() {
        guard let sp = spectra else { return }
        if engine.isRunning { applyBufferPreference() }   // shorter buffer while playing, longer when only analysing
        if synthOn {
            // the hardware rate changed since the node was made (and the engine is stopped): make it again
            if let n = synthNode, !engine.isRunning, AVAudioSession.sharedInstance().sampleRate != synthRate { engine.detach(n); synthNode = nil }
            if synthNode == nil {
                if !engine.isRunning { try? session(record: current == .mic) }
                let sr = AVAudioSession.sharedInstance().sampleRate
                sp.prepare(sampleRate: sr, maxFrames: 4096)   // the engine is stopped or the node not attached yet: nothing renders
                synthRate = sr
                let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
                let ring = synthRing, mono = synthMono
                let node = AVAudioSourceNode(format: fmt) { _, _, frameCount, abl -> OSStatus in
                    let b = UnsafeMutableAudioBufferListPointer(abl)
                    guard b.count >= 2, let l = b[0].mData?.assumingMemoryBound(to: Float.self),
                          let r = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                    var done = 0; let total = Int(frameCount)
                    while done < total {   // [RT] no allocation, no locks
                        let n = min(4096, total - done)
                        sp.render(l + done, r + done, frames: n)
                        for i in 0..<n { mono[i] = 0.5 * (l[done + i] + r[done + i]) }
                        ring.write(mono, count: n)
                        done += n
                    }
                    return noErr
                }
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: fmt)
                synthNode = node
            }
            if !engine.isRunning { try? session(record: current == .mic); try? engine.start(); onSampleRate?(AVAudioSession.sharedInstance().sampleRate) }
        } else if current == .off, engine.isRunning {
            engine.stop()
        }
    }
    /// Recording: receives what you hear (the main mix), or the microphone in microphone mode. Called on an audio thread.
    var recordSink: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)? { didSet { updateRecordTap() } }
    private var mixerTapped = false
    /// Format of the buffers `recordSink` gets for the current input.
    var recordFormat: AVAudioFormat {
        current == .mic ? engine.inputNode.outputFormat(forBus: 0) : engine.mainMixerNode.outputFormat(forBus: 0)
    }

    private func updateRecordTap() {
        let want = recordSink != nil && current != .mic && engine.isRunning
        if want && !mixerTapped {
            let mixer = engine.mainMixerNode
            mixer.installTap(onBus: 0, bufferSize: 2048, format: mixer.outputFormat(forBus: 0)) { [weak self] buf, when in self?.recordSink?(buf, when) }
            mixerTapped = true
        } else if !want && mixerTapped {
            engine.mainMixerNode.removeTap(onBus: 0); mixerTapped = false
        }
    }

    /// Starts an input and returns a short status line for the UI.
    func start(_ choice: AudioInputChoice, file url: URL?) -> String {
        stop()
        current = choice
        currentFile = url
        defer { updateRecordTap(); if synthOn { updateSynth() } }
        do {
            switch choice {
            case .demo:
                try session(record: false)
                let sr = AVAudioSession.sharedInstance().sampleRate
                synth.sampleRate = sr
                let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
                let synth = self.synth, ring = self.ring
                let node = AVAudioSourceNode(format: fmt) { _, _, frameCount, abl -> OSStatus in
                    let buffers = UnsafeMutableAudioBufferListPointer(abl)
                    guard let out = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                    synth.render(into: out, frames: Int(frameCount))
                    ring.write(out, count: Int(frameCount)) // realtime-safe
                    for i in 1..<buffers.count { buffers[i].mData?.copyMemory(from: out, byteCount: Int(frameCount) * 4) }
                    return noErr
                }
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: fmt)
                node.volume = hearDemo ? 0.8 : 0
                demoNode = node
                try engine.start()
                onSampleRate?(sr)
                return "Built-in demo beat at the set tempo."

            case .mic:
                guard AVAudioApplication.shared.recordPermission != .denied else {
                    return "Microphone access is off. Enable it in Settings › Privacy › Microphone."
                }
                if AVAudioApplication.shared.recordPermission == .undetermined {
                    AVAudioApplication.requestRecordPermission { granted in
                        DispatchQueue.main.async { if granted { _ = self.start(.mic, file: nil) } }
                    }
                    return "Waiting for microphone permission…"
                }
                try session(record: true)
                let input = engine.inputNode
                let fmt = input.outputFormat(forBus: 0)
                installTap(on: input, format: fmt)
                try engine.start()
                onSampleRate?(fmt.sampleRate)
                return "Listening to \(AVAudioSession.sharedInstance().currentRoute.inputs.first?.portName ?? "the microphone")."

            case .file:
                guard let url else { return "Choose an audio file." }
                try session(record: false)
                let f = try AVAudioFile(forReading: url)
                file = f
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: f.processingFormat)
                installTap(on: p, format: f.processingFormat)
                try engine.start()
                scheduleLoop(p, f)
                p.play()
                player = p
                onSampleRate?(f.processingFormat.sampleRate)
                return "Playing \(url.lastPathComponent) (looping)."

            case .track:
                try session(record: false)
                guard let p = trackAttach?(engine), let sr = trackSampleRate?() else { return "Load a track first." }
                installTap(on: p, format: p.outputFormat(forBus: 0))
                trackActive = true
                try engine.start()
                onSampleRate?(sr)
                return "Track timeline: scenes follow the song; tap the timeline to seek, drag to loop."

            case .bridge, .host:
                return ""
            case .off:
                return "No audio. Choose the demo beat, the microphone, a file or a track when you want sound."
            }
        } catch {
            return "Audio couldn't start: \(error.localizedDescription)"
        }
    }

    func stop() {
        if mixerTapped { engine.mainMixerNode.removeTap(onBus: 0); mixerTapped = false }
        current = .off
        if let t = tapped { t.removeTap(onBus: 0); tapped = nil }
        player?.stop()
        engine.stop()
        if let d = demoNode { engine.detach(d); demoNode = nil }
        if let p = player { engine.detach(p); player = nil }
        if trackActive { trackActive = false; trackDetach?() }
        file = nil
    }

    private func session(record: Bool) throws {
        let s = AVAudioSession.sharedInstance()
        if record {
            try s.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
        applyBufferPreference()   // before activating, so the hardware starts with them
        try s.setActive(true)
    }

    private func installTap(on node: AVAudioNode, format: AVAudioFormat) {
        let ring = self.ring
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buf, when in
            guard let self, let ch = buf.floatChannelData else { return }
            if self.current == .mic { self.recordSink?(buf, when) }
            let n = min(Int(buf.frameLength), self.mono.count)
            let chans = Int(buf.format.channelCount)
            self.mono.withUnsafeMutableBufferPointer { m in
                for i in 0..<n {
                    var s: Float = 0
                    for c in 0..<chans { s += ch[c][i] }
                    m[i] = s / Float(max(chans, 1))
                }
                ring.write(m.baseAddress!, count: n)
            }
        }
        tapped = node
    }

    private func scheduleLoop(_ p: AVAudioPlayerNode, _ f: AVAudioFile) {
        p.scheduleFile(f, at: nil, completionCallbackType: .dataPlayedBack) { [weak self, weak p] _ in
            DispatchQueue.main.async {
                guard let self, let p, self.player === p, let f = self.file else { return }
                self.scheduleLoop(p, f)
            }
        }
    }
}

/// The same four-on-the-floor pattern as the web build's demo beat: kick, hats,
/// snare and a saw bass, synthesised sample by sample (no allocation on the audio thread).
final class DemoBeat {
    var bpm: Double = 120
    var sampleRate: Double = 48_000
    private var sample: Int64 = 0
    private var step = -1
    private var kickT = 10.0, hatT = 10.0, snareT = 10.0, bassT = 10.0
    private var kickPhase = 0.0, bassPhase = 0.0, bassFreq = 55.0
    private var hatAmp = 0.0, noise: UInt32 = 0x1234567, lastNoise: Float = 0, bassLP: Float = 0
    /// Bass note per step (0 = rest): a fixed table, so the audio thread does no hashing.
    private let bassSteps: [Double] = [55, 0, 0, 55, 0, 0, 65.4, 0, 49, 0, 55, 73.4, 0, 0, 61.7, 0]

    func render(into out: UnsafeMutablePointer<Float>, frames: Int) {
        let sr = sampleRate, dt = 1.0 / sr
        let stepLen = max(1, Int64(sr * 60.0 / max(bpm, 20) / 4.0))
        for i in 0..<frames {
            let s = Int((sample / stepLen) % 16)
            if s != step {
                step = s
                if s % 4 == 0 { kickT = 0; kickPhase = 0 }
                if s % 2 == 1 || s == 14 { hatT = 0; hatAmp = s % 4 == 2 ? 0.35 : 0.18 }
                if s == 4 || s == 12 { snareT = 0 }
                let f = bassSteps[s]
                if f > 0 { bassT = 0; bassFreq = f * ((sample / (stepLen * 64)) % 2 == 1 ? 1.122 : 1) }
            }
            noise ^= noise << 13; noise ^= noise >> 17; noise ^= noise << 5
            let n = Float(Int32(bitPattern: noise)) / Float(Int32.max)

            var v: Float = 0
            if kickT < 0.4 {
                let f = 42 + 98 * exp(-kickT * 20)
                kickPhase += 2 * .pi * f * dt
                v += Float(sin(kickPhase) * exp(-kickT * 9)) * 0.9
                kickT += dt
            }
            if hatT < 0.08 { v += (n - lastNoise) * 0.5 * Float(hatAmp * exp(-hatT * 60)); hatT += dt }
            if snareT < 0.2 { v += n * Float(0.45 * exp(-snareT * 18)) + Float(sin(2 * .pi * 185 * snareT) * exp(-snareT * 25) * 0.2); snareT += dt }
            if bassT < 0.25 {
                bassPhase = (bassPhase + bassFreq * dt).truncatingRemainder(dividingBy: 1)
                let saw = Float(bassPhase * 2 - 1)
                let cutoff = Float(min(0.5, (140 + 760 * exp(-bassT * 14)) / sr * 6.28))
                bassLP += (saw - bassLP) * cutoff
                v += bassLP * Float(0.32 * exp(-bassT * 12))
                bassT += dt
            }
            lastNoise = n
            out[i] = max(-1, min(1, v * 0.8))
            sample += 1
        }
    }
}
