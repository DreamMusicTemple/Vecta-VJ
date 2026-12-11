import SwiftUI
import UniformTypeIdentifiers

/// The MPC page of the drum machine: 16 pads (the same 16 sounds as the sequencer's lanes), the selected pad's sample
/// in a waveform editor (start / end, transient markers, playhead), its sound, play mode, envelope and effects, the
/// sample library, GENERATE, slicing a break onto the pads, and what the pad does to the visuals.
struct MPCPage: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let live: DrumLive
    @Binding var pad: Int
    @State private var showLibrary = false
    @State private var showGenerate = false
    @State private var pickFile = false
    @State private var sens: Float = 0.5
    @State private var sliceFrom = 0

    private var d: DrumState { store.comp.drums }
    private var k: String { "t\(pad + 1)" }
    private var col: Color { DrumPanel.laneColors[pad] }
    private var sampled: Bool { d.smp[pad] != nil }
    private func padName(_ t: Int) -> String {
        if let n = store.drumSampleName(t) {
            let a = d.value("t\(t + 1).sstart"), b = d.value("t\(t + 1).send")
            return a > 0.001 || b < 0.999 ? "\(n) ✂︎" : n
        }
        return DrumPanel.modelShort[min(7, max(0, Int(d.value("t\(t + 1).model").rounded())))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: m.s(10)) {
            WaveformEditor(pad: pad, color: col)
                .frame(height: m.s(150))
            // side by side when the window is wide enough; in a narrow window the settings go under the pads
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: m.s(12)) {
                    padGrid.frame(width: min(m.s(470), 470))
                    settings.frame(minWidth: 400, maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: m.s(12)) {
                    padGrid.frame(maxWidth: min(m.s(470), 470))
                    settings.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .sheet(isPresented: $showLibrary) { SampleLibrarySheet(pad: pad).environmentObject(store).environment(\.vjTheme, store.theme) }
        .sheet(isPresented: $showGenerate) { SoundGenSheet(pad: pad).environmentObject(store).environment(\.vjTheme, store.theme) }
        .fileImporter(isPresented: $pickFile, allowedContentTypes: SampleTools.importTypes.compactMap { UTType(filenameExtension: $0) }, allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importDrumSample(pad, from: u) }
        }
    }

    // MARK: pads (MPC layout: 13–16 on top, 1–4 at the bottom)

    private var padGrid: some View {
        VStack(spacing: m.s(8)) {
            ForEach((0..<4).reversed(), id: \.self) { row in
                HStack(spacing: m.s(8)) {
                    ForEach(0..<4, id: \.self) { c in
                        let t = row * 4 + c
                        PulsePad(live: live, track: t, name: padName(t), color: DrumPanel.laneColors[t], selected: t == pad, hit: { vel in
                            store.drumHit(t, velocity: vel); if pad != t { pad = t }
                        }, release: { store.drumRelease(t) })
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(alignment: .topTrailing) {
                            let n = d.padClips[t].clips.count
                            if n > 0 && d.padClips[t].play != "off" {
                                Text("\(n)▶︎").font(.system(size: m.s(10), weight: .black)).foregroundStyle(Color.black)
                                    .padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(DrumPanel.laneColors[t])).padding(6)
                                    .accessibilityLabel("\(n) clips")
                            }
                        }
                        .modifier(PadClipDrop(pad: t) { pad = t })
                        .contextMenu {
                            Button { pad = t; showLibrary = true } label: { Label("Sample library…", systemImage: "books.vertical") }
                            Button { pad = t; pickFile = true } label: { Label("Import a sound file…", systemImage: "square.and.arrow.down") }
                            Button { pad = t; showGenerate = true } label: { Label("Generate a sound…", systemImage: "wand.and.stars") }
                            if store.drumSampleName(t) != nil {
                                Button(role: .destructive) { store.removeDrumSample(t) } label: { Label("Remove the sample", systemImage: "trash") }
                            }
                        }
                    }
                }
            }
            Text("Higher on a pad plays harder; hold a pad for its menu. With REC lit while the pattern plays, hits are written into the sequencer. Several pads can be played at once.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: the selected pad

    private var settings: some View {
        VStack(alignment: .leading, spacing: m.s(10)) {
            HStack(spacing: m.s(6)) {
                Text("PAD \(pad + 1)").font(.system(size: m.s(15), weight: .black)).kerning(2).foregroundStyle(col)
                Text(padName(pad)).font(.system(size: m.s(13), weight: .semibold)).foregroundStyle(theme.text).lineLimit(1)
                Spacer(minLength: 4)
                Text("NOTE \(noteName(pad))").font(.system(size: m.s(10), weight: .bold, design: .monospaced)).foregroundStyle(theme.muted)
            }
            FlowChips {
                Chip(title: "Library…") { showLibrary = true }
                Chip(title: "Import…") { pickFile = true }
                Chip(title: "Generate…") { showGenerate = true }
                if sampled { Chip(title: "Remove sample") { store.removeDrumSample(pad) } }
            }
            if !sampled {
                Text("This pad plays a drum model. Pick one, or give it a sample.").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                FlowChips {
                    ForEach(0..<8, id: \.self) { i in
                        Chip(title: DrumPanel.modelShort[i], on: Int(d.value(k + ".model").rounded()) == i) { store.setDrum(k + ".model", Float(i)) }
                    }
                }
                bars([".tune", ".decay", ".tone", ".snap", ".level", ".pan"], ["Tune", "Decay", "Tone", "Snap", "Level", "Pan"])
            } else {
                group("PLAY") {
                    FlowChips {
                        ForEach(DrumParams.sampleModes.indices, id: \.self) { i in
                            Chip(title: DrumParams.sampleModes[i], on: Int(d.value(k + ".smode").rounded()) == i) { store.setDrum(k + ".smode", Float(i)) }
                        }
                        Chip(title: "Reverse", on: d.value(k + ".srev") > 0.5) { store.setDrum(k + ".srev", d.value(k + ".srev") > 0.5 ? 0 : 1) }
                        Menu {
                            Button("No group") { store.setDrum(k + ".choke", 0) }
                            ForEach(1...8, id: \.self) { g in Button("Group \(g)") { store.setDrum(k + ".choke", Float(g)) } }
                        } label: {
                            let g = Int(d.value(k + ".choke").rounded())
                            Text(g == 0 ? "Mute group: none" : "Mute group \(g)").font(.system(size: m.s(12), weight: .semibold))
                        }
                    }
                    Text(modeHint).font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                }
                group("SOUND") { bars([".tune", ".sfine", ".level", ".pan", ".tone", ".decay"], ["Tune", "Fine", "Level", "Pan", "Tone (low-pass)", "Drum decay"]) }
                group("ENVELOPE (ADSR)") { bars([".satt", ".sdec", ".ssus", ".srel"], ["Attack", "Decay", "Sustain", "Release"]) }
                group("EDIT") {
                    FlowChips {
                        Chip(title: "Normalise") { store.normaliseDrumSample(pad) }
                        Chip(title: "Crop to start…end") { store.cropDrumSample(pad) }
                        Chip(title: "Reset start / end") { store.setDrum(k + ".sstart", 0); store.setDrum(k + ".send", 1) }
                    }
                }
                group("TRANSIENTS & SLICES") {
                    HStack(spacing: m.s(8)) {
                        Text("Sensitivity").font(.system(size: m.s(12))).foregroundStyle(theme.muted)
                        VJSlider(value: $sens, range: 0...1, def: 0.5, height: m.s(28), label: "Transient sensitivity")
                    }
                    FlowChips {
                        Chip(title: "Detect hits") { store.detectTransients(pad, sensitivity: sens) }
                        Menu {
                            ForEach(0..<DrumParams.tracks, id: \.self) { p in Button("Pads \(p + 1)…\(min(16, p + max(1, store.drumMarks(pad).count)))") { sliceFrom = p; store.sliceToPads(pad, firstPad: p) } }
                        } label: { Text("Slice to pads →").font(.system(size: m.s(12), weight: .semibold)) }
                        Chip(title: "Clear markers") { store.setDrumMarks(pad, []) }
                    }
                    Text("\(store.drumMarks(pad).count) markers. In the waveform: drag a marker to move it, double-tap to add one, touch and hold one to delete it. Slicing puts each part (marker to marker) on its own pad, starting from the pad you choose.")
                        .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            group("EFFECTS") { bars([".dly", ".rev", ".bits", ".rate"], ["Delay send", "Reverb send", "Bits", "Rate"]) }
            group("VISUALS") { padClipEditor }
        }
    }

    private var modeHint: String {
        switch Int(d.value(k + ".smode").rounded()) {
        case 1: return "Loop: repeats start…end while the pad is held (a sequencer step holds it for the step's length), then releases."
        case 2: return "Ping-pong: plays start…end forwards and backwards while held."
        case 3: return "Hold: plays once, but stops (with its release) when you let go."
        default: return "One shot: plays start…end to the end, however briefly you tap."
        }
    }
    private func noteName(_ t: Int) -> String {
        let n = d.value("dr.map") >= 0.5 ? 36 + t : DrumParams.notes[t]
        return "\(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][n % 12])\(n / 12 - 2) (\(n))"
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: m.s(6)) {
            Text(title).font(.system(size: m.s(10), weight: .heavy)).kerning(1.6).foregroundStyle(theme.muted)
            c()
        }
        .padding(m.s(10)).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.panel))
    }
    private func bars(_ keys: [String], _ names: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(150)), spacing: m.s(10))], alignment: .leading, spacing: m.s(8)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { i, key in
                if let p = DrumParams.byKey[k + key] {
                    PulseBar(title: names[i], text: DrumParams.format(p, d.value(p.key)), tint: col, path: "drums:" + p.key,
                             value: Binding(get: { DrumParams.norm(p, d.value(p.key)) }, set: { store.setDrum(p.key, DrumParams.denorm(p, $0)) }),
                             def: DrumParams.norm(p, p.def))
                }
            }
        }
    }

    // MARK: pad → clips

    private var padClipEditor: some View {
        let pc = d.padClips[pad]
        let layers = store.comp.layers
        return VStack(alignment: .leading, spacing: m.s(6)) {
            Text("Drag clips from the grid onto any pad (up to 16 per pad). When the pad plays — touch, MIDI or the sequencer — one of them is launched by the rule below.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            if !pc.usesLayer {
                if pc.clips.isEmpty {
                    Text("No clips on this pad yet.").font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.muted)
                } else {
                    FlowChips {
                        ForEach(Array(pc.clips.enumerated()), id: \.offset) { i, r in
                            Button { store.removeClipFromPad(pad, at: i) } label: {
                                HStack(spacing: 4) {
                                    Text("\(i + 1)").font(.system(size: m.s(10), weight: .bold, design: .monospaced)).foregroundStyle(theme.muted)
                                    Text(store.clip(r.l, r.c)?.name ?? "missing").font(.system(size: m.s(12), weight: .semibold)).lineLimit(1)
                                    Image(systemName: "xmark").font(.system(size: m.s(9), weight: .bold)).foregroundStyle(theme.muted)
                                }
                                .padding(.horizontal, m.s(8)).frame(minHeight: m.s(32))
                                .foregroundStyle(theme.text)
                                .background(Capsule().fill(theme.panel2)).overlay(Capsule().stroke(col.opacity(0.7)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clip \(i + 1), \(store.clip(r.l, r.c)?.name ?? "missing"). Tap to remove it from the pad")
                        }
                    }
                }
                if let sel = store.selectedClip, store.clip(store.sel.l, store.sel.c) != nil {
                    Chip(title: "Add the selected clip (“\(sel.name)”)") { store.addClipToPad(pad, store.sel) }
                }
            }
            Text("WHICH CLIP").font(.system(size: m.s(9), weight: .heavy)).kerning(1.2).foregroundStyle(theme.muted)
            FlowChips {
                ForEach(PadClip.picks, id: \.0) { p in
                    Chip(title: p.1, on: pc.pick == p.0) { var n = pc; n.pick = p.0; if n.play == "off" { n.play = "launch" }; store.setPadClip(pad, n) }
                }
            }
            if pc.usesLayer {
                Menu {
                    ForEach(layers.indices, id: \.self) { l in Button("Layer \(l + 1) · \(layers[l].name)") { var n = pc; n.layer = l; store.setPadClip(pad, n) } }
                } label: { Text("Layer \(pc.layer + 1)").font(.system(size: m.s(13), weight: .semibold)) }
            }
            Text("HOW IT PLAYS").font(.system(size: m.s(9), weight: .heavy)).kerning(1.2).foregroundStyle(theme.muted)
            FlowChips {
                ForEach(PadClip.plays, id: \.0) { p in
                    Chip(title: p.1, on: pc.play == p.0) { var n = pc; n.play = p.0; store.setPadClip(pad, n) }
                }
            }
            Text(clipHint(pc)).font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func clipHint(_ pc: PadClip) -> String {
        let pick: String
        switch pc.pick {
        case "random": pick = "Each hit picks one of the pad's clips at random."
        case "shuffle": pick = "Each hit picks a random clip, and every clip plays once before any repeats."
        case "velocity": pick = "Soft hits play the first clips in the list, hard hits the last (the list is split evenly across velocity)."
        case "all": pick = "Each hit launches every clip on the pad at once (clips on the same layer replace each other)."
        case "layerRandom": pick = "Each hit starts a different random clip of the layer."
        case "layerNext": pick = "Each hit starts the layer's next clip, round and round."
        default: pick = "Each hit plays the next clip in the list, round and round."
        }
        switch pc.play {
        case "oneshot": return pick + " The clip stops when the pad's sound ends."
        case "hold": return pick + " The clip plays while you hold the pad on the screen (from MIDI or the sequencer it just starts)."
        case "launch": return pick + " The clip starts from the beginning and keeps playing."
        default: return "Off: the pad doesn't touch the visuals."
        }
    }
}

/// The selected pad's sample: waveform, the start…end region (drag the handles), transient markers and the playhead.
struct WaveformEditor: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let pad: Int
    let color: Color
    @State private var dragMark: Int?
    private static var peakCache: [String: [(Float, Float)]] = [:]

    private var k: String { "t\(pad + 1)" }
    private func peaks() -> [(Float, Float)]? {
        guard let f = store.drumSampleFile(pad) else { return nil }
        if let p = Self.peakCache[f.key] { return p }
        guard let mono = DrumSampleDecoder.mono(for: f) else { return nil }
        let p = SampleTools.peaks(mono.frames, bins: 720)
        if Self.peakCache.count >= 48 { Self.peakCache.removeAll() }   // bounded: a few KB per sample
        Self.peakCache[f.key] = p
        return p
    }

    var body: some View {
        let d = store.comp.drums, a = CGFloat(d.value(k + ".sstart")), b = CGFloat(d.value(k + ".send"))
        let marks = store.drumMarks(pad), pk = peaks()
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(theme.panel)
                if let pk {
                    Canvas { ctx, size in
                        // outside the region dimmed
                        ctx.fill(Path(CGRect(x: 0, y: 0, width: a * size.width, height: size.height)), with: .color(Color.black.opacity(0.35)))
                        ctx.fill(Path(CGRect(x: b * size.width, y: 0, width: (1 - b) * size.width, height: size.height)), with: .color(Color.black.opacity(0.35)))
                        let mid = size.height / 2, n = CGFloat(pk.count)
                        var path = Path()
                        for (i, p) in pk.enumerated() {
                            let x = CGFloat(i) / n * size.width
                            path.move(to: CGPoint(x: x, y: mid - CGFloat(p.1) * mid * 0.92)); path.addLine(to: CGPoint(x: x, y: mid - CGFloat(p.0) * mid * 0.92))
                        }
                        ctx.stroke(path, with: .color(color.opacity(0.9)), lineWidth: max(1, size.width / n))
                        for mk in marks {
                            var l = Path(); l.move(to: CGPoint(x: CGFloat(mk) * size.width, y: 0)); l.addLine(to: CGPoint(x: CGFloat(mk) * size.width, y: size.height))
                            ctx.stroke(l, with: .color(theme.text.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                    }
                    .allowsHitTesting(false)
                    PadPlayhead(pad: pad, color: color).allowsHitTesting(false)
                    // markers (drag to move, hold to delete) and the start / end handles
                    ForEach(Array(marks.enumerated()), id: \.offset) { i, mk in
                        Rectangle().fill(Color.clear).frame(width: 28, height: h).contentShape(Rectangle())
                            .position(x: CGFloat(mk) * w, y: h / 2)
                            .gesture(DragGesture(minimumDistance: 2).onChanged { v in
                                var ms = marks; ms[i] = Float(min(max(v.location.x / w, 0), 1)); store.setDrumMarks(pad, ms)
                            })
                            .onLongPressGesture(minimumDuration: 0.45) { var ms = marks; ms.remove(at: i); store.setDrumMarks(pad, ms) }
                            .accessibilityLabel("Marker \(i + 1)")
                    }
                    handle(at: a, w: w, h: h, label: "S") { x in store.setDrum(k + ".sstart", Float(min(x, b - 0.002))) }
                    handle(at: b, w: w, h: h, label: "E") { x in store.setDrum(k + ".send", Float(max(x, a + 0.002))) }
                } else {
                    Text(store.drumSampleName(pad) == nil ? "Pad \(pad + 1) plays a drum model: give it a sample (Library, Import or Generate) to edit it here." : "Reading the sample…")
                        .font(.system(size: m.s(13))).foregroundStyle(theme.muted).padding(m.s(14))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { loc in
                guard pk != nil else { return }
                store.setDrumMarks(pad, marks + [Float(loc.x / w)])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Waveform of pad \(pad + 1)")
    }

    private func handle(at x: CGFloat, w: CGFloat, h: CGFloat, label: String, _ set: @escaping (CGFloat) -> Void) -> some View {
        ZStack(alignment: .top) {
            Rectangle().fill(color).frame(width: 2, height: h)
            Text(label).font(.system(size: 10, weight: .black)).foregroundStyle(Color.black)
                .frame(width: 20, height: 18).background(RoundedRectangle(cornerRadius: 4).fill(color))
        }
        .frame(width: 36, height: h).contentShape(Rectangle())
        .position(x: x * w, y: h / 2)
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in set(min(max(v.location.x / w, 0), 1)) })
        .accessibilityLabel(label == "S" ? "Start" : "End")
        .accessibilityValue("\(Int(x * 100)) percent")
        .accessibilityAdjustableAction { dir in set(min(max(x + (dir == .increment ? 0.01 : -0.01), 0), 1)) }
    }
}

/// Where the pad's sample is playing (polled 30 times a second, only while the MPC page is on screen).
private struct PadPlayhead: View {
    @EnvironmentObject var store: VJStore
    let pad: Int
    let color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
            let pos = store.spectra.samplePositions()
            Canvas { ctx, size in
                guard pos.indices.contains(pad), pos[pad] >= 0 else { return }
                let x = CGFloat(pos[pad]) * size.width
                var l = Path(); l.move(to: CGPoint(x: x, y: 0)); l.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(l, with: .color(.white), lineWidth: 2)
                ctx.stroke(l, with: .color(color), lineWidth: 1)
            }
        }
    }
}

/// A pad that accepts clips dragged from the grid (they join its clip list).
struct PadClipDrop: ViewModifier {
    @EnvironmentObject var store: VJStore
    let pad: Int
    var onDrop: () -> Void = {}
    @State private var targeted = false
    func body(content: Content) -> some View {
        content
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, let ref = VJStore.slot(fromDragPayload: s) else { return false }
                store.addClipToPad(pad, ref); onDrop()
                return true
            } isTargeted: { targeted = $0 }
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white, style: StrokeStyle(lineWidth: 3, dash: [6, 3])).opacity(targeted ? 1 : 0))
    }
}
