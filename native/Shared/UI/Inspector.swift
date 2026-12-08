import SwiftUI

/// Bottom panel: tabs for Clip / Layer / Master / Audio React / Advanced Output, parameters as a
/// horizontal row of cards (one per effect).
struct Inspector: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        tab(.clip, "Clip · \(store.selectedClip?.name ?? "empty")")
                        tab(.layer, "Layer · \(store.selectedLayer?.name ?? "-")")
                        tab(.master, "Master")
                        tab(.audio, "Audio React")
                        tab(.output, "Advanced Output")
                    }
                }
                if store.tab != .audio && store.tab != .output {
                    Button { store.library = .effects } label: {
                        Text("+ Effect").font(.system(size: m.s(13), weight: .bold)).padding(.horizontal, m.s(14))
                            .frame(maxHeight: .infinity).foregroundStyle(theme.accentText).background(theme.accent)
                    }.buttonStyle(.plain)
                }
            }
            .frame(height: m.s(44))
            .overlay(Rectangle().fill(theme.line).frame(height: 1), alignment: .bottom)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: m.s(6)) { content }
                    .padding(m.s(6))
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .background(theme.panel2)
    }

    private func tab(_ t: InspectorTab, _ title: String) -> some View {
        Button { store.tab = t } label: {
            Text(title).font(.system(size: m.s(13), weight: store.tab == t ? .bold : .regular)).lineLimit(1)
                .padding(.horizontal, m.s(14)).frame(maxHeight: .infinity)
                .foregroundStyle(store.tab == t ? theme.text : theme.muted)
                .overlay(Rectangle().fill(store.tab == t ? theme.accent : Color.clear).frame(height: 2), alignment: .bottom)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: m.s(240))
    }

    @ViewBuilder private var content: some View {
        switch store.tab {
        case .clip:
            if let clip = store.selectedClip {
                SourceCard(l: store.sel.l, c: store.sel.c, clip: clip)
                if clip.kind == .text { TextStyleCard(l: store.sel.l, c: store.sel.c, clip: clip) }
                if clip.kind == .svg { SVGClipCard(l: store.sel.l, c: store.sel.c, clip: clip) }
                if clip.kind == .patch { PatchCard(l: store.sel.l, c: store.sel.c) }
                if clip.kind == .gen, let g = clip.gen, g.hasPrefix("isf:") { CodeBlockCard(id: String(g.dropFirst(4))) }
                ScratchCard()
                FXCards(owner: .clip(store.sel.l, store.sel.c))
            } else {
                Text("Empty slot. Choose a source from the Sources library to load it here.")
                    .font(.system(size: m.s(13))).foregroundStyle(theme.muted).padding()
            }
        case .layer:
            if store.selectedLayer != nil {
                LayerCard(l: store.sel.l)
                FXCards(owner: .layer(store.sel.l))
            }
        case .master:
            MasterCard()
            LaunchCard()
            MacrosCard()
            FXCards(owner: .master)
        case .output:
            OutputMapCards()
        case .audio:
            AudioInputCard()
            AnalysisCard(meters: store.meters)
            LFOCard(meters: store.meters)
            ModifiersCard(meters: store.meters)
            Card(title: "Active modulations", width: m.s(360)) {
                let rows = store.allModulations
                if rows.isEmpty {
                    Text("Tap the ~ button beside any parameter to drive it from Low, Mid, High, Level, Beat, LFO 1–4, Pitch or one of your modifiers. Touch and hold ~ to build a new modifier.")
                        .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
                } else {
                    ForEach(rows, id: \.self) { Text($0).font(.system(size: m.s(12))).foregroundStyle(theme.text) }
                }
            }
        }
    }
}

