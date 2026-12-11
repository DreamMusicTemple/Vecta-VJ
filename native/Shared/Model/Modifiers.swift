import Foundation

/// A custom audio-reactive modifier, built from scratch in the set. Same JSON and maths as the web build
/// (web/modifiers.js) so sets move between the two.
public struct ModifierDef: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case env, beatenv, lfo, steps, pitch, expr
        public init(from d: Decoder) throws { self = Kind(rawValue: try d.singleValueContainer().decode(String.self)) ?? .env }
        public var label: String {
            switch self {
            case .env: return "Envelope follower"
            case .beatenv: return "Beat envelope"
            case .lfo: return "Synced LFO"
            case .steps: return "Step sequencer"
            case .pitch: return "Pitch tracker"
            case .expr: return "Expression"
            }
        }
    }
    public var id: String
    public var name: String
    public var kind: Kind
    // output stage
    public var smooth: Double = 0
    public var curve: Double = 1
    public var invert = false
    public var min: Double = 0
    public var max: Double = 1
    // envelope follower
    public var band = "low"
    public var attack: Double = 10
    public var release: Double = 250
    public var gain: Double = 1.5
    // beat envelope
    public var every: Double = 1
    public var offset: Double = 0
    public var decay: Double = 300
    public var trigger = "beat"
    // LFO
    public var shape = "sine"
    public var beats: Double = 4
    public var phase: Double = 0
    // step sequencer
    public var steps: [Double] = [1, 0, 0.5, 0, 1, 0, 0.75, 0.25, 1, 0, 0.5, 0, 1, 0.5, 0.25, 0]
    public var length: Double = 16
    public var rate: Double = 4
    public var glide: Double = 0
    // pitch
    public var lo: Double = 80
    public var hi: Double = 1000
    public var conf: Double = 0.5
    // expression
    public var expr = "low * (1 - phase) + kick * 0.5"

    public init(kind: Kind, index: Int) {
        id = "m" + UID.make()
        self.kind = kind
        name = kind.label.components(separatedBy: " ").first! + " \(index)"
        if kind == .pitch { smooth = 0.08 }
    }

    enum CodingKeys: String, CodingKey {
        case id, name, kind, smooth, curve, invert, min, max, band, attack, release, gain, every, offset, decay, trigger
        case shape, beats, phase, steps, length, rate, glide, lo, hi, conf, expr
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        id = v(.id, "m" + UID.make()); name = v(.name, "Modifier"); kind = v(.kind, Kind.env)
        let base = ModifierDef(kind: kind, index: 0)
        smooth = v(.smooth, base.smooth); curve = v(.curve, 1); invert = v(.invert, false); min = v(.min, 0); max = v(.max, 1)
        band = v(.band, "low"); attack = v(.attack, 10); release = v(.release, 250); gain = v(.gain, 1.5)
        every = v(.every, 1); offset = v(.offset, 0); decay = v(.decay, 300); trigger = v(.trigger, "beat")
        shape = v(.shape, "sine"); beats = v(.beats, 4); phase = v(.phase, 0)
        steps = v(.steps, base.steps); length = v(.length, 16); rate = v(.rate, 4); glide = v(.glide, 0)
        lo = v(.lo, 80); hi = v(.hi, 1000); conf = v(.conf, 0.5); expr = v(.expr, base.expr)
        while steps.count < 16 { steps.append(0) }
    }
}

// MARK: - expression language

/// Numbers, + - * / % ^, comparisons, && || !, ?:, functions and variables — identical to web/modifiers.js.
public enum ExprError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

public final class Expr: @unchecked Sendable {
    public typealias Vars = [String: Double]
    indirect enum Node {
        case num(Double), variable(String)
        case unary(String, Node), binary(String, Node, Node), ternary(Node, Node, Node), call(String, [Node])
    }
    static let variables: Set<String> = ["low", "mid", "high", "level", "kick", "beat", "onset", "lfo", "lfo1", "lfo2", "lfo3", "lfo4", "strip1", "strip2", "strip3", "pitch", "phase", "bar", "beats", "bars", "bpm", "time", "pi"]
    static let arity: [String: Int] = [
        "sin": 1, "cos": 1, "tan": 1, "abs": 1, "floor": 1, "ceil": 1, "fract": 1, "sqrt": 1, "exp": 1, "log": 1, "sign": 1,
        "min": 2, "max": 2, "pow": 2, "mod": 2, "step": 2, "clamp": 3, "mix": 3, "smoothstep": 3,
        "noise": 1, "rand": 1, "tri": 1, "saw": 1, "sq": 1,
    ]
    let root: Node

