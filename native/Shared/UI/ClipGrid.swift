import SwiftUI

/// Scenes across the top, layers down the side (highest layer on top), layer
/// controls on the right of each row.
struct ClipGrid: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m

    /// A slot's cell from plain values: cells don't observe the store themselves, and `.equatable()` skips every
    /// cell whose clip, state and thumbnail are unchanged — so a change elsewhere (a slider, the tempo) doesn't
    /// re-build hundreds of cells and their menus, and an open menu isn't rebuilt underneath your finger.
    private func clipCell(_ l: Int, _ c: Int) -> some View {
        let clip = store.clip(l, c)
        let layer = store.comp.layers.indices.contains(l) ? store.comp.layers[l] : nil
        return ClipCell(store: store, l: l, c: c, clip: clip, active: layer?.active == c && clip != nil,
                        selected: store.sel == SlotRef(l: l, c: c), queued: store.queued[l] == c && clip != nil,
                        thumb: clip.flatMap { store.thumbs[$0.id] }, clipboardName: store.clipboard?.name)
            .equatable()
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.mode == .standalone { TrackStrip().frame(height: m.s(96)) }
            GeometryReader { g in
                let gap: CGFloat = 2
                let n = store.sceneCount
                // fit up to 8 scenes in view; more scroll horizontally
                let visible = CGFloat(min(n, 8))
                let cellW = max(m.cellW, (g.size.width - m.stripW - gap * (visible + 2)) / visible)
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: gap) {
                        HStack(alignment: .bottom, spacing: gap) {
                            ForEach(0..<n, id: \.self) { c in SceneHeader(column: c).frame(width: cellW) }
                            // + Scene sits above the Layers column; "Layers" keeps its place underneath it
                            VStack(alignment: .leading, spacing: m.s(2)) {
                                Button { store.addScene() } label: {
                                    Text("+ Scene").font(.system(size: m.s(10), weight: .bold)).lineLimit(1)
                                        .padding(.horizontal, m.s(8)).frame(height: m.s(20))
                                        .foregroundStyle(n >= Composition.maxScenes ? theme.muted : theme.text)
                                        .background(RoundedRectangle(cornerRadius: 4).strokeBorder(theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                                }
                                .buttonStyle(.plain)
                                .disabled(n >= Composition.maxScenes)
                                .accessibilityLabel("Add scene (\(n) of \(Composition.maxScenes))")
                                Text("Layers").font(.system(size: m.s(12))).foregroundStyle(theme.muted)
                            }
                            .padding(.leading, m.s(4))
                            .frame(width: m.stripW, alignment: .leading)
                        }
                        ForEach(Array(store.comp.layers.indices.reversed()), id: \.self) { l in
                            HStack(spacing: gap) {
                                ForEach(0..<n, id: \.self) { c in
                                    clipCell(l, c).frame(width: cellW, height: m.cellH).clipped()
                                }
                                LayerStrip(l: l).frame(width: m.stripW, height: m.cellH)
                            }
                        }
                    }
                    .padding(gap)
                }
            }
            HStack(spacing: m.s(6)) {
                MiniButton(title: "+ Layer") { store.addLayer() }
                MiniButton(title: "− Layer") { store.deleteSelectedLayer() }
                Spacer()
                if store.movingSlot != nil {
                    Text("Tap the slot to move the clip to").font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.accent2)
                    MiniButton(title: "Cancel move") { store.movingSlot = nil }
                } else if !m.narrow {
                    Text("Tap: play · Hold: menu · Hold + drag: move / swap · Hold scene: length & loop").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                }
            }
            .padding(.horizontal, m.s(8)).padding(.vertical, m.s(3))
            .overlay(Rectangle().fill(theme.line).frame(height: 1), alignment: .top)
        }
        .background(theme.panel2)
        .confirmationDialog(dropTitle, isPresented: Binding(get: { store.pendingDrop != nil }, set: { if !$0 { store.pendingDrop = nil } }), titleVisibility: .visible) {
            if let d = store.pendingDrop {
                if store.clip(d.to.l, d.to.c) != nil {
                    Button("Replace “\(store.clip(d.to.l, d.to.c)?.name ?? "")”", role: .destructive) { store.clipDrop(d.from, d.to, .replace) }
                    Button("Swap the two clips") { store.clipDrop(d.from, d.to, .swap) }
                    Button("Copy here (keep the original)") { store.clipDrop(d.from, d.to, .copy) }
                } else {
                    Button("Move here") { store.clipDrop(d.from, d.to, .move) }
                    Button("Copy here") { store.clipDrop(d.from, d.to, .copy) }
                }
                Button("Cancel", role: .cancel) { store.pendingDrop = nil }
            }
        } message: { Text(store.pendingDrop.flatMap { store.clip($0.to.l, $0.to.c) } != nil ? "Replace overwrites the clip there; Swap exchanges the two." : "") }
        .sheet(item: Binding(get: { store.sceneSheet.map { SceneSheetID(index: $0) } }, set: { store.sceneSheet = $0?.index })) { s in
            SceneSheet(index: s.index).environmentObject(store).environment(\.vjTheme, store.theme)
        }
        .sheet(item: $store.motionEditor) { r in
            MotionPathEditor(ref: r).environmentObject(store).environment(\.vjTheme, store.theme)
        }
    }
}

