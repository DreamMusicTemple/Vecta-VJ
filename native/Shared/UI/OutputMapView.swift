import SwiftUI
import UniformTypeIdentifiers

// MARK: - SVG clips

/// Animation, file and mask controls of an SVG clip (the parameters themselves are in the Source card).
struct SVGClipCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int, c: Int
    let clip: Clip
    @State private var picking = false

    var body: some View {
        let d = SVGParser.parse(clip.svg ?? "")
        let mask = Int((clip.params["Mask"] ?? 0).rounded())
        Card(title: "SVG", width: m.cardW + m.s(40)) {
            Text(d.map { "\($0.count) path\($0.count == 1 ? "" : "s") · \($0.points) points" + ($0.truncated ? " (trimmed to \(SVGParser.maxPoints))" : "") }
                 ?? "This file has no paths Vektur VJ can draw.")
                .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            SectionLabel(text: "Animation")
            FlowChips {
                ForEach(Library.svgAnims.indices, id: \.self) { i in
                    let a = Library.svgAnims[i]
                    Chip(title: a.name, on: (clip.anim ?? "draw") == a.key) { if store.clip(l, c) != nil { store.comp.layers[l].clips[c]!.anim = a.key } }
                }
            }
            FlowChips {
                Chip(title: "Load SVG…") { picking = true }
                Chip(title: "Use as mask", on: mask >= 1) { store.toggleSVGMask(l, c) }
                Chip(title: "Invert mask", on: mask == 2) { store.toggleSVGMask(l, c, invert: true) }
                Chip(title: "Make output slices") {
                    let n = store.svgToSlices(clip.svg ?? "", name: clip.name)
                    store.flash(n > 0 ? "\(n) slice\(n == 1 ? "" : "s") added to Advanced Output" : "No closed shapes to turn into slices")
                }
            }
            Text(hint + " Mask: 0 off, 1 mask, 2 inverted (the layer blends with Multiply).")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.svg], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.replaceSVG(l, c, url: u) }
        }
    }

    private var hint: String {
        switch clip.anim ?? "draw" {
        case "dash": return "A dash runs along every path once per Cycle; Dash sets its length."
        case "pulse": return "Line width kicks on every cycle."
        case "static": return "Reveal sets how much of each path is drawn."
        default: return "Each path draws itself on over Cycle beats; Stagger spreads the paths out."
        }
    }
}

// MARK: - Advanced Output

private func dbl(_ get: @escaping () -> Double, _ set: @escaping (Double) -> Void) -> Binding<Float> {
    Binding(get: { Float(get()) }, set: { set(Double($0)) })
}

struct OutputMapCards: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var pickSVG = false
    @State private var pickXML = false
    @State private var confirmClear = false

    var body: some View {
        let M = store.comp.output
        Card(title: "Advanced Output", width: m.cardW + m.s(120)) {
            FlowChips {
                Chip(title: M.on ? "Mapping on" : "Mapping off", on: M.on) { store.comp.output.on.toggle() }
                Chip(title: "Outlines", on: M.outlines) { store.comp.output.outlines.toggle() }
                Chip(title: "Edit input", on: M.edit == .input) { store.comp.output.edit = .input }
                Chip(title: "Edit output", on: M.edit == .output) { store.comp.output.edit = .output }
            }
            Text("Drag a slice’s corners (or inside it) on the Output monitor. Edit input picks what each slice takes from the composition; Edit output places it on the stage. The monitor shows the composition while you edit input; the external display keeps the mapped picture.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            FlowChips {
                Chip(title: "Slices from SVG…") { pickSVG = true }
                Chip(title: "+ Quad") { store.addSlice([[0.3, 0.3], [0.7, 0.3], [0.7, 0.7], [0.3, 0.7]]) }
                Chip(title: "+ Triangle") { store.addSlice([[0.5, 0.25], [0.75, 0.7], [0.25, 0.7]]) }
                Chip(title: "+ Full frame") { store.addSlice([[0, 0], [1, 0], [1, 1], [0, 1]], name: "Screen \(M.slices.count + 1)") }
                if let url = store.outputMapURL() {
                    ShareLink(item: url) {
                        Text("Export XML").font(.system(size: m.s(12))).padding(.horizontal, m.s(12)).frame(minHeight: m.s(38))
                            .foregroundStyle(theme.text).overlay(Capsule().stroke(theme.line))
                    }.buttonStyle(.plain)
                }
                Chip(title: "Import XML…") { pickXML = true }
                Chip(title: "Clear all") { confirmClear = true }
            }
            SectionLabel(text: "Whole map")
            row("Move X", dbl({ store.comp.output.x }, { store.comp.output.x = $0 }), -1...1, 0, String(format: "%.2f", M.x))
            row("Move Y", dbl({ store.comp.output.y }, { store.comp.output.y = $0 }), -1...1, 0, String(format: "%.2f", M.y))
            row("Scale", dbl({ store.comp.output.scale }, { store.comp.output.scale = $0 }), 0.1...3, 1, String(format: "%.2f×", M.scale))
            row("Rotate", dbl({ store.comp.output.rot }, { store.comp.output.rot = $0 }), -180...180, 0, String(format: "%.0f°", M.rot))
        }
        .fileImporter(isPresented: $pickSVG, allowedContentTypes: [.svg], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importSlicesFromSVG(u) }
        }
        .confirmationDialog("Remove every slice?", isPresented: $confirmClear) {
            Button("Remove all slices", role: .destructive) { store.comp.output.slices = []; store.comp.output.sel = 0 }
        }
        Card(title: "Slices", width: m.s(230)) {
            if M.slices.isEmpty {
                Text("No slices yet. Load an SVG of your stage, or add a quad.").font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            ForEach(M.slices.indices, id: \.self) { i in
                Button { store.comp.output.sel = i } label: {
                    Text((M.slices[i].on ? "● " : "○ ") + M.slices[i].name).font(.system(size: m.s(13), weight: i == M.sel ? .bold : .regular))
                        .lineLimit(1).frame(maxWidth: .infinity, minHeight: m.s(38), alignment: .leading).padding(.horizontal, 8)
                        .foregroundStyle(i == M.sel ? theme.accentText : theme.text)
                        .background(RoundedRectangle(cornerRadius: 4).fill(i == M.sel ? theme.accent : theme.panel2))
                }.buttonStyle(.plain)
            }
        }
        .fileImporter(isPresented: $pickXML, allowedContentTypes: [.xml], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importOutputMap(u) }
        }
        if let i = store.selectedSliceIndex { SliceCard(i: i) }
    }

    private func row(_ name: String, _ b: Binding<Float>, _ r: ClosedRange<Float>, _ def: Float, _ txt: String) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(64), alignment: .trailing)
            VJSlider(value: b, range: r, def: def, label: name)
            Text(txt).font(.system(size: m.s(12), design: .monospaced)).frame(width: m.s(52), alignment: .trailing)
        }
    }
}

