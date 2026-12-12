import SwiftUI
import MetalKit

// MARK: - multi-touch slider

/// Drag anywhere on the bar to set the value; double-tap resets. Each slider tracks
/// its own finger, so several can be moved at once on a multi-touch screen.
struct VJSlider: View {
    @Environment(\.vjStoreRef) private var storeRef
    /// Acted on, not observed: these controls redraw for their own value and the learn ring only.
    private var store: VJStore { storeRef.store ?? VJStore.current! }
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Binding var value: Float
    var range: ClosedRange<Float>
    var def: Float
    var path: String?
    var marker: Float?
    var height: CGFloat?
    var label: String = ""
    /// Optional fast path while dragging: called on every touch event (e.g. straight to the audio engine). The bound
    /// value — the set, which every view observes — is then written at most `commitHz` times a second, and once more
    /// when the finger lifts, instead of on every touch event (up to 240 a second on a ProMotion iPad).
    var live: ((Float) -> Void)? = nil
    @State private var learnedThisTouch = false
    @State private var dragValue: Float?
    @State private var lastCommit: CFTimeInterval = 0
    private var shown: Float { dragValue ?? value }
    private func set(_ v: Float) {
        dragValue = v
        live?(v)
        let now = CACurrentMediaTime()
        // engine parameters (a live path) reach the set 4× a second; visual ones 30× (they draw from the set)
        if now - lastCommit >= (live == nil ? 1.0 / 30 : 0.25) { value = v; lastCommit = now }
    }

    private func frac(_ v: Float) -> CGFloat {
        CGFloat(min(max((v - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1))
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, t = frac(shown)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(theme.bg)
                Rectangle().fill(theme.line).frame(width: w * t)
                Rectangle().fill(theme.accent).frame(width: 3).offset(x: max(0, min(w - 3, w * t - 1.5)))
                if let mk = marker {
                    Rectangle().fill(theme.accent2).frame(width: 8, height: 5).offset(x: w * frac(mk) - 4)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        // a macro waiting for its target takes this slider (first touch only)
                        if learnedThisTouch { return }
                        if store.macroLearn != nil, store.catchMacro(path) { learnedThisTouch = true; return }
                        if store.midiLearn, let p = path {
                            if !learnedThisTouch { store.beginLearn(p); learnedThisTouch = true }
                            return
                        }
                        let f = Float(min(max(v.location.x / max(w, 1), 0), 1))
                        set(range.lowerBound + f * (range.upperBound - range.lowerBound))
                    }
                    .onEnded { _ in
                        learnedThisTouch = false
                        if let d = dragValue { value = d }   // the final position always lands in the set
                        dragValue = nil
                    }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { if !store.midiLearn { value = def } })
        }
        .frame(height: height ?? m.s(40))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(LearnRing(learn: store.learn, path: path, color: theme.accent2))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(String(format: "%.2f", shown))
        .accessibilityAdjustableAction { dir in
            let step = (range.upperBound - range.lowerBound) / 20
            value = min(max(value + (dir == .increment ? step : -step), range.lowerBound), range.upperBound)
        }
    }
}

/// Slider that also shows where audio modulation is currently pushing the value.
struct LiveModSlider: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var meters: LiveMeters
    let owner: ParamOwner
    let def: ParamDef
    var body: some View {
        let mod = store.modulation(owner, def.name)
        let base = store.param(owner, def)
        let eff: Float? = mod.map { m in
            let f = meters.features(audioFrom: store.audioFrom(owner))
            let v = base.wrappedValue + (m.amt * f.value(m) + f.linkOffset(def.name)) * (def.max - def.min)
            return min(max(v, def.min), def.max)
        }
        VJSlider(value: base, range: def.range, def: def.def, path: store.paramPath(owner, def.name), marker: eff, label: def.name)
    }
}

// MARK: - rows & buttons