struct SceneSheetID: Identifiable { let index: Int; var id: Int { index } }

extension ClipGrid {
    var dropTitle: String {
        guard let d = store.pendingDrop, let a = store.clip(d.from.l, d.from.c) else { return "Drop" }
        if let b = store.clip(d.to.l, d.to.c) { return "Drop “\(a.name)” on “\(b.name)”" }
        return "Drop “\(a.name)” on an empty slot"
    }
}

/// Makes a clip slot draggable (empty slots aren't).
struct SlotDrag: ViewModifier {
    let enabled: Bool
    let payload: String
    func body(content: Content) -> some View {
        if enabled { content.draggable(payload) } else { content }
    }
}

struct SceneHeader: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let column: Int
    var body: some View {
        let live = store.comp.layers.contains { $0.active == column } &&
            store.comp.layers.allSatisfy { !$0.clips.indices.contains(column) || $0.clips[column] == nil || $0.active == column }
        let playing = store.seqPlaying && store.seqScene == column
        let inLoop = store.isInLoop(column)
        VStack(spacing: 1) {
            Text(store.sceneName(column)).font(.system(size: m.s(12), weight: .bold)).lineLimit(1)
            Text("\(store.sceneBars(column)) bar\(store.sceneBars(column) == 1 ? "" : "s")").font(.system(size: m.s(10))).opacity(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: m.s(40))
        .foregroundStyle(playing || live ? theme.accentText : theme.text)
        .background(RoundedRectangle(cornerRadius: 4).fill(playing ? theme.accent2 : (live ? theme.accent : theme.panel)))
        .overlay(alignment: .bottom) { if inLoop { Rectangle().fill(theme.accent2).frame(height: 3) } }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .contentShape(Rectangle())
        .onTapGesture {
            if store.midiLearn { store.beginLearn("scene:\(column)") } else { store.sceneTapped(column) }
        }
        .onLongPressGesture(minimumDuration: 0.5) { store.sceneSheet = column }
        .accessibilityElement()
        .accessibilityLabel("\(store.sceneName(column)), \(store.sceneBars(column)) bars")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(playing ? "Playing" : (inLoop ? "In loop" : ""))
        .accessibilityAction(named: "Edit scene") { store.sceneSheet = column }
    }
}

struct ClipCell: View, Equatable {
    let store: VJStore   // for actions only (not observed)
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int, c: Int
    let clip: Clip?
    let active: Bool, selected: Bool, queued: Bool
    let thumb: CGImage?
    let clipboardName: String?
    @State private var targeted = false
    @State private var showMenu = false

