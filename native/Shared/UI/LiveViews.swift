import SwiftUI

// Live-performance views: macros, custom audio modifiers and node patches.
// Same layout and behaviour as the web build (web/modifiers.js, web/patch.js).

// MARK: - macros

/// Sixteen macro sliders (Master tab). Each drives any parameter in the set, and is also an AUv3 parameter
/// (Macro 1–16) so a host can automate it.
struct MacrosCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var renaming: Int?
    @State private var newName = ""

    var body: some View {
        Card(title: "Macros", width: m.cardW + m.s(70)) {
            ForEach(0..<min(Composition.macroCount, store.comp.macros.count), id: \.self) { i in
                let mac = store.comp.macros[i]
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(mac.name).font(.system(size: m.s(12))).foregroundStyle(theme.muted).lineLimit(1)
                            .frame(width: m.s(78), alignment: .trailing)
                        VJSlider(value: Binding(get: { store.comp.macros[safe: i]?.v ?? 0 }, set: { store.setMacro(i, $0) }),
                                 range: 0...1, def: 0, path: "macro:\(i)", label: mac.name)
                        SmallButton(title: store.macroLearn == i ? "…" : (mac.path != nil ? "✓" : "Set"), on: store.macroLearn == i,
                                    a11y: mac.path.map { "Macro \(i + 1) is assigned to \($0). Tap to reassign" } ?? "Assign macro \(i + 1)") {
                            store.toggleMacroLearn(i)
                        }
                        .contextMenu {
                            Button("Rename…") { newName = mac.name; renaming = i }
                            if mac.path != nil { Button("Clear assignment", role: .destructive) { store.clearMacro(i) } }
                        }
                    }
                    if let p = mac.path {
                        Text("→ " + p).font(.system(size: m.s(10), design: .monospaced)).foregroundStyle(theme.accent2)
                            .padding(.leading, m.s(84)).lineLimit(1)
                    }
                }
            }
            Text("Tap Set, then touch the slider the macro should control. Hold Set to rename or clear. In a host, Macro 1–16 are automatable AUv3 parameters.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
        .alert("Rename macro", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("OK") { if let i = renaming { store.renameMacro(i, newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }
}

// MARK: - modifiers

/// Audio tab: the set's custom modifiers with live meters.
struct ModifiersCard: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var meters: LiveMeters
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m

    var body: some View {
        Card(title: "Modifiers", width: m.cardW + m.s(30), trailing: AnyView(SmallButton(title: "+ New") { store.addModifier() })) {
            if store.comp.modifiers.isEmpty {
                Text("Build your own audio-reactive sources: envelope followers, beat envelopes, synced LFOs, step sequencers, pitch trackers and expressions.")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            ForEach(store.comp.modifiers) { md in
                Button { store.modifierEditor = md.id } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(md.name).font(.system(size: m.s(13), weight: .semibold)).foregroundStyle(theme.text).lineLimit(1)
                            Text(md.kind.label).font(.system(size: m.s(10))).foregroundStyle(theme.muted)
                        }
                        Spacer(minLength: 4)
                        Meter(value: meters.features.custom[md.id] ?? 0).frame(width: m.s(90), height: m.s(10))
                    }
                    .padding(.horizontal, 8).frame(minHeight: m.s(44))
                    .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit modifier \(md.name)")
            }
        }
    }
}

struct Meter: View {
    @Environment(\.vjTheme) var theme
    var value: Float
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.bg)
                Capsule().fill(theme.accent2).frame(width: g.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .accessibilityElement().accessibilityLabel("Level").accessibilityValue(String(format: "%.0f%%", value * 100))
    }
}

