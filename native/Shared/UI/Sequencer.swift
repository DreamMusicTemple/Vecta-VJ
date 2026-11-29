import SwiftUI
import UniformTypeIdentifiers

// MARK: - Master Scenes Play (top bar)

/// Tap: play / stop the scenes in order. Hold: toggle looping (loop end → loop start).
struct SeqPlayButton: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var held = false

    var body: some View {
        let on = store.seqPlaying
        HStack(spacing: m.s(5)) {
            Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: m.s(13)))
            Text(on ? "STOP · \(store.seqStatus)" : store.seqStatus).font(.system(size: m.s(12), weight: .semibold, design: .monospaced)).lineLimit(1)
                .frame(minWidth: m.narrow ? m.s(56) : m.s(92), alignment: .leading)
            if store.comp.seq.loop { Image(systemName: "repeat").font(.system(size: m.s(12))) }
        }
        .padding(.horizontal, m.s(10)).frame(height: m.s(40))
        .foregroundStyle(on ? theme.accentText : theme.text)
        .background(RoundedRectangle(cornerRadius: 4).fill(on ? theme.accent : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(store.comp.seq.loop ? theme.accent2 : (on ? theme.accent : theme.line), lineWidth: store.comp.seq.loop ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture { if store.midiLearn { store.beginLearn("seq.play") } else { store.seqToggle() } }
        .onLongPressGesture(minimumDuration: 0.5) { store.toggleSeqLoop() }
        .accessibilityElement()
        .accessibilityLabel(on ? "Stop scenes" : "Play scenes")
        .accessibilityValue(store.seqStatus)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Toggle loop") { store.toggleSeqLoop() }
    }
}

// MARK: - Track timeline

/// Imported song: waveform, bar grid, scene blocks (top band), loop region, playhead.
/// Tap = seek (snapped to the beat) · drag = set a loop (snapped to bars) ·
/// tap a scene block = loop that scene · double-tap = loop off.
struct TrackStrip: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var dragStart: (x: CGFloat, t: Double, band: Bool)?
    @State private var dragging = false
    @State private var lastTap = Date.distantPast

    var body: some View {
        VStack(spacing: m.s(4)) {
            HStack(spacing: m.s(6)) {
                SmallButton(title: store.track.playing ? "❚❚" : "▶", on: store.track.playing, a11y: store.track.playing ? "Pause track" : "Play track") { store.trackToggle() }
                SmallButton(title: "■", a11y: "Stop track") { store.trackStop() }
                SmallButton(title: "Track…", a11y: store.track.loaded ? "Replace track" : "Load track") { store.pickTrackFile = true }
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.track.loaded ? store.track.name : "No track loaded").font(.system(size: m.s(12), weight: .bold)).lineLimit(1)
                    Text(info).font(.system(size: m.s(10))).foregroundStyle(theme.muted).lineLimit(1)
                }
                .foregroundStyle(theme.text)
                Spacer(minLength: 4)
                if store.track.loaded {
                    SmallButton(title: "÷2", a11y: "Halve tempo") { store.scaleTrackTempo(0.5) }
                    SmallButton(title: "×2", a11y: "Double tempo") { store.scaleTrackTempo(2) }
                    if !m.narrow {
                        SmallButton(title: "◂", a11y: "Downbeat earlier") { store.nudgeTrackDownbeat(-1) }
                        SmallButton(title: "▸", a11y: "Downbeat later") { store.nudgeTrackDownbeat(1) }
                    }
                    SmallButton(title: "⟲ " + store.trackLoopLabel, on: store.comp.trackLoop.mode != .once, a11y: "Track loop and options") { store.trackSheet = true }
                    SmallButton(title: "Fit scenes", a11y: "Fit scenes to the track") { store.fitScenesToTrack() }
                }
            }
            GeometryReader { g in
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !store.track.playing)) { _ in
                    Canvas { ctx, size in draw(ctx, size) }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in changed(v, width: g.size.width) }.onEnded { v in ended(v) })
                .accessibilityLabel("Track timeline")
                .accessibilityHint("Tap to seek, drag to loop a section")
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .padding(.horizontal, m.s(8)).padding(.vertical, m.s(4))
        .background(theme.panel)
    }

    private var info: String {
        let t = store.track
        if !t.loaded { return "Load a song to sync scenes, loop sections and detect tempo" }
        if t.detecting { return "detecting tempo…" }
        return "\(t.bpm.formatted(.number.precision(.fractionLength(0...1)))) BPM · \(Int(min(1, t.confidence / 4) * 100))% · \(fmt(t.duration))"
    }
    private func fmt(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }

    private let band: CGFloat = 14

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let W = size.width, H = size.height
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.bg))
        let t = store.track
        guard t.loaded, t.duration > 0 else {
            ctx.draw(Text("Tap “Track…” to load a song. Scenes appear here as blocks of bars.").font(.system(size: 12)).foregroundColor(theme.muted),
                     at: CGPoint(x: 10, y: H / 2), anchor: .leading)
            return
        }
        let D = t.duration
        func tx(_ s: Double) -> CGFloat { CGFloat(s / D) * W }
        // scene blocks (repeat per the loop setting once the scenes run out)
        let total = store.sceneStartBeat(store.sceneCount)
        var beat = 0.0, guardN = 0
        if store.comp.trackLoop.mode == .scenes {
            // only the synced section: the looping scenes drawn over the track bars they're locked to
            let T = store.comp.trackLoop
            for k in T.from...max(T.from, T.to) {
                let a = tx(store.sceneBeatToSec(store.sceneStartBeat(k))), b = tx(store.sceneBeatToSec(store.sceneStartBeat(k + 1)))
                ctx.fill(Path(CGRect(x: a, y: 0, width: max(1, b - a - 1), height: band)),
                         with: .color((k % 2 == 1 ? theme.accent2 : theme.accent).opacity(store.seqPlaying && k == store.seqScene ? 1 : 0.75)))
                if b - a > 26 { ctx.draw(Text("S\(k + 1)").font(.system(size: 10, weight: .bold)).foregroundColor(theme.accentText), at: CGPoint(x: a + 3, y: band / 2), anchor: .leading) }
            }
            guardN = 4000
        }
        while t.beatToSec(beat) < D && guardN < 4000 {
            guardN += 1
            let k = store.sceneAtBeat(beat)
            let len = Double(store.sceneBars(k) * 4)
            var end = store.sceneStartBeat(k + 1)
            if store.comp.seq.loop && beat >= total { end = beat + len - (beat - store.sceneStartBeat(k)).truncatingRemainder(dividingBy: len) }
            if end <= beat { end = beat + len }
            let past = !store.comp.seq.loop && beat >= total
            let a = tx(t.beatToSec(beat)), b = tx(t.beatToSec(end))
            let col = past ? theme.line : (k % 2 == 1 ? theme.accent2 : theme.accent)
            let alpha = past ? 0.5 : (store.seqPlaying && k == store.seqScene ? 1 : 0.75)
            ctx.fill(Path(CGRect(x: a, y: 0, width: max(1, b - a - 1), height: band)), with: .color(col.opacity(alpha)))
            if b - a > 26 {
                ctx.draw(Text("S\(k + 1)").font(.system(size: 10, weight: .bold)).foregroundColor(theme.accentText), at: CGPoint(x: a + 3, y: band / 2), anchor: .leading)
            }
            beat = past ? .infinity : end
        }
        // bar grid
        let pxPerBar = tx(t.beatToSec(4)) - tx(t.beatToSec(0))
        if pxPerBar > 3 {
            var bar = 0
            while t.beatToSec(Double(bar * 4)) < D && bar < 10_000 {
                let x = tx(t.beatToSec(Double(bar * 4)))
                ctx.fill(Path(CGRect(x: x, y: band, width: 1, height: H - band)), with: .color(theme.line.opacity(bar % 4 == 0 ? 0.9 : 0.35)))
                bar += 1
            }
        }
        // waveform
        let mid = band + (H - band) / 2, amp = (H - band) / 2 - 2
        if !t.peaks.isEmpty {
            var p = Path()
            let n = Int(W)
            for i in 0..<max(1, n) {
                let v = CGFloat(t.peaks[min(t.peaks.count - 1, i * t.peaks.count / max(1, n))])
                p.addRect(CGRect(x: CGFloat(i), y: mid - v * amp, width: 1, height: max(1, v * amp * 2)))
            }
            ctx.fill(p, with: .color(theme.muted))
        }
        // loop region + playhead
        if t.loop.on {
            let a = tx(t.loop.a), b = tx(t.loop.b)
            ctx.fill(Path(CGRect(x: a, y: band, width: b - a, height: H - band)), with: .color(theme.accent.opacity(0.22)))
            ctx.fill(Path(CGRect(x: a, y: band, width: 2, height: H - band)), with: .color(theme.accent))
            ctx.fill(Path(CGRect(x: b - 2, y: band, width: 2, height: H - band)), with: .color(theme.accent))
        }
        ctx.fill(Path(CGRect(x: tx(store.trackPosition) - 1, y: 0, width: 2, height: H)), with: .color(theme.text))
    }

    private func timeAt(_ x: CGFloat, width: CGFloat) -> Double { min(max(Double(x / max(1, width)) * store.track.duration, 0), store.track.duration) }

    private func changed(_ v: DragGesture.Value, width: CGFloat) {
        guard store.track.loaded else { return }
        if dragStart == nil { dragStart = (v.startLocation.x, timeAt(v.startLocation.x, width: width), v.startLocation.y < band) }
        guard let d = dragStart, !d.band, abs(v.location.x - d.x) > 8 else { return }
        dragging = true
        let t = timeAt(v.location.x, width: width)
        store.track.loop = TrackLoop(on: true, a: store.snapToBar(min(d.t, t)), b: store.snapToBar(max(d.t, t)))
    }

    private func ended(_ v: DragGesture.Value) {
        defer { dragStart = nil; dragging = false }
        guard store.track.loaded else { store.pickTrackFile = true; return }
        guard let d = dragStart else { return }
        if d.band {
            let k = store.sceneAtBeat(store.track.secToBeat(d.t) + store.trackShift)
            store.sel.c = k
            store.loopScenesOnTrack(k, k)
            return
        }
        if dragging {
            let L = store.track.loop
            if L.b - L.a >= 0.1 { store.comp.trackLoop.mode = .section; store.comp.trackLoop.a = L.a; store.comp.trackLoop.b = L.b } else { store.comp.trackLoop.mode = .all }
            store.applyTrackLoop(seek: false)
            store.flash(store.trackLoopLabel)
            return
        }
        let now = Date()
        if now.timeIntervalSince(lastTap) < 0.3 { store.setTrackLoopMode(.all); store.flash("Whole track") }
        else { store.trackSeek(store.snapToBeat(d.t)) }
        lastTap = now
    }
}