    nonisolated static func == (a: ClipCell, b: ClipCell) -> Bool {
        a.l == b.l && a.c == b.c && a.active == b.active && a.selected == b.selected && a.queued == b.queued
            && a.thumb === b.thumb && a.clipboardName == b.clipboardName && a.clip == b.clip
    }

    @ViewBuilder private func menu(_ clip: Clip?) -> some View {
        if let clip {
            Section(clip.name) {
                Button { store.select(l, c, tab: .clip); store.flash("Cued") } label: { Label("Cue (preview without playing)", systemImage: "eye") }
                let isActive = active
                Button { store.trigger(l, c); store.select(l, c, tab: .clip) } label: { Label(isActive ? "Play from the start" : "Play", systemImage: "play.fill") }
                Button { store.stopClip(l, c) } label: { Label("Stop", systemImage: "stop.fill") }
                    .disabled(!isActive)
            }
            Button { store.clipCopy(l, c) } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { store.clipCut(l, c) } label: { Label("Cut", systemImage: "scissors") }
            if let cb = clipboardName { Button { store.clipPaste(l, c) } label: { Label("Paste “\(cb)” over this clip", systemImage: "doc.on.clipboard") } }
            Button { store.clipDuplicate(l, c) } label: { Label("Duplicate to next empty slot", systemImage: "plus.square.on.square") }
            Button { store.motionEditor = SlotRef(l: l, c: c) } label: {
                Label(clip.motion?.on == true ? "Motion path… (on)" : "Motion path…", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            }
            Button { store.select(l, c, tab: .clip); store.pickPhotos = true } label: { Label("Replace with a photo or video from Photos…", systemImage: "photo.on.rectangle") }
            Button { store.clipRename(l, c) } label: { Label("Rename…", systemImage: "pencil") }
            Button { store.saveClipToBank(clip) } label: { Label("Save to a bank…", systemImage: "tray.and.arrow.down") }
            Button(role: .destructive) { store.clipDelete(l, c) } label: { Label("Delete", systemImage: "trash") }
        } else {
            if let cb = clipboardName { Button { store.clipPaste(l, c) } label: { Label("Paste “\(cb)”", systemImage: "doc.on.clipboard") } }
            Button { store.select(l, c, tab: .clip); store.library = .sources } label: { Label("Load a source…", systemImage: "sparkles") }
            Button { store.select(l, c, tab: .clip); store.library = .banks } label: { Label("From a bank…", systemImage: "tray.full") }
            Button { store.select(l, c, tab: .clip); store.pickPhotos = true } label: { Label("Photo or video from Photos…", systemImage: "photo.on.rectangle") }
            Button { store.select(l, c, tab: .clip); store.pickBankFiles = true } label: { Label("Import a file (video, image, GIF)…", systemImage: "square.and.arrow.down") }
        }
    }

    /// The clip's name strip under the thumbnail (split out of `body` so the type checker stays fast).
    private func titleBar(_ clip: Clip, active: Bool, selected: Bool) -> some View {
        let label: String = (clip.missing == true ? "⚠ " : "") + clip.name
        let fg: Color = active || selected ? theme.accentText : theme.text
        let bg: Color = active ? theme.accent : (selected ? theme.accent2 : theme.panel)
        return Text(label)
            .font(.system(size: m.s(11)))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: m.s(20), alignment: .leading)
            .foregroundStyle(fg)
            .background(bg)
    }

