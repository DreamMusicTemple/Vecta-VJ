import Foundation
@_implementationOnly import VectaCBridge

/// Swift view of the Rust `VCFeatures`.
public struct AudioFeatures: Sendable {
    public var low: Float = 0, mid: Float = 0, high: Float = 0, level: Float = 0
    public var beat: Float = 0, lfo: Float = 0.5, onset: Float = 0
    /// LFOs 2–4 (LFO 1 is `lfo`), filled by LFOEngine each frame.
    public var lfo2: Float = 0.5, lfo3: Float = 0.5, lfo4: Float = 0.5
    /// Touch strips 1–3 (0 while untouched), set by the engine each frame.
    public var strip1: Float = 0, strip2: Float = 0, strip3: Float = 0
    public var bpm: Float = 120, phase: Float = 0
    public var beatCount: UInt32 = 0
    public var spectrum = [Float](repeating: 0, count: 64)
    public var waveform = [Float](repeating: 0.5, count: 256)
    /// Pitch tracking (Rust YIN): Hz, confidence 0…1, and 0…1 on a log scale 55 Hz – 1760 Hz.
    public var pitchHz: Float = 0, pitchConf: Float = 0, pitchN: Float = 0
    /// Custom modifier outputs by id (filled by ModifierEngine each frame).
    public var custom: [String: Float] = [:]
    /// Spectral centroid and flux, 0…1 (computed from `spectrum` by VisualLinkRuntime, same formula as the web build).
    public var centroid: Float = 0, flux: Float = 0
    /// Vektur Spectra signals by key (VisualLink.synthSignals) and Visual Link offsets by target key, filled per frame.
    public var synth: [String: Float] = [:]
    public var link: [String: Float] = [:]
    public init() {}

    public func value(_ s: ModSource) -> Float {
        switch s {
        case .none: return 0
        case .low: return low
        case .mid: return mid
        case .high: return high
        case .level: return level
        case .beat: return beat
        case .lfo: return lfo
        case .lfo2: return lfo2
        case .lfo3: return lfo3
        case .lfo4: return lfo4
        case .strip1: return strip1
        case .strip2: return strip2
        case .strip3: return strip3
        case .pitch: return pitchN
        case .centroid: return centroid
        case .flux: return flux
        case .custom, .synth: return 0
        }
    }
    public func value(_ m: Modulation) -> Float {
        switch m.src {
        case .custom: return custom[m.mod ?? ""] ?? 0
        case .synth: return synth[m.mod ?? ""] ?? 0
        default: return value(m.src)
        }
    }
    /// Visual Link offset (fraction of a parameter's range) for a parameter of this name.
    public func linkOffset(_ name: String) -> Float {
        if link.isEmpty { return 0 }
        guard let cls = VisualLink.targetsByName[name.lowercased()] else { return 0 }
        var o: Float = 0
        for c in cls { o += link[c] ?? 0 }
        return o
    }
    /// Visual Link offset for a master target ("m.hue", "m.sat", "m.bright", "m.xf").
    public func linkMaster(_ key: String) -> Float { link[key] ?? 0 }
}

/// Offline tempo detection for imported tracks (Rust `vc_detect_tempo`; same algorithm as the web build).
public enum TempoDetector {
    /// `mono` samples at `sampleRate`. Returns BPM (70–185), first-downbeat time (s) and a confidence score.
    public static func detect(_ mono: [Float], sampleRate: Double) -> (bpm: Double, offset: Double, confidence: Double) {
        AudioCore.detectTempo(mono, sampleRate: sampleRate)
    }
    /// Energy envelope for song-section detection (kept with the track, so sections can be re-detected after a tempo fix).
    public static func envelope(_ mono: [Float], sampleRate: Double) -> [Float] {
        AudioCore.energyEnvelope(mono, sampleRate: sampleRate)
    }
}

/// Where analysis audio comes from.
public enum AudioFeed {
    /// AUv3 plug-in: the C++ kernel captures the host track's audio.
    case pluginKernel(PluginKernel)
    /// Standalone app: microphone / file / demo beat written into a ring buffer.
    case ring(AudioRing)
    /// Standalone app reading features published by a running Vektur VJ plug-in instance.
    case bridge
    case none
}

/// Lock-free ring buffer (C++) shared between an audio callback and the render loop.
public final class AudioRing: @unchecked Sendable {
    let raw: OpaquePointer
    public init(capacity: UInt32 = 1 << 16) { raw = vd_ring_create(capacity) }
    deinit { vd_ring_destroy(raw) }
    /// Realtime-safe.
    public func write(_ p: UnsafePointer<Float>, count: Int) { _ = vd_ring_write(raw, p, UInt32(count)) }
    func read(into p: UnsafeMutablePointer<Float>, max: Int) -> Int { Int(vd_ring_read(raw, p, UInt32(max))) }
    var available: Int { Int(vd_ring_available(raw)) }
}

