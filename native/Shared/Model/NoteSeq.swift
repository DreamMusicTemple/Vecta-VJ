import Foundation

/// A synth's note sequence: 8 patterns of 1, 2 or 4 bars, each a list of notes (start and length in beats from the
/// pattern start), an optional set of effects the pattern brings while it plays, a chain, and the selected pattern.
/// Plays on the transport shared with the drum machine (Spectra.cpp, `VSQBank`).
public struct SeqNote: Codable, Hashable, Sendable {
    public var s: Float     // start, beats from the pattern start
    public var l: Float     // length, beats
    public var n: Int       // MIDI note
    public var v: Int       // velocity 1…127
    public init(s: Float, l: Float, n: Int, v: Int = 100) {
        self.s = max(0, s); self.l = min(64, max(0.01, l)); self.n = min(127, max(0, n)); self.v = min(127, max(1, v))
    }
    public init(from d: Decoder) throws {
        var c = try d.unkeyedContainer()   // [start, length, note, velocity]: compact in the saved set
        let s = (try? c.decode(Float.self)) ?? 0, l = (try? c.decode(Float.self)) ?? 0.25
        let n = (try? c.decode(Int.self)) ?? 60, v = (try? c.decode(Int.self)) ?? 100
        self.init(s: s, l: l, n: n, v: v)
    }
    public func encode(to e: Encoder) throws { var c = e.unkeyedContainer(); try c.encode(s); try c.encode(l); try c.encode(n); try c.encode(v) }
    public var end: Float { s + l }
}

public struct SeqPattern: Codable, Hashable, Sendable {
    public static let maxNotes = 256
    public var bars = 1
    public var notes: [SeqNote] = []
    /// The effects (chorus, phaser, delay, reverb: SeqPattern.fxKeys) this pattern plays with; nil = the synth's own.
    public var fx: [String: Float]?
    public init() {}
    public var beats: Float { Float(4 * bars) }
    enum CodingKeys: String, CodingKey { case bars, notes, fx }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let b = (try? c.decodeIfPresent(Int.self, forKey: .bars)) ?? 1
        bars = b >= 4 ? 4 : (b >= 2 ? 2 : 1)
        notes = Array(((try? c.decodeIfPresent([SeqNote].self, forKey: .notes)) ?? []).filter { $0.s < Float(4 * (b >= 4 ? 4 : (b >= 2 ? 2 : 1))) }.prefix(Self.maxNotes))
        fx = try? c.decodeIfPresent([String: Float].self, forKey: .fx)
    }
    /// The synth's effect parameters, in engine order (VS_CHO_MIX … VS_REV_WIDTH).
    public static let fxKeys: [String] = SpectraParams.all.filter { ["Chorus", "Phaser", "Delay", "Reverb"].contains($0.section) }.sorted { $0.id < $1.id }.map(\.key)
}

public struct NoteSeq: Codable, Hashable, Sendable {
    public static let patterns = 8
    /// Plays with the transport (the drum machine's PLAY, or the sequencer's own).
    public var on = true
    public var pats: [SeqPattern] = Array(repeating: SeqPattern(), count: NoteSeq.patterns)
    public var chain: [Int] = []
    public var chainOn = false
    public var sel = 0
    public init() {}
    enum CodingKeys: String, CodingKey { case on, pats, chain, chainOn, sel }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        on = (try? c.decodeIfPresent(Bool.self, forKey: .on)) ?? true
        let ps = (try? c.decodeIfPresent([SeqPattern].self, forKey: .pats)) ?? []
        pats = (0..<Self.patterns).map { $0 < ps.count ? ps[$0] : SeqPattern() }
        chain = Array(((try? c.decodeIfPresent([Int].self, forKey: .chain)) ?? []).prefix(16).map { min(Self.patterns - 1, max(0, $0)) })
        chainOn = (try? c.decodeIfPresent(Bool.self, forKey: .chainOn)) ?? false
        sel = min(Self.patterns - 1, max(0, (try? c.decodeIfPresent(Int.self, forKey: .sel)) ?? 0))
    }
    public var hasNotes: Bool { pats.contains { !$0.notes.isEmpty } }

    /// Adds a note (recorded or drawn), optionally snapped to a grid (in beats); keeps the pattern inside its limits.
    public mutating func add(_ note: SeqNote, pattern p: Int, quantize q: Float?) {
        guard pats.indices.contains(p) else { return }
        var n = note
        let len = pats[p].beats
        if let q, q > 0 {
            n.s = (n.s / q).rounded() * q
            n.l = max(q, (n.l / q).rounded() * q)
        }
        if n.s >= len { n.s -= len }            // a note played just before the loop point belongs at its start
        guard n.s >= 0, n.s < len else { return }
        // the same pitch starting at the same moment: replace it (overdubbing a loop doesn't stack copies)
        pats[p].notes.removeAll { $0.n == n.n && abs($0.s - n.s) < 0.01 }
        guard pats[p].notes.count < SeqPattern.maxNotes else { return }
        pats[p].notes.append(n)
        pats[p].notes.sort { $0.s < $1.s }
    }
}

/// The grid steps the editor and quantise offer (beats).
public enum SeqGrid {
    public static let names = ["1/32", "1/16", "1/8", "1/4", "1/2", "1 bar"]
    public static let beats: [Float] = [0.125, 0.25, 0.5, 1, 2, 4]
    public static let defaultIndex = 1
}

/// Visual punch-ins the perform lane can hold on its steps (Pads flags), in lane-row order.
public enum PerformLane {
    public static let punchNames = ["Pulsate", "Warp", "Fish-eye", "Explode", "Strobe", "Freeze", "Reverse", "Blackout"]
    public static let steps = 64
    /// Rows: the three touch strips (a value per step), then the punch-ins (on/off per step).
    public static var rowNames: [String] { ["Strip 1", "Strip 2", "Strip 3"] + punchNames }
}

/// Per drum pattern: the perform lane. `strips[i][k]` = strip i's value on 1/16 step k (0 off); `punch[j]` = the
/// steps (bit per step, 64 steps) where punch-in j is held.
public struct PerformLaneData: Codable, Hashable, Sendable {
    public var strips: [[Float]] = Array(repeating: Array(repeating: 0, count: PerformLane.steps), count: 3)
    public var punch: [UInt64] = Array(repeating: 0, count: PerformLane.punchNames.count)
    public init() {}
    public var isEmpty: Bool { strips.allSatisfy { $0.allSatisfy { $0 == 0 } } && punch.allSatisfy { $0 == 0 } }
    enum CodingKeys: String, CodingKey { case strips, punch }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let st = (try? c.decodeIfPresent([[Float]].self, forKey: .strips)) ?? []
        strips = (0..<3).map { i in (0..<PerformLane.steps).map { k in i < st.count && k < st[i].count ? min(1, max(0, st[i][k])) : 0 } }
        let pu = (try? c.decodeIfPresent([UInt64].self, forKey: .punch)) ?? []
        punch = (0..<PerformLane.punchNames.count).map { $0 < pu.count ? pu[$0] : 0 }
    }
}
