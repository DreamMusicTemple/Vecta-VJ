import Foundation

/// Advanced Output: projection mapping with polygon slices (same model and rules as web/mapping.js).
/// Each slice cuts a polygon out of the composition (`input`) and draws it on the stage (`output`); the slice and
/// the whole map can also be moved, scaled and rotated. Points are 0…1 of the output, origin top-left (like SVG).
public struct OutputSlice: Codable, Hashable, Identifiable, Sendable {
    public enum Mode: String, Codable, Sendable { case cut, fit
        public init(from d: Decoder) throws { self = Mode(rawValue: try d.singleValueContainer().decode(String.self)) ?? .cut } }
    public var id: String
    public var name: String
    public var on: Bool
    public var opacity: Float
    /// cut = take the part of the composition under the input polygon; fit = squeeze the whole picture into it.
    public var mode: Mode
    public var input: [[Double]]
    public var output: [[Double]]
    public var x: Double, y: Double, scale: Double, rot: Double

    public init(name: String, points: [[Double]]) {
        id = UID.make(); self.name = name; on = true; opacity = 1; mode = .cut
        input = points; output = points; x = 0; y = 0; scale = 1; rot = 0
    }
    enum CodingKeys: String, CodingKey { case id, name, on, opacity, mode, input, output, x, y, scale, rot }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UID.make()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Slice"
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? true
        opacity = try c.decodeIfPresent(Float.self, forKey: .opacity) ?? 1
        mode = try c.decodeIfPresent(Mode.self, forKey: .mode) ?? .cut
        input = (try c.decodeIfPresent([[Double]].self, forKey: .input) ?? []).filter { $0.count >= 2 }
        output = (try c.decodeIfPresent([[Double]].self, forKey: .output) ?? []).filter { $0.count >= 2 }
        if output.isEmpty { output = input }
        if input.isEmpty { input = output }
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1
        rot = try c.decodeIfPresent(Double.self, forKey: .rot) ?? 0
    }
}

public struct OutputMap: Codable, Hashable, Sendable {
    public enum EditMode: String, Codable, Sendable { case input, output
        public init(from d: Decoder) throws { self = EditMode(rawValue: try d.singleValueContainer().decode(String.self)) ?? .output } }
    public var on = false
    /// Slice outlines on the Output monitor (never on the external display or in recordings).
    public var outlines = true
    public var edit: EditMode = .output
    public var x = 0.0, y = 0.0, scale = 1.0, rot = 0.0
    public var sel = 0
    public var slices: [OutputSlice] = []
    public init() {}
    enum CodingKeys: String, CodingKey { case on, outlines, edit, x, y, scale, rot, sel, slices }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? false
        outlines = try c.decodeIfPresent(Bool.self, forKey: .outlines) ?? true
        edit = try c.decodeIfPresent(EditMode.self, forKey: .edit) ?? .output
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1
        rot = try c.decodeIfPresent(Double.self, forKey: .rot) ?? 0
        sel = try c.decodeIfPresent(Int.self, forKey: .sel) ?? 0
        slices = (try? c.decodeIfPresent([OutputSlice].self, forKey: .slices)) ?? []
    }
    public var active: Bool { on && !slices.isEmpty }
}