/// The AUv3 render kernel (C++). The extension's render block calls straight into it.
public final class PluginKernel: @unchecked Sendable {
    public let raw: UnsafeMutableRawPointer
    private var lastSerial: UInt32 = 0
    public init() { raw = UnsafeMutableRawPointer(vd_kernel_create()!) }
    deinit { vd_kernel_destroy(OpaquePointer(raw)) }
    var ptr: OpaquePointer { OpaquePointer(raw) }

    public func prepare(sampleRate: Double, channels: UInt32, maxFrames: UInt32) { vd_kernel_prepare(ptr, sampleRate, channels, maxFrames) }
    public var sampleRate: Double { vd_kernel_sample_rate(ptr) }
    public func setParam(_ address: UInt32, _ value: Float) { vd_kernel_set_param(ptr, address, value) }
    public func param(_ address: UInt32) -> Float { vd_kernel_get_param(ptr, address) }
    /// True once per batch of host-side parameter changes.
    func paramsChanged() -> Bool {
        let s = vd_kernel_param_serial(ptr)
        defer { lastSerial = s }
        return s != lastSerial
    }
    func readMIDI(_ handler: (UInt8, UInt8, UInt8) -> Void) {
        var buf = [UInt8](repeating: 0, count: 96)
        while true {
            let n = Int(vd_kernel_read_midi(ptr, &buf, 32))
            if n == 0 { break }
            for i in 0..<n { handler(buf[i * 3], buf[i * 3 + 1], buf[i * 3 + 2]) }
        }
    }
    func hostContext() -> (beat: Double, tempo: Double)? {
        hostTransport().map { ($0.beat, $0.tempo) }
    }
    /// Host song position (beats), tempo and whether the host transport is running.
    func hostTransport() -> (beat: Double, tempo: Double, playing: Bool)? {
        var b = 0.0, t = 0.0; var playing: Int32 = 0
        return vd_kernel_host_context(ptr, &b, &t, &playing) != 0 ? (b, t, playing != 0) : nil
    }

    public enum Param {
        public static let crossfader: UInt32 = 0, master: UInt32 = 1, scene: UInt32 = 2, blackout: UInt32 = 3, strobe: UInt32 = 4, wet: UInt32 = 5
        public static let masterSpeed: UInt32 = 6, hue: UInt32 = 7, saturation: UInt32 = 8
        public static func layer(_ i: Int) -> UInt32 { 16 + UInt32(i) }
        public static func layerSpeed(_ i: Int) -> UInt32 { 24 + UInt32(i) }
        public static func macro(_ i: Int) -> UInt32 { 32 + UInt32(i) }   // macros 1–16 → 32…47
        public static func layerFX(_ i: Int) -> UInt32 { 48 + UInt32(i) }
        /// Vektur Spectra: 0 XY X, 1 XY Y, 2…5 synth macros 1–4 → 56…61
        public static func synth(_ i: Int) -> UInt32 { 56 + UInt32(i) }
    }
}

/// Cross-process feature sharing via an App Group file (plug-in writes, app reads).
final class FeatureBridge {
    private let raw: OpaquePointer
    let isWriter: Bool
    init?(writer: Bool) {
        guard let dir = AppGroup.container else { return nil }
        let path = dir.appendingPathComponent("audio-bridge.shm").path
        guard let r = vd_bridge_open(path, writer ? 1 : 0) else { return nil }
        raw = r; isWriter = writer
    }
    deinit { vd_bridge_close(raw) }
    func write(_ f: VCFeatures) {
        var copy = f
        withUnsafeBytes(of: &copy) { vd_bridge_write(raw, $0.baseAddress, UInt32($0.count), Date().timeIntervalSince1970) }
    }
    func read() -> (VCFeatures, age: Double)? {
        var f = VCFeatures(); var ts = 0.0
        let ok = withUnsafeMutableBytes(of: &f) { vd_bridge_read(raw, $0.baseAddress, UInt32($0.count), &ts) }
        return ok != 0 ? (f, Date().timeIntervalSince1970 - ts) : nil
    }
}

