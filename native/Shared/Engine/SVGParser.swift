import Foundation

/// SVG files → flattened polylines in viewBox units. A line-for-line port of `svgParse` in web/svg.js (same
/// tokeniser, number grammar, flattening tolerances and point budget), so a file draws and animates the same in
/// both builds. Supported: svg (viewBox / width / height), g, path (every command, arcs per SVG 1.1 F.6.5),
/// rect (rx/ry), circle, ellipse, line, polyline, polygon; transforms (matrix, translate, scale, rotate(a cx cy),
/// skewX, skewY, nested); fill / stroke / stroke-width / opacity / fill-opacity / stroke-opacity / fill-rule /
/// display / visibility from attributes, style="" and plain class rules in <style>. defs, symbol, clipPath, mask,
/// pattern, marker, text and use are skipped.
public struct SVGSubpath: Sendable, Hashable {
    /// x0, y0, x1, y1, … in viewBox units.
    public var pts: [Double]
    public var closed: Bool
    public var len: Double
}
public struct SVGShape: Sendable, Hashable {
    /// r, g, b, a (0…1); nil = none.
    public var fill: [Double]?
    public var stroke: [Double]?
    public var sw: Double
    public var evenodd: Bool
    public var subs: [SVGSubpath]
}
public struct SVGDrawing: Sendable, Hashable {
    /// x, y, width, height.
    public var vb: [Double]
    public var shapes: [SVGShape]
    public var count: Int
    public var points: Int
    public var truncated: Bool
}

public enum SVGParser {
    public static let maxPoints = 24000

    static let named: [String: [Double]] = [
        "black": [0, 0, 0], "white": [255, 255, 255], "red": [255, 0, 0], "green": [0, 128, 0], "lime": [0, 255, 0], "blue": [0, 0, 255], "yellow": [255, 255, 0],
        "cyan": [0, 255, 255], "aqua": [0, 255, 255], "magenta": [255, 0, 255], "fuchsia": [255, 0, 255], "orange": [255, 165, 0], "purple": [128, 0, 128], "pink": [255, 192, 203],
        "gray": [128, 128, 128], "grey": [128, 128, 128], "silver": [192, 192, 192], "navy": [0, 0, 128], "teal": [0, 128, 128], "maroon": [128, 0, 0], "olive": [128, 128, 0],
        "gold": [255, 215, 0], "violet": [238, 130, 238], "indigo": [75, 0, 130], "turquoise": [64, 224, 208], "coral": [255, 127, 80], "crimson": [220, 20, 60],
    ]
    static let skip: Set<String> = ["defs", "symbol", "clippath", "mask", "pattern", "marker", "text", "use", "style", "title", "desc", "metadata",
                                    "lineargradient", "radialgradient", "filter", "script", "foreignobject", "image", "switch"]

    // MARK: numbers (grammar of the JS regex [-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?)