struct SourceCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int, c: Int
    let clip: Clip

    var body: some View {
        let title = "Source · " + (clip.kind == .gen ? (Library.gen(clip.gen ?? "")?.name ?? "Generator") : clip.kind == .svg ? "SVG" : clip.kind.rawValue.capitalized)
        let rollable = clip.kind == .gen || clip.kind == .svg || clip.kind == .text
        Card(title: title, width: m.cardW + m.s(40), trailing: AnyView(HStack(spacing: 3) {
            if rollable {
                SmallButton(title: "🎲", a11y: "Randomise parameters") { store.randomize(.clip(l, c), defs: clip.paramDefs) }
                if store.canUndoRandomize(.clip(l, c)) { SmallButton(title: "↶", a11y: "Undo randomise") { store.undoRandomize() } }
            }
            SmallButton(title: "PLAY", on: true) { store.trigger(l, c) }
        })) {
            TextField("Name", text: Binding(get: { store.clip(l, c)?.name ?? "" },
                                            set: { v in if store.clip(l, c) != nil { store.comp.layers[l].clips[c]!.name = v } }))
                .textFieldStyle(.roundedBorder).typingField()
            if clip.kind == .text {
                TextField("Text (one line per lyric line)", text: Binding(get: { store.clip(l, c)?.text ?? "" },
                                                set: { v in if store.clip(l, c) != nil { store.comp.layers[l].clips[c]!.text = v } }), axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.roundedBorder).typingField()
            }
            if clip.missing == true {
                Text("Media file not found on this iPad. Load it again from Sources.").font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            HStack(spacing: 6) {
                Text("Speed").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing)
                VJSlider(value: store.clipSpeed(l, c), range: -4...4, def: 1, path: "L\(l).C\(c).speed", label: "Speed")
                Text(String(format: "%.2f×", clip.speed)).font(.system(size: m.s(12), design: .monospaced)).frame(width: m.s(46), alignment: .trailing)
                Spacer().frame(width: m.s(40))
            }
            ForEach(clip.paramDefs, id: \.name) { d in ParamRow(owner: .clip(l, c), def: d) }
        }
    }
}

struct FXCards: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let owner: FXOwner

    var body: some View {
        let list = store.fxList(owner)
        ForEach(Array(list.enumerated()), id: \.element.id) { i, f in
            if let def = Library.fx(f.type) {
                Card(title: def.name, trailing: AnyView(HStack(spacing: 3) {
                    if f.type.hasPrefix("isf:") {
                        SmallButton(title: "</>", a11y: "Edit code in Code Lab") { store.shaderEditor = .existing(String(f.type.dropFirst(4))) }
                    }
                    SmallButton(title: "🎲", a11y: "Randomise parameters") { store.randomize(.fx(owner, i), defs: def.params) }
                    if store.canUndoRandomize(.fx(owner, i)) { SmallButton(title: "↶", a11y: "Undo randomise") { store.undoRandomize() } }
                    SmallButton(title: "◀", a11y: "Move earlier") { store.moveEffect(owner, i, by: -1) }
                    SmallButton(title: "▶", a11y: "Move later") { store.moveEffect(owner, i, by: 1) }
                    SmallButton(title: f.on ? "ON" : "OFF", on: f.on) { store.toggleEffect(owner, i) }
                    SmallButton(title: "✕", a11y: "Remove effect") { store.removeEffect(owner, i) }
                })) {
                    ForEach(def.params, id: \.name) { d in ParamRow(owner: .fx(owner, i), def: d) }
                }
            }
        }
        Button { store.library = .effects } label: {
            VStack(spacing: 6) { Image(systemName: "plus"); Text("Effect") }
                .font(.system(size: m.s(13))).foregroundStyle(theme.text)
                .frame(width: m.s(110)).frame(maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel))
        }
        .buttonStyle(.plain)
    }
}