/// Wraps the Rust analyzer. Called from the main-thread render loop once per frame.
final class AudioCore {
    private let analyzer: OpaquePointer
    private var scratch = [Float](repeating: 0, count: 1 << 15)
    private var scratch2 = [Float](repeating: 0, count: 1 << 15)
    /// Standalone app: the synth's own ring (each ring has exactly one producer thread). Summed sample-aligned with the input.
    var auxRing: AudioRing?
    private var raw = VCFeatures()
    var feed: AudioFeed = .none { didSet { bridgeReader = nil } }
    private var bridgeReader: FeatureBridge?
    private var bridgeWriter: FeatureBridge?
    private(set) var features = AudioFeatures()
    private(set) var bridgeAlive = false
    private var fallbackSampleRate: Double = 48_000

    /// When true (plug-in), every analysed frame is published for the standalone app.
    var publishToBridge = false

    init() {
        analyzer = vc_analyzer_new(48_000)
        AppGroup.ensureFolders()
    }
    deinit { vc_analyzer_free(analyzer) }

    func setSampleRate(_ sr: Double) { fallbackSampleRate = sr; vc_analyzer_set_sample_rate(analyzer, Float(sr)) }
    /// Offline export: the analyser hears exactly the samples rendered for each frame (feed `.none` meanwhile).
    func pushOffline(_ p: UnsafePointer<Float>, _ n: Int) { if n > 0 { vc_analyzer_push(analyzer, p, UInt32(n)) } }
    func setAnalyzerRate(_ sr: Double) { vc_analyzer_set_sample_rate(analyzer, Float(sr)) }
    var sampleRateInUse: Double { fallbackSampleRate }
    func setBPM(_ bpm: Float) { vc_analyzer_set_bpm(analyzer, bpm) }
    func setSync(_ s: TempoSync) { userSync = s; if !followingExternal { vc_analyzer_set_sync(analyzer, s.rustMode) } }
    func setGain(_ g: Float) { vc_analyzer_set_gain(analyzer, g) }
    func setSensitivity(_ s: Float) { vc_analyzer_set_sensitivity(analyzer, s) }
    func tap() { vc_analyzer_tap(analyzer, CACurrentMediaTimeSafe()) }

    /// When set (an imported track is playing), the tempo clock follows this beat position
    /// instead of the INT/AUDIO/HOST clock, so visuals and scenes lock to the song.
    var externalBeat: (beat: Double, tempo: Double)?
    private var userSync: TempoSync = .int
    private var followingExternal = false

    /// Energy envelope for song-section detection (Rust `vc_energy_envelope`): bass, all, treble per 100 ms.
    static func energyEnvelope(_ mono: [Float], sampleRate: Double) -> [Float] {
        let maxFrames = UInt32(min(Double(mono.count) / max(sampleRate * 0.1, 1) + 1, 200_000))
        var out = [Float](repeating: 0, count: Int(maxFrames) * 3)
        let n = mono.withUnsafeBufferPointer { m in out.withUnsafeMutableBufferPointer { o in
            vc_energy_envelope(m.baseAddress, UInt64(m.count), Float(sampleRate), o.baseAddress, maxFrames) } }
        return Array(out.prefix(Int(n) * 3))
    }
    /// First bar of each song section (Rust `vc_detect_sections`; same algorithm as the web build). count 0 = automatic.
    static func detectSections(_ env: [Float], bpm: Double, offset: Double, count: Int) -> [Int] {
        var out = [UInt32](repeating: 0, count: 64)
        let n = env.withUnsafeBufferPointer { e in out.withUnsafeMutableBufferPointer { o in
            vc_detect_sections(e.baseAddress, UInt32(e.count / 3), 0.1, Float(bpm), Float(offset), UInt32(max(0, count)), o.baseAddress, 64) } }
        return out.prefix(Int(n)).map { Int($0) }
    }

    /// Offline tempo + first-downbeat detection for an imported track (Rust `vc_detect_tempo`).
    /// Runs in a fraction of a second for a typical song; call it off the main thread.
    static func detectTempo(_ mono: [Float], sampleRate: Double) -> (bpm: Double, offset: Double, confidence: Double) {
        let r = mono.withUnsafeBufferPointer { vc_detect_tempo($0.baseAddress, UInt64($0.count), Float(sampleRate)) }
        return (Double(r.bpm), Double(r.offset), Double(r.confidence))
    }