struct ParamRow: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let owner: ParamOwner
    let def: ParamDef

    var body: some View {
        let mod = store.modulation(owner, def.name)
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Text(def.name).font(.system(size: m.s(12))).foregroundStyle(theme.muted)
                    .frame(width: m.s(78), alignment: .trailing).lineLimit(1)
                if VJDial.isDial(def) {
                    VJDial(value: store.param(owner, def), def: def, path: store.paramPath(owner, def.name), marker: mod.map { m in
                        let f = store.meters.features(audioFrom: store.audioFrom(owner))
                        return min(max(store.param(owner, def).wrappedValue + (m.amt * f.value(m) + f.linkOffset(def.name)) * (def.max - def.min), def.min), def.max) })
                    Spacer(minLength: 0)
                } else if mod != nil {
                    LiveModSlider(meters: store.meters, owner: owner, def: def)
                } else {
                    VJSlider(value: store.param(owner, def), range: def.range, def: def.def, path: store.paramPath(owner, def.name), label: def.name)
                }
                Text(format(store.param(owner, def).wrappedValue)).font(.system(size: m.s(12), design: .monospaced))
                    .frame(width: m.s(46), alignment: .trailing).foregroundStyle(theme.text)
                // Tap: a tree of every source (audio, synth, drums, modifiers) — one pick, no cycling.
                ModSourceButton(store: store, owner: owner, name: def.name, mod: mod, label: store.modLabel(mod), spoken: store.modSourceName(mod))
                    .equatable()
            }
            if mod != nil {
                HStack(spacing: 6) {
                    Text("↳ amount").font(.system(size: m.s(11))).foregroundStyle(theme.accent2).frame(width: m.s(78), alignment: .trailing)
                    VJSlider(value: store.modAmount(owner, def.name), range: -1...1, def: 0.5, height: m.s(26), label: "Modulation amount")
                    Spacer().frame(width: m.s(92))
                }
            }
        }
    }

    private func format(_ v: Float) -> String {
        // Generate's selectors show their choice by name (Torus, Ocean, Robot…)
        if case .clip(let l, let c) = owner, store.comp.layers.indices.contains(l), store.comp.layers[l].clips.indices.contains(c),
           let g = store.comp.layers[l].clips[c]?.gen, let names = GenerateLibrary.choiceNames[g]?[def.name], !names.isEmpty {
            return names[min(max(Int(v.rounded()), 0), names.count - 1)]
        }
        return abs(def.max - def.min) >= 20 ? String(format: "%.0f", v) : String(format: "%.2f", v)
    }
}

struct Chip: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(12), weight: on ? .bold : .regular))
                .padding(.horizontal, m.s(12)).frame(minHeight: m.s(38))
                .foregroundStyle(on ? theme.accentText : theme.text)
                .background(Capsule().fill(on ? theme.accent : Color.clear))
                .overlay(Capsule().stroke(on ? theme.accent : theme.line))
        }
        .buttonStyle(.plain)
    }
}

struct FlowChips<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { WrapLayout(spacing: 6) { content } }
}

/// Simple wrapping layout for chips.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); width = max(width, x - spacing)
        }
        return CGSize(width: min(width, maxW), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

struct SectionLabel: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: m.s(10), weight: .semibold)).kerning(1.2).foregroundStyle(theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, m.s(8))
    }
}

/// Inspector card container.
struct Card<Content: View>: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    var width: CGFloat?
    var trailing: AnyView? = nil
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(title).font(.system(size: m.s(14), weight: .bold)).foregroundStyle(theme.text).lineLimit(1)
                Spacer(minLength: 4)
                trailing
            }
            .padding(.horizontal, m.s(8)).frame(height: m.s(46))
            Divider().overlay(theme.line)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: m.s(6)) { content }.padding(m.s(8))
            }
        }
        .frame(width: width ?? m.cardW)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel))
    }
}

struct SmallButton: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    var on = false
    var a11y: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(12), weight: .semibold))
                .frame(minWidth: m.s(40), minHeight: m.s(40)).padding(.horizontal, 4)
                .foregroundStyle(on ? theme.accentText : theme.text)
                .background(RoundedRectangle(cornerRadius: 4).fill(on ? theme.accent : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(on ? theme.accent : theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y ?? title)
    }
}

/// Half-height SmallButton (+ / − Layer).
struct MiniButton: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    var a11y: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(10), weight: .semibold))
                .frame(minWidth: m.s(20), minHeight: m.s(20)).padding(.horizontal, m.s(6))
                .foregroundStyle(theme.text)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(theme.line))
                .contentShape(Rectangle().inset(by: -m.s(6)))   // the touch area stays comfortable
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y ?? title)
    }
}

// MARK: - jog wheel (scratch)