    // `body` is split into these pieces so the Swift type checker stays within its time limit.
    private func filledCell(_ clip: Clip, active: Bool, selected: Bool, queued: Bool) -> some View {
        return VStack(spacing: 0) {
            // the thumbnail fills the cell without making it wider (a .fill image in a ZStack would size the stack
            // to the image and spill over the next scene's column)
            Color.black
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if let img = thumb {
                        Image(decorative: img, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    } else if clip.kind == .camera {
                        Image(systemName: "camera").foregroundStyle(theme.muted)
                    }
                }
                .clipped()
            titleBar(clip, active: active, selected: selected)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(active ? theme.accent : Color.clear, lineWidth: 2))
        .overlay(RoundedRectangle(cornerRadius: 4).inset(by: 4).stroke(selected ? theme.accent2 : Color.clear, lineWidth: 2))
        .overlay {
            // waiting for a quantised launch (next beat / bar)
            if queued {
                TimelineView(.periodic(from: .now, by: 0.25)) { t in
                    RoundedRectangle(cornerRadius: 4).inset(by: 2)
                        .stroke(theme.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .opacity(Int(t.date.timeIntervalSinceReferenceDate * 4) % 2 == 0 ? 1 : 0.2)
                }
                .allowsHitTesting(false)
                .accessibilityLabel("Starts on the next beat or bar")
            }
        }
        .overlay(alignment: .topTrailing) {
            if active {
                stopButton(clip)
            }
        }
        .onAppear { store.requestThumbnail(clip.id) }
    }

    private func emptyCell(selected: Bool) -> some View {
        return RoundedRectangle(cornerRadius: 4)
            .strokeBorder(theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .overlay(Image(systemName: "plus").foregroundStyle(theme.line))
            .overlay(RoundedRectangle(cornerRadius: 4).inset(by: 3).stroke(selected ? theme.accent2 : Color.clear, lineWidth: 2))
    }

    /// Stop just this clip (its layer goes dark; other layers keep playing).
    private func stopButton(_ clip: Clip) -> some View {
        return Button { store.stopClip(l, c) } label: {
            Image(systemName: "stop.fill").font(.system(size: m.s(11), weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: m.s(30), height: m.s(30))
                .background(Circle().fill(Color.black.opacity(0.7)))
                .overlay(Circle().stroke(theme.accent, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(m.s(3))
        .accessibilityLabel("Stop \(clip.name)")
    }

    var body: some View {
        Group {
            if let clip {
                filledCell(clip, active: active, selected: selected, queued: queued)
            } else {
                emptyCell(selected: selected)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let from = store.movingSlot {   // "Move or swap…": this is where it goes
                store.movingSlot = nil
                if from != SlotRef(l: l, c: c) { store.pendingDrop = SlotDrop(from: from, to: SlotRef(l: l, c: c)) }
                return
            }
            if store.midiLearn { store.beginLearn("trig:\(l):\(c)"); return }
            if clip == nil { store.select(l, c, tab: .clip); store.library = .sources; return }
            store.trigger(l, c)
            store.select(l, c, tab: (store.tab == .audio || store.tab == .master) ? .clip : store.tab)
        }
        // Hold → menu (Copy, Cut, Paste, Delete…). Hold and move → drag onto another slot (Replace / Swap / Copy).
        // A popover rather than a system context menu: no full-screen blur over the live output, nothing rebuilt
        // while it is open, and it scrolls.
        .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 12) { showMenu = true }
        .popover(isPresented: $showMenu) {
            ClipMenuPopover(store: store, l: l, c: c, clip: clip, active: active, clipboardName: clipboardName) { showMenu = false }
                .environment(\.vjTheme, theme)
        }
        .modifier(SlotDrag(enabled: clip != nil, payload: "vjslot:\(l):\(c)"))
        .dropDestination(for: String.self) { items, _ in
            guard let s = items.first, let from = VJStore.slot(fromDragPayload: s), from != SlotRef(l: l, c: c) else { return false }
            store.pendingDrop = SlotDrop(from: from, to: SlotRef(l: l, c: c))
            return true
        } isTargeted: { targeted = $0 }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.accent2, style: StrokeStyle(lineWidth: 3, dash: [6, 3])).opacity(targeted ? 1 : 0))
        .accessibilityElement()
        .accessibilityLabel(clip.map { "Clip \($0.name)" } ?? "Empty slot, scene \(c + 1)")
        .accessibilityHint("Double-tap to play. Use the actions rotor for copy, paste, delete and more.")
        .accessibilityAction(named: "Stop") { store.stopClip(l, c) }
        .accessibilityAction(named: "Copy") { store.clipCopy(l, c) }
        .accessibilityAction(named: "Paste") { store.clipPaste(l, c) }
        .accessibilityAction(named: "Delete") { store.clipDelete(l, c) }
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(active ? "Playing" : "")
    }
}

struct LayerStrip: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let l: Int

    var body: some View {
        if store.comp.layers.indices.contains(l) {
            let L = store.comp.layers[l]
            VStack(spacing: 2) {
                Button { store.sel.l = l; store.tab = .layer } label: {
                    HStack(spacing: 4) {
                        Text(L.name).font(.system(size: m.s(12), weight: .bold)).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(theme.text)
                        if L.audioFrom > 0 {
                            // the layer follows a Vektur VJ Send: its number, lit while that Send is playing
                            Text("S\(L.audioFrom)").font(.system(size: m.s(9), weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 3)
                                .foregroundStyle(store.sendsLive[L.audioFrom - 1] ? theme.accentText : theme.muted)
                                .background(RoundedRectangle(cornerRadius: 3).fill(store.sendsLive[L.audioFrom - 1] ? theme.accent2 : theme.line))
                                .accessibilityLabel("Audio from Send \(L.audioFrom)")
                        }
                    }
                }.buttonStyle(.plain)
                HStack(spacing: 2) {
                    VJSlider(value: store.layerOpacity(l), range: 0...1, def: 1, path: "L\(l).opacity", height: nil, label: "\(L.name) opacity")
                    StripButton(title: "M", on: L.mute, a11y: "Mute") { store.comp.layers[l].mute.toggle() }
                    StripButton(title: "S", on: L.solo, alt: true, a11y: "Solo") { store.comp.layers[l].solo.toggle() }
                }
                HStack(spacing: 2) {
                    StripButton(title: BlendMode.names[min(L.blend, BlendMode.names.count - 1)], a11y: "Blend mode") {
                        store.comp.layers[l].blend = (L.blend + 1) % BlendMode.names.count
                    }
                    StripButton(title: "XF \(L.xf.rawValue)", on: L.xf != .both, a11y: "Crossfader side") { store.comp.layers[l].xf = L.xf.next }
                    StripButton(title: "SEQ", on: L.seq, alt: true, a11y: "Follow scene sequencer") { store.toggleLayerSeq(l) }
                    StripButton(title: "■", a11y: "Stop layer") { store.stopLayer(l) }
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 4).fill(theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(store.sel.l == l ? theme.accent2 : Color.clear, lineWidth: 2))
        }
    }
}

struct StripButton: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    var on = false
    var alt = false
    var a11y: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(11), weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(on ? theme.accentText : theme.text)
                .background(RoundedRectangle(cornerRadius: 3).fill(on ? (alt ? theme.accent2 : theme.accent) : theme.line))
        }
        .buttonStyle(.plain)
        .frame(minWidth: m.s(30))
        .accessibilityLabel(a11y)
    }
}

// MARK: - monitors column

struct MonitorColumn: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let portrait: Bool

    var body: some View {
        Group {
            if portrait {
                HStack(alignment: .top, spacing: m.s(8)) {
                    output.layoutPriority(1)
                    VStack(spacing: m.s(6)) {
                        if m.showCue { cue }
                        controls
                    }
                }
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: m.s(8)) {
                        label("Output"); output
                        if m.showCue { label("Cue"); cue }
                        controls
                    }
                }
            }
        }
        .padding(m.s(8))
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.panel2)
    }

    private func label(_ s: String) -> some View { SectionLabel(text: s) }

    private var output: some View {
        MetalMonitor(kind: .output, main: true)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay { SliceOverlay() }
            .overlay(alignment: .topLeading) {
                Text("LIVE").font(.system(size: m.s(11), weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                    .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 3).fill(theme.accent)).padding(6)
            }
            .overlay(alignment: .bottomTrailing) { FPSLabel(meters: store.meters, perf: store.perf).padding(6) }
            .overlay(alignment: .topTrailing) {
                Button { store.floatingOutput.toggle() } label: {
                    Image(systemName: "rectangle.on.rectangle").font(.system(size: m.s(12), weight: .bold))
                        .frame(width: m.s(32), height: m.s(28)).foregroundStyle(theme.text)
                        .background(RoundedRectangle(cornerRadius: 4).fill(theme.panel.opacity(0.85)))
                }
                .buttonStyle(.plain).padding(4)
                .accessibilityLabel("Floating output window")
            }
            .onTapGesture(count: 2) { store.floatingOutput = true; store.outputFullscreen = true }
            .accessibilityLabel("Live output")
    }

    private var cue: some View {
        MetalMonitor(kind: .cue)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .topLeading) {
                Text("Cue · \(store.selectedClip?.name ?? "empty")").font(.system(size: m.s(11))).lineLimit(1)
                    .padding(.horizontal, 6).padding(.vertical, 2).foregroundStyle(theme.text)
                    .background(RoundedRectangle(cornerRadius: 3).fill(theme.panel2)).padding(6)
            }
            .overlay(alignment: .topTrailing) {
                Button { store.trigger(store.sel.l, store.sel.c) } label: {
                    Text("GO").font(.system(size: m.s(13), weight: .bold)).frame(width: m.s(48), height: m.s(36))
                        .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 4).fill(theme.accent2))
                }.buttonStyle(.plain).padding(6)
            }
    }

    private var controls: some View {
        VStack(spacing: m.s(6)) {
            if !portrait { label("Crossfader") }
            HStack(spacing: 6) {
                Text("A").font(.system(size: m.s(13), weight: .bold)).foregroundStyle(theme.text)
                VJSlider(value: $store.comp.xf, range: 0...1, def: 0.5, path: "xf", height: m.s(25), label: "Crossfader")
                Text("B").font(.system(size: m.s(13), weight: .bold)).foregroundStyle(theme.text)
            }
            if !portrait { label("Master") }
            VJSlider(value: $store.comp.master.opacity, range: 0...1, def: 1, path: "master.opacity", height: m.s(36), label: "Master opacity")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                HoldPad(title: "STROBE", on: store.pads.strobe) { store.pads.strobe = $0 }
                Button { store.pads.freeze.toggle() } label: { padLabel("FREEZE", store.pads.freeze) }.buttonStyle(.plain)
                HoldPad(title: "REVERSE", on: store.pads.reverse) { store.pads.reverse = $0 }
                HoldPad(title: "BLACKOUT", on: store.pads.blackout) { store.pads.blackout = $0 }
                HoldPad(title: "PULSATE", on: store.pads.pulsate) { store.pads.pulsate = $0 }
                HoldPad(title: "WARP", on: store.pads.warp) { store.pads.warp = $0 }
                HoldPad(title: "FISH-EYE", on: store.pads.fisheye) { store.pads.fisheye = $0 }
                HoldPad(title: "EXPLODE", on: store.pads.explode) { store.pads.explode = $0 }
            }
        }
    }

    private func padLabel(_ t: String, _ on: Bool) -> some View {
        Text(t).font(.system(size: m.s(13), weight: .bold))
            .frame(maxWidth: .infinity, minHeight: m.s(portrait ? 44 : 52))
            .foregroundStyle(on ? theme.accentText : theme.text)
            .background(RoundedRectangle(cornerRadius: 5).fill(on ? theme.accent : theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(on ? theme.accent : theme.line))
    }
}