    func tick(dt: Float) -> AudioFeatures {
        if let e = externalBeat {
            if !followingExternal { vc_analyzer_set_sync(analyzer, TempoSync.host.rustMode); followingExternal = true }
            vc_analyzer_set_host_beat(analyzer, e.beat, e.tempo)
        } else if followingExternal {
            followingExternal = false
            vc_analyzer_set_sync(analyzer, userSync.rustMode)
        }
        switch feed {
        case .pluginKernel(let k):
            vc_analyzer_set_sample_rate(analyzer, Float(k.sampleRate))
            drain { vd_kernel_read_audio(k.ptr, $0, $1) }
            if externalBeat == nil, let ctx = k.hostContext() { vc_analyzer_set_host_beat(analyzer, ctx.beat, ctx.tempo) }
            vc_analyzer_process(analyzer, dt, &raw)
        case .ring(let r):
            if let aux = auxRing { drainMixed(r, aux) } else { drain { vd_ring_read(r.raw, $0, $1) } }
            vc_analyzer_process(analyzer, dt, &raw)
        case .bridge:
            if bridgeReader == nil { bridgeReader = FeatureBridge(writer: false) }
            if let r = bridgeReader?.read(), r.age < 1.0 {
                raw = r.0; bridgeAlive = true
                vc_analyzer_set_bpm(analyzer, r.0.bpm)
            } else {
                bridgeAlive = false
                vc_analyzer_process(analyzer, dt, &raw) // keep the clock running
            }
        case .none:
            vc_analyzer_process(analyzer, dt, &raw)
        }
        if publishToBridge {
            if bridgeWriter == nil { bridgeWriter = FeatureBridge(writer: true) }
            bridgeWriter?.write(raw)
        }
        features = AudioCore.convert(raw)
        return features
    }

    /// Two live streams (input + synth) are summed sample by sample. When only one has data and it has built up more
    /// than ~40 ms, the other is treated as silent and that one is analysed alone.
    private func drainMixed(_ a: AudioRing, _ b: AudioRing) {
        let cap = scratch.count
        scratch.withUnsafeMutableBufferPointer { s1 in scratch2.withUnsafeMutableBufferPointer { s2 in
            while true {
                let na = a.available, nb = b.available
                if na > 0 && nb > 0 {
                    let n = min(na, nb, cap)
                    _ = a.read(into: s1.baseAddress!, max: n); _ = b.read(into: s2.baseAddress!, max: n)
                    for i in 0..<n { s1[i] += s2[i] }
                    vc_analyzer_push(analyzer, s1.baseAddress!, UInt32(n))
                } else if na >= 2048 && nb == 0 {
                    let n = a.read(into: s1.baseAddress!, max: cap); vc_analyzer_push(analyzer, s1.baseAddress!, UInt32(n))
                } else if nb >= 2048 && na == 0 {
                    let n = b.read(into: s2.baseAddress!, max: cap); vc_analyzer_push(analyzer, s2.baseAddress!, UInt32(n))
                } else { break }
            }
        } }
    }

    private func drain(_ read: (UnsafeMutablePointer<Float>, UInt32) -> UInt32) {
        scratch.withUnsafeMutableBufferPointer { buf in
            while true {
                let n = read(buf.baseAddress!, UInt32(buf.count))
                if n == 0 { break }
                vc_analyzer_push(analyzer, buf.baseAddress!, n)
                if n < UInt32(buf.count) { break }
            }
        }
    }

    static func convert(_ r: VCFeatures) -> AudioFeatures {
        var f = AudioFeatures()
        f.low = r.low; f.mid = r.mid; f.high = r.high; f.level = r.level
        f.beat = r.beat; f.lfo = r.lfo; f.onset = r.onset; f.bpm = r.bpm; f.phase = r.phase; f.beatCount = r.beat_count
        f.pitchHz = r.pitch_hz; f.pitchConf = r.pitch_conf; f.pitchN = r.pitch_n
        var s = r.spectrum, w = r.waveform
        withUnsafeBytes(of: &s) { f.spectrum = Array($0.bindMemory(to: Float.self)) }
        withUnsafeBytes(of: &w) { f.waveform = Array($0.bindMemory(to: Float.self)) }
        return f
    }
}

func CACurrentMediaTimeSafe() -> Double { ProcessInfo.processInfo.systemUptime }

/// Shared container used by the app and the plug-in (media files, compositions, audio bridge).
public enum AppGroup {
    public static let identifier = "group.com.dreammusictemple.vekturvj.shared"
    public static var container: URL? {
        if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) { return u }
        // Fallback (e.g. App Group not yet configured): the process's own Application Support.
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("VectaVJ", isDirectory: true)
    }
    public static var media: URL? { container?.appendingPathComponent("Media", isDirectory: true) }
    public static var compositions: URL? { container?.appendingPathComponent("Compositions", isDirectory: true) }
    static func ensureFolders() {
        for u in [container, media, compositions].compactMap({ $0 }) {
            try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        }
    }
}