struct JogWheel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @State private var angle: Double = 0
    @State private var lastAngle: Double?
    var body: some View {
        GeometryReader { g in
            let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                Circle().fill(theme.bg)
                Circle().stroke(theme.line, lineWidth: 3)
                Circle().fill(theme.panel2).frame(width: g.size.width * 0.38)
                Capsule().fill(theme.accent).frame(width: 5, height: g.size.height * 0.2)
                    .offset(y: -g.size.height * 0.36).rotationEffect(.radians(angle))
            }
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let a = atan2(Double(v.location.y - c.y), Double(v.location.x - c.x))
                    if let l = lastAngle {
                        var d = a - l
                        if d > .pi { d -= 2 * .pi }
                        if d < -.pi { d += 2 * .pi }
                        angle += d
                        store.scratch(by: d)
                    }
                    lastAngle = a
                }
                .onEnded { _ in lastAngle = nil })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Scratch wheel")
    }
}

// MARK: - Metal monitors

struct MetalMonitor: UIViewRepresentable {
    enum Kind { case output, cue }
    @EnvironmentObject var store: VJStore
    let kind: Kind
    /// The Output monitor in the main window (shows the composition while Advanced Output slice inputs are edited).
    var main = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: store.engine.renderer?.device)
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = true
        v.isPaused = false
        v.enableSetNeedsDisplay = false
        v.preferredFramesPerSecond = kind == .output ? 60 : 30
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        v.backgroundColor = .black
        context.coordinator.renderer = store.engine.renderer
        context.coordinator.kind = kind
        context.coordinator.main = main
        v.delegate = context.coordinator
        return v
    }

    func updateUIView(_ v: MTKView, context: Context) {
        // battery saving: output 30 fps, monitors 15 fps
        let fps = store.prefs.batterySaver ? (kind == .output ? 30 : 15) : (kind == .output ? 60 : 30)
        if v.preferredFramesPerSecond != fps { v.preferredFramesPerSecond = fps }
        // Zoomed out, the view is laid out larger than it appears: draw at the size it appears on screen, so a 50 %
        // zoom doesn't render (and keep in memory) four times the pixels.
        let screenScale = max(1, v.traitCollection.displayScale)
        let want = screenScale * min(1, max(0.25, context.environment.vjZoom))
        if abs(v.contentScaleFactor - want) > 0.01 { v.contentScaleFactor = want }
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var renderer: Renderer?
        var kind: Kind = .output
        var main = false
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard let r = renderer else { return }
            r.present(kind == .output ? (main && r.monitorShowsInput ? r.premap : r.display) : r.cueDisplay, in: view)
        }
    }
}

/// External display / AirPlay output (standalone app): full-screen output picture.
public final class OutputViewController: UIViewController, MTKViewDelegate {
    private let renderer: Renderer?
    @MainActor public init(store: VJStore) { renderer = store.engine.renderer; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    public override func loadView() {
        let v = MTKView(frame: .zero, device: renderer?.device)
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = true
        v.preferredFramesPerSecond = 60
        v.delegate = self
        v.backgroundColor = .black
        view = v
    }
    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    public func draw(in view: MTKView) { renderer?.present(renderer?.display, in: view) }
}


/// Rotary dial for angle parameters (Yaw, Pitch, Bank, Rotate): the needle points at the angle. Drag around it to set,
/// double-tap to reset. MIDI learn and macro assignment work as on sliders. Same as the web build's dial.
struct VJDial: View {
    @Environment(\.vjStoreRef) private var storeRef
    /// Acted on, not observed: these controls redraw for their own value and the learn ring only.
    private var store: VJStore { storeRef.store ?? VJStore.current! }
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Binding var value: Float
    let def: ParamDef
    var path: String?
    var marker: Float?
    @State private var learned = false
    @State private var dragValue: Float?
    @State private var lastCommit: CFTimeInterval = 0

    static func isDial(_ d: ParamDef) -> Bool { ["Yaw", "Pitch", "Bank", "Rotate"].contains(d.name) && d.max - d.min >= 180 }

    private func angle(_ v: Float) -> Angle { .degrees(Double((v - def.min) / (def.max - def.min)) * 360 - 180) }

