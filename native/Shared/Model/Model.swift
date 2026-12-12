import Foundation

// Composition model. The JSON layout matches the web build exactly, so a set
// exported from the browser opens in the iPad app and the other way round.

public enum ModSource: String, Codable, CaseIterable, Sendable {
    case none, low, mid, high, level, beat, lfo, pitch
    /// LFOs 2–4 of the set (`.lfo` is LFO 1; see LFO.swift).
    case lfo2, lfo3, lfo4
    /// The three touch strips below the MPC pads (their position while touched, 0 otherwise).
    case strip1, strip2, strip3
    /// Spectral centroid (brightness) and spectral flux (change) of the analysed audio.
    case centroid, flux
    /// A custom modifier from the set (`Modulation.mod` holds its id).
    case custom = "mod"
    /// A Vektur Spectra signal (`Modulation.mod` holds its key, see VisualLink.synthSignals).
    case synth = "syn"
    public init(from d: Decoder) throws { self = ModSource(rawValue: try d.singleValueContainer().decode(String.self)) ?? .none }
    public var label: String {
        switch self {
        case .none: return "~"
        case .low: return "LOW"
        case .mid: return "MID"
        case .high: return "HI"
        case .level: return "LVL"
        case .beat: return "BEAT"
        case .lfo: return "LFO1"
        case .lfo2: return "LFO2"
        case .lfo3: return "LFO3"
        case .lfo4: return "LFO4"
        case .strip1: return "STRP1"
        case .strip2: return "STRP2"
        case .strip3: return "STRP3"
        case .pitch: return "PITCH"
        case .centroid: return "BRITE"
        case .flux: return "FLUX"
        case .custom: return "MOD"
        case .synth: return "SYN"
        }
    }
    /// Built-in sources in ~ button order (custom modifiers follow them, see VJStore.nextModulation).
    public static let builtIns: [ModSource] = [.none, .low, .mid, .high, .level, .beat, .lfo, .lfo2, .lfo3, .lfo4, .strip1, .strip2, .strip3, .centroid, .flux, .pitch]
    public var next: ModSource {
        let all = ModSource.builtIns
        return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
    }
}

public struct Modulation: Codable, Hashable, Sendable {
    public var src: ModSource
    public var amt: Float
    /// Custom modifier id when `src == .custom`.
    public var mod: String?
    public init(src: ModSource, amt: Float, mod: String? = nil) { self.src = src; self.amt = amt; self.mod = mod }
}

public struct EffectInstance: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var type: String
    public var on: Bool
    public var params: [String: Float]
    public var mods: [String: Modulation]

    public init(type: String, params overrides: [String: Float] = [:]) {
        id = UID.make()
        self.type = type
        on = true
        var p = Library.fx(type)?.defaults ?? [:]
        for (k, v) in overrides { p[k] = v }
        params = p
        mods = [:]
    }

    enum CodingKeys: String, CodingKey { case id, type, on, params, mods }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UID.make()
        type = try c.decode(String.self, forKey: .type)
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? true
        params = try c.decodeIfPresent([String: Float].self, forKey: .params) ?? (Library.fx(type)?.defaults ?? [:])
        mods = try c.decodeIfPresent([String: Modulation].self, forKey: .mods) ?? [:]
    }
}

public enum ClipKind: String, Codable, Sendable {
    case gen, text, camera, media, patch, svg
    public init(from d: Decoder) throws { self = ClipKind(rawValue: try d.singleValueContainer().decode(String.self)) ?? .gen }
}