/// Editor for one modifier (opens docked; the show keeps running).
struct ModifierEditorView: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) var dismiss
    @State private var exprText = ""
    @State private var exprError: String?
    @State private var confirmDelete = false

    private var id: String { store.modifierEditor ?? "" }
    private var md: ModifierDef? { store.modifier(id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let md {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Name", text: Binding(get: { store.modifier(id)?.name ?? "" }, set: { v in store.updateModifier(id) { $0.name = v } }))
                            .textFieldStyle(.roundedBorder).typingField()
                        LiveMeter(meters: store.meters, id: id).frame(height: m.s(14))
                        SectionLabel(text: "Type")
                        FlowChips {
                            ForEach(ModifierDef.Kind.allCases, id: \.self) { k in
                                Chip(title: k.label, on: md.kind == k) { store.setModifierKind(id, k); exprText = store.modifier(id)?.expr ?? "" }
                            }
                        }
                        kindControls(md)
                        SectionLabel(text: "Output")
                        dsl("Smooth s", \.smooth, 0, 2, 0)
                        dsl("Curve", \.curve, 0.2, 4, 1)
                        dsl("Min", \.min, 0, 1, 0)
                        dsl("Max", \.max, 0, 1, 1)
                        FlowChips { Chip(title: "Invert", on: md.invert) { store.updateModifier(id) { $0.invert.toggle() } } }
                        Text("Use it from any parameter: tap the ~ button beside the slider until it shows this modifier's name, or touch and hold ~ and pick it.")
                            .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                        Button("Delete modifier", role: .destructive) { confirmDelete = true }.padding(.top, 6)
                    }
                    .padding(12)
                } else {
                    Text("This modifier was deleted.").foregroundStyle(theme.muted).padding()
                }
            }
            .background(theme.bg)
            .navigationTitle("Audio modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Delete this modifier? Parameters using it go back to manual.", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteModifier(id); dismiss() }
            }
            .onAppear { exprText = md?.expr ?? ""; exprError = VJStore.checkExpression(exprText) }
        }
        .tint(theme.accent)
    }

    @ViewBuilder private func kindControls(_ md: ModifierDef) -> some View {
        switch md.kind {
        case .env:
            SectionLabel(text: "Follows")
            FlowChips {
                ForEach(["low", "mid", "high", "level", "pitch"], id: \.self) { b in
                    Chip(title: b == "level" ? "Level" : b.capitalized, on: md.band == b) { store.updateModifier(id) { $0.band = b } }
                }
            }
            dsl("Attack ms", \.attack, 1, 500, 10)
            dsl("Release ms", \.release, 10, 3000, 250)
            dsl("Gain", \.gain, 0, 4, 1.5)
        case .beatenv:
            SectionLabel(text: "Trigger")
            FlowChips {
                Chip(title: "Beat clock", on: md.trigger != "onset") { store.updateModifier(id) { $0.trigger = "beat" } }
                Chip(title: "Detected kick", on: md.trigger == "onset") { store.updateModifier(id) { $0.trigger = "onset" } }
            }
            if md.trigger != "onset" { choice("Every", \.every, [(0.25, "1/16"), (0.5, "1/8"), (1, "1 beat"), (2, "2 beats"), (4, "1 bar"), (8, "2 bars"), (16, "4 bars")]) }
            dsl("Offset (beats)", \.offset, 0, 4, 0)
            dsl("Decay ms", \.decay, 20, 4000, 300)
        case .lfo:
            SectionLabel(text: "Shape")
            FlowChips {
                ForEach([("sine", "Sine"), ("tri", "Triangle"), ("saw", "Saw"), ("square", "Square"), ("random", "Random S&H")], id: \.0) { s in
                    Chip(title: s.1, on: md.shape == s.0) { store.updateModifier(id) { $0.shape = s.0 } }
                }
            }
            choice("Cycle", \.beats, [(0.25, "1/16"), (0.5, "1/8"), (1, "1 beat"), (2, "2 beats"), (4, "1 bar"), (8, "2 bars"), (16, "4 bars"), (32, "8 bars")])
            dsl("Phase", \.phase, 0, 1, 0)
        case .steps:
            SectionLabel(text: "Steps (drag up / down)")
            StepGrid(steps: md.steps, length: Int(md.length.rounded())) { i, v in store.updateModifier(id) { $0.steps[i] = v } }
                .frame(height: m.s(110))
            dsl("Length", \.length, 1, 16, 16)
            choice("Rate", \.rate, [(0.5, "1/2 beat"), (1, "1/4"), (2, "1/8"), (4, "1/16")])
            dsl("Glide", \.glide, 0, 1, 0)
        case .pitch:
            dsl("Low Hz", \.lo, 30, 500, 80)
            dsl("High Hz", \.hi, 200, 4000, 1000)
            dsl("Min confidence", \.conf, 0, 1, 0.5)
            Text("Best on a single voice or lead line. Holds the last note while nothing pitched is playing.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        case .expr:
            SectionLabel(text: "Expression")
            TextField("Expression", text: $exprText, axis: .vertical)
                .font(.system(size: m.s(13), design: .monospaced))
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .textFieldStyle(.roundedBorder).lineLimit(1...4).typingField()
                .onChange(of: exprText) { _, v in
                    exprError = VJStore.checkExpression(v)
                    if exprError == nil { store.updateModifier(id) { $0.expr = v } }
                }
            Text(exprError ?? "OK").font(.system(size: m.s(11), design: .monospaced)).foregroundStyle(exprError == nil ? theme.muted : .red)
            Text("Variables: low mid high level kick onset lfo (lfo1) lfo2 lfo3 lfo4 pitch phase (0–1 in the beat) bar (0–1 in the bar) beats bars bpm time pi. Functions: sin cos abs floor fract min max clamp mix step smoothstep pow sqrt exp log mod noise rand tri saw sq. Operators: + - * / % ^ < > == && || ! ?:")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
    }

    private func dsl(_ label: String, _ kp: WritableKeyPath<ModifierDef, Double>, _ lo: Double, _ hi: Double, _ def: Double) -> some View {
        let b = Binding<Float>(get: { Float(store.modifier(id)?[keyPath: kp] ?? def) },
                               set: { v in store.updateModifier(id) { $0[keyPath: kp] = Double(v) } })
        return HStack(spacing: 6) {
            Text(label).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(110), alignment: .trailing)
            VJSlider(value: b, range: Float(lo)...Float(hi), def: Float(def), label: label)
            Text(hi - lo >= 20 ? String(format: "%.0f", b.wrappedValue) : String(format: "%.2f", b.wrappedValue))
                .font(.system(size: m.s(12), design: .monospaced)).frame(width: m.s(52), alignment: .trailing)
        }
    }

    private func choice(_ label: String, _ kp: WritableKeyPath<ModifierDef, Double>, _ opts: [(Double, String)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(text: label)
            FlowChips {
                ForEach(opts, id: \.0) { o in
                    Chip(title: o.1, on: abs((store.modifier(id)?[keyPath: kp] ?? -1) - o.0) < 1e-6) { store.updateModifier(id) { $0[keyPath: kp] = o.0 } }
                }
            }
        }
    }
}