struct LayerCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int
    var body: some View {
        let L = store.comp.layers[l]
        Card(title: "Layer", width: m.cardW + m.s(60)) {
            TextField("Name", text: Binding(get: { store.comp.layers.indices.contains(l) ? store.comp.layers[l].name : "" },
                                            set: { v in if store.comp.layers.indices.contains(l) { store.comp.layers[l].name = v } }))
                .textFieldStyle(.roundedBorder).typingField()
            HStack(spacing: 6) {
                Text("Opacity").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing)
                VJSlider(value: store.layerOpacity(l), range: 0...1, def: 1, path: "L\(l).opacity", label: "Opacity")
            }
            HStack(spacing: 6) {
                Text("Speed").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing)
                VJSlider(value: Binding(get: { store.comp.layers.indices.contains(l) ? store.comp.layers[l].speed : 1 },
                                        set: { v in if store.comp.layers.indices.contains(l) { store.comp.layers[l].speed = v } }),
                         range: 0...4, def: 1, path: "L\(l).speed", label: "Layer speed")
            }
            SectionLabel(text: "Blend mode")
            FlowChips {
                ForEach(Array(BlendMode.names.enumerated()), id: \.offset) { i, n in
                    Chip(title: n, on: L.blend == i) { store.comp.layers[l].blend = i }
                }
            }
            SectionLabel(text: "Crossfader side")
            FlowChips {
                Chip(title: "Both", on: L.xf == .both) { store.comp.layers[l].xf = .both }
                Chip(title: "A", on: L.xf == .a) { store.comp.layers[l].xf = .a }
                Chip(title: "B", on: L.xf == .b) { store.comp.layers[l].xf = .b }
            }
            SectionLabel(text: "Audio from")
            FlowChips {
                Chip(title: store.mode == .plugin ? "This channel" : "Audio input", on: L.audioFrom == 0) { store.comp.layers[l].audioFrom = 0 }
                ForEach(1...8, id: \.self) { n in
                    Chip(title: "Send \(n)\(store.sendsLive[n - 1] ? " ●" : "")", on: L.audioFrom == n) { store.comp.layers[l].audioFrom = n }
                        .accessibilityLabel("Vektur VJ Send \(n)\(store.sendsLive[n - 1] ? ", playing" : ", not playing")")
                }
            }
            Text(L.audioFrom == 0
                 ? "The layer reacts to Vektur VJ's own audio. Put a Vektur VJ Send on another channel of your host and choose its number here to make the layer follow that channel."
                 : (store.sendsLive[L.audioFrom - 1]
                    ? "Following Vektur VJ Send \(L.audioFrom) (● = playing). Tempo and beat stay the set's own."
                    : "Vektur VJ Send \(L.audioFrom) is not playing: add the Vektur VJ Send effect to another channel and set it to \(L.audioFrom). Until then the layer stays still."))
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            SectionLabel(text: "Autopilot · next clip every")
            FlowChips {
                ForEach([0, 1, 2, 4, 8], id: \.self) { n in
                    Chip(title: n == 0 ? "Off" : (n == 1 ? "1 bar" : "\(n) bars"), on: L.auto == n) { store.comp.layers[l].auto = n }
                }
            }
        }
    }
}

struct MasterCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        Card(title: "Composition") {
            row("Master") { VJSlider(value: $store.comp.master.opacity, range: 0...1, def: 1, path: "master.opacity", label: "Master") }
            row("Crossfader") { VJSlider(value: $store.comp.xf, range: 0...1, def: 0.5, path: "xf", label: "Crossfader") }
            row("BPM") { VJSlider(value: $store.comp.bpm, range: 60...200, def: 120, path: "bpm", label: "BPM") }
            row("Speed") { VJSlider(value: $store.comp.master.speed, range: 0...4, def: 1, path: "master.speed", label: "Master speed") }
            row("Hue shift") { VJSlider(value: $store.comp.master.hue, range: 0...1, def: 0, path: "master.hue", label: "Hue shift") }
            row("Saturation") { VJSlider(value: $store.comp.master.sat, range: 0...2, def: 1, path: "master.sat", label: "Saturation") }
            SectionLabel(text: "Output resolution")
            FlowChips {
                ForEach(["960x540", "1280x720", "1920x1080", "3840x2160", "1024x1024", "2048x2048", "4096x4096"], id: \.self) { r in
                    Chip(title: r.replacingOccurrences(of: "x", with: "×"), on: store.prefs.outputRes == r) { store.prefs.outputRes = r }
                }
            }
        }
    }
    private func row<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 6) { Text(t).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing); v() }
    }
}