    private static func isDigit(_ c: UInt8) -> Bool { c >= 48 && c <= 57 }
    /// Length of a number starting at `i`, or 0.
    static func numberLength(_ b: [UInt8], _ i: Int) -> Int {
        var j = i
        let n = b.count
        if j < n, b[j] == 43 || b[j] == 45 { j += 1 }
        let d0 = j
        while j < n, isDigit(b[j]) { j += 1 }
        let intDigits = j - d0
        if j < n, b[j] == 46 {
            var k = j + 1
            while k < n, isDigit(b[k]) { k += 1 }
            let frac = k - j - 1
            if frac > 0 || intDigits > 0 { j = k } else { return 0 }
        } else if intDigits == 0 { return 0 }
        if j < n, b[j] == 101 || b[j] == 69 {
            var k = j + 1
            if k < n, b[k] == 43 || b[k] == 45 { k += 1 }
            let e0 = k
            while k < n, isDigit(b[k]) { k += 1 }
            if k > e0 { j = k }
        }
        return j - i
    }
    static func number(_ b: [UInt8], _ i: Int, _ len: Int) -> Double {
        // "5." and ".5" are valid SVG numbers; give Double(_:) the full form
        var t = String(decoding: b[i..<(i + len)], as: UTF8.self)
        if let e = t.firstIndex(where: { $0 == "e" || $0 == "E" }) { if t[..<e].hasSuffix(".") { t.insert("0", at: e) } } else if t.hasSuffix(".") { t += "0" }
        if t.hasPrefix(".") { t = "0" + t } else if t.hasPrefix("-.") || t.hasPrefix("+.") { t.insert("0", at: t.index(after: t.startIndex)) }
        return Double(t) ?? .nan
    }
    /// JS parseFloat: leading white space, then the longest number.
    static func parseFloat(_ s: String?) -> Double {
        guard let s else { return .nan }
        let b = Array(s.utf8)
        var i = 0
        while i < b.count, b[i] == 32 || b[i] == 9 || b[i] == 10 || b[i] == 13 || b[i] == 12 { i += 1 }
        let l = numberLength(b, i)
        return l > 0 ? number(b, i, l) : .nan
    }
    /// Every number in `s` (anything else separates them).
    static func nums(_ s: String?) -> [Double] {
        let b = Array((s ?? "").utf8)
        var out: [Double] = []
        var i = 0
        while i < b.count {
            let l = numberLength(b, i)
            if l > 0 { out.append(number(b, i, l)); i += l } else { i += 1 }
        }
        return out
    }
    /// Length with unit (px / pt / mm / cm / in / pc / em / %); % of `ref`.
    static func length(_ v: String?, _ ref: Double) -> Double {
        guard let v else { return .nan }
        let b = Array(v.utf8)
        var i = 0
        while i < b.count, b[i] == 32 || b[i] == 9 || b[i] == 10 || b[i] == 13 { i += 1 }
        let l = numberLength(b, i)
        guard l > 0 else { return .nan }
        let x = number(b, i, l)
        var j = i + l
        while j < b.count, b[j] == 32 || b[j] == 9 || b[j] == 10 || b[j] == 13 { j += 1 }
        let rest = String(decoding: b[j...], as: UTF8.self).lowercased()
        if rest.hasPrefix("%") { return x / 100 * ref }
        let units: [(String, Double)] = [("px", 1), ("pt", 4.0 / 3), ("mm", 3.7795), ("cm", 37.795), ("in", 96), ("pc", 16), ("em", 16)]
        for (u, k) in units where rest.hasPrefix(u) { return x * k }
        return x
    }

    // MARK: colours