    public init(_ src: String) throws {
        var toks: [(t: Character, v: String)] = []   // t: n number, i identifier, o operator
        let chars = Array(src); var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace { i += 1; continue }
            if ch.isNumber || (ch == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var j = i; while j < chars.count && (chars[j].isNumber || chars[j] == ".") { j += 1 }
                if j < chars.count && (chars[j] == "e" || chars[j] == "E") {
                    var k = j + 1; if k < chars.count && (chars[k] == "+" || chars[k] == "-") { k += 1 }
                    if k < chars.count && chars[k].isNumber { j = k; while j < chars.count && chars[j].isNumber { j += 1 } }
                }
                toks.append(("n", String(chars[i..<j]))); i = j; continue
            }
            if ch.isLetter || ch == "_" {
                var j = i; while j < chars.count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_") { j += 1 }
                toks.append(("i", String(chars[i..<j]))); i = j; continue
            }
            let two = i + 1 < chars.count ? String(chars[i...i + 1]) : ""
            if ["&&", "||", "<=", ">=", "==", "!="].contains(two) { toks.append(("o", two)); i += 2; continue }
            if "-+*/%^<>!?:(),".contains(ch) { toks.append(("o", String(ch))); i += 1; continue }
            throw ExprError.message("Unexpected “\(ch)” at \(i + 1)")
        }
        if toks.isEmpty { throw ExprError.message("Empty expression") }
        var p = 0
        func eat(_ v: String) -> Bool { if p < toks.count && toks[p].t == "o" && toks[p].v == v { p += 1; return true }; return false }
        func need(_ v: String) throws { if !eat(v) { throw ExprError.message("Expected “\(v)”") } }
        func ternary() throws -> Node { let c = try orE(); if eat("?") { let a = try ternary(); try need(":"); let b = try ternary(); return .ternary(c, a, b) }; return c }
        func orE() throws -> Node { var l = try andE(); while eat("||") { l = .binary("||", l, try andE()) }; return l }
        func andE() throws -> Node { var l = try cmp(); while eat("&&") { l = .binary("&&", l, try cmp()) }; return l }
        func cmp() throws -> Node {
            let l = try add()
            if p < toks.count, toks[p].t == "o", ["<", ">", "<=", ">=", "==", "!="].contains(toks[p].v) { let op = toks[p].v; p += 1; return .binary(op, l, try add()) }
            return l
        }
        func add() throws -> Node { var l = try mul(); while true { if eat("+") { l = .binary("+", l, try mul()) } else if eat("-") { l = .binary("-", l, try mul()) } else { return l } } }
        func mul() throws -> Node { var l = try pw(); while true { if eat("*") { l = .binary("*", l, try pw()) } else if eat("/") { l = .binary("/", l, try pw()) } else if eat("%") { l = .binary("%", l, try pw()) } else { return l } } }
        func pw() throws -> Node { let l = try unary(); if eat("^") { return .binary("^", l, try pw()) }; return l }
        func unary() throws -> Node { if eat("-") { return .unary("-", try unary()) }; if eat("+") { return try unary() }; if eat("!") { return .unary("!", try unary()) }; return try primary() }
        func primary() throws -> Node {
            guard p < toks.count else { throw ExprError.message("Expression ends early") }
            let t = toks[p]; p += 1
            if t.t == "n" { return .num(Double(t.v) ?? 0) }
            if t.t == "i" {
                if eat("(") {
                    guard let n = Expr.arity[t.v] else { throw ExprError.message("Unknown function “\(t.v)”") }
                    var args: [Node] = []
                    if !eat(")") { repeat { args.append(try ternary()) } while eat(","); try need(")") }
                    if args.count != n { throw ExprError.message("\(t.v)() takes \(n) argument\(n > 1 ? "s" : "")") }
                    return .call(t.v, args)
                }
                guard Expr.variables.contains(t.v) else { throw ExprError.message("Unknown variable “\(t.v)”") }
                return .variable(t.v)
            }
            if t.v == "(" { let v = try ternary(); try need(")"); return v }
            throw ExprError.message("Unexpected “\(t.v)”")
        }
        root = try ternary()
        if p < toks.count { throw ExprError.message("Unexpected “\(toks[p].v)”") }
    }

    public func eval(_ vars: Vars) -> Double { Expr.eval(root, vars) }

    static func hash(_ n: Double) -> Double { let v = sin(n * 12.9898) * 43758.5453; return v - floor(v) }
    static func noise(_ x: Double) -> Double { let i = floor(x), f = x - i, u = f * f * (3 - 2 * f); return hash(i) * (1 - u) + hash(i + 1) * u }
    static func fract(_ x: Double) -> Double { x - floor(x) }

    static func eval(_ n: Node, _ v: Vars) -> Double {
        func b(_ x: Bool) -> Double { x ? 1 : 0 }
        switch n {
        case .num(let x): return x
        case .variable(let k): return k == "pi" ? Double.pi : (v[k] ?? 0)
        case .unary(let op, let a): let x = eval(a, v); return op == "-" ? -x : b(x == 0)
        case .ternary(let c, let a, let d): return eval(c, v) != 0 ? eval(a, v) : eval(d, v)
        case .binary(let op, let l, let r):
            let x = eval(l, v)
            if op == "&&" { return b(x != 0 && eval(r, v) != 0) }
            if op == "||" { return b(x != 0 || eval(r, v) != 0) }
            let y = eval(r, v)
            switch op {
            case "+": return x + y
            case "-": return x - y
            case "*": return x * y
            case "/": return y != 0 ? x / y : 0
            case "%": return y != 0 ? x - y * floor(x / y) : 0
            case "^": let r = pow(x, y); return r.isFinite ? r : 0
            case "<": return b(x < y)
            case ">": return b(x > y)
            case "<=": return b(x <= y)
            case ">=": return b(x >= y)
            case "==": return b(x == y)
            default: return b(x != y)
            }
        case .call(let f, let a):
            let x = a.map { eval($0, v) }
            switch f {
            case "sin": return sin(x[0])
            case "cos": return cos(x[0])
            case "tan": return tan(x[0])
            case "abs": return abs(x[0])
            case "floor": return floor(x[0])
            case "ceil": return ceil(x[0])
            case "fract", "saw": return fract(x[0])
            case "sqrt": return sqrt(Swift.max(0, x[0]))
            case "exp": return exp(x[0])
            case "log": return x[0] > 0 ? log(x[0]) : 0
            case "sign": return x[0] > 0 ? 1 : (x[0] < 0 ? -1 : 0)
            case "min": return Swift.min(x[0], x[1])
            case "max": return Swift.max(x[0], x[1])
            case "pow": let r = pow(x[0], x[1]); return r.isFinite ? r : 0
            case "mod": return x[1] != 0 ? x[0] - x[1] * floor(x[0] / x[1]) : 0
            case "step": return x[1] < x[0] ? 0 : 1
            case "clamp": return Swift.min(Swift.max(x[0], x[1]), x[2])
            case "mix": return x[0] + (x[1] - x[0]) * x[2]
            case "smoothstep": let d = (x[1] - x[0]) == 0 ? 1e-9 : (x[1] - x[0]); let t = Swift.min(Swift.max((x[2] - x[0]) / d, 0), 1); return t * t * (3 - 2 * t)
            case "noise": return noise(x[0])
            case "rand": return hash(x[0])
            case "tri": return 1 - abs(fract(x[0]) * 2 - 1)
            case "sq": return fract(x[0]) < 0.5 ? 1 : 0
            default: return 0
            }
        }
    }
}

