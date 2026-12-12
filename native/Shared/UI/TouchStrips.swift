import SwiftUI

/// The three touch strips along the bottom of the drum machine (all pages). Slide a finger along one to play the
/// effects ticked for it on the FX page; let go and the sound returns to normal. Each strip is also a modulation
/// source for the visuals (Touch strip 1–3 in any ~ menu).
struct TouchStripsBar: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var strips: StripState

    var body: some View {
        HStack(spacing: m.s(8)) {
            ForEach(0..<3, id: \.self) { i in strip(i) }
        }
        .padding(.horizontal, m.s(12)).padding(.vertical, m.s(8))
        .background(theme.panel)
        .overlay(Rectangle().fill(theme.line).frame(height: 1), alignment: .top)
    }

    private func names(_ i: Int) -> String {
        let mask = store.comp.drums.strips[i]
        let n = TouchStrips.fx.filter { mask & $0.bit != 0 }.map(\.name)
        return n.isEmpty ? "No effects (visuals only)" : n.joined(separator: " · ")
    }

    private func strip(_ i: Int) -> some View {
        let col = DrumPanel.laneColors[[0, 3, 2][i]]
        let on = strips.touched[i], v = CGFloat(strips.value[i])
        return VStack(alignment: .leading, spacing: m.s(3)) {
            HStack(spacing: 4) {
                Text("STRIP \(i + 1)").font(.system(size: m.s(10), weight: .heavy)).kerning(1.2).foregroundStyle(col)
                Text(names(i)).font(.system(size: m.s(10), weight: .semibold)).foregroundStyle(theme.muted).lineLimit(1)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [col.opacity(0.10), col.opacity(on ? 0.35 : 0.18)], startPoint: .leading, endPoint: .trailing))
                    RoundedRectangle(cornerRadius: 8).stroke(on ? col : theme.line, lineWidth: on ? 2 : 1)
                    Rectangle().fill(theme.line).frame(width: 1).offset(x: g.size.width / 2)   // centre: filter and pitch rest here
                    if on {
                        Capsule().fill(col.opacity(0.3)).frame(width: m.s(14), height: g.size.height - m.s(4))   // flat glow
                            .offset(x: max(0, min(g.size.width - m.s(14), v * g.size.width - m.s(7))))
                        Capsule().fill(col).frame(width: m.s(6), height: g.size.height - m.s(8))
                            .offset(x: max(0, min(g.size.width - m.s(6), v * g.size.width - m.s(3))))
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { e in store.setStrip(i, value: Float(e.location.x / max(1, g.size.width)), touched: true) }
                    .onEnded { _ in store.setStrip(i, value: 0.5, touched: false) })
            }
            .frame(height: m.s(46))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Touch strip \(i + 1): \(names(i))")
        .accessibilityValue(on ? "\(Int(v * 100)) percent" : "not touched")
        .accessibilityAdjustableAction { dir in
            let nv = Float(min(1, max(0, v + (dir == .increment ? 0.1 : -0.1))))
            store.setStrip(i, value: nv, touched: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { store.setStrip(i, value: 0.5, touched: false) }
        }
    }
}

/// The drum machine's effects page: what each touch strip plays (tick any effects for each), the delay / reverb /
/// mix / MIDI settings, and every pad's delay and reverb sends side by side.
struct PulseFXPage: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let live: DrumLive
    let mixAndEffects: AnyView

    var body: some View {
        VStack(alignment: .leading, spacing: m.s(12)) {
            section("TOUCH STRIPS") {
                Text("Tick the effects each strip plays. Slide along a strip to play them; let go and the sound returns to normal. Effects work on the drum machine and the MPC pads. Strips also move visuals: choose Touch strip 1–3 from any ~ menu.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: m.s(10)) {
                    ForEach(0..<3, id: \.self) { i in
                        VStack(alignment: .leading, spacing: m.s(4)) {
                            Text("STRIP \(i + 1)").font(.system(size: m.s(11), weight: .heavy)).kerning(1.2).foregroundStyle(DrumPanel.laneColors[[0, 3, 2][i]])
                            ForEach(TouchStrips.fx, id: \.bit) { fx in
                                let on = store.comp.drums.strips[i] & fx.bit != 0
                                Button { store.toggleStripFx(i, bit: fx.bit) } label: {
                                    HStack(spacing: m.s(6)) {
                                        Image(systemName: on ? "checkmark.square.fill" : "square").foregroundStyle(on ? theme.accent : theme.muted)
                                        Text(fx.name).font(.system(size: m.s(13), weight: .semibold)).foregroundStyle(theme.text)
                                        Spacer(minLength: 0)
                                    }
                                    .frame(minHeight: m.s(34)).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Strip \(i + 1): \(fx.name)").accessibilityValue(on ? "on" : "off")
                                .accessibilityHint(fx.hint)
                            }
                        }
                        .padding(m.s(10)).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                }
                ForEach(TouchStrips.fx, id: \.bit) { fx in
                    Text("**\(fx.name)**: \(fx.hint)").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                }
            }
            section("PERFORM LANE · PATTERN \(store.comp.drums.sel + 1)") {
                Text("Steps for the touch strips and the visual punch-ins, played by this drum pattern (1/16 steps; tap or drag to paint). A strip step plays the strip's ticked effects at the level you pick; a punch-in step holds it. MIDI notes on the perform channel (Settings → MIDI; default 16) play them too: 36–43 the punch-ins, 44–46 the strips (velocity = position).")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                PerformLaneEditor(live: store.seqLive)
            }
            section("DRUM & PAD EFFECTS") { mixAndEffects }
            section("SENDS PER PAD") {
                Text("Each pad's delay and reverb sends (the same effects as the drum machine's). Bit crush, rate and tone are on the MPC page.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(240)), spacing: m.s(10))], alignment: .leading, spacing: m.s(8)) {
                    ForEach(0..<DrumParams.tracks, id: \.self) { t in sendRow(t) }
                }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: m.s(8)) {
            Text(title).font(.system(size: m.s(10), weight: .heavy)).kerning(1.6).foregroundStyle(theme.muted)
            c()
        }
        .padding(m.s(10))
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.panel))
    }

    private func sendRow(_ t: Int) -> some View {
        let k = "t\(t + 1)", d = store.comp.drums, col = DrumPanel.laneColors[t]
        let name = store.drumSampleName(t) ?? DrumParams.models[min(7, max(0, Int(d.value(k + ".model").rounded())))]
        return VStack(alignment: .leading, spacing: m.s(2)) {
            Text("\(t + 1) · \(name)").font(.system(size: m.s(11), weight: .bold)).foregroundStyle(col).lineLimit(1)
            HStack(spacing: m.s(6)) {
                ForEach([("dly", "DLY"), ("rev", "REV")], id: \.0) { p in
                    if let pp = DrumParams.byKey[k + "." + p.0] {
                        Text(p.1).font(.system(size: m.s(9), weight: .bold)).foregroundStyle(theme.muted)
                        VJSlider(value: Binding(get: { DrumParams.norm(pp, d.value(pp.key)) }, set: { store.setDrum(pp.key, DrumParams.denorm(pp, $0)) }),
                                 range: 0...1, def: 0, path: "drums:" + pp.key, height: m.s(24), label: "Pad \(t + 1) \(p.1)",
                                 live: { store.setDrumLive(pp.key, DrumParams.denorm(pp, $0)) })
                    }
                }
            }
        }
    }
}