/// Clip launch: when tapped clips and scenes start (quantise) and how a layer blends into its new clip.
struct LaunchCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        Card(title: "Clip launch", width: m.cardW + m.s(40)) {
            SectionLabel(text: "Start on")
            FlowChips {
                ForEach(LaunchSettings.quantOptions.indices, id: \.self) { i in
                    let o = LaunchSettings.quantOptions[i]
                    Chip(title: o.1, on: store.comp.launch.quant == o.0) { store.comp.launch.quant = o.0 }
                }
            }
            SectionLabel(text: "Transition")
            FlowChips {
                ForEach(LaunchSettings.transOptions.indices, id: \.self) { i in
                    let o = LaunchSettings.transOptions[i]
                    Chip(title: o.1, on: store.comp.launch.trans == o.0) { store.comp.launch.trans = o.0 }
                }
            }
            SectionLabel(text: "Style")
            FlowChips {
                ForEach(LaunchSettings.styleNames.indices, id: \.self) { i in Chip(title: LaunchSettings.styleNames[i], on: store.comp.launch.style == i) { store.comp.launch.style = i } }
            }
            Text("Applies to tapped clips and scenes, MIDI and host automation. The scene sequencer always changes on its own bar grid, using the same transition.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
    }
}

struct AudioInputCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        Card(title: "Input", width: m.cardW + m.s(30)) {
            if store.mode == .plugin {
                Text("Audio from the host track — including other AUv3 instruments and effects routed into Vektur VJ — drives every modulated parameter. The sound passes through unchanged.")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            } else {
                FlowChips {
                    ForEach([AudioInputChoice.off, .demo, .mic, .file, .track, .bridge], id: \.self) { c in
                        Chip(title: c.label, on: store.prefs.audioInput == c) { store.chooseInput(c) }
                    }
                }
                if !store.audioStatus.isEmpty { Text(store.audioStatus).font(.system(size: m.s(12))).foregroundStyle(theme.muted) }
            }
            HStack(spacing: 6) {
                Text("Input gain").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing)
                VJSlider(value: $store.prefs.gain, range: 0...4, def: 1, label: "Input gain")
            }
            HStack(spacing: 6) {
                Text("Beat sense").font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(78), alignment: .trailing)
                VJSlider(value: $store.prefs.sensitivity, range: 1.05...2.5, def: 1.35, label: "Beat sensitivity")
            }
        }
    }
}

struct AnalysisCard: View {
    @ObservedObject var meters: LiveMeters
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        Card(title: "Analysis") {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(ModSource.builtIns.filter { $0 != .none }, id: \.self) { s in
                    VStack(spacing: 3) {
                        GeometryReader { g in
                            VStack { Spacer(minLength: 0); Rectangle().fill(theme.accent).frame(height: g.size.height * CGFloat(min(1, meters.features.value(s)))) }
                        }
                        Text(s.label).font(.system(size: m.s(10))).foregroundStyle(theme.muted)
                    }
                }
            }
            .frame(height: m.s(90))
            Canvas { ctx, size in
                let f = meters.features.spectrum
                let w = size.width / CGFloat(f.count)
                for (i, v) in f.enumerated() {
                    let h = size.height * CGFloat(v)
                    ctx.fill(Path(CGRect(x: CGFloat(i) * w, y: size.height - h, width: max(1, w - 1), height: h)), with: .color(theme.accent2))
                }
            }
            .frame(height: m.s(60))
            .background(theme.bg)
            Text(String(format: "%.1f BPM · beat %d", meters.features.bpm, Int(meters.features.beatCount))
                 + (meters.features.pitchHz > 0 ? String(format: " · %.0f Hz", meters.features.pitchHz) : ""))
                .font(.system(size: m.s(12), design: .monospaced)).foregroundStyle(theme.text)
        }
    }
}


