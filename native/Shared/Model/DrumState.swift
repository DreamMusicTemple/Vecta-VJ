import Foundation

/// Vektur Pulse in the set (same JSON as the web build's `drums`): power, sound parameters by key, 8 patterns of
/// 16 tracks × 16 steps (older 6-track sets open with tracks 7–16 empty), the chain and the selected pattern. A step is `[velocity, pan, pitch, ratchet]` or null.
public struct DrumStep: Codable, Hashable, Sendable {
    public var vel: Float = 0.8, pan: Float = 0, pitch: Int = 0, rat: Int = 1
    /// The step's own effects: crush 0…1 (0 off, 1 = 2 bits), delay and reverb sends 0…1 (added to the track's), and
    /// the probability 0…1 that it plays each time round. Saved as array items 5–8 (left out while at their defaults).
    public var crush: Float = 0, dly: Float = 0, rev: Float = 0, prob: Float = 1
    public init(vel: Float = 0.8, pan: Float = 0, pitch: Int = 0, rat: Int = 1, crush: Float = 0, dly: Float = 0, rev: Float = 0, prob: Float = 1) {
        self.vel = vel; self.pan = pan; self.pitch = pitch; self.rat = rat; self.crush = crush; self.dly = dly; self.rev = rev; self.prob = prob
    }
    public var hasFx: Bool { crush != 0 || dly != 0 || rev != 0 || prob != 1 }
    public init(from d: Decoder) throws {
        var c = try d.unkeyedContainer()
        func next(_ def: Float) -> Float { if c.isAtEnd { return def }; if let v = try? c.decode(Float.self) { return v }; _ = try? c.decodeNil(); return def }
        vel = min(1, max(0, next(0.8))); pan = min(1, max(-1, next(0)))
        pitch = min(12, max(-12, Int(next(0).rounded()))); rat = min(4, max(1, Int(next(1).rounded())))
        crush = min(1, max(0, next(0))); dly = min(1, max(0, next(0))); rev = min(1, max(0, next(0))); prob = min(1, max(0, next(1)))
    }
    public func encode(to e: Encoder) throws {
        var c = e.unkeyedContainer(); try c.encode(vel); try c.encode(pan); try c.encode(pitch); try c.encode(rat)
        if hasFx { try c.encode(crush); try c.encode(dly); try c.encode(rev); try c.encode(prob) }
    }
}

public struct DrumTrackSeq: Codable, Hashable, Sendable {
    public var len = 16, div = DrumParams.defaultDiv
    public var s: [DrumStep?] = Array(repeating: nil, count: 16)
    public init() {}
    public init(len: Int, div: Int, s: [DrumStep?]) {
        self.len = min(16, max(1, len)); self.div = min(DrumParams.divNames.count - 1, max(0, div))
        self.s = (0..<16).map { $0 < s.count ? s[$0] : nil }
    }
    enum CodingKeys: String, CodingKey { case len, div, s }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        len = min(16, max(1, (try? c.decodeIfPresent(Int.self, forKey: .len)) ?? 16))
        div = min(DrumParams.divNames.count - 1, max(0, (try? c.decodeIfPresent(Int.self, forKey: .div)) ?? DrumParams.defaultDiv))
        let st = (try? c.decodeIfPresent([DrumStep?].self, forKey: .s)) ?? []
        s = (0..<16).map { $0 < st.count ? st[$0] : nil }
    }
}