// MARK: - per-frame evaluation

/// Evaluates the set's modifiers once per frame. Values land in `AudioFeatures.custom[id]`.
public final class ModifierEngine {
    struct State { var env = 0.0, level = 0.0, lastIdx: Int? = nil, out = 0.0, onsetPrev: Float = 0, held = 0.0 }
    private var states: [String: State] = [:]
    private var exprCache: [String: Expr?] = [:]

    public init() {}

    public func update(_ mods: [ModifierDef], features f: inout AudioFeatures, dt: Double, bpm: Float, time: Double) {
        guard !mods.isEmpty else { f.custom = [:]; return }
        let beats = Double(Swift.max(0, f.phase))
        let vars: Expr.Vars = [
            "low": Double(f.low), "mid": Double(f.mid), "high": Double(f.high), "level": Double(f.level), "kick": Double(f.beat), "beat": Double(f.beat),
            "onset": Double(f.onset), "lfo": Double(f.lfo), "lfo1": Double(f.lfo), "lfo2": Double(f.lfo2), "lfo3": Double(f.lfo3), "lfo4": Double(f.lfo4), "strip1": Double(f.strip1), "strip2": Double(f.strip2), "strip3": Double(f.strip3), "pitch": Double(f.pitchN), "phase": Expr.fract(beats), "bar": Expr.fract(beats / 4),
            "beats": beats, "bars": beats / 4, "bpm": Double(bpm), "time": time,
        ]
        var out: [String: Float] = [:]
        for m in mods { out[m.id] = Float(eval(m, f, vars, beats, dt)) }
        f.custom = out
        if states.count > mods.count * 2 { let ids = Set(mods.map(\.id)); states = states.filter { ids.contains($0.key) } }
    }

