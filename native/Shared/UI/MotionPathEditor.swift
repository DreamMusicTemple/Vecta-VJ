import SwiftUI

/// Long-press a clip → Motion path…: drag points on a stage the shape of the output to set where the picture travels.
/// Tap empty space to add a point, double-tap a point to switch it between a curve and a sharp corner,
/// long-press a point to remove it. The trip length is set in bars and follows the tempo.
struct MotionPathEditor: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) var dismiss
    let ref: SlotRef
    @State private var dragging: Int? = nil

    private var path: MotionPath { store.clip(ref.l, ref.c)?.motion ?? .starter }
    private var hasPath: Bool { store.clip(ref.l, ref.c)?.motion != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !hasPath {
                        Text("The clip's picture moves along a path you draw, in time with the tempo. Tap **Add motion** to start from a circle, then shape it.")
                            .font(.system(size: 14)).foregroundStyle(theme.muted)
                        Button { store.updateMotion(ref) { _ in } } label: {
                            Label("Add motion", systemImage: "plus").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent).tint(theme.accent)
                    } else {
                        stage
                        Text("Drag points to move them · tap empty space to add one · double-tap a point for a curve or a sharp corner · touch and hold a point to remove it.")
                            .font(.system(size: 12)).foregroundStyle(theme.muted)
                        controls
                    }
                }
                .padding(16)
            }
            .background(theme.panel)
            .navigationTitle("Motion path · \(store.clip(ref.l, ref.c)?.name ?? "Clip")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if hasPath {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Remove", role: .destructive) { store.removeMotion(ref) }
                    }
                }
            }
        }
    }

    // MARK: stage

    private var stage: some View {
        GeometryReader { g in
            let size = g.size
            let mp = path
            ZStack {
                Canvas { ctx, sz in
                    // the output frame and its centre lines
                    ctx.stroke(Path(CGRect(origin: .zero, size: sz).insetBy(dx: 0.5, dy: 0.5)), with: .color(theme.line))
                    var cross = Path(); cross.move(to: CGPoint(x: sz.width / 2, y: 0)); cross.addLine(to: CGPoint(x: sz.width / 2, y: sz.height))
                    cross.move(to: CGPoint(x: 0, y: sz.height / 2)); cross.addLine(to: CGPoint(x: sz.width, y: sz.height / 2))
                    ctx.stroke(cross, with: .color(theme.line.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    // the path
                    var line = Path()
                    for (i, q) in mp.polyline().enumerated() { let pt = Self.screen(q.x, q.y, sz); if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) } }
                    ctx.stroke(line, with: .color(theme.accent), lineWidth: 2.5)
                    // the picture's size at the start of the path
                    let s0 = Self.screen(mp.points[0].x, mp.points[0].y, sz)
                    let w = sz.width * mp.size, h = sz.height * mp.size
                    ctx.stroke(Path(CGRect(x: s0.x - w / 2, y: s0.y - h / 2, width: w, height: h)), with: .color(theme.accent2.opacity(0.6)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .contentShape(Rectangle())
                .onTapGesture { loc in
                    guard mp.points.count < MotionPath.maxPoints else { store.flash("Up to \(MotionPath.maxPoints) points"); return }
                    let (x, y) = Self.model(loc, size)
                    store.updateMotion(ref) { m in m.points.insert(.init(x: x, y: y), at: nearestSegment(m, x, y) + 1) }
                }
                ForEach(Array(mp.points.enumerated()), id: \.offset) { i, p in
                    let pt = Self.screen(p.x, p.y, size)
                    Group {
                        if p.curve { Circle().fill(i == 0 ? theme.accent2 : theme.accent) }
                        else { Rectangle().fill(i == 0 ? theme.accent2 : theme.accent) }
                    }
                    .frame(width: dragging == i ? 26 : 20, height: dragging == i ? 26 : 20)
                    .overlay(Text("\(i + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.accentText))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .position(pt)
                    .gesture(DragGesture(minimumDistance: 2).onChanged { v in
                        dragging = i
                        let (x, y) = Self.model(v.location, size)
                        store.updateMotion(ref) { m in if m.points.indices.contains(i) { m.points[i].x = x; m.points[i].y = y } }
                    }.onEnded { _ in dragging = nil })
                    .onTapGesture(count: 2) { store.updateMotion(ref) { m in if m.points.indices.contains(i) { m.points[i].curve.toggle() } } }
                    .onLongPressGesture(minimumDuration: 0.5) {
                        guard mp.points.count > 2 else { store.flash("A path needs at least two points"); return }
                        store.updateMotion(ref) { m in if m.points.indices.contains(i) { m.points.remove(at: i) } }
                    }
                    .accessibilityLabel("Point \(i + 1), \(p.curve ? "curve" : "corner")")
                }
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.bg))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    /// Path space (−1…1, +y up) ↔ stage points.
    static func screen(_ x: Double, _ y: Double, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * (0.5 + x * 0.5), y: size.height * (0.5 - y * 0.5))
    }
    static func model(_ p: CGPoint, _ size: CGSize) -> (Double, Double) {
        (min(max(Double(p.x / max(size.width, 1) - 0.5) * 2, -1.2), 1.2), min(max(Double(0.5 - p.y / max(size.height, 1)) * 2, -1.2), 1.2))
    }

    /// The segment a new point belongs in (the one nearest to it), so taps extend the path where you expect.
    private func nearestSegment(_ m: MotionPath, _ x: Double, _ y: Double) -> Int {
        let n = m.points.count
        var best = n - 1, bestD = Double.infinity
        for i in 0..<(m.closed ? n : n - 1) {
            let a = m.points[i], b = m.points[(i + 1) % n]
            let dx = b.x - a.x, dy = b.y - a.y, l2 = max(dx * dx + dy * dy, 1e-9)
            let t = min(max(((x - a.x) * dx + (y - a.y) * dy) / l2, 0), 1)
            let d = hypot(a.x + dx * t - x, a.y + dy * t - y)
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    // MARK: controls

    private var controls: some View {
        let mp = path
        return VStack(alignment: .leading, spacing: 10) {
            Toggle("Motion on", isOn: Binding(get: { mp.on }, set: { v in store.updateMotion(ref) { $0.on = v } })).tint(theme.accent)
            SectionLabel(text: "One trip takes")
            FlowChips {
                ForEach(MotionPath.barChoices, id: \.0) { o in
                    Chip(title: o.1, on: abs(mp.bars - o.0) < 1e-6) { store.updateMotion(ref) { $0.bars = o.0 } }
                }
            }
            SectionLabel(text: "Plays")
            FlowChips {
                ForEach(MotionPath.modes, id: \.0) { o in
                    Chip(title: o.1, on: mp.mode == o.0) { store.updateMotion(ref) { $0.mode = o.0 } }
                }
            }
            SectionLabel(text: "Path")
            FlowChips {
                Chip(title: "Closed loop", on: mp.closed) { store.updateMotion(ref) { $0.closed.toggle() } }
                Chip(title: "All curves", on: mp.points.allSatisfy(\.curve)) { store.updateMotion(ref) { m in for i in m.points.indices { m.points[i].curve = true } } }
                Chip(title: "All lines", on: mp.points.allSatisfy { !$0.curve }) { store.updateMotion(ref) { m in for i in m.points.indices { m.points[i].curve = false } } }
                Chip(title: "Ease in & out", on: mp.ease) { store.updateMotion(ref) { $0.ease.toggle() } }
                Chip(title: "Turn with the path", on: mp.follow) { store.updateMotion(ref) { $0.follow.toggle() } }
            }
            HStack(spacing: 8) {
                Text("Picture size").font(.system(size: 13)).foregroundStyle(theme.muted).frame(width: 96, alignment: .leading)
                VJSlider(value: Binding(get: { Float(mp.size) }, set: { v in store.updateMotion(ref) { $0.size = Double(v) } }),
                         range: 0.1...1.5, def: 0.6, label: "Picture size")
                Text(String(format: "%.0f%%", mp.size * 100)).font(.system(size: 13, design: .monospaced)).frame(width: 52, alignment: .trailing)
            }
            .frame(height: 40)
            SectionLabel(text: "Start shape")
            FlowChips {
                Chip(title: "Circle") { store.updateMotion(ref) { $0.points = MotionPath.starter.points; $0.closed = true } }
                Chip(title: "Figure 8") { store.updateMotion(ref) { $0.points = MotionPathEditor.figure8; $0.closed = true } }
                Chip(title: "Zig-zag") { store.updateMotion(ref) { $0.points = MotionPathEditor.zigzag; $0.closed = false } }
                Chip(title: "Left to right") { store.updateMotion(ref) { $0.points = [.init(x: -1, y: 0, curve: false), .init(x: 1, y: 0, curve: false)]; $0.closed = false } }
            }
            Text("The trip starts when the clip is launched and keeps in time with the tempo. Effects on the clip follow the moving picture.")
                .font(.system(size: 12)).foregroundStyle(theme.muted)
        }
    }

    static let figure8: [MotionPath.Point] = (0..<8).map { i in
        let a = Double(i) / 8 * .pi * 2
        return .init(x: sin(a) * 0.6, y: sin(a * 2) * 0.35)
    }
    static let zigzag: [MotionPath.Point] = [.init(x: -0.8, y: -0.5, curve: false), .init(x: -0.4, y: 0.5, curve: false),
                                             .init(x: 0, y: -0.5, curve: false), .init(x: 0.4, y: 0.5, curve: false), .init(x: 0.8, y: -0.5, curve: false)]
}