public struct DrumPattern: Codable, Hashable, Sendable {
    public var bars = 1
    /// The perform lane: touch-strip values and visual punch-ins on 1/16 steps (nil = empty).
    public var lane: PerformLaneData?
    public var tr: [DrumTrackSeq] = Array(repeating: DrumTrackSeq(), count: DrumParams.tracks)
    public init() {}
    public init(bars: Int, tr: [DrumTrackSeq]) { self.bars = bars >= 4 ? 4 : (bars >= 2 ? 2 : 1); self.tr = (0..<DrumParams.tracks).map { $0 < tr.count ? tr[$0] : DrumTrackSeq() } }
    enum CodingKeys: String, CodingKey { case bars, tr, lane }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        lane = try? c.decodeIfPresent(PerformLaneData.self, forKey: .lane)
        let b = (try? c.decodeIfPresent(Int.self, forKey: .bars)) ?? 1
        bars = b >= 4 ? 4 : (b >= 2 ? 2 : 1)
        let t = (try? c.decodeIfPresent([DrumTrackSeq].self, forKey: .tr)) ?? []
        tr = (0..<DrumParams.tracks).map { $0 < t.count ? t[$0] : DrumTrackSeq() }
    }
    /// Pattern 1 of a new set: a simple groove, so PLAY makes sound straight away (same as the web build).
    public static var starter: DrumPattern {
        var p = DrumPattern()
        for k in [0, 4, 8, 12] { p.tr[0].s[k] = DrumStep(vel: 0.95) }
        for k in [4, 12] { p.tr[1].s[k] = DrumStep(vel: 0.85) }
        for k in stride(from: 0, to: 16, by: 2) { p.tr[2].s[k] = DrumStep(vel: k % 4 != 0 ? 0.45 : 0.7) }
        p.tr[3].s[14] = DrumStep(vel: 0.6); p.tr[2].s[15] = DrumStep(vel: 0.5, rat: 3)
        return p
    }
    public var hasNotes: Bool { tr.contains { $0.s.contains { $0 != nil } } }
}

public struct DrumState: Codable, Hashable, Sendable {
    public var on = false
    public var p: [String: Float] = [:]
    public var pats: [DrumPattern] = [DrumPattern.starter] + Array(repeating: DrumPattern(), count: 7)
    public var chain: [Int] = []
    public var chainOn = false
    public var sel = 0
    /// Your 16 preset slots (kit + patterns + chain), saved with the set; nil = empty. `preset`: the last one loaded.
    public var user: [DrumPreset?] = Array(repeating: nil, count: SoundPresetSlots.count)
    public var preset = ""
    /// Each track's imported sample: a key into the set's `drumSamples` (nil = the track's drum model plays).
    public var smp: [String?] = Array(repeating: nil, count: DrumParams.tracks)
    /// What each MPC pad does to the visuals when it plays (pad N = track N).
    public var padClips: [PadClip] = Array(repeating: PadClip(), count: DrumParams.tracks)
    /// The three touch strips: which performance effects each one plays (bit mask, see TouchStrips.fx).
    public var strips: [Int] = TouchStrips.defaults
    /// Transient markers per sample (sample key → positions 0…1), kept for slicing a break onto the pads.
    public var marks: [String: [Float]] = [:]
    public init() {}
    public func value(_ key: String) -> Float { p[key] ?? DrumParams.byKey[key]?.def ?? 0 }
    enum CodingKeys: String, CodingKey { case on, p, pats, chain, chainOn, sel, user, preset, smp, padClips, strips, marks }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        on = (try? c.decodeIfPresent(Bool.self, forKey: .on)) ?? false
        p = (try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:]
        let ps = (try? c.decodeIfPresent([DrumPattern].self, forKey: .pats)) ?? []
        pats = (0..<8).map { $0 < ps.count ? ps[$0] : ($0 == 0 && ps.isEmpty ? DrumPattern.starter : DrumPattern()) }
        chain = Array(((try? c.decodeIfPresent([Int].self, forKey: .chain)) ?? []).prefix(16).map { min(7, max(0, $0)) })
        chainOn = (try? c.decodeIfPresent(Bool.self, forKey: .chainOn)) ?? false
        sel = min(7, max(0, (try? c.decodeIfPresent(Int.self, forKey: .sel)) ?? 0))
        user = SoundPresetSlots.fit((try? c.decodeIfPresent([DrumPreset?].self, forKey: .user)) ?? [])
        preset = String(((try? c.decodeIfPresent(String.self, forKey: .preset)) ?? "").prefix(60))
        let sm = (try? c.decodeIfPresent([String?].self, forKey: .smp)) ?? []
        smp = (0..<DrumParams.tracks).map { $0 < sm.count ? sm[$0] : nil }
        let pc = (try? c.decodeIfPresent([PadClip].self, forKey: .padClips)) ?? []
        padClips = (0..<DrumParams.tracks).map { $0 < pc.count ? pc[$0] : PadClip() }
        let st = (try? c.decodeIfPresent([Int].self, forKey: .strips)) ?? TouchStrips.defaults
        strips = (0..<3).map { $0 < st.count ? st[$0] & 127 : TouchStrips.defaults[$0] }
        marks = (try? c.decodeIfPresent([String: [Float]].self, forKey: .marks)) ?? [:]
    }
}