/// Font and animation for a text clip.
struct TextStyleCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int, c: Int
    let clip: Clip

    var body: some View {
        Card(title: "Text style", width: m.cardW + m.s(80)) {
            SectionLabel(text: "Font")
            FlowChips {
                ForEach(TextFonts.all, id: \.key) { f in
                    let on = (clip.font ?? "chakra") == f.key
                    Button { set { $0.font = f.key } } label: {
                        Text(f.name).font(Font(MediaManager.ctFont(f.key, size: m.s(14))))
                            .padding(.horizontal, m.s(10)).frame(minHeight: m.s(36))
                            .foregroundStyle(on ? theme.accentText : theme.text)
                            .background(Capsule().fill(on ? theme.accent : Color.clear))
                            .overlay(Capsule().stroke(on ? theme.accent : theme.line))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Font \(f.name)")
                }
                // fonts imported into this set, then the import button
                ForEach(store.comp.fonts) { f in
                    let on = clip.font == f.key
                    Button { set { $0.font = f.key } } label: {
                        Text(f.name).font(Font(MediaManager.ctFont(f.key, size: m.s(14))))
                            .padding(.horizontal, m.s(10)).frame(minHeight: m.s(36))
                            .foregroundStyle(on ? theme.accentText : theme.text)
                            .background(Capsule().fill(on ? theme.accent : Color.clear))
                            .overlay(Capsule().strokeBorder(on ? theme.accent : theme.accent2, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Remove \(f.name) from the set", role: .destructive) { store.removeFont(f.key) } }
                    .accessibilityLabel("Imported font \(f.name)")
                }
                Button { store.pickFontFile = true } label: {
                    Label("Import font…", systemImage: "textformat")
                        .font(.system(size: m.s(13))).padding(.horizontal, m.s(10)).frame(minHeight: m.s(36))
                        .foregroundStyle(theme.text).overlay(Capsule().stroke(theme.line))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Adds a TTF, OTF, WOFF or WOFF2 font to this set")
            }
            if !store.comp.fonts.isEmpty {
                Text("Imported fonts are saved inside the set. Touch and hold one to remove it. Only import fonts you are licensed to use.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            SectionLabel(text: "Animation")
            FlowChips {
                ForEach(Library.textAnims.indices, id: \.self) { i in
                    let a = Library.textAnims[i]
                    Chip(title: a.name, on: (clip.anim ?? "static") == a.key) { set { $0.anim = a.key }; store.restartSelected() }
                }
            }
            if let hint = Library.textAnimHint(clip.anim) {
                Text(hint).font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
        }
    }

    private func set(_ f: (inout Clip) -> Void) {
        guard var cl = store.clip(l, c) else { return }
        f(&cl)
        store.comp.layers[l].clips[c] = cl
    }
}


/// Scratch: the jog wheel folds away behind an arrow (folded by default), leaving Reverse and Restart.
struct ScratchCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @AppStorage("vj.scratchOpen") private var open = false
    var body: some View {
        Card(title: "Scratch", width: m.s(open ? 190 : 118), trailing: AnyView(
            Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: m.s(12), weight: .bold))
                    .frame(width: m.s(32), height: m.s(32)).foregroundStyle(theme.text)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.line))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(open ? "Collapse the scratch wheel" : "Expand the scratch wheel")
        )) {
            if open { JogWheel().frame(maxWidth: .infinity) }
            if open {
                HStack {
                    SmallButton(title: "Reverse") { store.comp.layers[store.sel.l].clips[store.sel.c]?.speed *= -1 }
                    SmallButton(title: "Restart") { store.restartSelected() }
                }
            } else {
                SmallButton(title: "Reverse") { store.comp.layers[store.sel.l].clips[store.sel.c]?.speed *= -1 }
                SmallButton(title: "Restart") { store.restartSelected() }
            }
        }
    }
}