/// Momentary pad: active only while a finger is down (works alongside other touches).
struct HoldPad: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    let on: Bool
    let set: (Bool) -> Void
    var body: some View {
        Text(title).font(.system(size: m.s(13), weight: .bold))
            .frame(maxWidth: .infinity, minHeight: m.s(48))
            .foregroundStyle(on ? theme.accentText : theme.text)
            .background(RoundedRectangle(cornerRadius: 5).fill(on ? theme.accent : theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(on ? theme.accent : theme.line))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !on { set(true) } }.onEnded { _ in set(false) })
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(title), hold")
            .accessibilityAction { set(!on) }
    }
}

struct FPSLabel: View {
    @ObservedObject var meters: LiveMeters
    @ObservedObject var perf: PerfStats
    @Environment(\.vjTheme) var theme
    @State private var open = false
    var body: some View {
        Group {
            if open { PerfPanel(perf: perf) }
            else { Text("\(Int(meters.fps.rounded())) fps").font(.system(size: 10, design: .monospaced)) }
        }
        .padding(.horizontal, 4).padding(.vertical, 1).foregroundStyle(theme.text)
        .background(RoundedRectangle(cornerRadius: 2).fill(theme.panel2.opacity(open ? 0.9 : 1)))
        .contentShape(Rectangle())
        .onTapGesture { open.toggle(); perf.active = open }
        .onDisappear { perf.active = false }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(open ? "Performance panel, tap to close" : "Frame rate, tap for performance details")
    }
}