/// An MPC pad's clips: when the pad plays (touch, MIDI or the sequencer) it launches one of up to 16 clips, chosen by
/// its rule, and plays it in one of three ways. Drag clips from the grid onto a pad to add them.
public struct PadClip: Codable, Hashable, Sendable {
    public struct Ref: Codable, Hashable, Sendable { public var l: Int; public var c: Int; public init(l: Int, c: Int) { self.l = l; self.c = c } }
    public static let maxClips = 16
    /// The pad's clips (layer, slot), in order.
    public var clips: [Ref] = []
    /// Which clip a hit plays: "order" (each hit the next), "random", "shuffle" (random, all before any repeats),
    /// "velocity" (soft hits the first clips, hard hits the last), "all" (every clip at once, each on its own layer),
    /// "layerRandom" / "layerNext" (any clip of `layer`, ignoring the list).
    public var pick = "order"
    /// How it plays: "off", "launch" (starts it), "oneshot" (stops it when the pad's sound ends), "hold" (while held on screen).
    public var play = "off"
    public var layer = 0
    // ---- trigger behaviour (Clip triggers screen)
    /// How long a launched clip plays, in beats, before it stops (0 = "Launch": until something else replaces it;
    /// with "One shot" 0 means the pad's sound length).
    public var len: Double = 0
    /// Chance (0…1) that a hit launches anything.
    public var chance: Float = 1
    /// Only every Nth hit launches (1 = every hit).
    public var every = 1
    /// Hits softer than this (0…1) are ignored.
    public var minVel: Float = 0
    /// After this many launches (0 = never) do `action`, then count again: "scene" (go to `scene`), "next" (next
    /// scene), "stop" (stop the clip's layer), "random" (a random scene).
    public var count = 0
    public var action = "scene"
    public var scene = 0
    /// Choke group 1…8 (0 = none): launching stops the clips another source of the same group started. Pads use
    /// their drum choke group when this is 0.
    public var choke = 0
    /// A punch-in held while the clip plays (index into PerformLane.punchNames, -1 = none).
    public var punch = -1
    public init() {}

    public static let lengths: [(Double, String)] = [(0, "Until replaced"), (16, "4 bars"), (8, "2 bars"), (4, "1 bar"), (2, "½ bar"),
                                                    (1, "1/4"), (0.5, "1/8"), (0.25, "1/16")]
    public static let actions: [(String, String)] = [("scene", "Go to scene"), ("next", "Next scene"), ("random", "Random scene"), ("stop", "Stop the layer")]

    public static let picks: [(String, String)] = [("order", "In order"), ("random", "Random"), ("shuffle", "Shuffle"),
                                                   ("velocity", "By velocity"), ("all", "All at once"),
                                                   ("layerRandom", "Random of a layer"), ("layerNext", "Next of a layer")]
    public static let plays: [(String, String)] = [("off", "Off"), ("launch", "Launch"), ("oneshot", "One shot"), ("hold", "Hold")]
    public var usesLayer: Bool { pick == "layerRandom" || pick == "layerNext" }