    private func eval(_ m: ModifierDef, _ f: AudioFeatures, _ vars: Expr.Vars, _ beats: Double, _ dt: Double) -> Double {
        var st = states[m.id] ?? State()
        var v = 0.0
        switch m.kind {
        case .env:
            let src = m.band == "pitch" ? Double(f.pitchN) : (vars[m.band] ?? 0)
            let target = src * m.gain
            let tc = (target > st.env ? m.attack : m.release) / 1000
            st.env += (target - st.env) * (tc > 0 ? 1 - exp(-dt / tc) : 1)
            v = st.env
        case .beatenv:
            var fire = false
            if m.trigger == "onset" { if f.onset > 0.9 && st.onsetPrev <= 0.9 { fire = true }; st.onsetPrev = f.onset }
            else {
                let every = Swift.max(0.125, m.every), pos = (beats - m.offset) / every, idx = Int(floor(pos))
                if pos >= 0 && idx != st.lastIdx { if st.lastIdx != nil { fire = true }; st.lastIdx = idx }
            }
            if fire { st.level = 1 } else { st.level *= exp(-dt * 1000 / Swift.max(5, m.decay)) }
            v = st.level
        case .lfo:
            let ph = beats / Swift.max(0.0625, m.beats) + m.phase
            switch m.shape {
            case "tri": v = 1 - abs(Expr.fract(ph) * 2 - 1)
            case "saw": v = Expr.fract(ph)
            case "square": v = Expr.fract(ph) < 0.5 ? 1 : 0
            case "random": v = Expr.hash(floor(ph) + 0.37)
            default: v = 0.5 + 0.5 * sin(ph * .pi * 2)
            }
        case .steps:
            let len = Swift.max(1, Swift.min(16, Int(m.length.rounded()))), pos = beats * m.rate
            let i0 = ((Int(floor(pos)) % len) + len) % len, fr = Expr.fract(pos)
            v = i0 < m.steps.count ? m.steps[i0] : 0
            if m.glide > 0 {
                let nx = m.steps.indices.contains((i0 + 1) % len) ? m.steps[(i0 + 1) % len] : 0
                let g = Swift.min(1, m.glide), t = Swift.min(Swift.max((fr - (1 - g)) / Swift.max(g, 1e-6), 0), 1)
                v += (nx - v) * t * t * (3 - 2 * t)
            }
        case .pitch:
            if Double(f.pitchConf) >= m.conf && f.pitchHz > 0 {
                let lo = log2(Swift.max(20, m.lo)), hi = log2(Swift.max(m.lo + 1, m.hi))
                st.held = Swift.min(Swift.max((log2(Double(f.pitchHz)) - lo) / (hi - lo), 0), 1)
            }
            v = st.held
        case .expr:
            if exprCache[m.expr] == nil { exprCache[m.expr] = .some(try? Expr(m.expr)) }
            if let e = exprCache[m.expr] ?? nil { v = e.eval(vars) }
            if !v.isFinite { v = 0 }
        }
        v = Swift.min(Swift.max(v, 0), 1)
        if m.invert { v = 1 - v }
        v = pow(v, Swift.max(0.05, m.curve))
        st.out += (v - st.out) * (m.smooth > 0.001 ? 1 - exp(-dt / m.smooth) : 1)
        states[m.id] = st
        return m.min + st.out * (m.max - m.min)
    }
}