public struct Clip: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: ClipKind
    public var gen: String?
    public var name: String
    public var speed: Float
    public var params: [String: Float]
    public var mods: [String: Modulation]
    public var fx: [EffectInstance]
    public var text: String?
    /// Media file name inside the shared Media folder (video / image clips).
    public var file: String?
    /// Camera device unique ID (camera clips).
    public var device: String?
    public var missing: Bool?
    /// Text clips: font key (see `TextFonts`) and animation key (see `Library.textAnims`).
    public var font: String?
    public var anim: String?
    /// Patch clips: node graph (see Patch.swift).
    public var patch: PatchGraph?
    /// SVG clips: the file's text (kept in the set, so it travels with exports and banks). `anim` holds the animation.
    public var svg: String?
    /// Keyframe motion: the picture travels along this path in time with the tempo (MotionPath.swift).
    public var motion: MotionPath?

    public static func generator(_ key: String, name: String? = nil) -> Clip {
        let def = Library.gen(key)
        return Clip(id: UID.make(), kind: .gen, gen: key, name: name ?? def?.name ?? key, speed: 1,
                    params: def?.defaults ?? [:], mods: [:], fx: [], text: nil, file: nil, device: nil, missing: nil)
    }
    public static func text(_ s: String = "DREAM MUSIC TEMPLE") -> Clip {
        var c = Clip(id: UID.make(), kind: .text, gen: nil, name: "Text", speed: 1, params: Dictionary(uniqueKeysWithValues: Library.textParams.map { ($0.name, $0.def) }),
                     mods: [:], fx: [], text: s, file: nil, device: nil, missing: nil)
        c.font = "orbitron"; c.anim = "static"
        return c
    }
    public static func text(preset p: TextPreset) -> Clip {
        var c = Clip.text(p.text)
        c.name = p.name; c.font = p.font; c.anim = p.anim
        for (k, v) in p.params { c.params[k] = v }
        return c
    }
    public static func patch(_ g: PatchGraph = .starter(), name: String = "Patch") -> Clip {
        var c = Clip(id: UID.make(), kind: .patch, gen: nil, name: name, speed: 1, params: [:], mods: [:], fx: [], text: nil, file: nil, device: nil, missing: nil)
        c.patch = g
        return c
    }
    public static func svg(_ text: String, name: String = "SVG") -> Clip {
        var c = Clip(id: UID.make(), kind: .svg, gen: nil, name: name, speed: 1, params: Dictionary(uniqueKeysWithValues: Library.svgParams.map { ($0.name, $0.def) }),
                     mods: [:], fx: [], text: nil, file: nil, device: nil, missing: nil)
        c.svg = text; c.anim = "draw"
        return c
    }
    public static func camera(device: String?, name: String = "Camera") -> Clip {
        Clip(id: UID.make(), kind: .camera, gen: nil, name: name, speed: 1, params: ["Size": 1, "Hue": -1, "Pulse": 0],
             mods: [:], fx: [], text: nil, file: nil, device: device, missing: nil)
    }
    public static func media(file: String, name: String) -> Clip {
        Clip(id: UID.make(), kind: .media, gen: nil, name: name, speed: 1, params: ["Size": 1, "Hue": -1, "Pulse": 0],
             mods: [:], fx: [], text: nil, file: file, device: nil, missing: nil)
    }

    /// Parameter definitions shown in the Source card.
    public var paramDefs: [ParamDef] {
        if kind == .gen, let g = gen, let def = Library.gen(g) { return def.params }
        if kind == .gen { return [] }
        if kind == .text { return Library.textParams }
        if kind == .patch { return [] }
        if kind == .svg { return Library.svgParams }
        return Library.mediaParams
    }

    public func duplicated() -> Clip {
        var c = self
        c.id = UID.make()
        c.fx = fx.map { var f = $0; f.id = UID.make(); return f }
        if var g = c.patch { g.renewIDs(); c.patch = g }
        return c
    }

    init(id: String, kind: ClipKind, gen: String?, name: String, speed: Float, params: [String: Float], mods: [String: Modulation],
         fx: [EffectInstance], text: String?, file: String?, device: String?, missing: Bool?) {
        self.id = id; self.kind = kind; self.gen = gen; self.name = name; self.speed = speed; self.params = params
        self.mods = mods; self.fx = fx; self.text = text; self.file = file; self.device = device; self.missing = missing
    }

    enum CodingKeys: String, CodingKey { case id, kind, gen, name, speed, params, mods, fx, text, file, device, missing, font, anim, patch, svg, motion }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UID.make()
        kind = try c.decodeIfPresent(ClipKind.self, forKey: .kind) ?? .gen
        gen = try c.decodeIfPresent(String.self, forKey: .gen)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Clip"
        speed = try c.decodeIfPresent(Float.self, forKey: .speed) ?? 1
        params = try c.decodeIfPresent([String: Float].self, forKey: .params) ?? [:]
        mods = try c.decodeIfPresent([String: Modulation].self, forKey: .mods) ?? [:]
        // Unknown effect types are kept (ISF / Code Lab effects register after the set loads); the renderer skips them.
        fx = try c.decodeIfPresent([EffectInstance].self, forKey: .fx) ?? []
        text = try c.decodeIfPresent(String.self, forKey: .text)
        file = try c.decodeIfPresent(String.self, forKey: .file)
        device = try c.decodeIfPresent(String.self, forKey: .device)
        missing = try c.decodeIfPresent(Bool.self, forKey: .missing)
        font = try c.decodeIfPresent(String.self, forKey: .font)
        anim = try c.decodeIfPresent(String.self, forKey: .anim)
        patch = try c.decodeIfPresent(PatchGraph.self, forKey: .patch)
        svg = try c.decodeIfPresent(String.self, forKey: .svg)
        motion = try? c.decodeIfPresent(MotionPath.self, forKey: .motion)
        if kind == .text && font == nil { font = "chakra" }
    }
}