private struct LiveMeter: View {
    @ObservedObject var meters: LiveMeters
    let id: String
    var body: some View { Meter(value: meters.features.custom[id] ?? 0) }
}

/// 16-step grid; drag on a column to set its level (snaps to 0.05).
struct StepGrid: View {
    @Environment(\.vjTheme) var theme
    let steps: [Double]
    let length: Int
    let set: (Int, Double) -> Void
    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 16
            HStack(spacing: 2) {
                ForEach(0..<16, id: \.self) { i in
                    ZStack(alignment: .bottom) {
                        Rectangle().fill(theme.bg)
                        Rectangle().fill(i < length ? theme.accent : theme.line).frame(height: g.size.height * CGFloat(steps[safe: i] ?? 0))
                    }
                    .frame(width: max(2, w - 2))
                    .accessibilityElement().accessibilityLabel("Step \(i + 1)").accessibilityValue(String(format: "%.0f%%", (steps[safe: i] ?? 0) * 100))
                    .accessibilityAdjustableAction { d in set(i, min(1, max(0, (steps[safe: i] ?? 0) + (d == .increment ? 0.1 : -0.1)))) }
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let i = Int(v.location.x / max(w, 1))
                guard (0..<16).contains(i) else { return }
                let level = 1 - Double(v.location.y / max(g.size.height, 1))
                set(i, (min(1, max(0, level)) * 20).rounded() / 20)
            })
        }
    }
}

// MARK: - node patches