    var body: some View {
        let size = m.s(52)
        ZStack {
            Circle().fill(theme.bg).overlay(Circle().stroke(theme.line, lineWidth: 2))
            Capsule().fill(theme.accent).frame(width: 3, height: size * 0.42).offset(y: -size * 0.21).rotationEffect(angle(dragValue ?? value))
            if let mk = marker {
                Circle().fill(theme.accent2).frame(width: 7, height: 7).offset(y: -size * 0.42).rotationEffect(angle(mk))
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                if learned { return }
                if store.macroLearn != nil, store.catchMacro(path) { learned = true; return }
                if store.midiLearn, let p = path { store.beginLearn(p); learned = true; return }
                let dx = Double(g.location.x - size / 2), dy = Double(g.location.y - size / 2)
                let a = atan2(dx, -dy) / .pi   // -1…1, 0 = up
                let v = def.min + Float((a + 1) / 2) * (def.max - def.min)
                dragValue = v
                let now = CACurrentMediaTime()
                if now - lastCommit >= 1.0 / 60 { value = v; lastCommit = now }
            }
            .onEnded { _ in learned = false; if let d = dragValue { value = d }; dragValue = nil })
        .simultaneousGesture(TapGesture(count: 2).onEnded { value = def.def })
        .accessibilityElement()
        .accessibilityLabel(def.name)
        .accessibilityValue(String(format: "%.0f degrees", value))
        .accessibilityAdjustableAction { d in
            let step = (def.max - def.min) / 24
            value = min(max(value + (d == .increment ? step : -step), def.min), def.max)
        }
    }
}


/// The ~ button's source list as a tree: None, Audio, Synth (envelopes, LFOs, notes, filter & sound, pads &
/// macros), Drums (one entry per track, named by its sound) and Modifiers. Synth and drum signals are listed even
/// while those are off (marked "off"), so a link can be set up first. The current source is ticked.
/// The ~ button. It redraws only when its own source changes: the open menu must not be rebuilt by the many small
/// updates elsewhere in the app (meters, drum lights, Send status), which made it flicker.
struct ModSourceButton: View, Equatable {
    let store: VJStore
    let owner: ParamOwner
    let name: String
    let mod: Modulation?
    let label: String
    let spoken: String
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    static func == (a: Self, b: Self) -> Bool { a.owner == b.owner && a.name == b.name && a.mod == b.mod && a.label == b.label }

    @State private var open = false

    var body: some View {
        // A popover list rather than a system menu: it scrolls, it isn't rebuilt while open, and iPadOS doesn't blur
        // the whole screen behind it (a full-screen blur over the live output costs the GPU every frame).
        Button { open = true } label: {
            Text(label).font(.system(size: m.s(10), weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: m.s(40), height: m.s(40))
                .foregroundStyle(mod != nil ? theme.accent2 : theme.muted)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(mod != nil ? theme.accent2 : theme.line))
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .leading) {
            ModSourcePicker(store: store, owner: owner, name: name, current: mod, snapshot: ModSourcePicker.Snapshot(store)) { open = false }
                .environment(\.vjTheme, theme)
        }
        .accessibilityLabel("Audio-reactive source for \(name)")
        .accessibilityValue(mod == nil ? "none" : spoken)
        .accessibilityHint("Opens the list of sources, grouped: audio, synth, drums and modifiers.")
    }
}

struct ModSourceMenu: View {
    let store: VJStore
    let owner: ParamOwner
    let name: String
    let current: Modulation?

    static let audioNames: [ModSource: String] = [.low: "Bass", .mid: "Mid", .high: "High", .level: "Level", .beat: "Beat",
        .lfo: "LFO 1", .lfo2: "LFO 2", .lfo3: "LFO 3", .lfo4: "LFO 4", .strip1: "Touch strip 1", .strip2: "Touch strip 2", .strip3: "Touch strip 3", .centroid: "Brightness", .flux: "Change", .pitch: "Pitch"]
    static let synthGroups: [(String, [String])] = [("Envelopes", ["aenv", "fenv", "menv"]), ("LFOs", ["lfo1", "lfo2", "lfo3"]),
        ("Notes", ["note", "vel", "gate", "on", "off"]), ("Filter & sound", ["cutoff", "res", "morph", "level", "voices"]),
        ("Pads & macros", ["x", "y", "ax", "ay", "m1", "m2", "m3", "m4"])]