public enum CrossfaderSide: String, Codable, Sendable {
    case both = "-", a = "A", b = "B"
    public var next: CrossfaderSide { self == .both ? .a : (self == .a ? .b : .both) }
}

public struct Layer: Codable, Identifiable, Hashable, Sendable {
    /// Scenes a new composition starts with; compositions can grow to `Composition.maxScenes`.
    public static let defaultScenes = 8
    public var id: String
    public var name: String
    public var opacity: Float
    public var blend: Int
    public var mute: Bool
    public var solo: Bool
    public var xf: CrossfaderSide
    public var clips: [Clip?]
    public var active: Int
    public var fx: [EffectInstance]
    /// Autopilot: advance to the next clip every `auto` bars (0 = off).
    public var auto: Int
    /// Follows the master scene sequencer (SEQ button).
    public var seq: Bool
    /// Playback speed of every clip on the layer (× each clip's own speed and the master speed).
    public var speed: Float
    /// Where the layer's audio reactivity comes from: 0 = Vektur VJ's own input (the channel it is on, or the app's
    /// audio input), 1…8 = a Vektur VJ Send plug-in with that number on another channel of the host.
    public var audioFrom: Int = 0

    public init(index: Int, scenes: Int = Layer.defaultScenes) {
        id = UID.make(); name = "Layer \(index + 1)"; opacity = 1; blend = index == 0 ? 0 : 1
        mute = false; solo = false; xf = .both; clips = Array(repeating: nil, count: scenes); active = -1; fx = []; auto = 0; seq = true; speed = 1
    }

    public var activeClip: Clip? { active >= 0 && active < clips.count ? clips[active] : nil }

    enum CodingKeys: String, CodingKey { case id, name, opacity, blend, mute, solo, xf, clips, active, fx, auto, seq, speed, audioFrom }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UID.make()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Layer"
        opacity = try c.decodeIfPresent(Float.self, forKey: .opacity) ?? 1
        blend = try c.decodeIfPresent(Int.self, forKey: .blend) ?? 0
        mute = try c.decodeIfPresent(Bool.self, forKey: .mute) ?? false
        solo = try c.decodeIfPresent(Bool.self, forKey: .solo) ?? false
        xf = try c.decodeIfPresent(CrossfaderSide.self, forKey: .xf) ?? .both
        clips = try c.decodeIfPresent([Clip?].self, forKey: .clips) ?? [] // padded to the scene count by Composition
        active = try c.decodeIfPresent(Int.self, forKey: .active) ?? -1
        fx = try c.decodeIfPresent([EffectInstance].self, forKey: .fx) ?? []
        auto = try c.decodeIfPresent(Int.self, forKey: .auto) ?? 0
        seq = try c.decodeIfPresent(Bool.self, forKey: .seq) ?? true
        speed = try c.decodeIfPresent(Float.self, forKey: .speed) ?? 1
        audioFrom = min(max((try? c.decodeIfPresent(Int.self, forKey: .audioFrom)) ?? 0, 0), 8)
    }
}

/// One column of the grid: how many bars it lasts when the scene sequencer runs.
public struct SceneInfo: Codable, Hashable, Sendable {
    public var name: String = ""
    public var bars: Int = 4
    public init(name: String = "", bars: Int = 4) { self.name = name; self.bars = bars }
    enum CodingKeys: String, CodingKey { case name, bars }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        bars = max(1, try c.decodeIfPresent(Int.self, forKey: .bars) ?? 4)
    }
}