/// Inspector card for a patch clip: node list and the selected node's parameters.
struct PatchCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int, c: Int

    var body: some View {
        let slot = SlotRef(l: l, c: c)
        if let g = store.patchGraph(slot) {
            Card(title: "Patch", width: m.cardW, trailing: AnyView(SmallButton(title: "Edit nodes", on: true) { store.patchEditor = slot })) {
                ForEach(g.nodes) { n in
                    Button { store.patchSelection = n.id } label: {
                        Text(n.displayName).font(.system(size: m.s(13))).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: m.s(36), alignment: .leading).padding(.horizontal, 8)
                            .foregroundStyle(store.patchSelection == n.id ? theme.accentText : theme.text)
                            .background(RoundedRectangle(cornerRadius: 5).fill(store.patchSelection == n.id ? theme.accent : theme.panel2))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let n = g.node(store.patchSelection), !n.paramDefs.isEmpty {
                Card(title: n.displayName) {
                    ForEach(n.paramDefs, id: \.name) { d in ParamRow(owner: .node(l, c, n.id), def: d) }
                }
            }
        }
    }
}

/// Node editor: drag nodes by their title; tap an output (right dot) then an input (left dot) to connect;
/// tap a connected input to unplug it. Loops need a Feedback node.
struct PatchEditorView: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) var dismiss
    @State private var connecting: String?
    @State private var drag: (id: String, dx: CGFloat, dy: CGFloat)?

    private let nodeW: CGFloat = 150, titleH: CGFloat = 30, portGap: CGFloat = 26

    var body: some View {
        NavigationStack {
            if let slot = store.patchEditor, let g = store.patchGraph(slot) {
                VStack(spacing: 8) {
                    tools(slot, g)
                    Text(connecting != nil ? "Now tap an input (left dot) to connect — or tap the same output to cancel."
                         : "Drag nodes by their title. Tap an output (right dot), then an input (left dot). Tap a connected input to unplug it. Loops need a Feedback node.")
                        .font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(alignment: .top, spacing: 8) {
                        ScrollView([.horizontal, .vertical]) { canvas(slot, g) }
                            .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
                        side(slot, g).frame(width: m.cardW)
                    }
                }
                .padding(12)
                .background(theme.bg)
                .navigationTitle("Patch · nodes")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            } else {
                Text("This patch clip is no longer in the set.").foregroundStyle(theme.muted)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
        }
        .tint(theme.accent)
    }

    private func tools(_ slot: SlotRef, _ g: PatchGraph) -> some View {
        FlowChips {
            PopMenu {
                ForEach(Library.gens) { gd in Button(gd.name) { store.addPatchNode(slot, .gen, key: gd.key) } }
            } label: { menuLabel("+ Source") }
            PopMenu {
                ForEach(Library.categories, id: \.self) { cat in
                    let list = Library.effects.filter { $0.category == cat }
                    if !list.isEmpty {
                        PopSection(cat) { ForEach(list) { f in Button(f.name) { store.addPatchNode(slot, .fx, key: f.key) } } }
                    }
                }
            } label: { menuLabel("+ Effect") }
            Chip(title: "+ Mix") { store.addPatchNode(slot, .mix) }
            Chip(title: "+ Feedback") { store.addPatchNode(slot, .feedback) }
            Chip(title: "+ Layer input") { store.addPatchNode(slot, .layer) }
            if !g.nodes.contains(where: { $0.type == .out }) { Chip(title: "+ Out") { store.addPatchNode(slot, .out) } }
        }
    }

    private func menuLabel(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(12))).padding(.horizontal, m.s(12)).frame(minHeight: m.s(38))
            .foregroundStyle(theme.text).overlay(Capsule().stroke(theme.line))
    }

    private func pos(_ n: PatchNode) -> CGPoint {
        var p = CGPoint(x: n.x, y: n.y)
        if let d = drag, d.id == n.id { p.x += d.dx; p.y += d.dy }
        return CGPoint(x: max(0, p.x), y: max(0, p.y))
    }
    private func nodeH(_ n: PatchNode) -> CGFloat { titleH + max(1, CGFloat(n.inputs)) * portGap + 8 }
    private func inPort(_ n: PatchNode, _ i: Int) -> CGPoint { let p = pos(n); return CGPoint(x: p.x, y: p.y + titleH + portGap * (CGFloat(i) + 0.5)) }
    private func outPort(_ n: PatchNode) -> CGPoint { let p = pos(n); return CGPoint(x: p.x + nodeW, y: p.y + titleH + portGap * 0.5) }

    private func canvas(_ slot: SlotRef, _ g: PatchGraph) -> some View {
        let w = max(700, (g.nodes.map { pos($0).x }.max() ?? 0) + nodeW + 60)
        let h = max(360, (g.nodes.map { pos($0).y + nodeH($0) }.max() ?? 0) + 60)
        return ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for l in g.links {
                    guard let a = g.node(l.from), let b = g.node(l.to) else { continue }
                    let p0 = outPort(a), p1 = inPort(b, l.port)
                    let dx = max(40, abs(p1.x - p0.x) / 2)
                    var path = Path()
                    path.move(to: p0)
                    path.addCurve(to: p1, control1: CGPoint(x: p0.x + dx, y: p0.y), control2: CGPoint(x: p1.x - dx, y: p1.y))
                    let fb = a.type == .feedback || b.type == .feedback
                    ctx.stroke(path, with: .color(fb ? theme.accent2 : theme.accent), style: StrokeStyle(lineWidth: 2.5, dash: fb ? [6, 4] : []))
                }
            }
            .frame(width: w, height: h)
            ForEach(g.nodes) { n in node(slot, g, n) }
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }

    private func node(_ slot: SlotRef, _ g: PatchGraph, _ n: PatchNode) -> some View {
        let sel = store.patchSelection == n.id
        let p = pos(n)
        return VStack(alignment: .leading, spacing: 0) {
            Text(n.displayName).font(.system(size: m.s(12), weight: .semibold)).lineLimit(1)
                .padding(.horizontal, 8).frame(width: nodeW, height: titleH, alignment: .leading)
                .foregroundStyle(sel ? theme.accentText : theme.text)
                .background(sel ? theme.accent : theme.panel)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4)
                    .onChanged { v in drag = (n.id, v.translation.width, v.translation.height) }
                    .onEnded { v in drag = nil; store.movePatchNode(slot, n.id, x: n.x + v.translation.width, y: n.y + v.translation.height) })
                .onTapGesture { store.patchSelection = n.id }
            Spacer(minLength: 0)
        }
        .frame(width: nodeW, height: nodeH(n), alignment: .top)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(sel ? theme.accent : theme.line, lineWidth: sel ? 2 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(0..<n.inputs, id: \.self) { i in
                    let connected = g.input(n.id, i) != nil
                    Button { tapInput(slot, g, n, i) } label: {
                        ZStack {
                            Circle().fill(connected ? theme.accent : theme.bg).overlay(Circle().stroke(theme.accent, lineWidth: 2)).frame(width: 18, height: 18)
                            if n.type == .mix { Text(i == 0 ? "A" : "B").font(.system(size: 9, weight: .bold)).foregroundStyle(connected ? theme.accentText : theme.text) }
                        }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Input \(i + 1) of \(n.displayName)")
                    .offset(x: -22, y: titleH + portGap * (CGFloat(i) + 0.5) - 22)
                }
                if n.type != .out {
                    Button { connecting = connecting == n.id ? nil : n.id } label: {
                        Circle().fill(connecting == n.id ? theme.accent2 : theme.bg).overlay(Circle().stroke(theme.accent2, lineWidth: 2)).frame(width: 18, height: 18)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Output of \(n.displayName)")
                    .offset(x: nodeW - 22, y: titleH + portGap * 0.5 - 22)
                }
            }
        }
        .offset(x: p.x, y: p.y)
    }

    private func tapInput(_ slot: SlotRef, _ g: PatchGraph, _ n: PatchNode, _ i: Int) {
        if let from = connecting {
            if from == n.id { return }
            if store.connectPatch(slot, from: from, to: n.id, port: i) { connecting = nil }
        } else {
            store.disconnectPatch(slot, to: n.id, port: i)
        }
    }

    @ViewBuilder private func side(_ slot: SlotRef, _ g: PatchGraph) -> some View {
        if let n = g.node(store.patchSelection) {
            Card(title: n.displayName, width: m.cardW) {
                if n.type == .mix {
                    SectionLabel(text: "Blend")
                    FlowChips {
                        ForEach(Array(BlendMode.names.enumerated()), id: \.offset) { i, name in
                            Chip(title: name, on: (n.mode ?? 0) == i) { store.setPatchNode(slot, n.id) { $0.mode = i } }
                        }
                    }
                }
                if n.type == .layer {
                    SectionLabel(text: "Layer")
                    FlowChips {
                        ForEach(store.comp.layers.indices, id: \.self) { i in
                            Chip(title: store.comp.layers[i].name, on: (n.layer ?? 0) == i) { store.setPatchNode(slot, n.id) { $0.layer = i } }
                        }
                    }
                    Text("Uses that layer's picture from this frame (layers above this one in the stack are drawn first).")
                        .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                }
                ForEach(n.paramDefs, id: \.name) { d in ParamRow(owner: .node(slot.l, slot.c, n.id), def: d) }
                Button("Delete node", role: .destructive) { store.removePatchNode(slot, n.id) }.padding(.top, 6)
            }
        } else {
            Text("Tap a node's title to select it and edit its settings.")
                .font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