/// Tap the fps readout to see how hard the iPad is working (for testing; costs nothing while closed).
struct PerfPanel: View {
    @ObservedObject var perf: PerfStats
    var body: some View {
        let s = perf.sample
        VStack(alignment: .leading, spacing: 1) {
            row("fps", String(format: "%.0f", s.fps))
            row("slowest", String(format: "%.1f ms", s.worstMs), warn: s.worstMs > 34)
            row("GPU", String(format: "%.1f ms", s.gpuMs), warn: s.gpuMs > 14)
            row("CPU", String(format: "%.0f%%", s.cpu), warn: s.cpu > 150)
            row("memory", String(format: "%.0f MB", s.memoryMB), warn: s.memoryMB > 1200)
            row("heat", heat(s.thermal), warn: s.thermal == .serious || s.thermal == .critical)
        }
        .font(.system(size: 10, design: .monospaced))
        .padding(.vertical, 2)
    }
    private func row(_ k: String, _ v: String, warn: Bool = false) -> some View {
        HStack(spacing: 6) { Text(k).opacity(0.7); Spacer(minLength: 4); Text(v).foregroundColor(warn ? .orange : nil) }
            .frame(width: 118)
    }
    private func heat(_ t: ProcessInfo.ThermalState) -> String {
        switch t { case .nominal: return "normal"; case .fair: return "warm"; case .serious: return "hot"; case .critical: return "critical"; @unknown default: return "?" }
    }
}


