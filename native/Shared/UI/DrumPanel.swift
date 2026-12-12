import SwiftUI
import UniformTypeIdentifiers

/// Vektur VJ's drum machine (the Vektur Pulse engine), with its own look: flat neon panels in the app's colour scheme,
/// colour-coded lanes, a step grid drawn in one pass (tap a step, drag along a lane to paint, hold to edit it), and
/// tabs below for the pads, the track's sound, the selected step, and effects & mix. It is laid out differently from
/// Vektur Drum on purpose.
///
/// Main-thread budget: this view does NOT observe `DrumLive`. Only the small views that show live state (playhead,
/// pad lights, the readout, pattern lights) do, so a playing pattern redraws a few cheap layers per step, never the
/// whole panel, and the visuals keep their frame rate.
struct DrumPanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) private var dismiss
    let live: DrumLive
    @State private var trk = 0
    @State private var step = -1
    @State private var edit = false
    @State private var clip: DrumPattern?
    @State private var showPresets = false
    @State private var pickSample = false
    @State private var sampleTrack = 0
    @State private var tab: PulseTab = .pads
    @State private var page: PulsePage = .seq
    /// Lanes 1–8 or 9–16 in the sequencer (the grid shows eight at a time, like an MPC's pad banks).
    @State private var bank = 0

    enum PulseTab: String, CaseIterable { case pads = "PADS", sound = "SOUND", step = "STEP", fx = "FX & MIX" }
    /// One page at a time: the step sequencer or the MPC pads (both play the same 16 sounds), or the effects.
    enum PulsePage: String, CaseIterable { case seq = "SEQUENCER", mpc = "MPC", fx = "FX" }

    private var d: DrumState { store.comp.drums }
    private var pat: DrumPattern { d.pats[d.sel] }
    static let modelShort = ["KICK", "SNARE", "C.HAT", "O.HAT", "CLAP", "TOM", "RIM", "BELL"]
    /// One colour per lane, used for its steps, pad and label.
    static let laneColors: [Color] = [Color(hex: 0xFF3D7F), Color(hex: 0xFFB547), Color(hex: 0x3DF5D2), Color(hex: 0x7C93FF), Color(hex: 0xC6F432), Color(hex: 0xB56BFF),
                                      Color(hex: 0xFF7A3D), Color(hex: 0x3DB8FF), Color(hex: 0xF5E23D), Color(hex: 0x5CFF8A), Color(hex: 0xFF5CE1), Color(hex: 0x9EA7FF),
                                      Color(hex: 0x3DFFF0), Color(hex: 0xFFA0A0), Color(hex: 0xD2FF7A), Color(hex: 0xC9A2FF)]
    private var lanes8: Range<Int> { bank * 8 ..< bank * 8 + 8 }

    private func trackName(_ t: Int) -> String {
        if let n = store.drumSampleName(t) { return String(n.uppercased().prefix(10)) }
        return Self.modelShort[min(7, max(0, Int(d.value("t\(t + 1).model").rounded())))]
    }
    @ViewBuilder private func sampleMenu(_ t: Int) -> some View {
        Button { sampleTrack = t; pickSample = true } label: { Label("Import a sample (WAV, AIFF, FLAC, MP3, M4A)…", systemImage: "waveform") }
        Button { trk = t; page = .mpc } label: { Label("Edit on the MPC page…", systemImage: "square.grid.4x3.fill") }
        if store.drumSampleName(t) != nil {
            Button(role: .destructive) { store.removeDrumSample(t) } label: { Label("Remove sample — back to \(DrumParams.models[min(7, max(0, Int(d.value("t\(t + 1).model").rounded())))])", systemImage: "trash") }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            pageBar
            ScrollView {
                VStack(alignment: .leading, spacing: m.s(10)) {
                    switch page {
                    case .seq:
                        patternBar
                        lanes
                        tabBar
                        Group {
                            switch tab {
                            case .pads: pads
                            case .sound: sound
                            case .step: stepEditor
                            case .fx: fxMix
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    case .mpc:
                        MPCPage(live: live, pad: $trk)
                    case .fx:
                        PulseFXPage(live: live, mixAndEffects: AnyView(fxMix))
                    }
                }
                .padding(m.s(12))
            }
            TouchStripsBar(strips: store.strips)
        }
        .background(theme.bg)
        .fileImporter(isPresented: $pickSample, allowedContentTypes: SampleTools.importTypes.compactMap { UTType(filenameExtension: $0) }, allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importDrumSample(sampleTrack, from: u) }
        }
        .sheet(isPresented: $showPresets) {
            PresetBrowser(kind: .drums).environmentObject(store).environment(\.vjTheme, store.theme).environment(\.vjMetrics, m)
        }
    }

    // ---------------------------------------------------------------- header
    private var header: some View {
        HStack(spacing: m.s(10)) {
            HStack(spacing: m.s(6)) {
                Circle().fill(LinearGradient(colors: [Self.laneColors[0], Self.laneColors[3]], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: m.s(14), height: m.s(14))
                VStack(alignment: .leading, spacing: 0) {
                    Text("PULSE").font(.system(size: m.s(17), weight: .black)).kerning(4).foregroundStyle(theme.text)
                    Text("VJ DRUM SYNTH").font(.system(size: m.s(8), weight: .semibold)).kerning(2).foregroundStyle(theme.muted)
                }
            }
            .fixedSize()
            PulseTransport(live: live)
            PulseReadout(live: live, track: trk, trackName: trackName(trk))
            Spacer(minLength: 4)
            if !d.preset.isEmpty && !m.narrow {
                Text(d.preset).font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.muted).lineLimit(1)
            }
            pill(d.on ? "ON" : "OFF", on: d.on) { store.setDrumsOn(!d.on) }.accessibilityLabel(d.on ? "Drums on" : "Drums off")
            pill("PRESETS") { showPresets = true }.accessibilityLabel("Drum presets")
            Button { store.showDrums = false } label: {
                Image(systemName: "xmark").font(.system(size: m.s(14), weight: .bold)).frame(width: m.s(38), height: m.s(38))
                    .foregroundStyle(theme.text).background(Circle().fill(theme.panel2))
            }
            .buttonStyle(.plain).accessibilityLabel("Close the drum machine")
        }
        .padding(.horizontal, m.s(12)).padding(.vertical, m.s(8))
        .background(theme.panel)
        .overlay(Rectangle().fill(theme.line).frame(height: 1), alignment: .bottom)
    }

    // ---------------------------------------------------------------- pages
    private var pageBar: some View {
        HStack(spacing: m.s(6)) {
            ForEach(PulsePage.allCases, id: \.self) { p in
                Button { page = p } label: {
                    Text(p.rawValue).font(.system(size: m.s(12), weight: .heavy)).kerning(1.4)
                        .frame(maxWidth: .infinity, minHeight: m.s(38))
                        .foregroundStyle(page == p ? theme.accentText : theme.text)
                        .background(RoundedRectangle(cornerRadius: 8).fill(page == p ? theme.accent : theme.panel2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == p ? .isSelected : [])
                .accessibilityHint(p == .seq ? "The step sequencer" : (p == .mpc ? "The 16 MPC pads, sample editor and library" : "Effects and touch strips"))
            }
        }
        .padding(.horizontal, m.s(12)).padding(.vertical, m.s(6))
        .background(theme.panel)
    }

    // ---------------------------------------------------------------- pattern bar
    private var patternBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: m.s(6)) {
                label("PATTERN")
                ForEach(0..<8, id: \.self) { p in PulsePatternChip(live: live, index: p, selected: p == d.sel, hasNotes: d.pats[p].hasNotes) { store.selectDrumPattern(p) } }
                divider
                pill("CHAIN", on: d.chainOn) { store.setDrumChainOn(!d.chainOn) }
                pill("+\(d.sel + 1)") { store.addToDrumChain() }.accessibilityLabel("Add pattern \(d.sel + 1) to the chain")
                pill("⌫") { store.dropFromDrumChain() }.accessibilityLabel("Remove the last pattern from the chain")
                PulseChainView(live: live, chain: d.chain, chainOn: d.chainOn)
                divider
                label("BARS")
                ForEach([1, 2, 4], id: \.self) { n in pill("\(n)", on: pat.bars == n) { store.setDrumBars(n) } }
                divider
                pill("COPY") { clip = pat; store.flash("Pattern \(d.sel + 1) copied") }
                pill("PASTE") { if let c = clip { store.pasteDrumPattern(c) } }
                pill("CLEAR") { store.clearDrumPattern() }
            }
        }
    }

    // ---------------------------------------------------------------- lanes
    private var rowH: CGFloat { m.s(42) }
    private var lanes: some View {
        VStack(alignment: .leading, spacing: m.s(4)) {
            HStack {
                label("LANES · PATTERN \(d.sel + 1)")
                pill("1–8", on: bank == 0) { bank = 0 }.accessibilityLabel("Lanes 1 to 8")
                pill("9–16", on: bank == 1) { bank = 1 }.accessibilityLabel("Lanes 9 to 16")
                Spacer()
                Text(edit ? "Tap a step to edit it" : "Tap: on / off · drag: paint · hold: edit").font(.system(size: m.s(10))).foregroundStyle(theme.muted)
                pill("EDIT", on: edit) { edit.toggle() }
                    .accessibilityHint("On: tapping a step selects it for editing instead of switching it on or off")
            }
            HStack(alignment: .top, spacing: m.s(6)) {
                VStack(spacing: m.s(4)) { ForEach(lanes8, id: \.self) { t in laneHead(t).frame(height: rowH) } }
                    .frame(width: m.s(124))
                PulseGrid(pattern: pat, mutes: (0..<DrumParams.tracks).map { d.value("t\($0 + 1).mute") > 0.5 }, selected: step >= 0 ? (trk, step) : nil,
                          edit: edit, base: bank * 8, rows: 8, rowH: rowH, gap: m.s(4),
                          onToggle: { t, s in store.toggleDrumStep(t, s); trk = t; if store.comp.drums.pats[d.sel].tr[t].s[s] != nil { step = s } },
                          onPaint: { t, s, on in store.setDrumStepOn(t, s, on) },
                          onSelect: { t, s in trk = t; step = s; tab = .step })
                    .overlay { PulsePlayhead(live: live, pattern: pat, base: bank * 8, rows: 8, rowH: rowH, gap: m.s(4)).allowsHitTesting(false) }
                    .frame(height: rowH * 8 + m.s(4) * 7)
                    .frame(minWidth: m.s(16 * 22))
                VStack(spacing: m.s(4)) { ForEach(lanes8, id: \.self) { t in laneTail(t).frame(height: rowH) } }
            }
        }
        .padding(m.s(10))
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.panel))
    }

    private func laneHead(_ t: Int) -> some View {
        let k = "t\(t + 1)", muted = d.value(k + ".mute") > 0.5, solo = d.value(k + ".solo") > 0.5
        let col = Self.laneColors[t]
        return HStack(spacing: m.s(4)) {
            Button { trk = t; if tab == .pads { tab = .sound } } label: {
                HStack(spacing: m.s(6)) {
                    RoundedRectangle(cornerRadius: 2).fill(col).frame(width: m.s(4))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(trackName(t)).font(.system(size: m.s(11), weight: .bold)).foregroundStyle(t == trk ? col : theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        Text("LANE \(t + 1)").font(.system(size: m.s(8), weight: .semibold)).foregroundStyle(theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, m.s(4)).padding(.trailing, m.s(2))
                .frame(maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 6).fill(t == trk ? col.opacity(0.14) : Color.clear))
            }
            .buttonStyle(.plain)
            .contextMenu { sampleMenu(t) }
            .accessibilityLabel("Lane \(t + 1), \(trackName(t))")
            .accessibilityHint("Touch and hold to import a sample")
            round("M", on: muted, color: theme.muted) { store.setDrum(k + ".mute", muted ? 0 : 1) }.accessibilityLabel("Mute lane \(t + 1)")
            round("S", on: solo, color: col) { store.setDrum(k + ".solo", solo ? 0 : 1) }.accessibilityLabel("Solo lane \(t + 1)")
        }
    }

    private func laneTail(_ t: Int) -> some View {
        let tr = pat.tr[t]
        return HStack(spacing: m.s(3)) {
            round("−", on: false, color: theme.muted) { store.setDrumLength(t, tr.len - 1) }.accessibilityLabel("Lane \(t + 1) shorter")
            Text(String(format: "%02d", tr.len)).font(.system(size: m.s(12), weight: .semibold, design: .monospaced)).foregroundStyle(theme.text).frame(width: m.s(24))
                .accessibilityLabel("Lane \(t + 1) length \(tr.len)")
            round("+", on: false, color: theme.muted) { store.setDrumLength(t, tr.len + 1) }.accessibilityLabel("Lane \(t + 1) longer")
            PopMenu {
                ForEach(DrumParams.divNames.indices, id: \.self) { i in Button(DrumParams.divNames[i]) { store.setDrumDivision(t, i) } }
            } label: {
                Text(DrumParams.divNames[tr.div]).font(.system(size: m.s(11), weight: .semibold, design: .monospaced)).foregroundStyle(theme.text)
                    .frame(width: m.s(44), height: m.s(30)).background(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
            }
            .accessibilityLabel("Lane \(t + 1) timing division")
            PopMenu {
                PopSection("Euclidean fill") {
                    ForEach([2, 3, 4, 5, 6, 7, 8], id: \.self) { k in Button("\(k) hits over \(tr.len)") { store.euclidDrumLane(t, hits: k) } }
                }
                Button { store.shiftDrumLane(t, by: -1) } label: { Label("Shift left", systemImage: "arrow.left") }
                Button { store.shiftDrumLane(t, by: 1) } label: { Label("Shift right", systemImage: "arrow.right") }
                Button(role: .destructive) { store.clearDrumLane(t) } label: { Label("Clear lane", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: m.s(13), weight: .bold)).foregroundStyle(theme.text)
                    .frame(width: m.s(30), height: m.s(30)).background(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
            }
            .accessibilityLabel("Lane \(t + 1) tools")
        }
    }

    // ---------------------------------------------------------------- tabs
    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(PulseTab.allCases, id: \.self) { t in
                Button { tab = t } label: {
                    Text(t == .sound ? "SOUND · \(trackName(trk))" : (t == .step && step >= 0 ? "STEP · L\(trk + 1) \(String(format: "%02d", step + 1))" : t.rawValue))
                        .font(.system(size: m.s(12), weight: .bold)).kerning(1).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: m.s(40))
                        .foregroundStyle(tab == t ? theme.accentText : theme.text)
                        .background(RoundedRectangle(cornerRadius: 8).fill(tab == t ? theme.accent : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(m.s(3))
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.panel))
    }

    private var pads: some View {
        VStack(alignment: .leading, spacing: m.s(6)) {
            HStack(spacing: m.s(8)) {
                ForEach(lanes8, id: \.self) { t in
                    PulsePad(live: live, track: t, name: trackName(t), color: Self.laneColors[t], selected: t == trk, hit: { vel in
                        store.drumHit(t, velocity: vel); if trk != t { trk = t }
                    }, release: { store.drumRelease(t) })
                    .modifier(PadClipDrop(pad: t))
                    .frame(height: m.s(118))
                    .contextMenu { sampleMenu(t) }
                }
            }
            Text("Pads \(bank * 8 + 1)–\(bank * 8 + 8) (switch with 1–8 / 9–16 above; all 16 are on the MPC page). Higher on a pad plays harder. With REC on while the pattern plays, hits are written to the nearest step. MIDI notes on the drum channel play the pads too (FX page → Pad notes).")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sound: some View {
        let k = "t\(trk + 1)", sampled = store.drumSampleName(trk) != nil, col = Self.laneColors[trk]
        return VStack(alignment: .leading, spacing: m.s(8)) {
            FlowChips {
                ForEach(0..<8, id: \.self) { i in
                    pill(Self.modelShort[i], on: !sampled && Int(d.value(k + ".model").rounded()) == i, tint: col) {
                        if sampled { store.removeDrumSample(trk) }   // choosing a model goes back to the synthesised sound
                        store.setDrum(k + ".model", Float(i))
                    }
                }
                pill(sampled ? "SAMPLE ✓" : "SAMPLE…", on: sampled, tint: col) { sampleTrack = trk; pickSample = true }
                    .accessibilityLabel(sampled ? "Replace the sample" : "Import a sample")
            }
            if sampled {
                Text("Tune, decay (full = play to the end), tone (low-pass), level, pan, crush and sends shape the sample.")
                    .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
            paramGrid([k + ".tune", k + ".decay", k + ".tone", k + ".snap", k + ".level", k + ".pan", k + ".bits", k + ".rate", k + ".dly", k + ".rev", k + ".bend", k + ".brate"],
                      ["Tune", "Decay", "Tone", "Snap", "Level", "Pan", "Bits", "Rate", "Delay send", "Reverb send", "Bend", "Bend rate"], tint: col)
        }
    }

    private var stepEditor: some View {
        let st = step >= 0 ? pat.tr[trk].s[step] : nil
        return VStack(alignment: .leading, spacing: m.s(8)) {
            if step < 0 {
                Text("Hold a step (or turn EDIT on and tap one) to set its velocity, pan, pitch, ratchet, crush, delay, reverb and chance.")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            } else {
                let col = Self.laneColors[trk]
                LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(170)), spacing: m.s(10))], alignment: .leading, spacing: m.s(8)) {
                    stepSlider("Velocity", "\(Int(((st?.vel ?? 0.8) * 127).rounded()))", st?.vel ?? 0.8, 0.8, col) { v in store.setDrumStep(trk, step) { $0.vel = v } }
                    stepSlider("Pan", { let p = st?.pan ?? 0; return abs(p) < 0.03 ? "C" : (p < 0 ? "L" : "R") + "\(Int((abs(p) * 100).rounded()))" }(),
                               ((st?.pan ?? 0) + 1) / 2, 0.5, col) { v in store.setDrumStep(trk, step) { $0.pan = abs(v * 2 - 1) < 0.03 ? 0 : v * 2 - 1 } }
                    stepSlider("Pitch", "\((st?.pitch ?? 0) > 0 ? "+" : "")\(st?.pitch ?? 0) st", Float((st?.pitch ?? 0) + 12) / 24, 0.5, col) { v in store.setDrumStep(trk, step) { $0.pitch = Int((v * 24 - 12).rounded()) } }
                    stepSlider("Crush", { let c = st?.crush ?? 0; return c <= 0 ? "OFF" : "\(16 - Int((c * 14).rounded())) bit" }(), st?.crush ?? 0, 0, col) { v in store.setDrumStep(trk, step) { $0.crush = v < 0.02 ? 0 : v } }
                    stepSlider("Delay", "\(Int(((st?.dly ?? 0) * 100).rounded()))", st?.dly ?? 0, 0, col) { v in store.setDrumStep(trk, step) { $0.dly = v < 0.01 ? 0 : v } }
                    stepSlider("Reverb", "\(Int(((st?.rev ?? 0) * 100).rounded()))", st?.rev ?? 0, 0, col) { v in store.setDrumStep(trk, step) { $0.rev = v < 0.01 ? 0 : v } }
                    stepSlider("Chance", "\(Int(((st?.prob ?? 1) * 100).rounded()))%", st?.prob ?? 1, 1, col) { v in store.setDrumStep(trk, step) { $0.prob = v > 0.99 ? 1 : v } }
                }
                HStack(spacing: m.s(6)) {
                    label("RATCHET")
                    ForEach(1...4, id: \.self) { n in pill("×\(n)", on: (st?.rat ?? 1) == n, tint: col) { store.setDrumStep(trk, step) { $0.rat = n } } }
                    divider
                    pill(st == nil ? "STEP OFF" : "STEP ON", on: st != nil, tint: col) { if st == nil { store.setDrumStep(trk, step) { _ in } } else { store.clearDrumStep(trk, step) } }
                }
            }
        }
    }

    private var fxMix: some View {
        VStack(alignment: .leading, spacing: m.s(10)) {
            label("MIX")
            paramGrid(["dr.swing", "dr.warmth", "dr.level"], ["Swing", "Warmth", "Level"], tint: theme.accent)
            label("DELAY & REVERB")
            HStack(spacing: m.s(8)) {
                Text("DELAY TIME").font(.system(size: m.s(10), weight: .bold)).foregroundStyle(theme.muted)
                PopMenu {
                    ForEach(DrumParams.divNames.indices, id: \.self) { i in Button(DrumParams.divNames[i]) { store.setDrum("dr.dlydiv", Float(i)) } }
                } label: {
                    Text(DrumParams.divNames[min(DrumParams.divNames.count - 1, Int(d.value("dr.dlydiv").rounded()))])
                        .font(.system(size: m.s(12), weight: .semibold, design: .monospaced)).foregroundStyle(theme.text)
                        .padding(.horizontal, m.s(10)).frame(height: m.s(32)).background(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                }
                .accessibilityLabel("Delay time")
                pill("PING-PONG", on: d.value("dr.dlypp") > 0.5) { store.setDrum("dr.dlypp", d.value("dr.dlypp") > 0.5 ? 0 : 1) }
            }
            paramGrid(["dr.dlyfb", "dr.dlytone", "dr.revsize", "dr.revdamp"], ["Feedback", "Delay tone", "Reverb size", "Damping"], tint: theme.accent2)
            label("PLAYING")
            HStack(spacing: m.s(8)) {
                pill("HAT CHOKE", on: d.value("dr.choke") > 0.5) { store.setDrum("dr.choke", d.value("dr.choke") > 0.5 ? 0 : 1) }
                PopMenu {
                    ForEach(0...16, id: \.self) { c in Button(c == 0 ? "Any channel" : "Channel \(c)") { store.setDrum("dr.ch", Float(c)) } }
                } label: {
                    Text(Int(d.value("dr.ch")) == 0 ? "MIDI · ANY CHANNEL" : "MIDI · CHANNEL \(Int(d.value("dr.ch")))")
                        .font(.system(size: m.s(11), weight: .bold)).foregroundStyle(theme.text)
                        .padding(.horizontal, m.s(10)).frame(height: m.s(32)).background(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                }
                .accessibilityLabel("Drum MIDI channel")
            }
            label("PAD NOTES & MIDI OUT")
            HStack(spacing: m.s(8)) {
                pill("GM DRUMS", on: d.value("dr.map") < 0.5) { store.setDrum("dr.map", 0) }
                    .accessibilityHint("Pads 1–6 on 36, 38, 42, 46, 39, 45 and the rest of the General MIDI drum notes")
                pill("CHROMATIC C1", on: d.value("dr.map") >= 0.5) { store.setDrum("dr.map", 1) }
                    .accessibilityHint("Pads 1–16 on notes 36–51, like an MPC")
                divider
                pill("MIDI OUT", on: d.value("dr.mout") > 0.5) { store.setDrum("dr.mout", d.value("dr.mout") > 0.5 ? 0 : 1) }
                    .accessibilityHint("Pad hits and sequencer steps are sent as MIDI notes")
                PopMenu {
                    ForEach(1...16, id: \.self) { c in Button("Channel \(c)") { store.setDrum("dr.moch", Float(c)) } }
                } label: {
                    Text("OUT CH \(Int(d.value("dr.moch")))")
                        .font(.system(size: m.s(11), weight: .bold)).foregroundStyle(theme.text)
                        .padding(.horizontal, m.s(10)).frame(height: m.s(32)).background(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                }
                .accessibilityLabel("MIDI out channel")
            }
            Text(store.mode == .plugin ? "MIDI out goes to the host as \"Vektur VJ Pads\": route it to another instrument there." : "MIDI out appears as \"Vektur VJ Pads\" for other apps and DAWs, and goes to every connected MIDI device.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
        }
    }

    // ---------------------------------------------------------------- small building blocks
    private var divider: some View { Rectangle().fill(theme.line).frame(width: 1, height: m.s(24)) }
    private func label(_ s: String) -> some View {
        Text(s).font(.system(size: m.s(10), weight: .heavy)).kerning(1.6).foregroundStyle(theme.muted).fixedSize()
    }
    private func pill(_ title: String, on: Bool = false, tint: Color? = nil, _ action: @escaping () -> Void) -> some View {
        let c = tint ?? theme.accent
        return Button(action: action) {
            Text(title).font(.system(size: m.s(11), weight: .bold)).kerning(0.6).lineLimit(1)
                .padding(.horizontal, m.s(10)).frame(minWidth: m.s(34), minHeight: m.s(32))
                .foregroundStyle(on ? Color.black : theme.text)
                .background(Capsule().fill(on ? c : theme.panel2))
                .overlay(Capsule().stroke(on ? c : theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    private func round(_ title: String, on: Bool, color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(11), weight: .bold))
                .frame(width: m.s(28), height: m.s(28))
                .foregroundStyle(on ? Color.black : theme.text)
                .background(Circle().fill(on ? color : theme.panel2))
                .overlay(Circle().stroke(on ? color : theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    /// A labelled bar for one drum parameter (0…1 through the parameter's own taper, MIDI-learnable like the knobs were).
    private func paramGrid(_ keys: [String], _ names: [String], tint: Color) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(150)), spacing: m.s(10))], alignment: .leading, spacing: m.s(8)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { i, key in
                if let p = DrumParams.byKey[key] {
                    PulseBar(title: names[i], text: DrumParams.format(p, d.value(key)), tint: tint, path: "drums:" + key,
                             value: Binding(get: { DrumParams.norm(p, d.value(key)) }, set: { store.setDrum(key, DrumParams.denorm(p, $0)) }),
                             def: DrumParams.norm(p, p.def), live: { store.setDrumLive(key, DrumParams.denorm(p, $0)) })
                }
            }
        }
    }
    private func stepSlider(_ title: String, _ text: String, _ v: Float, _ def: Float, _ tint: Color, _ set: @escaping (Float) -> Void) -> some View {
        PulseBar(title: title, text: text, tint: tint, path: nil, value: Binding(get: { v }, set: set), def: def)
    }
}

// ---------------------------------------------------------------- pieces that show live state (each observes DrumLive)

/// Play / stop / record. Play lights while the pattern runs.
private struct PulseTransport: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var live: DrumLive
    var body: some View {
        HStack(spacing: m.s(6)) {
            icon("play.fill", on: live.playing > 0, color: theme.accent2, a11y: "Play") { store.drumPlay(true) }
            icon("stop.fill", on: false, color: theme.text, a11y: "Stop") { store.drumPlay(false) }
            icon("record.circle", on: store.drumRec, color: Color(red: 1, green: 0.3, blue: 0.3), a11y: store.drumRec ? "Stop recording pads" : "Record pads") { store.setDrumRecord(!store.drumRec) }
        }
    }
    private func icon(_ name: String, on: Bool, color: Color, a11y: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: m.s(15), weight: .bold))
                .frame(width: m.s(40), height: m.s(40))
                .foregroundStyle(on ? Color.black : theme.text)
                .background(Circle().fill(on ? color : theme.panel2))
                .overlay(Circle().stroke(on ? color : theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Pattern, chain position, tempo and the selected lane's step, in one line.
private struct PulseReadout: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var live: DrumLive
    let track: Int
    let trackName: String
    var body: some View {
        let d = store.comp.drums, playing = live.playing == 1
        let st = playing ? max(0, live.steps[track]) + 1 : 0
        let chain = d.chainOn && !d.chain.isEmpty ? " · CHAIN \(live.chainPos + 1)/\(d.chain.count)" : ""
        Text("\(playing ? "▶" : live.playing > 0 ? "…" : "■") P\(String(format: "%02d", (playing ? live.pattern : d.sel) + 1))\(chain) · \(String(format: "%.1f", store.comp.bpm)) BPM · L\(track + 1) \(trackName) \(String(format: "%02d/%02d", st, d.pats[d.sel].tr[track].len))")
            .font(.system(size: m.s(11), weight: .semibold, design: .monospaced)).foregroundStyle(theme.accent2).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, m.s(10)).frame(height: m.s(32))
            .background(Capsule().fill(theme.panel2))
    }
}

private struct PulsePatternChip: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var live: DrumLive
    let index: Int
    let selected: Bool
    let hasNotes: Bool
    let action: () -> Void
    var body: some View {
        let playing = live.playing == 1 && live.pattern == index
        Button(action: action) {
            Text("\(index + 1)").font(.system(size: m.s(13), weight: .bold, design: .monospaced))
                .frame(width: m.s(34), height: m.s(32))
                .foregroundStyle(selected ? theme.accentText : theme.text)
                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? theme.accent : theme.panel2))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(playing ? theme.accent2 : (hasNotes ? theme.muted : theme.line), lineWidth: playing ? 2 : 1))
                .overlay(alignment: .bottom) { if hasNotes { Capsule().fill(selected ? theme.accentText : theme.accent2).frame(width: m.s(10), height: 2).padding(.bottom, 3) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pattern \(index + 1)\(hasNotes ? "" : ", empty")\(playing ? ", playing" : "")")
    }
}

private struct PulseChainView: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var live: DrumLive
    let chain: [Int]
    let chainOn: Bool
    var body: some View {
        if chain.isEmpty {
            Text("no chain").font(.system(size: m.s(10), design: .monospaced)).foregroundStyle(theme.muted)
        } else {
            HStack(spacing: 2) {
                ForEach(Array(chain.enumerated()), id: \.offset) { i, p in
                    let now = live.playing == 1 && chainOn && live.chainPos == i
                    Text("\(p + 1)").font(.system(size: m.s(11), weight: .semibold, design: .monospaced))
                        .foregroundStyle(now ? Color.black : theme.text).padding(.horizontal, m.s(4))
                        .background(RoundedRectangle(cornerRadius: 3).fill(now ? theme.accent2 : theme.panel2))
                }
            }
        }
    }
}

/// The step grid, drawn in one Canvas (6 × 16 steps): a step's dot grows with its velocity and fades with its chance;
/// ticks under it show ratchets, a small mark shows pitch or the step's own effects. Tap toggles, dragging along the
/// grid paints (on or off, following the first step touched), holding selects the step for editing.
private struct PulseGrid: View {
    @Environment(\.vjTheme) var theme
    let pattern: DrumPattern
    let mutes: [Bool]
    let selected: (Int, Int)?
    let edit: Bool
    var base = 0
    var rows = 8
    let rowH: CGFloat
    let gap: CGFloat
    let onToggle: (Int, Int) -> Void
    let onPaint: (Int, Int, Bool) -> Void
    let onSelect: (Int, Int) -> Void
    @State private var startCell: (Int, Int)?
    @State private var startTime = Date()
    @State private var painting: Bool?
    @State private var lastCell: (Int, Int)?
    @State private var holdFired = false

    static func cellRect(_ t: Int, _ s: Int, width: CGFloat, rowH: CGFloat, gap: CGFloat) -> CGRect {
        let groupGap = gap * 2, cw = (width - groupGap * 3 - gap * 12) / 16
        let x = CGFloat(s) * (cw + gap) + CGFloat(s / 4) * (groupGap - gap)
        return CGRect(x: x, y: CGFloat(t) * (rowH + gap), width: cw, height: rowH)
    }
    private func cell(at p: CGPoint, width: CGFloat) -> (Int, Int)? {
        let row = Int(p.y / (rowH + gap)), t = base + row
        guard p.y >= 0, (0..<rows).contains(row), pattern.tr.indices.contains(t) else { return nil }
        // nearest step by its centre, so touches in the gaps still land
        var best = 0, bestD = CGFloat.greatestFiniteMagnitude
        for s in 0..<16 {
            let d = abs(Self.cellRect(row, s, width: width, rowH: rowH, gap: gap).midX - p.x)
            if d < bestD { bestD = d; best = s }
        }
        return best < pattern.tr[t].len ? (t, best) : nil
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            Canvas { ctx, _ in
                for t in base..<min(base + rows, pattern.tr.count) {
                    let tr = pattern.tr[t], col = DrumPanel.laneColors[t % DrumPanel.laneColors.count], dim = mutes[t] ? 0.35 : 1.0
                    for s in 0..<16 {
                        let r = Self.cellRect(t - base, s, width: w, rowH: rowH, gap: gap)
                        let beyond = s >= tr.len
                        let bg = RoundedRectangle(cornerRadius: min(8, r.width * 0.25)).path(in: r)
                        ctx.fill(bg, with: .color(((s / 4) % 2 == 0 ? theme.panel2 : theme.bg).opacity(beyond ? 0.35 : 1)))
                        if beyond { continue }
                        if let st = tr.s[s] {
                            let d = min(r.width, r.height) * CGFloat(0.42 + 0.48 * st.vel)
                            let dot = CGRect(x: r.midX - d / 2, y: r.midY - d / 2 - r.height * 0.06, width: d, height: d)
                            ctx.fill(Path(ellipseIn: dot), with: .color(col.opacity(dim * (0.35 + 0.65 * Double(st.prob)))))
                            if st.rat > 1 {
                                let tw = r.width * 0.12
                                for k in 0..<st.rat {
                                    let x = r.midX + (CGFloat(k) - CGFloat(st.rat - 1) / 2) * tw * 1.6 - tw / 2
                                    ctx.fill(Path(roundedRect: CGRect(x: x, y: r.maxY - r.height * 0.14, width: tw, height: r.height * 0.06), cornerRadius: 1), with: .color(col.opacity(dim)))
                                }
                            }
                            if st.pitch != 0 || st.hasFx {
                                let md = r.width * 0.14
                                ctx.fill(Path(ellipseIn: CGRect(x: r.maxX - md * 1.6, y: r.minY + md * 0.6, width: md, height: md)), with: .color(theme.text.opacity(0.85 * dim)))
                            }
                        } else {
                            let d = min(r.width, r.height) * 0.14
                            ctx.fill(Path(ellipseIn: CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)), with: .color(theme.line))
                        }
                        if let sel = selected, sel.0 == t, sel.1 == s {
                            ctx.stroke(bg, with: .color(theme.text), lineWidth: 2)
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard let c = cell(at: v.location, width: w) else { return }
                    if startCell == nil { startCell = c; lastCell = c; startTime = Date(); holdFired = false; return }
                    guard let s0 = startCell else { return }
                    if painting == nil, c != s0 {
                        if edit { return }                                  // EDIT mode: no painting
                        let on = pattern.tr[s0.0].s[s0.1] == nil            // paint the opposite of the first step
                        painting = on
                        onPaint(s0.0, s0.1, on)
                    }
                    if let on = painting, let l = lastCell, c != l { onPaint(c.0, c.1, on) }
                    lastCell = c
                    if painting == nil, !holdFired, Date().timeIntervalSince(startTime) > 0.38 { holdFired = true; onSelect(s0.0, s0.1) }
                }
                .onEnded { _ in
                    defer { startCell = nil; lastCell = nil; painting = nil; holdFired = false }
                    guard let s0 = startCell, painting == nil, !holdFired else { return }
                    if edit || Date().timeIntervalSince(startTime) > 0.38 { onSelect(s0.0, s0.1) } else { onToggle(s0.0, s0.1) }
                })
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Step grid, pattern lanes")
        .accessibilityChildren {
            // VoiceOver: one button per step (the grid itself is a single drawing)
            VStack {
                ForEach(base..<min(base + rows, pattern.tr.count), id: \.self) { t in
                    HStack {
                        ForEach(0..<pattern.tr[t].len, id: \.self) { s in
                            Button("Lane \(t + 1) step \(s + 1)") { onToggle(t, s) }
                                .accessibilityValue(pattern.tr[t].s[s] == nil ? "off" : "on")
                        }
                    }
                }
            }
        }
    }
}

/// The playhead on every lane: a bright outline on the step playing. The only part of the grid that redraws per step.
private struct PulsePlayhead: View {
    @Environment(\.vjTheme) var theme
    @ObservedObject var live: DrumLive
    let pattern: DrumPattern
    var base = 0
    var rows = 8
    let rowH: CGFloat
    let gap: CGFloat
    var body: some View {
        GeometryReader { g in
            Canvas { ctx, _ in
                guard live.playing == 1 else { return }
                for t in base..<min(base + rows, live.steps.count) {
                    let s = live.steps[t]
                    guard (0..<16).contains(s) else { continue }
                    let r = PulseGrid.cellRect(t - base, s, width: g.size.width, rowH: rowH, gap: gap)
                    let p = RoundedRectangle(cornerRadius: min(8, r.width * 0.25)).path(in: r.insetBy(dx: -1, dy: -1))
                    ctx.fill(p, with: .color(DrumPanel.laneColors[t].opacity(pattern.tr[t].s[s] != nil ? 0.28 : 0.12)))
                    ctx.stroke(p, with: .color(live.lit[t] ? DrumPanel.laneColors[t] : theme.text.opacity(0.6)), lineWidth: live.lit[t] ? 2.5 : 1.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A performance pad in its lane's colour. It lights while its sound plays; higher on the pad plays harder.
/// Letting go releases it (looping and held samples, "Hold clip" links).
struct PulsePad: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var live: DrumLive
    let track: Int
    let name: String
    let color: Color
    let selected: Bool
    let hit: (Int) -> Void
    var release: () -> Void = {}
    @State private var down = false
    var body: some View {
        let lit = live.lit[track]
        GeometryReader { g in
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [color.opacity(lit ? 0.85 : 0.32), color.opacity(lit ? 0.5 : 0.12)], startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: 14).stroke(selected ? color : theme.line, lineWidth: selected ? 2 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(track + 1)").font(.system(size: m.s(11), weight: .bold, design: .monospaced)).foregroundStyle(theme.text.opacity(0.8))
                    Text(name).font(.system(size: m.s(12), weight: .heavy)).kerning(1).foregroundStyle(theme.text).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(m.s(10))
            }
            .scaleEffect(down ? 0.97 : 1)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { e in
                    guard !down else { return }
                    down = true
                    hit(Int(50 + 77 * min(max(1 - e.startLocation.y / max(1, g.size.height), 0), 1)))
                }
                .onEnded { _ in down = false; release() })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pad \(track + 1), \(name)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hit(100) }
    }
}

/// A labelled parameter bar: name and value above, the app's slider below (double-tap resets, MIDI learn works).
struct PulseBar: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let title: String
    let text: String
    let tint: Color
    let path: String?
    @Binding var value: Float
    let def: Float
    var live: ((Float) -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: m.s(3)) {
            HStack {
                Circle().fill(tint).frame(width: m.s(6), height: m.s(6))
                Text(title.uppercased()).font(.system(size: m.s(10), weight: .bold)).kerning(0.8).foregroundStyle(theme.muted).lineLimit(1)
                Spacer(minLength: 4)
                Text(text).font(.system(size: m.s(11), weight: .semibold, design: .monospaced)).foregroundStyle(theme.text).lineLimit(1)
            }
            VJSlider(value: $value, range: 0...1, def: def, path: path, height: m.s(28), label: title, live: live)
        }
    }
}