/// Scene loop: when on, playback wraps from `end` back to `start` (end = -1 means the last scene).
public struct SeqSettings: Codable, Hashable, Sendable {
    public var loop = false
    public var start = 0
    public var end = -1
    /// Scenes start and stop with the imported track.
    public var follow = false
    public init() {}
    enum CodingKeys: String, CodingKey { case loop, start, end, follow }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        loop = try c.decodeIfPresent(Bool.self, forKey: .loop) ?? false
        start = try c.decodeIfPresent(Int.self, forKey: .start) ?? 0
        end = try c.decodeIfPresent(Int.self, forKey: .end) ?? -1
        follow = try c.decodeIfPresent(Bool.self, forKey: .follow) ?? false
    }
}

/// Clip launching (same JSON as the web build's `S.launch`). `quant` beats: 0 = immediately, 1 = next beat, 4 = next
/// bar, 16 = next 4 bars. `trans` = transition length in beats (0 = cut). `style` 0 fade · 1 wipe · 2 luma · 3 glitch.
public struct LaunchSettings: Codable, Hashable, Sendable {
    public var quant: Double = 0
    public var trans: Double = 0
    public var style: Int = 0
    public init() {}
    enum CodingKeys: String, CodingKey { case quant, trans, style }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        quant = (try? c.decodeIfPresent(Double.self, forKey: .quant)) ?? 0
        trans = (try? c.decodeIfPresent(Double.self, forKey: .trans)) ?? 0
        style = (try? c.decodeIfPresent(Int.self, forKey: .style)) ?? 0
    }
    public static let quantOptions: [(Double, String)] = [(0, "Now"), (1, "Next beat"), (4, "Next bar"), (16, "Next 4 bars")]
    public static let transOptions: [(Double, String)] = [(0, "Cut"), (0.5, "½ beat"), (1, "1 beat"), (2, "2 beats"), (4, "1 bar"), (8, "2 bars")]
    public static let styleNames = ["Fade", "Wipe", "Luma", "Glitch"]
}

/// An ISF shader stored with the set (so the composition is portable).
public struct ShaderEntry: Codable, Hashable, Sendable {
    public var name: String
    public var src: String
    /// "generator" or "filter" (fixed by the user for Shadertoy-style code; detected for ISF).
    public var kind: String?
    /// nil / "isf" = ISF, "shadertoy" = Shadertoy-style GLSL (mainImage).
    public var lang: String?
    /// Shadertoy channels: "input", "audio", "feedback", "noise" or "none" for iChannel0–3.
    public var channels: [String]?
    public init(name: String, src: String, kind: String? = nil, lang: String? = nil, channels: [String]? = nil) {
        self.name = name; self.src = src; self.kind = kind; self.lang = lang; self.channels = channels
    }
    public var isShadertoy: Bool { lang == "shadertoy" }
}

/// Track loop settings saved with the set (same JSON as the web build's `S.trackLoop`).
/// - all: play to the end, then from the start (default) · once: play to the end and stop
/// - section: loop `a`…`b` seconds · scenes: loop scenes `from`…`to` against a section of the track that starts at
///   `startBar` (nil = where those scenes naturally sit) and lasts exactly as many bars as the scenes.
public struct TrackSync: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, Sendable, CaseIterable {
        case all, once, section, scenes
        public init(from d: Decoder) throws { self = Mode(rawValue: try d.singleValueContainer().decode(String.self)) ?? .all }
        public var label: String {
            switch self { case .all: return "Whole track, then repeat"; case .once: return "Play once"; case .section: return "Section"; case .scenes: return "In sync with scenes" }
        }
    }
    public var mode: Mode = .all
    public var a: Double = 0
    public var b: Double = 0
    public var from: Int = 0
    public var to: Int = 0
    public var startBar: Double?
    public init() {}
    enum CodingKeys: String, CodingKey { case mode, a, b, from, to, startBar }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        mode = (try? c.decodeIfPresent(Mode.self, forKey: .mode)) ?? .all
        a = (try? c.decodeIfPresent(Double.self, forKey: .a)) ?? 0; b = (try? c.decodeIfPresent(Double.self, forKey: .b)) ?? 0
        from = (try? c.decodeIfPresent(Int.self, forKey: .from)) ?? 0; to = (try? c.decodeIfPresent(Int.self, forKey: .to)) ?? 0
        startBar = try? c.decodeIfPresent(Double.self, forKey: .startBar)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode); try c.encode(a, forKey: .a); try c.encode(b, forKey: .b)
        try c.encode(from, forKey: .from); try c.encode(to, forKey: .to)
        if let s = startBar { try c.encode(s, forKey: .startBar) } else { try c.encodeNil(forKey: .startBar) }
    }
}