struct SliceCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let i: Int

    var body: some View {
        let s = store.comp.output.slices[i]
        Card(title: "Slice", width: m.cardW + m.s(40)) {
            TextField("Name", text: Binding(get: { store.comp.output.slices.indices.contains(i) ? store.comp.output.slices[i].name : "" },
                                            set: { v in if store.comp.output.slices.indices.contains(i) { store.comp.output.slices[i].name = v } }))
                .textFieldStyle(.roundedBorder).typingField()
            FlowChips {
                Chip(title: s.on ? "Enabled" : "Disabled", on: s.on) { store.comp.output.slices[i].on.toggle() }
                Chip(title: "Cut from same place", on: s.mode == .cut) { store.comp.output.slices[i].mode = .cut }
                Chip(title: "Fit whole picture", on: s.mode == .fit) { store.comp.output.slices[i].mode = .fit }
            }
            row("Opacity", Binding(get: { store.comp.output.slices.indices.contains(i) ? store.comp.output.slices[i].opacity : 1 },
                                   set: { v in if store.comp.output.slices.indices.contains(i) { store.comp.output.slices[i].opacity = v } }), 0...1, 1, String(format: "%.2f", s.opacity))
            row("Move X", bind(\.x), -1...1, 0, String(format: "%.2f", s.x))
            row("Move Y", bind(\.y), -1...1, 0, String(format: "%.2f", s.y))
            row("Scale", bind(\.scale), 0.1...3, 1, String(format: "%.2f×", s.scale))
            row("Rotate", bind(\.rot), -180...180, 0, String(format: "%.0f°", s.rot))
            FlowChips {
                Chip(title: "Output = input") { store.resetSelectedSliceOutput() }
                Chip(title: "Duplicate") { store.duplicateSelectedSlice() }
                Chip(title: "Up") { store.moveSelectedSliceUp() }
                Chip(title: "Delete") { store.deleteSelectedSlice() }
            }
            Text("\(s.input.count) points. Overlapping slices add together, for soft edge blends between projectors.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
    }

    private func bind(_ k: WritableKeyPath<OutputSlice, Double>) -> Binding<Float> {
        Binding(get: { store.comp.output.slices.indices.contains(i) ? Float(store.comp.output.slices[i][keyPath: k]) : 0 },
                set: { v in if store.comp.output.slices.indices.contains(i) { store.comp.output.slices[i][keyPath: k] = Double(v) } })
    }
    private func row(_ name: String, _ b: Binding<Float>, _ r: ClosedRange<Float>, _ def: Float, _ txt: String) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(64), alignment: .trailing)
            VJSlider(value: b, range: r, def: def, label: name)
            Text(txt).font(.system(size: m.s(12), design: .monospaced)).frame(width: m.s(52), alignment: .trailing)
        }
    }
}

// MARK: - slice outlines and editing on the Output monitor

