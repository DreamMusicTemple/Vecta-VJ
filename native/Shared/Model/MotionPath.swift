import Foundation

/// A clip's motion path: its picture travels along lines and curves through the points, once round in `bars` bars,
/// in time with the tempo (long-press a clip → Motion path…). Points are offsets from the centre of the screen,
/// −1…1 on each axis (1 = the picture's edge reaches the far side). Saved in the set, so it works in the plug-in too.
public struct MotionPath: Codable, Hashable, Sendable {
    public struct Point: Codable, Hashable, Sendable {
        public var x: Double, y: Double
        /// true: the path curves smoothly through this point; false: a sharp corner (straight lines either side).
        public var curve: Bool
        public init(x: Double, y: Double, curve: Bool = true) { self.x = x; self.y = y; self.curve = curve }
    }
    public var on = true
    public var points: [Point]
    /// Bars for one trip along the whole path.
    public var bars: Double = 4
    /// "loop" (back to the start and again), "once" (stops at the end), "pingpong" (there and back).
    public var mode = "loop"
    /// Return from the last point to the first, closing the shape.
    public var closed = true
    /// Picture size while moving (1 = full).
    public var size: Double = 0.6
    /// Turn the picture to face the direction of travel.
    public var follow = false
    /// Smooth start and stop of each trip.
    public var ease = false

    public static let barChoices: [(Double, String)] = [(0.25, "1 beat"), (0.5, "2 beats"), (1, "1 bar"), (2, "2 bars"), (4, "4 bars"),
                                                        (8, "8 bars"), (16, "16 bars"), (32, "32 bars")]
    public static let modes: [(String, String)] = [("loop", "Loop"), ("pingpong", "Back & forth"), ("once", "Once")]
    public static let maxPoints = 16

    public init(points: [Point]) { self.points = points }

    /// A starter shape: a smooth circle around the centre.
    public static var starter: MotionPath {
        MotionPath(points: (0..<4).map { i in
            let a = Double(i) / 4 * .pi * 2
            return Point(x: cos(a) * 0.5, y: sin(a) * 0.5)
        })
    }

    enum CodingKeys: String, CodingKey { case on, points, bars, mode, closed, size, follow, ease }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        on = v(.on, true)
        points = Array(v(.points, MotionPath.starter.points).prefix(MotionPath.maxPoints))
        if points.isEmpty { points = MotionPath.starter.points }
        bars = max(0.25, v(.bars, 4)); mode = v(.mode, "loop"); closed = v(.closed, true)
        size = min(max(v(.size, 0.6), 0.05), 2); follow = v(.follow, false); ease = v(.ease, false)
    }

    // MARK: geometry

    /// Position along the path, `u` 0…1 of the whole trip (by distance, so the speed is even).
    public func position(_ u: Double) -> (x: Double, y: Double, angle: Double) {
        let poly = polyline()
        guard poly.count > 1 else { return (points.first?.x ?? 0, points.first?.y ?? 0, 0) }
        var total = 0.0
        var lens = [Double](); lens.reserveCapacity(poly.count)
        for i in 1..<poly.count { let l = hypot(poly[i].x - poly[i - 1].x, poly[i].y - poly[i - 1].y); lens.append(l); total += l }
        guard total > 1e-9 else { return (poly[0].x, poly[0].y, 0) }
        var target = min(max(u, 0), 1) * total
        for i in 0..<lens.count {
            if target <= lens[i] || i == lens.count - 1 {
                let f = lens[i] > 0 ? min(1, target / lens[i]) : 0
                let a = poly[i], b = poly[i + 1]
                return (a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, atan2(b.y - a.y, b.x - a.x))
            }
            target -= lens[i]
        }
        return (poly.last!.x, poly.last!.y, 0)
    }

    /// The path drawn as short straight pieces: Catmull-Rom through curved points, straight lines at corners.
    public func polyline(steps: Int = 24) -> [(x: Double, y: Double)] {
        let n = points.count
        guard n > 1 else { return points.map { ($0.x, $0.y) } }
        let segs = closed ? n : n - 1
        func p(_ i: Int) -> Point {
            if closed { return points[((i % n) + n) % n] }
            return points[min(max(i, 0), n - 1)]
        }
        var out: [(x: Double, y: Double)] = [(p(0).x, p(0).y)]
        for s in 0..<segs {
            let p0 = p(s - 1), p1 = p(s), p2 = p(s + 1), p3 = p(s + 2)
            let straight = !p1.curve && !p2.curve
            // a sharp corner pins the tangent: use the point itself as the neighbour on that side
            let a = p1.curve ? p0 : p1, d = p2.curve ? p3 : p2
            for k in 1...steps {
                let t = Double(k) / Double(steps)
                if straight { out.append((p1.x + (p2.x - p1.x) * t, p1.y + (p2.y - p1.y) * t)); continue }
                let t2 = t * t, t3 = t2 * t
                func cr(_ v0: Double, _ v1: Double, _ v2: Double, _ v3: Double) -> Double {
                    0.5 * ((2 * v1) + (-v0 + v2) * t + (2 * v0 - 5 * v1 + 4 * v2 - v3) * t2 + (-v0 + 3 * v1 - 3 * v2 + v3) * t3)
                }
                out.append((cr(a.x, p1.x, p2.x, d.x), cr(a.y, p1.y, p2.y, d.y)))
            }
        }
        return out
    }

    /// Where the picture is `beats` beats after the clip started: x, y offset, size and rotation (radians).
    public func transform(beats: Double) -> (x: Float, y: Float, size: Float, angle: Float) {
        let trip = max(0.25, bars) * 4
        let raw = max(0, beats) / trip
        var u: Double
        switch mode {
        case "once": u = min(1, raw)
        case "pingpong": let k = raw.truncatingRemainder(dividingBy: 2); u = k <= 1 ? k : 2 - k
        default: u = raw - floor(raw)
        }
        if ease { u = u * u * (3 - 2 * u) }
        let p = position(u)
        return (Float(p.x), Float(p.y), Float(size), follow ? Float(p.angle) : 0)
    }
}