    enum Paint: Equatable { case none, current, rgb([Double]) }
    /// nil = unreadable (keep the inherited value).
    static func color(_ raw: String?) -> Paint? {
        guard let raw else { return nil }
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if v == "none" || v == "transparent" { return Paint.none }
        if v == "currentcolor" { return .current }
        if v.hasPrefix("url(") {
            let fb = v.replacingOccurrences(of: #"^url\([^)]*\)\s*"#, with: "", options: .regularExpression)
            return fb.isEmpty ? .rgb([1, 1, 1]) : color(fb)
        }
        if v.hasPrefix("#") {
            var h = Array(v.dropFirst())
            if h.count == 3 || h.count == 4 { h = [h[0], h[0], h[1], h[1], h[2], h[2]] }
            guard h.count >= 6 else { return nil }
            let six = String(h[0..<6])
            guard six.allSatisfy({ $0.isHexDigit }) else { return nil }
            func c(_ k: Int) -> Double { Double(Int(String(h[k..<(k + 2)]), radix: 16) ?? 0) / 255 }
            return .rgb([c(0), c(2), c(4)])
        }
        if v.hasPrefix("rgb"), let o = v.firstIndex(of: "("), let cl = v[o...].firstIndex(of: ")") {
            let pre = v[..<o]
            guard pre == "rgb" || pre == "rgba" else { return nil }
            let inner = String(v[v.index(after: o)..<cl])
            let parts = inner.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "/" || $0 == "\t" || $0 == "\n" }).map(String.init).prefix(3)
            let p = parts.map { $0.hasSuffix("%") ? parseFloat($0) * 2.55 : parseFloat($0) }
            guard p.count == 3, p.allSatisfy({ $0.isFinite }) else { return nil }
            return .rgb(p.map { min(1, max(0, $0 / 255)) })
        }
        if let n = named[v] { return .rgb(n.map { $0 / 255 }) }
        return nil
    }

    // MARK: transforms

    typealias M6 = [Double]
    static let identity: M6 = [1, 0, 0, 1, 0, 0]
    static func mul(_ a: M6, _ b: M6) -> M6 {
        [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
         a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]]
    }
    static let transformRE = try! NSRegularExpression(pattern: #"(matrix|translate|scale|rotate|skewX|skewY)\s*\(([^)]*)\)"#)
    static func transform(_ s: String?) -> M6 {
        var M = identity
        let str = (s ?? "") as NSString
        for m in transformRE.matches(in: str as String, range: NSRange(location: 0, length: str.length)) {
            let name = str.substring(with: m.range(at: 1)), a = nums(str.substring(with: m.range(at: 2)))
            var T = identity
            func at(_ i: Int) -> Double? { i < a.count ? a[i] : nil }
            switch name {
            case "matrix": if a.count >= 6 { T = Array(a[0..<6]) }
            case "translate": T = [1, 0, 0, 1, at(0) ?? 0, at(1) ?? 0]
            case "scale": T = [at(0) ?? 1, 0, 0, at(1) ?? at(0) ?? 1, 0, 0]
            case "rotate":
                let r = (at(0) ?? 0) * .pi / 180, c = cos(r), sn = sin(r)
                T = [c, sn, -sn, c, 0, 0]
                if a.count >= 3 { T = mul(mul([1, 0, 0, 1, a[1], a[2]], T), [1, 0, 0, 1, -a[1], -a[2]]) }
            case "skewX": T = [1, 0, tan((at(0) ?? 0) * .pi / 180), 1, 0, 0]
            case "skewY": T = [1, tan((at(0) ?? 0) * .pi / 180), 0, 1, 0, 0]
            default: break
            }
            M = mul(M, T)
        }
        return M
    }

    // MARK: XML

    struct Token { enum Kind { case open, close, text }; var kind: Kind; var name = ""; var attrs: [String: String] = [:]; var selfClosing = false; var text = "" }
    static let tokenRE = try! NSRegularExpression(pattern: #"<!--[\s\S]*?-->|<!\[CDATA\[([\s\S]*?)\]\]>|<[!?][^>]*>|<\/\s*([\w:.-]+)\s*>|<([\w:.-]+)((?:\s+[^\s=\/>]+(?:\s*=\s*(?:"[^"]*"|'[^']*'))?)*)\s*(\/?)>|([^<]+)"#)
    static let attrRE = try! NSRegularExpression(pattern: #"([^\s=\/>]+)\s*=\s*(?:"([^"]*)"|'([^']*)')"#)
    static let entityRE = try! NSRegularExpression(pattern: #"&#(\d+);"#)
    static func entities(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
        let ns = t as NSString
        var out = ""
        var last = 0
        for m in entityRE.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            if let code = Int(ns.substring(with: m.range(at: 1))), let u = UnicodeScalar(UInt32(min(code, 0xFFFF))) { out.append(Character(u)) }
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        t = out.replacingOccurrences(of: "&amp;", with: "&")
        return t
    }
    static func tokens(_ src: String) -> [Token] {
        let ns = src as NSString
        var out: [Token] = []
        func g(_ m: NSTextCheckingResult, _ i: Int) -> String? { let r = m.range(at: i); return r.location == NSNotFound ? nil : ns.substring(with: r) }
        func lname(_ s: String) -> String { let l = s.lowercased(); return l.hasPrefix("svg:") ? String(l.dropFirst(4)) : l }
        for m in tokenRE.matches(in: src, range: NSRange(location: 0, length: ns.length)) {
            if let t = g(m, 1) { out.append(Token(kind: .text, text: t)) }
            else if let c = g(m, 2), !c.isEmpty { out.append(Token(kind: .close, name: lname(c))) }
            else if let o = g(m, 3), !o.isEmpty {
                var attrs: [String: String] = [:]
                let a = g(m, 4) ?? ""
                let an = a as NSString
                for am in attrRE.matches(in: a, range: NSRange(location: 0, length: an.length)) {
                    let k = an.substring(with: am.range(at: 1)).lowercased()
                    let v = am.range(at: 2).location != NSNotFound ? an.substring(with: am.range(at: 2)) : an.substring(with: am.range(at: 3))
                    attrs[k] = entities(v)
                }
                out.append(Token(kind: .open, name: lname(o), attrs: attrs, selfClosing: g(m, 5) == "/"))
            } else if let t = g(m, 6) { out.append(Token(kind: .text, text: t)) }
        }
        return out
    }
    static func decl(_ s: String?) -> [String: String] {
        var o: [String: String] = [:]
        for d in (s ?? "").split(separator: ";", omittingEmptySubsequences: false) {
            guard let i = d.firstIndex(of: ":"), i != d.startIndex else { continue }
            o[d[..<i].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = d[d.index(after: i)...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return o
    }
    static let cssCommentRE = try! NSRegularExpression(pattern: #"/\*[\s\S]*?\*/"#)
    static let cssRuleRE = try! NSRegularExpression(pattern: #"([^{}]+)\{([^}]*)\}"#)
    static func css(_ text: String, _ rules: inout [String: [String: String]]) {
        let clean = cssCommentRE.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
        let ns = clean as NSString
        for m in cssRuleRE.matches(in: clean, range: NSRange(location: 0, length: ns.length)) {
            let d = decl(ns.substring(with: m.range(at: 2)))
            for sel in ns.substring(with: m.range(at: 1)).split(separator: ",") {
                let s = sel.trimmingCharacters(in: .whitespacesAndNewlines)
                guard s.hasPrefix("."), s.count > 1, s.dropFirst().allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else { continue }
                let k = String(s.dropFirst())
                rules[k, default: [:]].merge(d) { _, b in b }
            }
        }
    }

    // MARK: path data

    final class Sub { var pts: [Double] = []; var closed = false }

    static func pathData(_ d: String, tol: Double, _ M: M6) -> [Sub] {
        let s = Array(d.utf8)
        let n = s.count
        var i = 0
        var subs: [Sub] = []
        var cur: Sub?
        var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0
        var lq: (Double, Double)?, lc: (Double, Double)?
        var cmd: UInt8 = 0
        func T(_ px: Double, _ py: Double) -> (Double, Double) { (M[0] * px + M[2] * py + M[4], M[1] * px + M[3] * py + M[5]) }
        func isSep(_ c: UInt8) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 || c == 12 || c == 11 || c == 44 }
        func skipSep() { while i < n, isSep(s[i]) { i += 1 } }
        func num() -> Double? {
            skipSep()
            let l = numberLength(s, i)
            guard l > 0 else { return nil }
            let v = number(s, i, l); i += l; return v
        }
        func flag() -> Bool? { skipSep(); guard i < n else { return nil }; let c = s[i]; if c == 48 || c == 49 { i += 1; return c == 49 }; return nil }
        func add(_ px: Double, _ py: Double) { let p = T(px, py); cur?.pts.append(p.0); cur?.pts.append(p.1) }
        func start(_ px: Double, _ py: Double) { let c = Sub(); cur = c; subs.append(c); add(px, py) }
        func ensure() { if cur == nil { start(x, y) } }
        func segs(_ len: Double) -> Int { min(64, max(2, Int((len / tol).rounded(.up)))) }
        func cubic(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x3: Double, _ y3: Double) {
            let a = T(x, y), b = T(x1, y1), c = T(x2, y2), e = T(x3, y3)
            let k = segs(hypot(b.0 - a.0, b.1 - a.1) + hypot(c.0 - b.0, c.1 - b.1) + hypot(e.0 - c.0, e.1 - c.1))
            for j in 1...k {
                let t = Double(j) / Double(k), u = 1 - t, w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t
                cur?.pts.append(w0 * a.0 + w1 * b.0 + w2 * c.0 + w3 * e.0); cur?.pts.append(w0 * a.1 + w1 * b.1 + w2 * c.1 + w3 * e.1)
            }
        }
        func quad(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
            let a = T(x, y), b = T(x1, y1), e = T(x2, y2)
            let k = segs(hypot(b.0 - a.0, b.1 - a.1) + hypot(e.0 - b.0, e.1 - b.1))
            for j in 1...k {
                let t = Double(j) / Double(k), u = 1 - t
                cur?.pts.append(u * u * a.0 + 2 * u * t * b.0 + t * t * e.0); cur?.pts.append(u * u * a.1 + 2 * u * t * b.1 + t * t * e.1)
            }
        }
        func arc(_ rx0: Double, _ ry0: Double, _ phi: Double, _ fa: Bool, _ fs: Bool, _ x2: Double, _ y2: Double) {
            if x == x2 && y == y2 { return }
            var rx = abs(rx0), ry = abs(ry0)
            if rx == 0 || ry == 0 { add(x2, y2); return }
            let ph = phi * .pi / 180, cp = cos(ph), sp = sin(ph)
            let dx = (x - x2) / 2, dy = (y - y2) / 2
            let x1p = cp * dx + sp * dy, y1p = -sp * dx + cp * dy
            let lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
            if lam > 1 { let r = lam.squareRoot(); rx *= r; ry *= r }
            let nu = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
            let de = rx * rx * y1p * y1p + ry * ry * x1p * x1p
            var co = max(0, nu / de).squareRoot()
            if fa == fs { co = -co }
            let cxp = co * rx * y1p / ry, cyp = -co * ry * x1p / rx
            let cx = cp * cxp - sp * cyp + (x + x2) / 2, cy = sp * cxp + cp * cyp + (y + y2) / 2
            func ang(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double { atan2(ux * vy - uy * vx, ux * vx + uy * vy) }
            let t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
            var dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
            if !fs && dt > 0 { dt -= 2 * .pi } else if fs && dt < 0 { dt += 2 * .pi }
            let rr = max(rx, ry) * (hypot(M[0], M[1]) + hypot(M[2], M[3])) * 0.5
            let step = min(Double.pi / 18, 2 * (2 * tol / max(rr, 1e-9)).squareRoot())
            let k = min(96, max(2, Int((abs(dt) / step).rounded(.up))))
            for j in 1...k {
                let t = t1 + dt * Double(j) / Double(k), ex = rx * cos(t), ey = ry * sin(t)
                add(cp * ex - sp * ey + cx, sp * ex + cp * ey + cy)
            }
        }
        func isLetter(_ c: UInt8) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) }
        while i < n {
            skipSep()
            if i >= n { break }
            let ch = s[i]
            if isLetter(ch) {
                cmd = ch; i += 1
                if cmd == 122 || cmd == 90 { // z Z
                    if let c = cur { c.closed = true; x = sx; y = sy; cur = nil }
                    lq = nil; lc = nil; continue
                }
            } else if cmd == 0 { i += 1; continue }
            let rel = cmd >= 97
            let C = rel ? cmd - 32 : cmd
            let ox = rel ? x : 0, oy = rel ? y : 0
            var ok = true
            switch C {
            case 77: // M
                if let a = num(), let b = num() { x = ox + a; y = oy + b; sx = x; sy = y; start(x, y); cmd = rel ? 108 : 76; lq = nil; lc = nil } else { ok = false }
            case 76: // L
                if let a = num(), let b = num() { ensure(); x = ox + a; y = oy + b; add(x, y); lq = nil; lc = nil } else { ok = false }
            case 72: // H
                if let a = num() { ensure(); x = (rel ? x : 0) + a; add(x, y); lq = nil; lc = nil } else { ok = false }
            case 86: // V
                if let a = num() { ensure(); y = (rel ? y : 0) + a; add(x, y); lq = nil; lc = nil } else { ok = false }
            case 67: // C
                let v = [num(), num(), num(), num(), num(), num()]
                if v.contains(where: { $0 == nil }) { ok = false } else {
                    let w = v.map { $0! }
                    ensure(); cubic(ox + w[0], oy + w[1], ox + w[2], oy + w[3], ox + w[4], oy + w[5]); lc = (ox + w[2], oy + w[3]); lq = nil; x = ox + w[4]; y = oy + w[5]
                }
            case 83: // S
                let v = [num(), num(), num(), num()]
                if v.contains(where: { $0 == nil }) { ok = false } else {
                    let w = v.map { $0! }
                    ensure(); let c1 = lc.map { (2 * x - $0.0, 2 * y - $0.1) } ?? (x, y)
                    cubic(c1.0, c1.1, ox + w[0], oy + w[1], ox + w[2], oy + w[3]); lc = (ox + w[0], oy + w[1]); lq = nil; x = ox + w[2]; y = oy + w[3]
                }
            case 81: // Q
                let v = [num(), num(), num(), num()]
                if v.contains(where: { $0 == nil }) { ok = false } else {
                    let w = v.map { $0! }
                    ensure(); quad(ox + w[0], oy + w[1], ox + w[2], oy + w[3]); lq = (ox + w[0], oy + w[1]); lc = nil; x = ox + w[2]; y = oy + w[3]
                }
            case 84: // T
                let v = [num(), num()]
                if v.contains(where: { $0 == nil }) { ok = false } else {
                    let w = v.map { $0! }
                    ensure(); let c1 = lq.map { (2 * x - $0.0, 2 * y - $0.1) } ?? (x, y)
                    quad(c1.0, c1.1, ox + w[0], oy + w[1]); lq = c1; lc = nil; x = ox + w[0]; y = oy + w[1]
                }
            case 65: // A
                let rx = num(), ry = num(), ph = num(), fa = flag(), fs = flag(), a = num(), b = num()
                if let rx, let ry, let ph, let fa, let fs, let a, let b {
                    ensure(); arc(rx, ry, ph, fa, fs, ox + a, oy + b); x = ox + a; y = oy + b; lq = nil; lc = nil
                } else { ok = false }
            default: ok = false
            }
            if !ok { i += 1; cmd = 0 }
        }
        return subs.filter { $0.pts.count >= 4 }
    }

    /// Basic shapes → path data (same strings as the web build).
    static func shapeData(_ name: String, _ a: [String: String]) -> String {
        func f(_ k: String) -> Double { let v = parseFloat(a[k]); return v.isFinite ? v : 0 }
        func s(_ v: Double) -> String { v == v.rounded() && abs(v) < 1e15 ? String(Int64(v)) : String(v) }
        switch name {
        case "rect":
            let x = f("x"), y = f("y"), w = f("width"), h = f("height")
            if w <= 0 || h <= 0 { return "" }
            var rx = a["rx"] != nil ? f("rx") : .nan, ry = a["ry"] != nil ? f("ry") : .nan
            if rx.isNaN { rx = ry.isNaN ? 0 : ry }
            if ry.isNaN { ry = rx }
            rx = min(abs(rx), w / 2); ry = min(abs(ry), h / 2)
            if rx == 0 || ry == 0 { return "M\(s(x)) \(s(y))H\(s(x + w))V\(s(y + h))H\(s(x))Z" }
            return "M\(s(x + rx)) \(s(y))H\(s(x + w - rx))A\(s(rx)) \(s(ry)) 0 0 1 \(s(x + w)) \(s(y + ry))V\(s(y + h - ry))A\(s(rx)) \(s(ry)) 0 0 1 \(s(x + w - rx)) \(s(y + h))H\(s(x + rx))A\(s(rx)) \(s(ry)) 0 0 1 \(s(x)) \(s(y + h - ry))V\(s(y + ry))A\(s(rx)) \(s(ry)) 0 0 1 \(s(x + rx)) \(s(y))Z"
        case "circle", "ellipse":
            let cx = f("cx"), cy = f("cy")
            let rx = name == "circle" ? f("r") : f("rx"), ry = name == "circle" ? f("r") : f("ry")
            if rx <= 0 || ry <= 0 { return "" }
            return "M\(s(cx + rx)) \(s(cy))A\(s(rx)) \(s(ry)) 0 0 1 \(s(cx)) \(s(cy + ry))A\(s(rx)) \(s(ry)) 0 0 1 \(s(cx - rx)) \(s(cy))A\(s(rx)) \(s(ry)) 0 0 1 \(s(cx)) \(s(cy - ry))A\(s(rx)) \(s(ry)) 0 0 1 \(s(cx + rx)) \(s(cy))Z"
        case "line":
            return "M\(s(f("x1"))) \(s(f("y1")))L\(s(f("x2"))) \(s(f("y2")))"
        case "polyline", "polygon":
            let p = nums(a["points"])
            if p.count < 4 { return "" }
            var d = "M\(s(p[0])) \(s(p[1]))"
            var k = 2
            while k + 1 < p.count { d += "L\(s(p[k])) \(s(p[k + 1]))"; k += 2 }
            return d + (name == "polygon" ? "Z" : "")
        default:
            return a["d"] ?? ""
        }
    }

    // MARK: document

    private struct Style {
        var fill: [Double]? = [0, 0, 0]
        var stroke: [Double]? = nil
        var sw = 1.0, fo = 1.0, so = 1.0, op = 1.0
        var color: [Double] = [0, 0, 0]
        var evenodd = false, show = true
        var M: M6 = SVGParser.identity
    }

    public static func parse(_ src: String) -> SVGDrawing? {
        let toks = tokens(src)
        var rules: [String: [String: String]] = [:]
        for k in toks.indices where toks[k].kind == .open && toks[k].name == "style" && !toks[k].selfClosing {
            var j = k + 1
            while j < toks.count, toks[j].kind == .text { css(toks[j].text, &rules); j += 1 }
        }
        guard let rootIdx = toks.firstIndex(where: { $0.kind == .open && $0.name == "svg" }) else { return nil }
        let root = toks[rootIdx]
        var vbv: [Double]? = nums(root.attrs["viewbox"])
        let rw = length(root.attrs["width"], 0), rh = length(root.attrs["height"], 0)
        if let v = vbv, v.count < 4 || v[2] <= 0 || v[3] <= 0 { vbv = (rw > 0 && rh > 0) ? [0, 0, rw, rh] : nil }
        let tol = vbv.map { hypot($0[2], $0[3]) / 600 } ?? 0.5
        var shapes: [SVGShape] = []
        var points = 0
        var truncated = false
        var stack = [Style()]
        var skipDepth = 0, depth = 0
        let shapeNames: Set<String> = ["path", "rect", "circle", "ellipse", "line", "polyline", "polygon"]
        func num01(_ v: String) -> Double {
            let x = parseFloat(v)
            guard x.isFinite else { return 1 }
            return min(1, max(0, v.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("%") ? x / 100 : x))
        }
        for (ti, tk) in toks.enumerated() {
            if tk.kind == .text { continue }
            if tk.kind == .close {
                if skipDepth > 0 { if depth == skipDepth { skipDepth = 0 }; depth -= 1; continue }
                if stack.count > 1 { stack.removeLast() }
                depth -= 1; continue
            }
            if skipDepth > 0 { if !tk.selfClosing { depth += 1 }; continue }
            if skip.contains(tk.name) { if !tk.selfClosing { depth += 1; skipDepth = depth }; continue }
            let par = stack[stack.count - 1], a = tk.attrs
            var st = par
            var props: [String: String] = [:]
            for k in ["fill", "stroke", "stroke-width", "opacity", "fill-opacity", "stroke-opacity", "fill-rule", "display", "visibility", "color"] { if let v = a[k] { props[k] = v } }
            for c in (a["class"] ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }) { if let r = rules[String(c)] { props.merge(r) { _, b in b } } }
            props.merge(decl(a["style"])) { _, b in b }
            if let v = props["color"], case .rgb(let c)? = color(v) { st.color = c }
            if let v = props["fill"], let c = color(v) { switch c { case .none: st.fill = nil; case .current: st.fill = st.color; case .rgb(let x): st.fill = x } }
            if let v = props["stroke"], let c = color(v) { switch c { case .none: st.stroke = nil; case .current: st.stroke = st.color; case .rgb(let x): st.stroke = x } }
            if let v = props["stroke-width"] {
                let w = length(v, vbv.map { hypot($0[2], $0[3]) / 2.0.squareRoot() } ?? 100)
                if w.isFinite { st.sw = max(0, w) }
            }
            if let v = props["fill-opacity"] { st.fo = num01(v) }
            if let v = props["stroke-opacity"] { st.so = num01(v) }
            if let v = props["opacity"] { st.op = par.op * num01(v) }
            if let v = props["fill-rule"] { st.evenodd = v.trimmingCharacters(in: .whitespacesAndNewlines) == "evenodd" }
            if let v = props["display"], v.trimmingCharacters(in: .whitespacesAndNewlines) == "none" { st.show = false }
            if let v = props["visibility"] { let t = v.trimmingCharacters(in: .whitespacesAndNewlines); st.show = st.show && t != "hidden" && t != "collapse" }
            if let t = a["transform"] { st.M = mul(par.M, transform(t)) }
            if tk.name == "svg" && ti != rootIdx {
                let ox = parseFloat(a["x"]), oy = parseFloat(a["y"])
                st.M = mul(st.M, [1, 0, 0, 1, ox.isFinite && ox != 0 ? ox : 0, oy.isFinite && oy != 0 ? oy : 0])
            }
            if shapeNames.contains(tk.name) && st.show && !truncated {
                let d = shapeData(tk.name, a)
                let det = abs(st.M[0] * st.M[3] - st.M[1] * st.M[2]).squareRoot()
                let sc = det == 0 || det.isNaN ? 1 : det
                let subs = pathData(d, tol: tol, st.M)
                let open = tk.name == "line" || tk.name == "polyline"
                let fill: [Double]? = open ? nil : st.fill.map { $0 + [st.fo * st.op] }
                let stroke: [Double]? = st.stroke.map { $0 + [st.so * st.op] }
                if !subs.isEmpty && (fill != nil || stroke != nil) {
                    var keep: [SVGSubpath] = []
                    for p in subs {
                        var L = 0.0
                        var k = 2
                        while k < p.pts.count { L += hypot(p.pts[k] - p.pts[k - 2], p.pts[k + 1] - p.pts[k - 1]); k += 2 }
                        if p.closed { L += hypot(p.pts[0] - p.pts[p.pts.count - 2], p.pts[1] - p.pts[p.pts.count - 1]) }
                        if L > 1e-6 { keep.append(SVGSubpath(pts: p.pts, closed: p.closed, len: L)) }
                    }
                    var room = maxPoints - points
                    var out: [SVGSubpath] = []
                    for p in keep {
                        let np = p.pts.count / 2
                        if np > room { truncated = true; break }
                        room -= np; points += np; out.append(p)
                    }
                    if !out.isEmpty { shapes.append(SVGShape(fill: fill, stroke: stroke, sw: st.sw * sc, evenodd: st.evenodd, subs: out)) }
                }
            }
            if !tk.selfClosing { stack.append(st); depth += 1 }
        }
        if shapes.isEmpty { return nil }
        let vb: [Double]
        if let v = vbv { vb = v } else {
            var x0 = Double.infinity, y0 = Double.infinity, x1 = -Double.infinity, y1 = -Double.infinity
            for s in shapes { for p in s.subs { var k = 0; while k < p.pts.count { x0 = min(x0, p.pts[k]); x1 = max(x1, p.pts[k]); y0 = min(y0, p.pts[k + 1]); y1 = max(y1, p.pts[k + 1]); k += 2 } } }
            vb = [x0, y0, max(1e-3, x1 - x0), max(1e-3, y1 - y0)]
        }
        return SVGDrawing(vb: vb, shapes: shapes, count: shapes.reduce(0) { $0 + $1.subs.count }, points: points, truncated: truncated)
    }

    // MARK: clip animation (same rules as svgPathAnim in web/svg.js)

    public struct PathAnim { public var f: Double; public var a: Double; public var w: Double; public var dash: [Double]?; public var off: Double }
    static func ease(_ t: Double) -> Double { let x = min(1, max(0, t)); return x * x * (3 - 2 * x) }
    public static func pathAnim(_ anim: String, _ i: Int, _ n: Int, _ len: Double, beat: Double, v: [String: Double]) -> PathAnim {
        let cyc = max(0.25, v["Cycle"] ?? 4), st = (v["Stagger"] ?? 0.5) * Double(i) / Double(max(1, n))
        let ph = beat / cyc - st, loc = ph - floor(ph)
        let reveal = v["Reveal"] ?? 1
        switch anim {
        case "draw":
            let f = ease(loc / 0.7) * reveal, a = 1 - ease((loc - 0.85) / 0.15)
            return PathAnim(f: f, a: a, w: 1, dash: f < 0.999 ? [max(0.001, len * f), len + 1] : nil, off: 0)
        case "dash":
            let d = max(0.5, len * (v["Dash"] ?? 0.25) * reveal)
            return PathAnim(f: 1, a: 1, w: 1, dash: [d, max(0.5, len - d)], off: -loc * len)
        case "pulse":
            return PathAnim(f: reveal, a: 1, w: 0.4 + 1.6 * exp(-loc * 5), dash: reveal < 0.999 ? [max(0.001, len * reveal), len + 1] : nil, off: 0)
        default:
            return PathAnim(f: reveal, a: 1, w: 1, dash: reveal < 0.999 ? [max(0.001, len * reveal), len + 1] : nil, off: 0)
        }
    }
    /// Dark colours (black icons) are drawn white so they show on the black stage.
    public static func stageColor(_ c: [Double]?, white: Bool) -> [Double] {
        guard !white, let c else { return [1, 1, 1] }
        let l = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        return l < 0.08 ? [1, 1, 1] : [c[0], c[1], c[2]]
    }
    /// Long side 1280, matching the output aspect.
    public static func canvasSize(aspect ar: Double) -> (Int, Int) {
        ar >= 1 ? (1280, max(64, Int((1280 / ar).rounded()))) : (max(64, Int((1280 * ar).rounded())), 1280)
    }

    public static let sample = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400">
    <g fill="none" stroke-width="3">
    <circle cx="200" cy="200" r="150" stroke="#29f0ff"/>
    <polygon points="200,60 321,270 79,270" stroke="#ff3df0"/>
    <polygon points="200,340 79,130 321,130" stroke="#ffd23d"/>
    <circle cx="200" cy="200" r="60" stroke="#7dff6a"/>
    <path d="M200 50 Q260 200 200 350 Q140 200 200 50Z" stroke="#ffffff"/>
    </g></svg>
    """
}