/// The perform lane grid: 3 strip rows (a level per step) and 8 punch-in rows (on/off per step), drawn in one Canvas.
struct PerformLaneEditor: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var live: SeqLive
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var level: Float = 1
    @State private var painting: Bool?
    @State private var lastCell: (Int, Int)?
    private let labelW: CGFloat = 70

    var body: some View {
        let p = store.comp.drums.sel
        let lane = store.comp.drums.pats[p].lane ?? PerformLaneData()
        let steps = min(PerformLane.steps, store.comp.drums.pats[p].bars * 16)
        let names = PerformLane.rowNames
        VStack(alignment: .leading, spacing: m.s(6)) {
            HStack(spacing: m.s(6)) {
                Text("Strip level").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                ForEach([0.25, 0.5, 0.75, 1.0] as [Float], id: \.self) { v in Chip(title: "\(Int(v * 100))%", on: level == v) { level = v } }
                Spacer()
                SmallButton(title: "Clear lane", a11y: "Clear this pattern's perform lane") { store.clearLane() }
            }
            GeometryReader { g in
                let cw = (g.size.width - labelW) / CGFloat(steps), rh = g.size.height / CGFloat(names.count)
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        for r in names.indices {
                            let y = CGFloat(r) * rh
                            ctx.draw(Text(names[r]).font(.system(size: 10, weight: .semibold)).foregroundColor(r < 3 ? theme.accent2 : theme.text),
                                     at: CGPoint(x: 4, y: y + rh / 2), anchor: .leading)
                            for k in 0..<steps {
                                let rect = CGRect(x: labelW + CGFloat(k) * cw + 0.5, y: y + 1, width: cw - 1, height: rh - 2)
                                ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(k % 4 == 0 ? theme.panel2 : theme.bg))
                                if r < 3 {
                                    let v = CGFloat(lane.strips[r][k])
                                    if v > 0 { ctx.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.maxY - rect.height * v, width: rect.width, height: rect.height * v), cornerRadius: 2), with: .color(theme.accent2)) }
                                } else if (lane.punch[r - 3] >> UInt64(k)) & 1 == 1 {
                                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(theme.accent))
                                }
                            }
                        }
                    }
                    if live.laneStep >= 0 && live.laneStep < steps && store.drumLive.pattern == p {
                        Rectangle().fill(Color.white.opacity(0.18)).frame(width: cw, height: g.size.height)
                            .offset(x: labelW + CGFloat(live.laneStep) * cw).allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let k = Int((v.location.x - labelW) / cw), r = Int(v.location.y / rh)
                        guard k >= 0, k < steps, r >= 0, r < names.count else { return }
                        if let l = lastCell, l == (r, k) { return }
                        lastCell = (r, k)
                        let isOn = r < 3 ? lane.strips[r][k] > 0 : (lane.punch[r - 3] >> UInt64(k)) & 1 == 1
                        if painting == nil { painting = !isOn }
                        let on = painting ?? true
                        if r < 3 { store.setLaneStrip(r, step: k, value: on ? level : 0) } else { store.setLanePunch(r - 3, step: k, on: on) }
                    }
                    .onEnded { _ in painting = nil; lastCell = nil })
                .accessibilityElement()
                .accessibilityLabel("Perform lane, \(steps) steps; rows: \(names.joined(separator: ", "))")
            }
            .frame(height: m.s(CGFloat(names.count) * 20))
        }
    }
}
