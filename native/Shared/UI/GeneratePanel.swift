import SwiftUI

/// Generate (top of Sources): build a new source from a few choices — a shape, a landscape or a face — with its
/// colours, look, motion and effects, then create it in the selected slot. Every setting stays editable (and
/// modulatable with LFOs, audio or MIDI) in the Clip panel afterwards. The three generators are
/// gshape / gland / gface (tools/gens_generate.py); this is a starting point for more generative sources.
enum GenerateLibrary {
    enum Kind: String, CaseIterable, Identifiable { case shapes = "Shapes", landscapes = "Landscapes", faces = "Faces"; var id: String { rawValue } }
    static func key(_ k: Kind) -> String { k == .shapes ? "gshape" : (k == .landscapes ? "gland" : "gface") }
    static func selector(_ k: Kind) -> String { k == .shapes ? "Shape" : (k == .landscapes ? "Landscape" : "Face") }
    static let shapes = ["Polygon", "Star", "Prism", "Pyramid", "Cube", "Bipyramid", "Sphere", "Torus", "Vecta Ship", "Pixel Invader", "Arcade Cabinet"]
    static let landscapes = ["Synth Grid", "Mountains", "Ocean", "Canyon"]
    static let faces = ["Wire Head", "Mask", "Robot", "Alien"]
    static func names(_ k: Kind) -> [String] { k == .shapes ? shapes : (k == .landscapes ? landscapes : faces) }
    /// Names shown instead of numbers for the selector parameter in the Clip panel.
    static let choiceNames: [String: [String: [String]]] = [
        "gshape": ["Shape": shapes], "gland": ["Landscape": landscapes], "gface": ["Face": faces],
    ]
    /// Shapes that use the Sides control.
    static let shapesWithSides: Set<Int> = [0, 1, 2, 3, 5, 6, 7]
}

extension VJStore {
    /// Creates the generated source in the selected slot and plays it.
    func createGenerated(_ kind: GenerateLibrary.Kind, params: [String: Float], name: String) {
        guard comp.layers.indices.contains(sel.l) else { flash("Select a slot first"); return }
        var clip = Clip.generator(GenerateLibrary.key(kind), name: name)
        for (k, v) in params { clip.params[k] = v }
        load(clip)
        trigger(sel.l, sel.c, now: true)
        flash("\(name) created in \(comp.layers[sel.l].name), scene \(sel.c + 1)")
    }
}

