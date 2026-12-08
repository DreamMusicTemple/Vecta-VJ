import SwiftUI

/// The set's four LFOs (Audio tab). Pick one, choose its shape (or draw one), cycle length and how many times it plays.
struct LFOCard: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var meters: LiveMeters
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var sel = 0

    var body: some View {
        Card(title: "LFOs", width: m.cardW + m.s(30),
             trailing: AnyView(SmallButton(title: "↻", a11y: "Restart all LFOs") { store.restartLFOs() })) {
            HStack(spacing: m.s(4)) {
                ForEach(0..<4, id: \.self) { i in
                    Button { sel = i } label: {
                        VStack(spacing: 3) {
                            Text("LFO \(i + 1)").font(.system(size: m.s(12), weight: .semibold))
                            Meter(value: value(i)).frame(height: m.s(5))
                        }
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: m.s(44))
                        .foregroundStyle(sel == i ? theme.accentText : theme.text)
                        .background(RoundedRectangle(cornerRadius: 5).fill(sel == i ? theme.accent : theme.panel2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("LFO \(i + 1)").accessibilityAddTraits(sel == i ? .isSelected : [])
                }
            }
            let d = store.comp.lfos[min(sel, store.comp.lfos.count - 1)]
            LFOCurve(def: d, drawing: d.shape == "draw") { pts in store.updateLFO(sel) { $0.drawn = pts } }
                .frame(height: m.s(90))
            if d.shape == "draw" {
                Text("Draw the shape with your finger. It plays left to right over one cycle.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
            SectionLabel(text: "Shape")
            FlowChips {
                ForEach(LFODef.shapes, id: \.key) { s in
                    Chip(title: s.name, on: d.shape == s.key) { store.updateLFO(sel) { $0.shape = s.key } }
                }
            }
            SectionLabel(text: "Cycle")
            FlowChips {
                ForEach(LFODef.cycles, id: \.0) { o in
                    Chip(title: o.1, on: abs(d.beats - o.0) < 1e-6) { store.updateLFO(sel) { $0.beats = o.0 } }
                }
            }
            SectionLabel(text: "Plays")
            FlowChips {
                ForEach(LFODef.playChoices, id: \.0) { o in
                    Chip(title: o.1, on: d.plays == o.0) { store.updateLFO(sel) { $0.plays = o.0 } }
                }
            }
            if d.plays > 0 {
                Chip(title: "Restart when a clip or scene launches", on: d.restartOnLaunch) { store.updateLFO(sel) { $0.restartOnLaunch.toggle() } }
                Text("Plays \(d.plays == 1 ? "once" : "\(d.plays) times") from each restart, then holds its last value. ↻ restarts every LFO.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
            HStack(spacing: 6) {
                Text("Phase").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(60), alignment: .trailing)
                VJSlider(value: Binding(get: { Float(d.phase) }, set: { v in store.updateLFO(sel) { $0.phase = Double(v) } }),
                         range: 0...1, def: 0, label: "LFO \(sel + 1) phase")
                Text(String(format: "%.2f", d.phase)).font(.system(size: m.s(12), design: .monospaced)).frame(width: m.s(44), alignment: .trailing)
            }
            Text("Use them from any ~ button: LFO 1–4 under Audio.").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
    }

    private func value(_ i: Int) -> Float {
        switch i { case 0: return meters.features.lfo; case 1: return meters.features.lfo2; case 2: return meters.features.lfo3; default: return meters.features.lfo4 }
    }
}

/// One cycle of an LFO's shape. With `drawing`, drag across it to draw the shape.
struct LFOCurve: View {
    @Environment(\.vjTheme) var theme
    let def: LFODef
    let drawing: Bool
    let onDraw: ([Double]) -> Void
    @State private var pts: [Double]? = nil
    @State private var lastIndex: Int? = nil

    /// The shape as drawn on the card: one looping cycle, with the stroke in progress.
    private var preview: LFODef { var d = def; d.plays = 0; d.phase = 0; if let p = pts { d.drawn = p }; return d }

    var body: some View {
        GeometryReader { g in
            let shown = preview
            Canvas { ctx, size in
                var path = Path()
                let n = 120
                for k in 0...n {
                    let x = Double(k) / Double(n)
                    let y = shown.shape == "random" || shown.shape == "smooth" ? shown.value(cycles: x * 4) : shown.value(cycles: min(x, 0.9999))
                    let pt = CGPoint(x: size.width * x, y: size.height * (1 - y) * 0.9 + size.height * 0.05)
                    if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)), with: .color(theme.line))
                ctx.stroke(path, with: .color(theme.accent), lineWidth: 2)
            }
            .background(theme.bg)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard drawing else { return }
                var p = pts ?? def.drawn
                let n = p.count
                let i = min(n - 1, max(0, Int(v.location.x / max(1, g.size.width) * CGFloat(n))))
                let y = Double(min(1, max(0, 1 - (v.location.y / max(1, g.size.height) - 0.05) / 0.9)))
                // a fast stroke skips points: fill the gap from the last one in a straight line
                if let j = lastIndex, j != i, pts != nil {
                    let y0 = p[j], step = i > j ? 1 : -1
                    for k in stride(from: j, through: i, by: step) { p[k] = y0 + (y - y0) * Double(k - j) / Double(i - j) }
                } else { p[i] = y }
                lastIndex = i
                pts = p
            }.onEnded { _ in
                if let p = pts { onDraw(p) }
                pts = nil; lastIndex = nil
            }, including: drawing ? .all : .subviews)
        }
        .accessibilityElement().accessibilityLabel(drawing ? "LFO shape, draw with your finger" : "LFO shape preview")
    }
}
