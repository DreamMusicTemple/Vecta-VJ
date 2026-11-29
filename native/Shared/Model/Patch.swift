import Foundation

/// Node graph inside a patch clip. Same JSON as the web build (web/patch.js):
/// Source (generator / code source), Effect (processor / code effect), Mix (blend two inputs),
/// Feedback (previous frame of its input — the only way to close a loop), Layer input, Out.
public struct PatchNode: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case gen, fx, mix, feedback, layer, out
        public init(from d: Decoder) throws { self = Kind(rawValue: try d.singleValueContainer().decode(String.self)) ?? .gen }
        public var label: String {
            switch self {
            case .gen: return "Source"
            case .fx: return "Effect"
            case .mix: return "Mix"
            case .feedback: return "Feedback"
            case .layer: return "Layer input"
            case .out: return "Out"
            }
        }
    }
    public var id: String
    public var type: Kind
    public var key: String?
    public var x: Double
    public var y: Double
    public var params: [String: Float]
    public var mods: [String: Modulation]
    /// Mix: blend mode index (BlendMode.names).
    public var mode: Int?
    /// Layer input: layer index.
    public var layer: Int?

    public init(_ type: Kind, key: String? = nil, x: Double = 0, y: Double = 0) {
        id = "n" + UID.make(); self.type = type; self.key = key; self.x = x; self.y = y; params = [:]; mods = [:]
        if type == .mix { mode = 1 }
        if type == .layer { layer = 0 }
        for d in paramDefs { params[d.name] = d.def }
    }

    public var inputs: Int {
        switch type {
        case .mix: return 2
        case .fx, .feedback, .out: return 1
        default: return 0
        }
    }
    public var paramDefs: [ParamDef] {
        switch type {
        case .gen: return key.flatMap { Library.gen($0)?.params } ?? []
        case .fx: return key.flatMap { Library.fx($0)?.params } ?? []
        case .mix: return [.init("Mix", 0, 1, 0.5)]
        case .feedback: return [.init("Fade", 0, 1, 0.92)]
        default: return []
        }
    }
    public var displayName: String {
        switch type {
        case .gen: return key.flatMap { Library.gen($0)?.name } ?? (key ?? "Source")
        case .fx: return key.flatMap { Library.fx($0)?.name } ?? (key ?? "Effect")
        case .mix: return "Mix · " + BlendMode.names[min(max(mode ?? 0, 0), BlendMode.names.count - 1)]
        case .layer: return "Layer \((layer ?? 0) + 1)"
        default: return type.label
        }
    }

    enum CodingKeys: String, CodingKey { case id, type, key, x, y, params, mods, mode, layer }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "n" + UID.make()
        type = try c.decodeIfPresent(Kind.self, forKey: .type) ?? .gen
        key = try c.decodeIfPresent(String.self, forKey: .key)
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        params = try c.decodeIfPresent([String: Float].self, forKey: .params) ?? [:]
        mods = try c.decodeIfPresent([String: Modulation].self, forKey: .mods) ?? [:]
        mode = try c.decodeIfPresent(Int.self, forKey: .mode)
        layer = try c.decodeIfPresent(Int.self, forKey: .layer)
    }
}

public struct PatchLink: Codable, Hashable, Sendable {
    public var from: String
    public var to: String
    public var port: Int
    public init(from: String, to: String, port: Int) { self.from = from; self.to = to; self.port = port }
    enum CodingKeys: String, CodingKey { case from, to, port }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        from = try c.decode(String.self, forKey: .from); to = try c.decode(String.self, forKey: .to)
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? 0
    }
}

public struct PatchGraph: Codable, Hashable, Sendable {
    public var nodes: [PatchNode]
    public var links: [PatchLink]

    public init(nodes: [PatchNode] = [], links: [PatchLink] = []) { self.nodes = nodes; self.links = links }

    /// Tunnel → Kaleidoscope → Mix (add) ← Feedback ← Mix; Mix → Out.
    public static func starter() -> PatchGraph {
        let g = PatchNode(.gen, key: "tunnel", x: 20, y: 30), k = PatchNode(.fx, key: "kaleido", x: 200, y: 30)
        let m = PatchNode(.mix, x: 380, y: 60), o = PatchNode(.out, x: 560, y: 60)
        var f = PatchNode(.feedback, x: 380, y: 190); f.params["Fade"] = 0.85
        return PatchGraph(nodes: [g, k, m, f, o], links: [
            .init(from: g.id, to: k.id, port: 0), .init(from: k.id, to: m.id, port: 0), .init(from: f.id, to: m.id, port: 1),
            .init(from: m.id, to: f.id, port: 0), .init(from: m.id, to: o.id, port: 0),
        ])
    }

    public func node(_ id: String?) -> PatchNode? { id.flatMap { i in nodes.first { $0.id == i } } }
    public func input(_ id: String, _ port: Int) -> String? { links.first { $0.to == id && $0.port == port }?.from }

    /// True when linking from → to would close a loop that doesn't pass through a Feedback node.
    public func makesCycle(from: String, to: String) -> Bool {
        var seen = Set<String>(), stack = [from]
        while let id = stack.popLast() {
            if id == to { return true }
            if !seen.insert(id).inserted { continue }
            guard let n = node(id), n.type != .feedback else { continue }
            stack += links.filter { $0.to == id }.map(\.from)
        }
        return false
    }

    public mutating func connect(from: String, to: String, port: Int) -> Bool {
        if from == to || makesCycle(from: from, to: to) { return false }
        links.removeAll { $0.to == to && $0.port == port }
        links.append(.init(from: from, to: to, port: port))
        return true
    }
    public mutating func disconnect(to: String, port: Int) { links.removeAll { $0.to == to && $0.port == port } }
    public mutating func remove(_ id: String) { nodes.removeAll { $0.id == id }; links.removeAll { $0.from == id || $0.to == id } }

    /// Fresh node ids (duplicating a clip).
    public mutating func renewIDs() {
        var map: [String: String] = [:]
        for i in nodes.indices { let n = "n" + UID.make(); map[nodes[i].id] = n; nodes[i].id = n }
        for i in links.indices { links[i].from = map[links[i].from] ?? links[i].from; links[i].to = map[links[i].to] ?? links[i].to }
    }
}