/// A slot's menu (hold a clip): play / stop, copy / cut / paste, move, attach to a drum pad or a synth, motion path,
/// replace, rename, bank, delete. Plain buttons in a scrolling popover.
struct ClipMenuPopover: View {
    let store: VJStore
    let l: Int, c: Int
    let clip: Clip?
    let active: Bool
    let clipboardName: String?
    let done: () -> Void
    @Environment(\.vjTheme) var theme
    @State private var attach: String?   // "pads" / "synths" while that list is open

    private func item(_ title: String, _ icon: String, role: ButtonRole? = nil, disabled: Bool = false, keepOpen: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(role: role) { act(); if !keepOpen { done() } } label: {
            HStack(spacing: 12) {
                Text(title).foregroundStyle(role == .destructive ? Color.red : (disabled ? theme.muted : theme.text))
                Spacer()
                Image(systemName: icon).foregroundStyle(role == .destructive ? Color.red : theme.muted)
            }
            .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(disabled)
    }
    private var line: some View { Rectangle().fill(theme.line).frame(height: 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let clip {
                    Text(clip.name).font(.system(size: 13, weight: .bold)).foregroundStyle(theme.accent).padding(.horizontal, 16).padding(.vertical, 10)
                    item("Cue (preview without playing)", "eye") { store.select(l, c, tab: .clip); store.flash("Cued") }
                    item(active ? "Play from the start" : "Play", "play.fill") { store.trigger(l, c); store.select(l, c, tab: .clip) }
                    item("Stop", "stop.fill", disabled: !active) { store.stopClip(l, c) }
                    line
                    item("Attach to a drum pad…", "square.grid.4x3.fill", keepOpen: true) { attach = attach == "pads" ? nil : "pads" }
                    if attach == "pads" {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                            ForEach(0..<DrumParams.tracks, id: \.self) { t in
                                Button { store.addClipToPad(t, SlotRef(l: l, c: c)); done() } label: {
                                    VStack(spacing: 1) {
                                        Text("\(t + 1)").font(.system(size: 15, weight: .bold))
                                        Text("\(store.comp.drums.padClips[t].clips.count)/16").font(.system(size: 9)).foregroundStyle(theme.muted)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(DrumPanel.laneColors[t % DrumPanel.laneColors.count].opacity(0.35)))
                                    .foregroundStyle(theme.text)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Pad \(t + 1)")
                            }
                        }
                        .padding(.horizontal, 16).padding(.bottom, 8)
                    }
                    item("Clip triggers… (pads, synths, rules)", "bolt.horizontal") { store.showTriggers = true }
                    item("Attach to a synth…", "pianokeys", keepOpen: true) { attach = attach == "synths" ? nil : "synths" }
                    if attach == "synths" {
                        HStack(spacing: 6) {
                            ForEach(0..<VJStore.synthCount, id: \.self) { i in
                                Button { store.addClipToSynth(i, SlotRef(l: l, c: c)); done() } label: {
                                    Text("Synth \(i + 1)").font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2)).foregroundStyle(theme.text)
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16).padding(.bottom, 4)
                        Text("The clip joins the pad's (or synth's) clips and launches when it plays.").font(.system(size: 11)).foregroundStyle(theme.muted).padding(.horizontal, 16).padding(.bottom, 8)
                    }
                    line
                    item("Copy", "doc.on.doc") { store.clipCopy(l, c) }
                    item("Cut", "scissors") { store.clipCut(l, c) }
                    if let cb = clipboardName { item("Paste “\(cb)” over this clip", "doc.on.clipboard") { store.clipPaste(l, c) } }
                    item("Move or swap… (then tap a slot)", "arrow.left.arrow.right") { store.movingSlot = SlotRef(l: l, c: c); store.flash("Tap the slot to move “\(clip.name)” to") }
                    item("Duplicate to next empty slot", "plus.square.on.square") { store.clipDuplicate(l, c) }
                    line
                    item(clip.motion?.on == true ? "Motion path… (on)" : "Motion path…", "point.topleft.down.to.point.bottomright.curvepath") { store.motionEditor = SlotRef(l: l, c: c) }
                    item("Replace with a photo or video from Photos…", "photo.on.rectangle") { store.select(l, c, tab: .clip); store.pickPhotos = true }
                    item("Rename…", "pencil") { store.clipRename(l, c) }
                    item("Save to a bank…", "tray.and.arrow.down") { store.saveClipToBank(clip) }
                    line
                    item("Delete", "trash", role: .destructive) { store.clipDelete(l, c) }
                } else {
                    if let cb = clipboardName { item("Paste “\(cb)”", "doc.on.clipboard") { store.clipPaste(l, c) } }
                    item("Load a source…", "sparkles") { store.select(l, c, tab: .clip); store.library = .sources }
                    item("From a bank…", "tray.full") { store.select(l, c, tab: .clip); store.library = .banks }
                    item("Photo or video from Photos…", "photo.on.rectangle") { store.select(l, c, tab: .clip); store.pickPhotos = true }
                    item("Import a file (video, image, GIF)…", "square.and.arrow.down") { store.select(l, c, tab: .clip); store.pickBankFiles = true }
                }
            }
            .padding(.bottom, 8)
        }
        .frame(width: 330)
        .frame(minHeight: 200, idealHeight: clip == nil ? 260 : 620, maxHeight: 720)
        .background(theme.panel)
    }
}