/// Geometry shared by the renderer, the editor and the importers (identical to web/mapping.js).
public enum MapGeometry {
    public typealias Pt = [Double]
    public static func area(_ p: [Pt]) -> Double {
        var a = 0.0
        for i in p.indices { let q = p[(i + 1) % p.count]; a += p[i][0] * q[1] - q[0] * p[i][1] }
        return a / 2
    }
    public static func centroid(_ p: [Pt]) -> Pt {
        var x = 0.0, y = 0.0
        for q in p { x += q[0]; y += q[1] }
        let n = Double(max(1, p.count)); return [x / n, y / n]
    }
    public static func bounds(_ p: [Pt]) -> (Double, Double, Double, Double) {
        var x0 = Double.infinity, y0 = Double.infinity, x1 = -Double.infinity, y1 = -Double.infinity
        for q in p { x0 = min(x0, q[0]); y0 = min(y0, q[1]); x1 = max(x1, q[0]); y1 = max(y1, q[1]) }
        return (x0, y0, x1, y1)
    }
    /// Ear clipping: index triples, either winding.
    public static func triangulate(_ pts: [Pt]) -> [Int] {
        let n = pts.count
        guard n >= 3 else { return [] }
        let pos = area(pts) >= 0
        var V = (0..<n).map { pos ? $0 : n - 1 - $0 }
        func cr(_ a: Int, _ b: Int, _ c: Int) -> Double { (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[b][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[b][0]) }
        func inTri(_ p: Pt, _ a: Int, _ b: Int, _ c: Int) -> Bool {
            func s(_ u: Int, _ v: Int) -> Double { (pts[v][0] - pts[u][0]) * (p[1] - pts[u][1]) - (pts[v][1] - pts[u][1]) * (p[0] - pts[u][0]) }
            return s(a, b) >= 0 && s(b, c) >= 0 && s(c, a) >= 0
        }
        var out: [Int] = []
        var guardN = 0
        while V.count > 3 && guardN < n * n {
            guardN += 1
            var cut = false
            for k in 0..<V.count {
                let a = V[(k + V.count - 1) % V.count], b = V[k], c = V[(k + 1) % V.count]
                if cr(a, b, c) <= 1e-12 { continue }
                var blocked = false
                for j in V where j != a && j != b && j != c {
                    let p = pts[j]
                    if p == pts[a] || p == pts[b] || p == pts[c] { continue }
                    if inTri(p, a, b, c) { blocked = true; break }
                }
                if blocked { continue }
                out += [a, b, c]; V.remove(at: k); cut = true; break
            }
            if !cut { break }
        }
        if V.count >= 3 { for k in 1..<(V.count - 1) { out += [V[0], V[k], V[k + 1]] } }
        return out
    }
    /// Douglas-Peucker on a closed ring, coarser until ≤ maxN points.
    public static func simplifyRing(_ pts: [Pt], eps: Double, maxN: Int) -> [Pt] {
        func dp(_ a: [Pt], _ e: Double) -> [Pt] {
            if a.count < 3 { return a }
            var keep = [Bool](repeating: false, count: a.count); keep[0] = true; keep[a.count - 1] = true
            var st = [(0, a.count - 1)]
            while let top = st.popLast() {
                let (i, j) = top
                var md = -1.0, mk = -1
                let ax = a[i][0], ay = a[i][1], bx = a[j][0], by = a[j][1]
                let L = hypot(bx - ax, by - ay) == 0 ? 1e-9 : hypot(bx - ax, by - ay)
                if j > i + 1 { for k in (i + 1)..<j { let d = abs((bx - ax) * (ay - a[k][1]) - (ax - a[k][0]) * (by - ay)) / L; if d > md { md = d; mk = k } } }
                if md > e && mk > 0 { keep[mk] = true; st.append((i, mk)); st.append((mk, j)) }
            }
            return a.indices.filter { keep[$0] }.map { a[$0] }
        }
        var far = 0, fd = -1.0
        for (k, p) in pts.enumerated() { let d = hypot(p[0] - pts[0][0], p[1] - pts[0][1]); if d > fd { fd = d; far = k } }
        var e = eps, out = pts
        for _ in 0..<24 {
            let a = dp(Array(pts[0...far]), e), b = dp(Array(pts[far...]) + [pts[0]], e)
            out = a + (b.count > 2 ? Array(b[1..<(b.count - 1)]) : [])
            if out.count <= maxN { break }
            e *= 1.6
        }
        let n = out.count
        return out.enumerated().filter { k, p in let q = out[(k + n - 1) % n]; return n < 4 || hypot(p[0] - q[0], p[1] - q[1]) > 1e-6 }.map { $0.1 }
    }

    /// 2×3 affine [a b c d e f]: x' = a x + c y + e, y' = b x + d y + f.
    public typealias Aff = [Double]
    public static func mul(_ m: Aff, _ n: Aff) -> Aff {
        [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
         m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]]
    }
    public static func apply(_ m: Aff, _ p: Pt) -> Pt { [m[0] * p[0] + m[2] * p[1] + m[4], m[1] * p[0] + m[3] * p[1] + m[5]] }
    public static func invert(_ m: Aff) -> Aff {
        let d0 = m[0] * m[3] - m[1] * m[2], det = d0 == 0 ? 1e-9 : d0
        let a = m[3] / det, b = -m[1] / det, c = -m[2] / det, d = m[0] / det
        return [a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])]
    }
    /// Move / scale / rotate about `c` in aspect-correct space (ar = width ÷ height).
    public static func about(_ c: Pt, _ x: Double, _ y: Double, _ s: Double, _ rotDeg: Double, _ ar: Double) -> Aff {
        let r = rotDeg * .pi / 180, co = cos(r) * s, si = sin(r) * s
        let m: Aff = [co, si / ar, -si * ar, co, 0, 0]
        return mul([1, 0, 0, 1, c[0] + x, c[1] + y], mul(m, [1, 0, 0, 1, -c[0], -c[1]]))
    }
    public static func matrix(_ map: OutputMap, _ s: OutputSlice, ar: Double) -> Aff {
        let own = about(centroid(s.output), s.x, s.y, s.scale, s.rot, ar)
        let all = about([0.5, 0.5], map.x, map.y, map.scale, map.rot, ar)
        return mul(all, own)
    }
    public static func stage(_ map: OutputMap, _ s: OutputSlice, ar: Double) -> [Pt] {
        let m = matrix(map, s, ar: ar)
        return s.output.map { apply(m, $0) }
    }
    /// Per vertex: stage x, stage y, composition u, composition v (all 0…1, y down), opacity.
    public static func vertices(_ map: OutputMap, ar: Double) -> [Float] {
        var v: [Float] = []
        for s in map.slices where s.on && s.opacity > 0.001 {
            let n = min(s.input.count, s.output.count)
            guard n >= 3 else { continue }
            let inp = Array(s.input.prefix(n)), st = Array(stage(map, s, ar: ar).prefix(n)), tri = triangulate(inp)
            let bb = bounds(inp), bw = max(1e-6, bb.2 - bb.0), bh = max(1e-6, bb.3 - bb.1)
            for k in tri {
                let uv = s.mode == .fit ? [(inp[k][0] - bb.0) / bw, (inp[k][1] - bb.1) / bh] : inp[k]
                v += [Float(st[k][0]), Float(st[k][1]), Float(uv[0]), Float(uv[1]), s.opacity]
            }
        }
        return v
    }

    // MARK: SVG → slices

    /// Closed shapes of an SVG as rings in 0…1 of the file (stretched to the output, as stage templates are drawn).
    public static func svgRings(_ text: String) -> [[Pt]] {
        guard let d = SVGParser.parse(text) else { return [] }
        let vb = d.vb
        var rings: [[Pt]] = []
        for sh in d.shapes {
            for p in sh.subs {
                if !p.closed && sh.fill == nil { continue }
                var pts: [Pt] = []
                var k = 0
                while k < p.pts.count { pts.append([(p.pts[k] - vb[0]) / vb[2], (p.pts[k + 1] - vb[1]) / vb[3]]); k += 2 }
                if pts.count > 2, let a = pts.first, let b = pts.last, hypot(a[0] - b[0], a[1] - b[1]) < 1e-6 { pts.removeLast() }
                if pts.count < 3 { continue }
                pts = simplifyRing(pts, eps: 0.0015, maxN: 64)
                if pts.count >= 3 && abs(area(pts)) > 1e-6 { rings.append(pts) }
            }
        }
        return rings
    }

    // MARK: XML (VekturOutputMap — Vektur VJ's own format, same as the web build)

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func fmt(_ x: Double) -> String {
        let r = (x * 1000).rounded() / 1000
        return r == r.rounded() && abs(r) < 1e15 ? String(Int64(r)) : String(r)
    }
    public static func xml(_ map: OutputMap, width W: Int, height H: Int) -> String {
        let w = Double(W), h = Double(H)
        func pts(_ p: [Pt]) -> String { p.map { "      <Point x=\"\(fmt($0[0] * w))\" y=\"\(fmt($0[1] * h))\"/>" }.joined(separator: "\n") }
        let sl = map.slices.map { s in
            """
              <Slice name="\(esc(s.name))" enabled="\(s.on ? 1 : 0)" opacity="\(fmt(Double(s.opacity)))" mode="\(s.mode.rawValue)" x="\(fmt(s.x * w))" y="\(fmt(s.y * h))" scale="\(fmt(s.scale))" rotate="\(fmt(s.rot))">
                <Input>
            \(pts(s.input))
                </Input>
                <Output>
            \(pts(s.output))
                </Output>
              </Slice>
            """
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!-- Vektur VJ Advanced Output map. Points are in pixels of the output size below, origin top-left. -->
        <VekturOutputMap version="1" width="\(W)" height="\(H)" enabled="\(map.on ? 1 : 0)">
          <Transform x="\(fmt(map.x * w))" y="\(fmt(map.y * h))" scale="\(fmt(map.scale))" rotate="\(fmt(map.rot))"/>
        \(sl)
        </VekturOutputMap>

        """
    }
    public static func parseXML(_ text: String) -> OutputMap? {
        let toks = SVGParser.tokens(text)
        guard let root = toks.first(where: { $0.kind == .open && $0.name == "vekturoutputmap" }) else { return nil }
        func num(_ v: String?, _ d: Double) -> Double { let x = SVGParser.parseFloat(v); return x.isFinite ? x : d }
        let W = num(root.attrs["width"], 1) == 0 ? 1 : num(root.attrs["width"], 1), H = num(root.attrs["height"], 1) == 0 ? 1 : num(root.attrs["height"], 1)
        var map = OutputMap(); map.on = root.attrs["enabled"] != "0"
        var cur: OutputSlice?
        var list: String?
        for t in toks {
            if t.kind == .open && t.name == "transform" && cur == nil {
                map.x = num(t.attrs["x"], 0) / W; map.y = num(t.attrs["y"], 0) / H; map.scale = num(t.attrs["scale"], 1); map.rot = num(t.attrs["rotate"], 0)
            } else if t.kind == .open && t.name == "slice" {
                var s = OutputSlice(name: t.attrs["name"] ?? "Slice", points: [])
                s.on = t.attrs["enabled"] != "0"; s.opacity = Float(min(1, max(0, num(t.attrs["opacity"], 1))))
                s.mode = t.attrs["mode"] == "fit" ? .fit : .cut
                s.x = num(t.attrs["x"], 0) / W; s.y = num(t.attrs["y"], 0) / H; s.scale = num(t.attrs["scale"], 1); s.rot = num(t.attrs["rotate"], 0)
                cur = t.selfClosing ? nil : s
            } else if t.kind == .open && cur != nil && (t.name == "input" || t.name == "output") {
                list = t.name
            } else if t.kind == .open && cur != nil && list != nil && t.name == "point" {
                let p = [num(t.attrs["x"], 0) / W, num(t.attrs["y"], 0) / H]
                if list == "input" { cur?.input.append(p) } else { cur?.output.append(p) }
            } else if t.kind == .close && (t.name == "input" || t.name == "output") {
                list = nil
            } else if t.kind == .close && t.name == "slice", var s = cur {
                if s.output.isEmpty { s.output = s.input }
                if s.input.isEmpty { s.input = s.output }
                if s.input.count >= 3 { map.slices.append(s) }
                cur = nil
            }
        }
        return map
    }
}