/// One of 16 macro sliders; drives any parameter path (and is an AUv3 automation parameter).
public struct MacroSlot: Codable, Hashable, Sendable {
    public var name: String
    public var path: String?
    public var v: Float
    public init(name: String, path: String? = nil, v: Float = 0) { self.name = name; self.path = path; self.v = v }
}

public struct Master: Codable, Hashable, Sendable {
    public var opacity: Float = 1
    public var fx: [EffectInstance] = []
    /// Speed of every clip (× layer and clip speed), hue shift (0…1 of the colour wheel) and saturation (0…2).
    public var speed: Float = 1
    public var hue: Float = 0
    public var sat: Float = 1
    public init(opacity: Float = 1, fx: [EffectInstance] = []) { self.opacity = opacity; self.fx = fx }
    enum CodingKeys: String, CodingKey { case opacity, fx, speed, hue, sat }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        opacity = try c.decodeIfPresent(Float.self, forKey: .opacity) ?? 1
        fx = try c.decodeIfPresent([EffectInstance].self, forKey: .fx) ?? []
        speed = try c.decodeIfPresent(Float.self, forKey: .speed) ?? 1
        hue = try c.decodeIfPresent(Float.self, forKey: .hue) ?? 0
        sat = try c.decodeIfPresent(Float.self, forKey: .sat) ?? 1
    }
}

public enum TempoSync: String, Codable, Sendable {
    case int, audio, host, midi
    public init(from d: Decoder) throws { self = TempoSync(rawValue: try d.singleValueContainer().decode(String.self)) ?? .int }
    /// MIDI clock drives the analyzer through the external-beat path, so its own mode is "internal".
    var rustMode: Int32 { switch self { case .int, .midi: return 0; case .audio: return 1; case .host: return 2 } }
    public var label: String { switch self { case .int: return "INT"; case .audio: return "AUDIO"; case .host: return "HOST"; case .midi: return "MIDI" } }
}

public struct Composition: Codable, Hashable, Sendable {
    public static let maxScenes = 32
    public static let maxLayers = 16
    public var v: Int = 2
    public var name: String
    public var bpm: Float
    public var xf: Float
    public var master: Master
    public var layers: [Layer]
    public var sync: TempoSync
    public var scenes: [SceneInfo]
    public var seq: SeqSettings
    public var shaders: [String: ShaderEntry]
    /// Custom audio-reactive modifiers (see Modifiers.swift).
    public var modifiers: [ModifierDef]
    /// 16 macro sliders.
    public var macros: [MacroSlot]
    /// How tapped clips and scenes start (quantise) and blend in (transition).
    public var launch: LaunchSettings
    /// How the imported track loops (whole song, once, a section, or in sync with a scene range).
    public var trackLoop: TrackSync
    /// Advanced Output: polygon slices for projection mapping.
    public var output: OutputMap
    /// Vektur Spectra, the built-in synth: on/off and its sound, stored by parameter key (same JSON as the web build).
    public var synth: SynthState
    /// Vektur Pulse, the drum machine (DrumState.swift).
    public var drums: DrumState
    /// Fonts you imported for text clips, stored inside the set so it opens the same anywhere (ImportedFonts.swift).
    public var fonts: [ImportedFont] = []
    /// Samples imported into Vektur Pulse tracks (WAV / FLAC files, stored in the set; see DrumSamples.swift).
    public var drumSamples: [DrumSampleFile] = []
    /// The four tempo-synced LFOs (ModSource .lfo … .lfo4).
    public var lfos: [LFODef] = LFODef.defaults
    /// Synths 2 and 3 (synth 1 is `synth`): each its own sound, MIDI channel (2 and 3 by default) and sequence.
    public var synths: [SynthState] = Composition.defaultExtraSynths
    public static var defaultExtraSynths: [SynthState] { (2...3).map { var s = SynthState(); s.p["midi.ch"] = Float($0); return s } }

    public init(name: String, layers: [Layer]) {
        self.name = name; bpm = 120; xf = 0.5; master = Master(); self.layers = layers; sync = .int
        scenes = Array(repeating: SceneInfo(), count: max(1, layers.map(\.clips.count).max() ?? Layer.defaultScenes))
        seq = SeqSettings(); shaders = [:]; modifiers = []; macros = Composition.defaultMacros; trackLoop = TrackSync(); launch = LaunchSettings(); output = OutputMap(); synth = SynthState(); drums = DrumState()
        normalizeScenes()
    }
    public static let macroCount = 16
    public static var defaultMacros: [MacroSlot] { (0..<macroCount).map { MacroSlot(name: "Macro \($0 + 1)") } }