struct GeneratePanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var kind: GenerateLibrary.Kind = .shapes
    @State private var choice = 4
    @State private var p: [String: Float] = [:]
    private let m = VJMetrics()

    private var def: GenDef? { Library.gen(GenerateLibrary.key(kind)) }
    private func defaults() -> [String: Float] { def?.defaults ?? [:] }
    private func binding(_ name: String) -> Binding<Float> {
        Binding(get: { p[name] ?? def?.params.first { $0.name == name }?.def ?? 0 }, set: { p[name] = $0 })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Build a source from a few choices. Everything here stays editable afterwards in the Clip panel, where every setting can also be driven by an LFO, the audio or MIDI.")
                        .font(.system(size: 13)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                    // choosing a type starts from that generator's defaults
                    Picker("Type", selection: Binding(get: { kind }, set: { k in
                        kind = k; p = Library.gen(GenerateLibrary.key(k))?.defaults ?? [:]; choice = Int(p[GenerateLibrary.selector(k)] ?? 0)
                    })) {
                        ForEach(GenerateLibrary.Kind.allCases) { k in Text(k.rawValue).tag(k) }
                    }
                    .pickerStyle(.segmented)

                    SectionLabel(text: kind.rawValue)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                        ForEach(Array(GenerateLibrary.names(kind).enumerated()), id: \.offset) { i, n in
                            Button { choice = i; p[GenerateLibrary.selector(kind)] = Float(i) } label: {
                                Text(n).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(choice == i ? theme.accentText : theme.text)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(choice == i ? theme.accent : theme.panel2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(choice == i ? .isSelected : [])
                        }
                    }

                    SectionLabel(text: "Colours")
                    sliders(["Hue", "Hue 2"])
                    HStack(spacing: 8) {
                        swatch(p["Hue"] ?? def?.params.first { $0.name == "Hue" }?.def ?? 0)
                        swatch(p["Hue 2"] ?? def?.params.first { $0.name == "Hue 2" }?.def ?? 0)
                    }

                    SectionLabel(text: "Look")
                    switch kind {
                    case .shapes:
                        sliders((GenerateLibrary.shapesWithSides.contains(choice) ? ["Sides"] : []) + ["Size", "Wireframe", "Outline", "Geometry", "Warp"])
                    case .landscapes:
                        sliders(["Height", "Geometry", "Wireframe", "Outline", "Warp", "Sun", "Stars", "Fog"])
                    case .faces:
                        sliders(["Detail", "Size", "Wireframe", "Outline", "Expression", "Blink", "Warp"])
                    }

                    SectionLabel(text: "Motion")
                    switch kind {
                    case .shapes: sliders(["Speed", "Spin X", "Spin Y", "Spin Z", "Move X", "Move Y", "Move Z"])
                    case .landscapes: sliders(["Speed", "Turn", "Move X", "Move Y"])
                    case .faces: sliders(["Speed", "Spin X", "Spin Y", "Spin Z", "Move X", "Move Y"])
                    }

                    SectionLabel(text: "Effects")
                    sliders(["Break Apart", "Surge", "Sparks", "Audio"])
                    Text("Surge sends a glow travelling along the lines; Sparks throws sparks off it. Break Apart pulls the pieces away from each other.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button { create() } label: {
                            Label("Create in selected slot", systemImage: "wand.and.stars")
                                .font(.system(size: 15, weight: .bold)).padding(.horizontal, 16).frame(minHeight: 48)
                                .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 10).fill(theme.accent))
                        }
                        .buttonStyle(.plain)
                        Button { surprise() } label: {
                            Label("Surprise me", systemImage: "dice")
                                .font(.system(size: 15, weight: .semibold)).padding(.horizontal, 16).frame(minHeight: 48)
                                .foregroundStyle(theme.text).overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.line))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Picks a random type and settings; then tap Create")
                    }
                    Text("Into: \(store.comp.layers.indices.contains(store.sel.l) ? store.comp.layers[store.sel.l].name : "–"), scene \(store.sel.c + 1). Create again to replace it, or choose another slot in the grid first.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)
                }
                .padding(18)
            }
            .background(theme.panel)
            .navigationTitle("Generate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .environment(\.vjMetrics, m)
        .onAppear { if p.isEmpty { p = defaults(); choice = Int(p[GenerateLibrary.selector(kind)] ?? 0) } }
    }

    private func sliders(_ names: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], alignment: .leading, spacing: 10) {
            ForEach(names, id: \.self) { n in
                if let d = def?.params.first(where: { $0.name == n }) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(n).font(.system(size: 12)).foregroundStyle(theme.muted)
                            Spacer()
                            Text(abs(d.max - d.min) >= 20 ? String(format: "%.0f", binding(n).wrappedValue) : String(format: "%.2f", binding(n).wrappedValue))
                                .font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.text)
                        }
                        VJSlider(value: binding(n), range: d.min...d.max, def: d.def, path: nil, height: 30, label: n)
                    }
                }
            }
        }
    }

    private func swatch(_ h: Float) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(Color(hue: Double(h), saturation: 0.75, brightness: 1)).frame(width: 44, height: 22)
            .accessibilityHidden(true)
    }

    private func create() {
        p[GenerateLibrary.selector(kind)] = Float(choice)
        store.createGenerated(kind, params: p, name: GenerateLibrary.names(kind)[min(choice, GenerateLibrary.names(kind).count - 1)])
    }

    /// A random type with settings near the middle of their ranges (so it looks designed, not noisy).
    private func surprise() {
        let k = GenerateLibrary.Kind.allCases.randomElement() ?? .shapes
        guard let nd = Library.gen(GenerateLibrary.key(k)) else { return }
        var r: [String: Float] = nd.defaults
        for q in nd.params where q.name != "Audio" {
            let t = (Float.random(in: 0...1) + Float.random(in: 0...1)) / 2
            r[q.name] = q.min + t * (q.max - q.min)
        }
        for n in ["Break Apart", "Surge", "Warp"] where Float.random(in: 0...1) < 0.6 { r[n] = 0 }   // effects only sometimes
        for n in ["Sides", "Detail"] { if let v = r[n] { r[n] = v.rounded() } }
        let c = Int.random(in: 0..<GenerateLibrary.names(k).count)
        r[GenerateLibrary.selector(k)] = Float(c)
        kind = k; choice = c; p = r
    }
}
