import Foundation

/// One of the set's four tempo-synced LFOs (ModSource .lfo, .lfo2, .lfo3, .lfo4).
/// LFO 1 defaults to the original single LFO (a sine over one bar), so older sets look the same.
public struct LFODef: Codable, Hashable, Sendable {
    public var shape = "sine"
    /// Length of one cycle in beats.
    public var beats: Double = 4
    /// Start offset, 0…1 of a cycle.
    public var phase: Double = 0
    /// How many cycles play after a restart: 1, 2 or 4, or 0 = loop forever. After the last cycle the LFO holds its end value.
    public var plays: Int = 0
    /// Restart (cycle 1) when a clip or scene is launched. Off: counted plays start from the last ↻ restart.
    public var restartOnLaunch = true
    /// Points of the drawn shape (0…1), used when `shape == "draw"`.
    public var drawn: [Double] = LFODef.defaultDrawn

    public static let pointCount = 32
    public static let defaultDrawn: [Double] = (0..<pointCount).map { 0.5 + 0.5 * sin(Double($0) / Double(pointCount) * .pi * 2) }

    public static let shapes: [(key: String, name: String)] = [
        ("sine", "Sine"), ("tri", "Triangle"), ("saw", "Saw up"), ("ramp", "Saw down"), ("square", "Square"),
        ("pulse", "Pulse 25%"), ("halfsine", "Half sine"), ("expup", "Exp rise"), ("expdown", "Exp decay"),
        ("bounce", "Bounce"), ("stairs", "Stairs 4"), ("random", "Random S&H"), ("smooth", "Smooth random"),
        ("draw", "Draw"),
    ]
    public static let cycles: [(Double, String)] = [(0.25, "1/16"), (0.5, "1/8"), (1, "1 beat"), (2, "2 beats"), (4, "1 bar"),
                                                     (8, "2 bars"), (16, "4 bars"), (32, "8 bars")]
    public static let playChoices: [(Int, String)] = [(1, "Once"), (2, "Twice"), (4, "4 times"), (0, "Loop")]

    public init() {}

    enum CodingKeys: String, CodingKey { case shape, beats, phase, plays, restartOnLaunch, drawn }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        shape = v(.shape, "sine"); beats = max(0.0625, v(.beats, 4)); phase = v(.phase, 0)
        plays = [0, 1, 2, 4].contains(v(.plays, 0)) ? v(.plays, 0) : 0
        restartOnLaunch = v(.restartOnLaunch, true)
        var p = v(.drawn, LFODef.defaultDrawn).map { min(max($0, 0), 1) }
        if p.count != LFODef.pointCount { p = LFODef.defaultDrawn }
        drawn = p
    }

    public static var defaults: [LFODef] {
        var a = LFODef(), b = LFODef(), c = LFODef(), d = LFODef()
        b.shape = "tri"; b.beats = 8
        c.shape = "saw"; c.beats = 2
        d.shape = "smooth"; d.beats = 16
        a.restartOnLaunch = false
        return [a, b, c, d]
    }

    /// Value 0…1 at `pos` cycles since the (re)start. Pure, so the UI preview and the engine agree.
    public func value(cycles pos: Double) -> Double {
        let total = plays > 0 ? Double(plays) : .infinity
        let p = (pos >= total ? total - 1e-6 : pos) + phase
        let x = p - floor(p)
        switch shape {
        case "tri": return 1 - abs(x * 2 - 1)
        case "saw": return x
        case "ramp": return 1 - x
        case "square": return x < 0.5 ? 1 : 0
        case "pulse": return x < 0.25 ? 1 : 0
        case "halfsine": return sin(x * .pi)
        case "expup": return (exp(x * 4) - 1) / (exp(4) - 1)
        case "expdown": return exp(-x * 5)
        case "bounce": return abs(cos(x * .pi * 2.5)) * (1 - x)
        case "stairs": return floor(x * 4) / 3
        case "random": return LFODef.hash(floor(p) + 0.37)
        case "smooth":
            let a = LFODef.hash(floor(p) + 0.37), b = LFODef.hash(floor(p) + 1.37), t = x * x * (3 - 2 * x)
            return a + (b - a) * t
        case "draw":
            let n = drawn.count, fi = x * Double(n), i = Int(fi) % n, f = fi - floor(fi)
            return drawn[i] + (drawn[(i + 1) % n] - drawn[i]) * f
        default: return 0.5 + 0.5 * sin(x * .pi * 2)
        }
    }
    static func hash(_ v: Double) -> Double { let s = sin(v * 127.1) * 43758.5453; return s - floor(s) }
}

/// Runs the four LFOs once per frame from the beat clock. Lives on the main thread with the engine.
final class LFOEngine {
    /// Beat position of each LFO's last restart.
    private var start = [Double](repeating: 0, count: 4)
    private var lastBeats = 0.0

    /// Restart LFOs: `onLaunch` restarts only those set to restart on launch; otherwise all of them (↻).
    func restart(onLaunch: Bool, defs: [LFODef]) {
        for i in 0..<min(4, defs.count) where !onLaunch || defs[i].restartOnLaunch { start[i] = lastBeats }
    }

    func update(_ defs: [LFODef], features f: inout AudioFeatures) {
        let beats = Double(max(0, f.phase))
        // the clock jumped back (transport restart, new set): start counting again
        if beats + 0.5 < lastBeats { for i in start.indices { start[i] = min(start[i], beats) } }
        lastBeats = beats
        var out: (Float, Float, Float, Float) = (0.5, 0.5, 0.5, 0.5)
        for i in 0..<min(4, defs.count) {
            let d = defs[i]
            // a looping LFO keeps the bar grid (like before); a counted one runs from its restart
            let pos = d.plays == 0 ? beats / d.beats : max(0, beats - start[i]) / d.beats
            let v = Float(min(max(d.value(cycles: pos), 0), 1))
            switch i { case 0: out.0 = v; case 1: out.1 = v; case 2: out.2 = v; default: out.3 = v }
        }
        f.lfo = out.0; f.lfo2 = out.1; f.lfo3 = out.2; f.lfo4 = out.3
    }

    /// Progress 0…1 of a counted LFO (for the UI), or nil while looping.
    func progress(_ i: Int, _ d: LFODef) -> Double? {
        guard d.plays > 0, start.indices.contains(i) else { return nil }
        return min(1, max(0, lastBeats - start[i]) / (d.beats * Double(d.plays)))
    }
}