    public static func empty() -> Composition { Composition(name: "Untitled", layers: (0..<3).map { Layer(index: $0) }) }

    public var sceneCount: Int { scenes.count }

    /// Makes every layer hold exactly one slot per scene.
    mutating func normalizeScenes() {
        let n = min(Composition.maxScenes, max(1, scenes.count, layers.map(\.clips.count).max() ?? 1))
        if scenes.count < n { scenes += Array(repeating: SceneInfo(), count: n - scenes.count) }
        scenes = Array(scenes.prefix(n))
        for i in layers.indices {
            if layers[i].clips.count < n { layers[i].clips += Array(repeating: nil, count: n - layers[i].clips.count) }
            layers[i].clips = Array(layers[i].clips.prefix(n))
            if layers[i].active >= n { layers[i].active = -1 }
        }
    }

    enum CodingKeys: String, CodingKey { case v, name, bpm, xf, master, layers, sync, scenes, seq, shaders, modifiers, macros, trackLoop, launch, output, synth, drums, fonts, drumSamples, lfos, synths }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        v = try c.decodeIfPresent(Int.self, forKey: .v) ?? 1
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        bpm = try c.decodeIfPresent(Float.self, forKey: .bpm) ?? 120
        xf = try c.decodeIfPresent(Float.self, forKey: .xf) ?? 0.5
        master = try c.decodeIfPresent(Master.self, forKey: .master) ?? Master()
        layers = try c.decodeIfPresent([Layer].self, forKey: .layers) ?? []
        sync = try c.decodeIfPresent(TempoSync.self, forKey: .sync) ?? .int
        scenes = try c.decodeIfPresent([SceneInfo].self, forKey: .scenes) ?? []
        seq = try c.decodeIfPresent(SeqSettings.self, forKey: .seq) ?? SeqSettings()
        shaders = try c.decodeIfPresent([String: ShaderEntry].self, forKey: .shaders) ?? [:]
        modifiers = (try? c.decodeIfPresent([ModifierDef].self, forKey: .modifiers)) ?? []
        var m = (try? c.decodeIfPresent([MacroSlot].self, forKey: .macros)) ?? []
        while m.count < Composition.macroCount { m.append(MacroSlot(name: "Macro \(m.count + 1)")) }
        macros = Array(m.prefix(Composition.macroCount))
        trackLoop = (try? c.decodeIfPresent(TrackSync.self, forKey: .trackLoop)) ?? TrackSync()
        launch = (try? c.decodeIfPresent(LaunchSettings.self, forKey: .launch)) ?? LaunchSettings()
        output = (try? c.decodeIfPresent(OutputMap.self, forKey: .output)) ?? OutputMap()
        synth = (try? c.decodeIfPresent(SynthState.self, forKey: .synth)) ?? SynthState()
        drums = (try? c.decodeIfPresent(DrumState.self, forKey: .drums)) ?? DrumState()
        fonts = Array(((try? c.decodeIfPresent([ImportedFont?].self, forKey: .fonts)) ?? []).compactMap { $0 }.filter { !$0.data.isEmpty }.prefix(ImportedFont.maxCount))
        drumSamples = ((try? c.decodeIfPresent([DrumSampleFile?].self, forKey: .drumSamples)) ?? []).compactMap { $0 }.filter { !$0.data.isEmpty }
        var l = (try? c.decodeIfPresent([LFODef].self, forKey: .lfos)) ?? LFODef.defaults
        while l.count < 4 { l.append(LFODef.defaults[l.count]) }
        lfos = Array(l.prefix(4))
        let xs = (try? c.decodeIfPresent([SynthState].self, forKey: .synths)) ?? []
        synths = (0..<2).map { $0 < xs.count ? xs[$0] : Composition.defaultExtraSynths[$0] }
        if layers.isEmpty { layers = [Layer(index: 0)] }
        normalizeScenes()
    }

    public func encoded() -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return (try? e.encode(self)) ?? Data()
    }
    public static func decode(_ data: Data) -> Composition? { try? JSONDecoder().decode(Composition.self, from: data) }
}