    private func item(_ title: String, _ src: ModSource, _ mod: String? = nil) -> some View {
        let on = current?.src == src && (mod == nil || current?.mod == mod)
        return Button { store.setModulation(owner, name, src: src, mod: mod) } label: {
            if on { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }
    private func synthName(_ k: String) -> String { VisualLink.synthSignals.first { $0.key == k }?.name ?? k }

    var body: some View {
        item("None", .none)
        Section("Audio") {
            ForEach([ModSource.low, .mid, .high, .level, .beat, .lfo, .lfo2, .lfo3, .lfo4, .centroid, .flux, .pitch], id: \.self) { s in item(Self.audioNames[s] ?? s.label, s) }
        }
        Section("Touch strips (MPC)") {
            ForEach([ModSource.strip1, .strip2, .strip3], id: \.self) { s in item(Self.audioNames[s] ?? s.label, s) }
        }
        Menu(store.comp.synth.on ? "Synth" : "Synth (off)") {
            ForEach(Self.synthGroups, id: \.0) { g in
                Menu(g.0) { ForEach(g.1, id: \.self) { k in item(synthName(k), .synth, k) } }
            }
        }
        Menu(store.comp.drums.on ? "Drums" : "Drums (off)") {
            ForEach(0..<DrumParams.tracks, id: \.self) { t in
                item("Pad \(t + 1) · \(store.drumSampleName(t) ?? DrumParams.models[min(7, max(0, Int(store.comp.drums.value("t\(t + 1).model").rounded())))])", .synth, "k\(t + 1)")
            }
            item("Kit level", .synth, "kl")
        }
        Menu("Modifiers") {
            ForEach(store.comp.modifiers) { md in item(md.name, .custom, md.id) }
            if let m = current, m.src == .custom, let id = m.mod {
                Button { store.modifierEditor = id } label: { Label("Edit this modifier…", systemImage: "slider.horizontal.3") }
            }
            Button { store.linkNewModifier(owner, name) } label: { Label("New modifier for \(name)…", systemImage: "waveform.badge.plus") }
        }
    }
}

/// The ~ source list in a popover: a plain scrolling list with Synth, Drums and Modifiers folding open. Its content is
/// a snapshot taken when it opens (names, on/off), so nothing elsewhere in the app redraws it while you scroll.
struct ModSourcePicker: View {
    struct Snapshot {
        let synthOn: Bool, drumsOn: Bool
        let pads: [String]
        struct Mod: Identifiable { let id: String; let name: String }
        let modifiers: [Mod]
        @MainActor init(_ s: VJStore) {
            synthOn = s.comp.synth.on; drumsOn = s.comp.drums.on
            pads = (0..<DrumParams.tracks).map { t in "Pad \(t + 1) · \(s.drumSampleName(t) ?? DrumParams.models[min(7, max(0, Int(s.comp.drums.value("t\(t + 1).model").rounded())))])" }
            modifiers = s.comp.modifiers.map { Mod(id: $0.id, name: $0.name) }
        }
    }
    let store: VJStore
    let owner: ParamOwner
    let name: String
    let current: Modulation?
    let snapshot: Snapshot
    let done: () -> Void
    @Environment(\.vjTheme) var theme
    @State private var openGroups: Set<String> = []

    private func row(_ title: String, _ src: ModSource, _ mod: String? = nil, indent: CGFloat = 0) -> some View {
        let on = current?.src == src && (mod == nil || current?.mod == mod) && !(src == .none && current != nil)
        return Button { store.setModulation(owner, name, src: src, mod: mod); done() } label: {
            HStack {
                Text(title).foregroundStyle(theme.text)
                Spacer()
                if on || (src == .none && current == nil) { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
            }
            .padding(.leading, 14 + indent).padding(.trailing, 14).frame(minHeight: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func header(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 11, weight: .bold)).kerning(1).foregroundStyle(theme.muted)
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 2).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func group<C: View>(_ key: String, _ title: String, @ViewBuilder _ content: () -> C) -> some View {
        let isOpen = openGroups.contains(key)
        return VStack(spacing: 0) {
            Button { if isOpen { openGroups.remove(key) } else { openGroups.insert(key) } } label: {
                HStack {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text)
                    Spacer()
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 14).frame(minHeight: 42).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "open" : "closed")
            if isOpen { content() }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Source for \(name)").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.accent)
                    .padding(.horizontal, 14).padding(.top, 12)
                row("None", .none)
                header("Audio")
                ForEach([ModSource.low, .mid, .high, .level, .beat, .lfo, .lfo2, .lfo3, .lfo4, .centroid, .flux, .pitch], id: \.self) { s in
                    row(ModSourceMenu.audioNames[s] ?? s.label, s)
                }
                header("Touch strips (MPC)")
                ForEach([ModSource.strip1, .strip2, .strip3], id: \.self) { s in row(ModSourceMenu.audioNames[s] ?? s.label, s) }
                Divider().padding(.vertical, 6)
                group("synth", snapshot.synthOn ? "Synth" : "Synth (off)") {
                    ForEach(ModSourceMenu.synthGroups, id: \.0) { g in
                        Text(g.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted).padding(.leading, 24).padding(.top, 6)
                        ForEach(g.1, id: \.self) { k in row(VisualLink.synthSignals.first { $0.key == k }?.name ?? k, .synth, k, indent: 16) }
                    }
                }
                group("drums", snapshot.drumsOn ? "Drums" : "Drums (off)") {
                    ForEach(Array(snapshot.pads.enumerated()), id: \.offset) { t, n in row(n, .synth, "k\(t + 1)", indent: 16) }
                    row("Kit level", .synth, "kl", indent: 16)
                }
                group("mods", "Modifiers") {
                    ForEach(snapshot.modifiers) { md in row(md.name, .custom, md.id, indent: 16) }
                    if let m = current, m.src == .custom, let id = m.mod {
                        Button { store.modifierEditor = id; done() } label: { Label("Edit this modifier…", systemImage: "slider.horizontal.3").padding(.horizontal, 30).frame(minHeight: 40) }.buttonStyle(.plain)
                    }
                    Button { store.linkNewModifier(owner, name); done() } label: { Label("New modifier for \(name)…", systemImage: "waveform.badge.plus").padding(.horizontal, 30).frame(minHeight: 40) }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 12)
        }
        .frame(width: 300)
        .frame(minHeight: 300, idealHeight: 560, maxHeight: 700)
        .background(theme.panel)
        .onAppear {   // the current source's group starts open
            if current?.src == .custom { openGroups.insert("mods") }
            else if current?.src == .synth { openGroups.insert(current?.mod?.hasPrefix("k") == true ? "drums" : "synth") }
        }
    }
}

/// Hardware palette shared by the hardware-style controls (VJKnob, the drum machine's panel): graphite, gunmetal,
/// printed labels, amber / red / cyan LEDs. Fixed colours, like a physical instrument, in every app theme.
enum HW {
    static let chassisTop = Color(red: 0.165, green: 0.173, blue: 0.188), chassis = Color(red: 0.094, green: 0.098, blue: 0.106)
    static let recess = Color(red: 0.067, green: 0.071, blue: 0.078), key = Color(red: 0.169, green: 0.176, blue: 0.192), keyTop = Color(red: 0.27, green: 0.282, blue: 0.302)
    static let print = Color(red: 0.604, green: 0.62, blue: 0.651), legend = Color(red: 0.85, green: 0.84, blue: 0.80)
    static let led = Color(red: 1.0, green: 0.698, blue: 0.239), ledLow = Color(red: 0.227, green: 0.165, blue: 0.071)
    static let accent = Color(red: 1.0, green: 0.478, blue: 0.18), red = Color(red: 1.0, green: 0.302, blue: 0.239)
    static let cyan = Color(red: 0.239, green: 0.839, blue: 1.0), ice = Color(red: 0.75, green: 0.914, blue: 1.0), oled = Color(red: 0.012, green: 0.02, blue: 0.024)
}

/// Hardware rotary knob — the app's shared knob control. 270° sweep with a lit value arc (from `center` when
/// bipolar), a raised cap lit from above whose highlight stays on top, and a turning pointer. The value is 0…1, so
/// each caller keeps its own range and taper. Drag up / down; double-tap returns to `def`; VoiceOver can adjust it.
/// It redraws only when its value changes.
struct VJKnob: View {
    @Environment(\.vjStoreRef) private var storeRef
    /// Acted on, not observed: these controls redraw for their own value and the learn ring only.
    private var store: VJStore { storeRef.store ?? VJStore.current! }
    @Environment(\.vjMetrics) var m
    @Binding var value: Float
    let label: String
    var text: String
    var def: Float = 0
    var center: Float? = nil
    var size: CGFloat = 44
    var path: String? = nil
    var showLabel = true
    var live: ((Float) -> Void)? = nil
    @State private var start: Float?
    @State private var dragValue: Float?
    @State private var lastCommit: CFTimeInterval = 0

    var body: some View {
        let s = m.s(size), t = CGFloat(min(max(dragValue ?? value, 0), 1)), c = CGFloat(center ?? 0)
        let lo = center == nil ? 0 : min(t, c), hi = center == nil ? t : max(t, c)
        VStack(spacing: m.s(2)) {
            if showLabel { Text(label.uppercased()).font(.system(size: m.s(8.5), weight: .bold)).kerning(1.1).foregroundStyle(HW.print).lineLimit(1) }
            ZStack {
                Circle().trim(from: 0, to: 0.75).stroke(Color(white: 0.15), style: StrokeStyle(lineWidth: s * 0.075, lineCap: .round)).rotationEffect(.degrees(135))
                Circle().trim(from: lo * 0.75, to: max(hi * 0.75, lo * 0.75 + 0.0001)).stroke(HW.led, style: StrokeStyle(lineWidth: s * 0.075, lineCap: .round))
                    .rotationEffect(.degrees(135)).opacity(hi - lo > 0.002 ? 1 : 0)
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.36), Color(white: 0.21), Color(white: 0.115)], center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0, endRadius: s * 0.42))
                    .overlay(Circle().stroke(LinearGradient(colors: [Color.white.opacity(0.25), Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .background(Circle().fill(Color.black.opacity(0.6)).offset(y: s * 0.05))   // flat drop, no blurred shadow
                    .padding(s * 0.17)
                Capsule().fill(Color(red: 0.94, green: 0.91, blue: 0.86)).frame(width: max(2, s * 0.045), height: s * 0.22)
                    .offset(y: -s * 0.2).rotationEffect(.degrees(Double(t) * 270 - 135))
            }
            .frame(width: s, height: s)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if start == nil {
                        if store.macroLearn != nil, store.catchMacro(path) { start = .infinity; return }
                        if store.midiLearn, let p = path { store.beginLearn(p); start = .infinity; return }
                        start = value
                    }
                    guard let s0 = start, s0.isFinite else { return }
                    let v = min(max(s0 - Float(g.translation.height) / 160, 0), 1)
                    dragValue = v; live?(v)   // the knob moves with the finger; the set is written at most 60 / 20 times a second
                    let now = CACurrentMediaTime()
                    if now - lastCommit >= (live == nil ? 1.0 / 60 : 1.0 / 20) { value = v; lastCommit = now }
                }
                .onEnded { _ in start = nil; if let d = dragValue { value = d }; dragValue = nil })
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = def })
            Text(text).font(.system(size: m.s(9), weight: .semibold).monospacedDigit()).foregroundStyle(HW.legend)
                .padding(.horizontal, m.s(4)).padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.035)))
        }
        .frame(minWidth: s + m.s(14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(text)
        .accessibilityAdjustableAction { d in value = min(max(value + (d == .increment ? 0.02 : -0.02), 0), 1) }
    }
}

/// Marks a text field: while it has focus, the app's hardware-keyboard shortcuts (Space = tap, digits = scenes,
/// Delete = clear slot, F/P/L/T/B/S…) are switched off so every key types into the field.
struct TypingField: ViewModifier {
    @EnvironmentObject var store: VJStore
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onChange(of: focused) { _, f in store.textFieldsFocused = max(0, store.textFieldsFocused + (f ? 1 : -1)) }
            .onDisappear { if focused { store.textFieldsFocused = max(0, store.textFieldsFocused - 1) } }
    }
}
extension View {
    func typingField() -> some View { modifier(TypingField()) }
}


/// The dashed ring a control shows while MIDI learn or a macro is waiting for it. Only this small view watches the
/// learn state.
struct LearnRing: View {
    @ObservedObject var learn: LearnState
    let path: String?
    let color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
            .opacity(learn.marks(path) ? 1 : 0)
            .allowsHitTesting(false)
    }
}