    enum CodingKeys: String, CodingKey { case clips, pick, play, layer, mode, slot, len, chance, every, minVel, count, action, scene, choke, punch }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        clips = Array(((try? c.decodeIfPresent([Ref].self, forKey: .clips)) ?? []).prefix(Self.maxClips))
        pick = (try? c.decodeIfPresent(String.self, forKey: .pick)) ?? "order"
        play = (try? c.decodeIfPresent(String.self, forKey: .play)) ?? "off"
        layer = max(0, (try? c.decodeIfPresent(Int.self, forKey: .layer)) ?? 0)
        len = max(0, min(64, (try? c.decodeIfPresent(Double.self, forKey: .len)) ?? 0))
        chance = max(0, min(1, (try? c.decodeIfPresent(Float.self, forKey: .chance)) ?? 1))
        every = max(1, min(64, (try? c.decodeIfPresent(Int.self, forKey: .every)) ?? 1))
        minVel = max(0, min(1, (try? c.decodeIfPresent(Float.self, forKey: .minVel)) ?? 0))
        count = max(0, min(999, (try? c.decodeIfPresent(Int.self, forKey: .count)) ?? 0))
        action = (try? c.decodeIfPresent(String.self, forKey: .action)) ?? "scene"
        scene = max(0, (try? c.decodeIfPresent(Int.self, forKey: .scene)) ?? 0)
        choke = max(0, min(8, (try? c.decodeIfPresent(Int.self, forKey: .choke)) ?? 0))
        punch = max(-1, min(7, (try? c.decodeIfPresent(Int.self, forKey: .punch)) ?? -1))
        // the first version stored one clip and a mode (launch, oneshot, hold, random, next)
        if let mode = try? c.decodeIfPresent(String.self, forKey: .mode), mode != "off", play == "off" {
            let slot = max(0, (try? c.decodeIfPresent(Int.self, forKey: .slot)) ?? 0)
            switch mode {
            case "random": pick = "layerRandom"; play = "launch"
            case "next": pick = "layerNext"; play = "launch"
            default: clips = [Ref(l: layer, c: slot)]; play = mode
            }
        }
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(clips, forKey: .clips); try c.encode(pick, forKey: .pick); try c.encode(play, forKey: .play); try c.encode(layer, forKey: .layer)
        if len != 0 { try c.encode(len, forKey: .len) }
        if chance != 1 { try c.encode(chance, forKey: .chance) }
        if every != 1 { try c.encode(every, forKey: .every) }
        if minVel != 0 { try c.encode(minVel, forKey: .minVel) }
        if count != 0 { try c.encode(count, forKey: .count); try c.encode(action, forKey: .action); try c.encode(scene, forKey: .scene) }
        if choke != 0 { try c.encode(choke, forKey: .choke) }
        if punch >= 0 { try c.encode(punch, forKey: .punch) }
    }
    /// Anything set besides the clips and how they play.
    public var hasBehaviour: Bool { len != 0 || chance != 1 || every != 1 || minVel != 0 || count != 0 || choke != 0 || punch >= 0 }
}

/// The three touch strips below the pads: each plays any of seven performance effects on the drum machine / pads,
/// and is also a modulation source (Strip 1–3) for any visual parameter.
public enum TouchStrips {
    public static let fx: [(bit: Int, name: String, hint: String)] = [
        (1, "Stutter", "Repeats the beat from your touch: further right, shorter repeats (1 beat … 1/8)."),
        (2, "Delay", "Throws the pads into the tempo delay: further right, more."),
        (4, "Reverb", "Throws the pads into the reverb: further right, more."),
        (8, "Filter", "Left of centre: low-pass, closing as you go left. Right: high-pass. Centre: open."),
        (16, "Pitch", "Left: down to −12 semitones. Right: up to +12. Centre: no change."),
        (32, "Gate", "Chops the sound in time: further right, faster (1/8 … 1/64)."),
        (64, "Bit crush", "Fewer bits and a lower sample rate as you go right."),
    ]
    /// Strip 1 filter, strip 2 stutter, strip 3 delay + reverb.
    public static let defaults = [8, 1, 6]
}