// MARK: - Scene sheet (hold a scene header)

struct SceneSheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) var dismiss
    let index: Int
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                if store.comp.scenes.indices.contains(index) {
                    Section("Name") {
                        TextField("Scene name (optional)", text: Binding(get: { store.comp.scenes[index].name }, set: { store.setSceneName(index, $0) })).typingField()
                    }
                    Section {
                        chips([1, 2, 4, 8, 16, 32, 64].map { n in ("\(n) bar\(n == 1 ? "" : "s")", store.sceneBars(index) == n, { store.setSceneBars(index, n) }) })
                        Stepper("Custom: \(store.sceneBars(index)) bars", value: Binding(get: { store.sceneBars(index) }, set: { store.setSceneBars(index, $0) }), in: 1...256)
                    } header: { Text("Length") } footer: {
                        Text("Starts at bar \(Int(store.sceneStartBeat(index) / 4) + 1)" + (store.track.loaded ? " · \(fmt(store.track.beatToSec(store.sceneStartBeat(index)))) in “\(store.track.name)”" : ""))
                    }
                    Section("Playback") {
                        Button("▶ Play scenes from here") { store.seqPlay(from: index); dismiss() }
                        Button("■ Stop") { store.seqStop() }
                            .disabled(!store.seqPlaying)
                            .accessibilityLabel("Stop the scenes")
                        Button("Trigger now") { store.triggerScene(index) }
                    }
                    Section {
                        let (la, lb) = store.loopRange
                        chips([
                            ("Loop starts here", store.comp.seq.loop && la == index, { store.setLoopStart(index) }),
                            ("Loop ends here", store.comp.seq.loop && lb == index, { store.setLoopEnd(index) }),
                            ("Loop only this scene", store.comp.seq.loop && la == index && lb == index, { store.loopOnly(index) }),
                            ("Loop all (end → first)", false, { store.loopAllScenes() }),
                            ("Loop off", !store.comp.seq.loop, { store.comp.seq.loop = false }),
                        ])
                        Button("Loop the track with this scene…") { store.loopScenesOnTrack(index, index); dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { store.trackSheet = true } }
                        Button("Loop the track from Scene 1 to here…") { store.loopScenesOnTrack(0, index); dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { store.trackSheet = true } }
                    } header: { Text("Loop") } footer: {
                        Text("With a track playing, scenes follow the song. If the song runs longer than the scenes, loop on repeats the loop range; loop off holds the last scene.")
                    }
                    Section("Edit") {
                        Button("+ Insert scene after") { store.addScene(at: index + 1) }.disabled(store.sceneCount >= Composition.maxScenes)
                        Button("Delete scene", role: .destructive) { confirmDelete = true }.disabled(store.sceneCount <= 1)
                    }
                }
            }
            .navigationTitle(store.sceneName(index))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Delete Scene \(index + 1) and its clips?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteScene(index); dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(theme.accent)
    }

    private func fmt(_ s: Double) -> String { String(format: "%d:%02d", Int(max(0, s)) / 60, Int(max(0, s)) % 60) }

    @ViewBuilder private func chips(_ items: [(String, Bool, () -> Void)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items.indices, id: \.self) { i in
                    let it = items[i]
                    Button(action: it.2) {
                        Text(it.0).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).frame(minHeight: 36)
                            .foregroundStyle(it.1 ? theme.accentText : theme.text)
                            .background(RoundedRectangle(cornerRadius: 6).fill(it.1 ? theme.accent : theme.panel2))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - ISF shader editor

enum ISFFileTypes {
    static var all: [UTType] {
        var t: [UTType] = [.plainText, .sourceCode]
        for ext in ["fs", "frag", "isf", "glsl"] { if let u = UTType(filenameExtension: ext) { t.append(u) } }
        return t
    }
}


// MARK: - Track sheet (⟲ button): transport, replace / remove, loop modes

struct TrackSheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if store.track.loaded {
                        Text("\(store.track.name) · \(fmt(store.track.duration)) · \(store.track.bpm.formatted(.number.precision(.fractionLength(0...1)))) BPM")
                        HStack {
                            Button(store.track.playing ? "❚❚ Pause" : "▶ Play") { store.trackToggle() }.buttonStyle(.bordered)
                            Button("■ Stop") { store.trackStop() }.buttonStyle(.bordered)
                            Spacer()
                        }
                    } else {
                        Text("No track loaded. WAV, MP3, FLAC, AIFF and M4A work — and MP4 / MOV videos, whose audio is extracted.").foregroundStyle(.secondary)
                    }
                    Button(store.track.loaded ? "Replace track…" : "Load track…") { store.pickTrackFile = true }
                    if store.track.loaded { Button("Remove track", role: .destructive) { store.trackEject() } }
                } header: { Text("Track") }
                if store.track.loaded {
                    Section {
                        Button("Detect sections") { store.sectionsToScenes(0) }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach([4, 6, 8, 10, 12, 16], id: \.self) { k in
                                    Button("\(k) sections") { store.sectionsToScenes(k) }.buttonStyle(.bordered)
                                }
                                Button("Equal 8-bar scenes") { store.fitScenesToTrack() }.buttonStyle(.bordered)
                            }
                        }
                        Toggle("Scenes follow the track", isOn: Binding(get: { store.comp.seq.follow }, set: { _ in store.toggleFollowTrack() }))
                    } header: { Text("Song sections → scenes") } footer: {
                        Text("Detect sections listens for where the song changes (intro, build, drop, break…) and makes one scene per section, each as long as its section. Pick a number to get exactly that many. With “Scenes follow the track” on, scenes start and stop with the track.")
                    }
                }
                Section {
                    Picker("When playing", selection: Binding(get: { store.comp.trackLoop.mode }, set: { store.setTrackLoopMode($0) })) {
                        ForEach(TrackSync.Mode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: { Text("Looping") } footer: { Text(footer) }
                if store.comp.trackLoop.mode == .scenes {
                    let T = store.comp.trackLoop
                    Section("Scenes") {
                        Stepper("From Scene \(T.from + 1)", value: Binding(get: { store.comp.trackLoop.from }, set: { v in
                            store.comp.trackLoop.from = v; if store.comp.trackLoop.to < v { store.comp.trackLoop.to = v }; store.applyTrackLoop(seek: true) }), in: 0...max(0, store.sceneCount - 1))
                        Stepper("To Scene \(T.to + 1)", value: Binding(get: { store.comp.trackLoop.to }, set: { v in
                            store.comp.trackLoop.to = v; store.applyTrackLoop(seek: true) }), in: T.from...max(T.from, store.sceneCount - 1))
                    }
                    Section {
                        HStack {
                            Button("−1 bar") { store.nudgeTrackStartBar(-1) }.buttonStyle(.bordered)
                            Text("Bar \(Int(store.trackStartBar) + 1) (\(Int(store.trackStartBar)) bars in)").frame(maxWidth: .infinity)
                            Button("+1 bar") { store.nudgeTrackStartBar(1) }.buttonStyle(.bordered)
                        }
                        Button("Match the scenes' position in the song") { store.matchTrackStartBar() }.disabled(T.startBar == nil)
                    } header: { Text("Track section starts at") }
                }
            }
            .navigationTitle("Track")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(theme.accent)
    }

    private var footer: String {
        let T = store.comp.trackLoop
        switch T.mode {
        case .all: return "The track plays from beginning to end, then starts again. Scenes follow the song position."
        case .once: return "The track plays to the end and stops."
        case .section: return "Drag across the waveform to choose the section (it snaps to bars). Double-tap the timeline to go back to the whole track."
        case .scenes:
            let bars = Int((store.sceneStartBeat(T.to + 1) - store.sceneStartBeat(T.from)) / 4), sb = Int(store.trackStartBar)
            return "Scenes \(T.from + 1)–\(T.to + 1) last \(bars) bar\(bars == 1 ? "" : "s"), so the track loops bars \(sb + 1)–\(sb + bars) (\(sb) bars in to bar \(sb + bars)) while those scenes loop. The scene loop is set to match."
        }
    }
    private func fmt(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
}