/// Vektur Spectra settings saved in the set. `p` holds only what was changed; missing keys use the defaults
/// (SpectraParams), so sets keep loading as parameters are added.
public struct SynthState: Codable, Hashable, Sendable {
    public var on = false
    public var p: [String: Float] = [:]
    /// Visual Link routes (up to 8): signal → visual target → amount.
    public var links: [VisualLink] = []
    /// Your own linked presets (sound + routes), saved with the set.
    public var saved: [SavedLinkedPreset] = []
    /// A/B/C/D morph pad corners (A top-left, B top-right, C bottom-left, D bottom-right); nil = empty.
    public var snaps: [SynthSnapshot?] = [nil, nil, nil, nil]
    /// Your 16 sound preset slots, saved with the set; nil = empty. `preset`: the name of the last one loaded.
    public var user: [SynthPreset?] = Array(repeating: nil, count: SoundPresetSlots.count)
    public var preset = ""
    /// The note sequence (NoteSeq.swift).
    public var seq = NoteSeq()
    /// Clips this synth launches on each note it plays (same rules as an MPC pad's clips).
    public var clips = PadClip()
    public init() {}
    public func value(_ key: String) -> Float { p[key] ?? SpectraParams.byKey[key]?.def ?? 0 }
    enum CodingKeys: String, CodingKey { case on, p, links, saved, snaps, user, preset, seq, clips }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        on = (try? c.decodeIfPresent(Bool.self, forKey: .on)) ?? false
        p = (try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:]
        links = Array(((try? c.decodeIfPresent([VisualLink].self, forKey: .links)) ?? []).prefix(8))
        saved = Array(((try? c.decodeIfPresent([SavedLinkedPreset].self, forKey: .saved)) ?? []).prefix(64))
        let sn = (try? c.decodeIfPresent([SynthSnapshot?].self, forKey: .snaps)) ?? []
        snaps = (0..<4).map { $0 < sn.count ? sn[$0] : nil }
        user = SoundPresetSlots.fit((try? c.decodeIfPresent([SynthPreset?].self, forKey: .user)) ?? [])
        preset = String(((try? c.decodeIfPresent(String.self, forKey: .preset)) ?? "").prefix(60))
        seq = (try? c.decodeIfPresent(NoteSeq.self, forKey: .seq)) ?? NoteSeq()
        clips = (try? c.decodeIfPresent(PadClip.self, forKey: .clips)) ?? PadClip()
    }
}

/// One stored sound on the morph pad (same JSON as the web build: `{ "p": { key: value } }`). Holds only the
/// parameters the pad blends (SpectraParams.morph).
public struct SynthSnapshot: Codable, Hashable, Sendable {
    public var p: [String: Float]
    public init(p: [String: Float]) { self.p = p }
    enum CodingKeys: String, CodingKey { case p }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        p = (try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:]
    }
}

/// A linked preset you saved: the synth's sound and its Visual Link routes (same JSON as the web build's `synth.saved`).
public struct SavedLinkedPreset: Codable, Hashable, Sendable, Identifiable {
    public var name: String
    public var p: [String: Float]
    public var links: [VisualLink]
    public var visual: String
    public var id: String { name + String(p.count) + String(links.count) }
    public init(name: String, p: [String: Float], links: [VisualLink], visual: String = "") { self.name = name; self.p = p; self.links = links; self.visual = visual }
    enum CodingKeys: String, CodingKey { case name, p, links, visual }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = String(((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Linked preset").prefix(60))
        p = (try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:]
        links = Array(((try? c.decodeIfPresent([VisualLink].self, forKey: .links)) ?? []).prefix(8))
        visual = (try? c.decodeIfPresent(String.self, forKey: .visual)) ?? ""
    }
}

public enum UID {
    public static func make() -> String { "n" + String(UUID().uuidString.prefix(8)).lowercased() }
}

public enum BlendMode {
    public static let names = ["Normal", "Add", "Screen", "Multiply", "Lighten", "Darken", "Difference", "Overlay"]
}

/// Where an effect chain lives.
public enum FXOwner: Hashable, Sendable {
    case clip(Int, Int)
    case layer(Int)
    case master

    public func pathPrefix() -> String {
        switch self {
        case .clip(let l, let c): return "L\(l).C\(c)"
        case .layer(let l): return "L\(l)"
        case .master: return "M"
        }
    }
}