/// Drawn over the Output monitor only (never on the external display, output windows or recordings).
/// While the Advanced Output tab is open, drag a corner of the selected slice, or inside a slice to move it.
struct SliceOverlay: View {
    @EnvironmentObject var store: VJStore
    @State private var drag: (slice: Int, corner: Int, start: [Double], orig: [[Double]], input: Bool)?

    var body: some View {
        let M = store.comp.output
        let (ow, oh) = store.engine.requestedOutputSize
        let ar = Double(ow) / Double(max(1, oh))
        GeometryReader { g in
            // the picture is letterboxed inside the monitor
            let vw = g.size.width, vh = g.size.height
            let w = min(vw, vh * CGFloat(ar)), h = w / CGFloat(ar)
            let x0 = (vw - w) / 2, y0 = (vh - h) / 2
            let editing = store.tab == .output
            let inputView = editing && M.edit == .input
            let view: (OutputSlice) -> [[Double]] = { s in inputView ? s.input : MapGeometry.stage(M, s, ar: ar) }
            let pt: ([Double]) -> CGPoint = { p in CGPoint(x: x0 + CGFloat(p[0]) * w, y: y0 + CGFloat(p[1]) * h) }
            ZStack(alignment: .topLeading) {
                if M.on && M.outlines && !store.recording {
                    Canvas { ctx, _ in
                        for (i, s) in M.slices.enumerated() {
                            let pts = view(s)
                            guard pts.count >= 2 else { continue }
                            var path = Path()
                            path.move(to: pt(pts[0])); for p in pts.dropFirst() { path.addLine(to: pt(p)) }; path.closeSubpath()
                            let sel = editing && i == M.sel
                            let col: Color = sel ? Color(red: 1, green: 0.82, blue: 0.24) : (s.on ? Color(red: 0.16, green: 0.94, blue: 1).opacity(0.85) : .gray.opacity(0.6))
                            ctx.stroke(path, with: .color(col), lineWidth: 1.5)
                            let c = MapGeometry.centroid(pts)
                            ctx.draw(Text(s.name).font(.system(size: 11, weight: .semibold)).foregroundColor(col), at: pt(c))
                            if sel { for p in pts { ctx.fill(Path(CGRect(x: pt(p).x - 5, y: pt(p).y - 5, width: 10, height: 10)), with: .color(col)) } }
                        }
                    }
                    .allowsHitTesting(false)
                    if inputView {
                        Text("INPUT — what each slice takes from the composition").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.24)).padding(.leading, x0 + 6).padding(.top, y0 + 4)
                            .allowsHitTesting(false)
                    }
                }
                if editing && M.on {
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let p = [Double((v.location.x - x0) / w), Double((v.location.y - y0) / h)]
                                if drag == nil { begin(p, ar: ar, inputView: inputView) }
                                guard let d = drag, store.comp.output.slices.indices.contains(d.slice) else { return }
                                let s = store.comp.output.slices[d.slice]
                                let inv = d.input ? [1, 0, 0, 1, 0, 0] : MapGeometry.invert(MapGeometry.matrix(store.comp.output, s, ar: ar))
                                let a = MapGeometry.apply(inv, d.start), b = MapGeometry.apply(inv, p)
                                let dx = b[0] - a[0], dy = b[1] - a[1]
                                var list = d.orig
                                for k in list.indices where d.corner < 0 || k == d.corner { list[k] = [d.orig[k][0] + dx, d.orig[k][1] + dy] }
                                if d.input { store.comp.output.slices[d.slice].input = list } else { store.comp.output.slices[d.slice].output = list }
                            }
                            .onEnded { _ in drag = nil })
                }
            }
        }
    }

    private func begin(_ p: [Double], ar: Double, inputView: Bool) {
        let M = store.comp.output
        func view(_ s: OutputSlice) -> [[Double]] { inputView ? s.input : MapGeometry.stage(M, s, ar: ar) }
        if let i = store.selectedSliceIndex {
            let pts = view(M.slices[i])
            var best = -1, bd = 1e9
            for (k, q) in pts.enumerated() { let d = hypot((q[0] - p[0]) * ar, q[1] - p[1]); if d < bd { bd = d; best = k } }
            if bd < 0.04 { drag = (i, best, p, inputView ? M.slices[i].input : M.slices[i].output, inputView); return }
        }
        func inside(_ p: [Double], _ pts: [[Double]]) -> Bool {
            var c = false
            var j = pts.count - 1
            for i in pts.indices {
                if (pts[i][1] > p[1]) != (pts[j][1] > p[1]) && p[0] < (pts[j][0] - pts[i][0]) * (p[1] - pts[i][1]) / (pts[j][1] - pts[i][1]) + pts[i][0] { c.toggle() }
                j = i
            }
            return c
        }
        if let hit = M.slices.indices.first(where: { inside(p, view(M.slices[$0])) }) {
            store.comp.output.sel = hit
            drag = (hit, -1, p, inputView ? M.slices[hit].input : M.slices[hit].output, inputView)
        }
    }
}
