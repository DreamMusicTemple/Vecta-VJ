import SwiftUI
import UniformTypeIdentifiers

/// Vektur Pulse — the drum machine's hardware-style panel. Graphite chassis with a brushed-aluminium top strip,
/// recessed sections with printed labels, raised buttons with LEDs, illuminated step keys, rubber pads, OLED
/// readouts and VJKnob dials, all lit from above. Live LEDs come from `store.drumLive`, which publishes only when a
/// playhead moves or a pad lights, so nothing redraws while the drums are idle. Same layout as the web build.
struct DrumPanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var live: DrumLive
    @State private var trk = 0
    @State private var step = -1
    @State private var edit = false
    @State private var clip: DrumPattern?
    @State private var showPresets = false
    @State private var pickSample = false
    @State private var sampleTrack = 0

    private var d: DrumState { store.comp.drums }
    private var pat: DrumPattern { d.pats[d.sel] }
    /// The model's short name — or, when the track plays an imported sample, the sample's name.
    private func trackName(_ t: Int) -> String {
        if let n = store.drumSampleName(t) { return String(n.uppercased().prefix(10)) }
        return ["KICK", "SNARE", "C.HAT", "O.HAT", "CLAP", "TOM", "RIM", "BELL"][min(7, max(0, Int(d.value("t\(t + 1).model").rounded())))]
    }
    /// Long press on a track name (or a pad): import a WAV / FLAC sample for that track, or remove it.
    @ViewBuilder private func sampleMenu(_ t: Int) -> some View {
        Button { sampleTrack = t; pickSample = true } label: { Label("Import sample (WAV or FLAC)…", systemImage: "waveform") }
        if store.drumSampleName(t) != nil {
            Button(role: .destructive) { store.removeDrumSample(t) } label: { Label("Remove sample — back to \(["Kick", "Snare", "Closed hat", "Open hat", "Clap", "Tom", "Rim", "Bell"][min(7, max(0, Int(d.value("t\(t + 1).model").rounded())))])", systemImage: "trash") }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topStrip
            ScrollView {
                VStack(alignment: .leading, spacing: m.s(8)) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: m.s(8)) { transport; display; patternSection; master }
                    }
                    sequencer
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: m.s(8)) { pads; sound; stepSection; effects }
                    }
                }
                .padding(m.s(10))
            }
        }
        .background(LinearGradient(colors: [HW.chassisTop, HW.chassis], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.08)))
        .environment(\.colorScheme, .dark)
    }

    // ---------------------------------------------------------------- building blocks
    private func section<C: View>(_ title: String, _ extra: String? = nil, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: m.s(6)) {
            HStack(spacing: m.s(6)) {
                Text(title).font(.system(size: m.s(8.5), weight: .bold)).kerning(2).foregroundStyle(HW.print)
                if let e = extra { Text(e).font(.system(size: m.s(8.5), weight: .bold)).kerning(1.4).foregroundStyle(HW.led) }
            }
            c()
        }
        .padding(m.s(8))
        .background(RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: [HW.recess, Color(red: 0.086, green: 0.09, blue: 0.1)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(LinearGradient(colors: [Color.black.opacity(0.9), Color.white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)))
    }
    private func oled<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        c().font(.system(size: m.s(11), weight: .semibold, design: .monospaced)).foregroundStyle(HW.cyan)
            .padding(.horizontal, m.s(7)).padding(.vertical, m.s(4))
            .background(RoundedRectangle(cornerRadius: 4).fill(HW.oled).overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black, lineWidth: 1)))
    }
    private func knob(_ key: String, _ label: String, size: CGFloat = 42) -> some View {
        let p = DrumParams.byKey[key]!
        let bip = p.min < 0 && p.max > 0
        return VJKnob(value: Binding(get: { DrumParams.norm(p, d.value(key)) }, set: { store.setDrum(key, DrumParams.denorm(p, $0)) }),
                      label: label, text: DrumParams.format(p, d.value(key)), def: DrumParams.norm(p, p.def),
                      center: bip ? DrumParams.norm(p, 0) : nil, size: size, path: "drums:" + key)
    }

    // ---------------------------------------------------------------- top strip (brushed aluminium)
    private var topStrip: some View {
        HStack(spacing: m.s(8)) {
            Text(DrumParams.name.uppercased()).font(.system(size: m.s(13), weight: .heavy)).kerning(5).foregroundStyle(Color(white: 0.1))
            Text("6-TRACK DRUM SYNTH").font(.system(size: m.s(8), weight: .semibold)).kerning(2.5).foregroundStyle(Color(white: 0.18))
            Spacer()
            if !d.preset.isEmpty {
                Text(d.preset).font(.system(size: m.s(10), weight: .bold)).kerning(1).foregroundStyle(Color(white: 0.18)).lineLimit(1)
            }
            HWButton(title: d.on ? "ON" : "OFF", on: d.on, small: true) { store.setDrumsOn(!d.on) }
            HWButton(title: "PRESETS", small: true) { showPresets = true }
                .accessibilityLabel("Drum presets")
                .sheet(isPresented: $showPresets) {
                    PresetBrowser(kind: .drums).environmentObject(store).environment(\.vjTheme, store.theme).environment(\.vjMetrics, m)
                }
                // a track's sample: WAV or FLAC (one importer for the whole panel; the track comes from the menu)
                .fileImporter(isPresented: $pickSample, allowedContentTypes: [.wav] + ["flac", "wave"].compactMap { UTType(filenameExtension: $0) }, allowsMultipleSelection: false) { r in
                    if case .success(let urls) = r, let u = urls.first { store.importDrumSample(sampleTrack, from: u) }
                }
            HWButton(title: "CLOSE", small: true) { store.showDrums = false; dismiss() }
        }
        .padding(.horizontal, m.s(12)).padding(.vertical, m.s(7))
        .background(LinearGradient(colors: [Color(white: 0.5), Color(white: 0.34), Color(white: 0.28)], startPoint: .top, endPoint: .bottom)
            .overlay(Rectangle().fill(Color.white.opacity(0.4)).frame(height: 1), alignment: .top)
            .overlay(Rectangle().fill(Color.black).frame(height: 1), alignment: .bottom))
    }

    // ---------------------------------------------------------------- transport · display · pattern · master
    private var transport: some View {
        section("TRANSPORT") {
            HStack(spacing: m.s(6)) {
                HWButton(title: "PLAY", on: live.playing > 0, wide: true) { store.drumPlay(true) }
                HWButton(title: "STOP", wide: true) { store.drumPlay(false) }
                HWButton(title: "REC", on: store.drumRec, led: HW.red, wide: true) { store.setDrumRecord(!store.drumRec) }
            }
        }
    }
    private var display: some View {
        let playing = live.playing == 1
        let st = playing ? max(0, live.steps[trk]) + 1 : 0
        let chainText = d.chainOn && !d.chain.isEmpty ? "CHAIN \(live.chainPos + 1)/\(d.chain.count)" : "LOOP"
        return section("DISPLAY") {
            oled {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(playing ? "▶" : live.playing > 0 ? "…" : "■") PAT \(String(format: "%02d", (playing ? live.pattern : d.sel) + 1))  \(chainText)")
                    HStack(spacing: 0) { Text(String(format: "%.1f", store.comp.bpm)).foregroundStyle(HW.led); Text(" BPM   STEP \(String(format: "%02d/%02d", st, pat.tr[trk].len))") }
                    HStack(spacing: 0) { Text("T\(trk + 1) \(trackName(trk))"); if store.drumRec { Text("  ● REC").foregroundStyle(HW.led) }; if !d.on { Text("  OFF") } }
                }
            }
            .frame(minWidth: m.s(190), alignment: .leading)
        }
    }
    private var patternSection: some View {
        section("PATTERN", d.chainOn ? "CHAIN" : "LOOP") {
            HStack(spacing: m.s(5)) {
                ForEach(0..<8, id: \.self) { p in
                    HWButton(title: "\(p + 1)", on: live.playing == 1 && live.pattern == p, square: true, selected: p == d.sel, dot: d.pats[p].hasNotes) { store.selectDrumPattern(p) }
                        .accessibilityLabel("Pattern \(p + 1)")
                }
            }
            HStack(spacing: m.s(5)) {
                HWButton(title: "CHAIN", on: d.chainOn, led: HW.cyan, small: true) { store.setDrumChainOn(!d.chainOn) }
                HWButton(title: "+ \(d.sel + 1)", small: true) { store.addToDrumChain() }
                HWButton(title: "⌫", small: true) { store.dropFromDrumChain() }
                if d.chain.isEmpty { Text("no chain — tap + to add the selected pattern").font(.system(size: m.s(9), design: .monospaced)).foregroundStyle(HW.print) }
                ForEach(Array(d.chain.enumerated()), id: \.offset) { i, p in
                    Text("\(p + 1)").font(.system(size: m.s(10), weight: .semibold, design: .monospaced))
                        .foregroundStyle(live.playing == 1 && d.chainOn && live.chainPos == i ? Color.black : HW.legend)
                        .padding(.horizontal, m.s(4)).background(RoundedRectangle(cornerRadius: 3).fill(live.playing == 1 && d.chainOn && live.chainPos == i ? HW.led : Color(white: 0.04)))
                }
            }
            HStack(spacing: m.s(5)) {
                Text("BARS").font(.system(size: m.s(8.5), weight: .bold)).kerning(1.5).foregroundStyle(HW.print)
                ForEach([1, 2, 4], id: \.self) { n in HWButton(title: "\(n)", on: pat.bars == n, small: true) { store.setDrumBars(n) } }
                HWButton(title: "COPY", small: true) { clip = pat; store.flash("Pattern \(d.sel + 1) copied") }
                HWButton(title: "PASTE", small: true) { if let c = clip { store.pasteDrumPattern(c) } }
                HWButton(title: "CLEAR", small: true) { store.clearDrumPattern() }
            }
        }
    }
    private var master: some View {
        section("MASTER") { HStack(spacing: m.s(4)) { knob("dr.swing", "Swing"); knob("dr.warmth", "Warmth"); knob("dr.level", "Level") } }
    }

    // ---------------------------------------------------------------- sequencer
    private var sequencer: some View {
        section("SEQUENCER", "PATTERN \(d.sel + 1)") {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: m.s(4)) {
                    HStack(spacing: m.s(5)) {
                        Text("TRACK").frame(width: m.s(78), alignment: .leading); Text("M").frame(width: m.s(28)); Text("S").frame(width: m.s(28))
                        HStack(spacing: 0) { ForEach(["1", "5", "9", "13"], id: \.self) { Text($0).frame(width: m.s(31) * 4, alignment: .leading) } }
                        Text("LENGTH").frame(width: m.s(84), alignment: .leading); Text("DIV").frame(width: m.s(62), alignment: .leading)
                        Spacer(minLength: 0)
                        HWButton(title: "EDIT", on: edit, led: HW.cyan, small: true) { edit.toggle() }
                            .accessibilityHint("On: tapping a step selects it for editing instead of switching it on or off")
                    }
                    .font(.system(size: m.s(7.5), weight: .bold)).kerning(1.5).foregroundStyle(HW.print)
                    ForEach(0..<6, id: \.self) { t in trackRow(t) }
                }
            }
        }
    }
    private func trackRow(_ t: Int) -> some View {
        let k = "t\(t + 1)", tr = pat.tr[t], muted = d.value(k + ".mute") > 0.5
        return HStack(spacing: m.s(5)) {
            Button { trk = t } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(trackName(t)).font(.system(size: m.s(9.5), weight: .bold)).kerning(1.2).foregroundStyle(HW.legend)
                    Text("TRACK \(t + 1)").font(.system(size: m.s(7), weight: .semibold)).kerning(1).foregroundStyle(HW.print)
                }
                .frame(width: m.s(64), height: m.s(34), alignment: .leading).padding(.horizontal, m.s(7))
                .background(HWKeyShape(on: live.lit[t], led: HW.led, selected: t == trk))
            }
            .buttonStyle(HWPress())
            .contextMenu { sampleMenu(t) }
            .accessibilityLabel("Track \(t + 1), \(trackName(t))")
            .accessibilityHint("Touch and hold to import a sample")
            HWButton(title: "M", on: muted, small: true) { store.setDrum(k + ".mute", muted ? 0 : 1) }.accessibilityLabel("Mute track \(t + 1)")
            HWButton(title: "S", on: d.value(k + ".solo") > 0.5, led: HW.cyan, small: true) { store.setDrum(k + ".solo", d.value(k + ".solo") > 0.5 ? 0 : 1) }.accessibilityLabel("Solo track \(t + 1)")
            HStack(spacing: m.s(3)) {
                ForEach(0..<16, id: \.self) { s in
                    StepKey(step: tr.s[s], playhead: live.steps[t] == s, selected: t == trk && s == step, beyond: s >= tr.len, muted: muted)
                        .frame(width: m.s(28), height: m.s(34))
                        .padding(.leading, s % 4 == 0 && s > 0 ? m.s(3) : 0)
                        .onTapGesture { if edit { select(t, s) } else { store.toggleDrumStep(t, s); if store.comp.drums.pats[d.sel].tr[t].s[s] != nil { select(t, s) } } }
                        .onLongPressGesture(minimumDuration: 0.38) { select(t, s) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Track \(t + 1) step \(s + 1)").accessibilityValue(tr.s[s] == nil ? "off" : "on")
                        .accessibilityAddTraits(.isButton)
                }
            }
            HStack(spacing: m.s(3)) {
                HWButton(title: "−", small: true) { store.setDrumLength(t, tr.len - 1) }
                oled { Text(String(format: "%02d", tr.len)) }
                HWButton(title: "+", small: true) { store.setDrumLength(t, tr.len + 1) }
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Track \(t + 1) length")
            Menu {
                ForEach(DrumParams.divNames.indices, id: \.self) { i in Button(DrumParams.divNames[i]) { store.setDrumDivision(t, i) } }
            } label: { oled { Text(DrumParams.divNames[tr.div]).frame(width: m.s(44), alignment: .leading) } }
            .accessibilityLabel("Track \(t + 1) timing division")
        }
    }
    private func select(_ t: Int, _ s: Int) { trk = t; step = s }

    // ---------------------------------------------------------------- pads · sound · step · effects
    private var pads: some View {
        section("PERFORMANCE") {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(m.s(80)), spacing: m.s(8)), count: 3), spacing: m.s(8)) {
                ForEach(0..<6, id: \.self) { t in
                    DrumPad(number: t + 1, name: trackName(t), lit: live.lit[t], selected: t == trk) { vel in store.drumHit(t, velocity: vel); if trk != t { trk = t } }
                        .frame(width: m.s(80), height: m.s(80))
                        .contextMenu { sampleMenu(t) }
                }
            }
            Text("Higher on a pad plays harder. With REC lit and the pattern playing, hits are written to the nearest step. MIDI notes 36, 38, 42, 46, 39, 45 on the drum channel play the pads too.")
                .font(.system(size: m.s(9))).foregroundStyle(HW.print).frame(width: m.s(256), alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var sound: some View {
        let k = "t\(trk + 1)"
        let sampled = store.drumSampleName(trk) != nil
        return section("SOUND", "TRACK \(trk + 1) · \(trackName(trk))") {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(m.s(62)), spacing: m.s(4)), count: 4), spacing: m.s(4)) {
                ForEach(0..<8, id: \.self) { i in
                    HWButton(title: ["KICK", "SNARE", "C.HAT", "O.HAT", "CLAP", "TOM", "RIM", "BELL"][i], on: !sampled && Int(d.value(k + ".model").rounded()) == i, small: true) {
                        if sampled { store.removeDrumSample(trk) }   // choosing a model goes back to the synthesised sound
                        store.setDrum(k + ".model", Float(i))
                    }
                }
            }
            HStack(spacing: m.s(4)) {
                HWButton(title: sampled ? "SAMPLE ✓" : "SAMPLE…", on: sampled, small: true) { sampleTrack = trk; pickSample = true }
                    .accessibilityLabel(sampled ? "Replace the sample" : "Import a sample")
                if sampled {
                    Text("Tune, decay (full = play to the end), tone (low-pass), level, pan, crush and sends shape the sample.")
                        .font(.system(size: m.s(8.5))).foregroundStyle(HW.print).frame(width: m.s(200), alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(m.s(62)), spacing: m.s(2)), count: 5), spacing: m.s(6)) {
                knob(k + ".tune", "Tune"); knob(k + ".decay", "Decay"); knob(k + ".tone", "Tone"); knob(k + ".snap", "Snap"); knob(k + ".level", "Level")
                knob(k + ".pan", "Pan"); knob(k + ".bits", "Bits"); knob(k + ".rate", "Rate"); knob(k + ".dly", "Delay"); knob(k + ".rev", "Reverb")
            }
            // bend: a small, quiet pair — rate 0 Hz holds the bend; above that the pitch swings ± the bend at that rate
            HStack(spacing: m.s(2)) {
                Rectangle().fill(Color(white: 0.16)).frame(width: 1, height: m.s(44))
                knob(k + ".bend", "Bend", size: 30); knob(k + ".brate", "Bend rate", size: 30)
            }
            .opacity(0.9)
        }
    }
    private var stepSection: some View {
        let st = step >= 0 ? pat.tr[trk].s[step] : nil
        return section("STEP", step >= 0 ? "T\(trk + 1) · \(String(format: "%02d", step + 1))" : "—") {
            if step < 0 {
                Text("Hold a step (or turn EDIT on and tap one) to set its velocity, pan, pitch, ratchet, crush, delay, reverb and chance.")
                    .font(.system(size: m.s(9))).foregroundStyle(HW.print).frame(width: m.s(170), alignment: .leading).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: m.s(4)) {
                    VJKnob(value: Binding(get: { st?.vel ?? 0.8 }, set: { v in store.setDrumStep(trk, step) { $0.vel = v } }), label: "Velocity", text: "\(Int(((st?.vel ?? 0.8) * 127).rounded()))", def: 0.8)
                    VJKnob(value: Binding(get: { ((st?.pan ?? 0) + 1) / 2 }, set: { v in store.setDrumStep(trk, step) { $0.pan = abs(v * 2 - 1) < 0.03 ? 0 : v * 2 - 1 } }), label: "Pan",
                           text: { let p = st?.pan ?? 0; return abs(p) < 0.03 ? "C" : (p < 0 ? "L" : "R") + "\(Int((abs(p) * 100).rounded()))" }(), def: 0.5, center: 0.5)
                    VJKnob(value: Binding(get: { Float((st?.pitch ?? 0) + 12) / 24 }, set: { v in store.setDrumStep(trk, step) { $0.pitch = Int((v * 24 - 12).rounded()) } }), label: "Pitch",
                           text: "\((st?.pitch ?? 0) > 0 ? "+" : "")\(st?.pitch ?? 0) st", def: 0.5, center: 0.5)
                }
                // the step's own effects and its chance of playing
                HStack(spacing: m.s(4)) {
                    VJKnob(value: Binding(get: { st?.crush ?? 0 }, set: { v in store.setDrumStep(trk, step) { $0.crush = v < 0.02 ? 0 : v } }), label: "Crush",
                           text: { let c = st?.crush ?? 0; return c <= 0 ? "OFF" : "\(16 - Int((c * 14).rounded())) bit" }(), def: 0)
                    VJKnob(value: Binding(get: { st?.dly ?? 0 }, set: { v in store.setDrumStep(trk, step) { $0.dly = v < 0.01 ? 0 : v } }), label: "Delay", text: "\(Int(((st?.dly ?? 0) * 100).rounded()))", def: 0)
                    VJKnob(value: Binding(get: { st?.rev ?? 0 }, set: { v in store.setDrumStep(trk, step) { $0.rev = v < 0.01 ? 0 : v } }), label: "Reverb", text: "\(Int(((st?.rev ?? 0) * 100).rounded()))", def: 0)
                    VJKnob(value: Binding(get: { st?.prob ?? 1 }, set: { v in store.setDrumStep(trk, step) { $0.prob = v > 0.99 ? 1 : v } }), label: "Chance", text: "\(Int(((st?.prob ?? 1) * 100).rounded()))%", def: 1)
                }
                HStack(spacing: m.s(4)) {
                    Text("RATCHET").font(.system(size: m.s(8.5), weight: .bold)).kerning(1.4).foregroundStyle(HW.print)
                    ForEach(1...4, id: \.self) { n in HWButton(title: "×\(n)", on: (st?.rat ?? 1) == n, small: true) { store.setDrumStep(trk, step) { $0.rat = n } } }
                }
                HWButton(title: st == nil ? "STEP OFF" : "STEP ON", on: st != nil, small: true) { if st == nil { store.setDrumStep(trk, step) { _ in } } else { store.clearDrumStep(trk, step) } }
            }
        }
    }
    private var effects: some View {
        section("EFFECTS") {
            HStack(alignment: .top, spacing: m.s(4)) {
                VStack(spacing: m.s(2)) {
                    Text("DELAY").font(.system(size: m.s(8.5), weight: .bold)).kerning(1.1).foregroundStyle(HW.print)
                    Menu {
                        ForEach(DrumParams.divNames.indices, id: \.self) { i in Button(DrumParams.divNames[i]) { store.setDrum("dr.dlydiv", Float(i)) } }
                    } label: { oled { Text(DrumParams.divNames[min(DrumParams.divNames.count - 1, Int(d.value("dr.dlydiv").rounded()))]) } }
                    .accessibilityLabel("Delay time")
                }
                knob("dr.dlyfb", "Feedback"); knob("dr.dlytone", "D.Tone"); knob("dr.revsize", "Rev size"); knob("dr.revdamp", "Damping")
            }
            HStack(spacing: m.s(5)) {
                HWButton(title: "PING-PONG", on: d.value("dr.dlypp") > 0.5, small: true) { store.setDrum("dr.dlypp", d.value("dr.dlypp") > 0.5 ? 0 : 1) }
                HWButton(title: "HAT CHOKE", on: d.value("dr.choke") > 0.5, small: true) { store.setDrum("dr.choke", d.value("dr.choke") > 0.5 ? 0 : 1) }
                Menu {
                    ForEach(0...16, id: \.self) { c in Button(c == 0 ? "Any channel" : "Channel \(c)") { store.setDrum("dr.ch", Float(c)) } }
                } label: { oled { Text(Int(d.value("dr.ch")) == 0 ? "MIDI ANY" : "MIDI CH \(Int(d.value("dr.ch")))") } }
                .accessibilityLabel("Drum MIDI channel")
            }
        }
    }
}

// ---------------------------------------------------------------- hardware controls (shared by the panel)
/// Pressed look for raised controls: moves down a point and loses its drop shadow.
struct HWPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.offset(y: configuration.isPressed ? 1 : 0).brightness(configuration.isPressed ? -0.06 : 0)
    }
}
/// A raised key face: lit from above (light top edge, shadow underneath), with a status LED.
struct HWKeyShape: View {
    var on = false
    var led: Color = HW.led
    var selected = false
    var showLED = true
    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(LinearGradient(colors: [HW.keyTop, HW.key, Color(red: 0.137, green: 0.145, blue: 0.157)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(LinearGradient(colors: [Color.white.opacity(0.2), Color.black.opacity(0.8)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if showLED { Circle().fill(on ? led : HW.ledLow).frame(width: 6, height: 6).shadow(color: on ? led : .clear, radius: 3).padding(5) }
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? HW.cyan : .clear, lineWidth: 2).padding(-2))
            .shadow(color: .black.opacity(0.7), radius: 2, y: 2)
    }
}
struct HWButton: View {
    @Environment(\.vjMetrics) var m
    let title: String
    var on = false
    var led: Color = HW.led
    var small = false
    var wide = false
    var square = false
    var selected = false
    var dot = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: m.s(square ? 13 : (small ? 9 : 11)), weight: .bold)).kerning(square ? 0 : 1.6).foregroundStyle(HW.legend)
                .padding(.horizontal, m.s(small ? 8 : 12))
                .frame(minWidth: m.s(square ? 34 : (wide ? 64 : (small ? 30 : 44))), minHeight: m.s(small ? 28 : 36))
                .background(HWKeyShape(on: on, led: led, selected: selected))
                .overlay(alignment: .topLeading) { if dot { Circle().fill(Color(white: 0.42)).frame(width: 4, height: 4).padding(5) } }
        }
        .buttonStyle(HWPress())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// An illuminated sequencer key: LED bar on top (amber active, orange accent, white playhead), small marks for ratchet / pitch.
struct StepKey: View {
    @Environment(\.vjMetrics) var m
    let step: DrumStep?
    let playhead: Bool
    let selected: Bool
    let beyond: Bool
    let muted: Bool
    var body: some View {
        let ledColor: Color = playhead ? Color(red: 1, green: 0.95, blue: 0.87) : (step == nil ? Color(red: 0.106, green: 0.086, blue: 0.067) : ((step!.vel >= 0.9) ? HW.accent : HW.led))
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: playhead ? [Color(white: 0.33), Color(white: 0.23)] : [Color(white: 0.205), Color(white: 0.14)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(LinearGradient(colors: [Color.white.opacity(0.15), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1.5)
            Capsule().fill(ledColor).frame(height: m.s(4)).padding(.horizontal, m.s(6)).padding(.top, m.s(4))
                .shadow(color: (step != nil || playhead) ? ledColor.opacity(0.8) : .clear, radius: 3)
                .saturation(muted ? 0.2 : 1)
            if let s = step, s.rat > 1 || s.pitch != 0 || s.prob < 1 {
                Text((s.rat > 1 ? "×\(s.rat)" : "") + (s.pitch != 0 ? (s.pitch > 0 ? "+" : "") + "\(s.pitch)" : "") + (s.prob < 1 ? "\(Int((s.prob * 100).rounded()))%" : ""))
                    .font(.system(size: m.s(7), weight: .semibold, design: .monospaced)).foregroundStyle(HW.print)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, m.s(3))
            }
            if let s = step, s.crush > 0 || s.dly > 0 || s.rev > 0 {
                Circle().fill(HW.cyan).frame(width: m.s(3), height: m.s(3)).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, m.s(4)).padding(.top, m.s(10))   // the step has its own effects
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(selected ? HW.cyan : .clear, lineWidth: 2))
        .opacity(beyond ? 0.25 : 1)
        .allowsHitTesting(!beyond)
    }
}
/// A rubber performance pad: raised, soft-edged, LED strip on top; higher on the pad plays harder.
struct DrumPad: View {
    @Environment(\.vjMetrics) var m
    let number: Int
    let name: String
    let lit: Bool
    let selected: Bool
    let hit: (Int) -> Void
    @State private var down = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(RadialGradient(colors: lit ? [Color(white: 0.27), Color(white: 0.17), Color(white: 0.125)] : [Color(white: 0.23), Color(white: 0.15), Color(white: 0.115)],
                                         center: .top, startRadius: 0, endRadius: g.size.height * 1.1))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(LinearGradient(colors: [Color.white.opacity(0.13), Color.black.opacity(0.9)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
                    .shadow(color: .black.opacity(down ? 0.4 : 0.75), radius: down ? 1 : 3, y: down ? 1 : 4)
                Capsule().fill(lit ? HW.led : Color(red: 0.17, green: 0.125, blue: 0.08)).frame(width: g.size.width * 0.4, height: 3.5)
                    .shadow(color: lit ? HW.led : .clear, radius: 4).frame(maxHeight: .infinity, alignment: .top).padding(.top, 7)
                Text("\(number)").font(.system(size: m.s(10), weight: .bold)).foregroundStyle(HW.print)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(7)
                Text(name).font(.system(size: m.s(10), weight: .bold)).kerning(2).foregroundStyle(HW.legend)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
            }
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(selected ? HW.cyan : .clear, lineWidth: 2).padding(-2))
            .scaleEffect(down ? 0.985 : 1).offset(y: down ? 2 : 0)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { e in
                    guard !down else { return }
                    down = true
                    hit(Int(50 + 77 * min(max(1 - e.startLocation.y / max(1, g.size.height), 0), 1)))
                }
                .onEnded { _ in down = false })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pad \(number), \(name)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hit(100) }
    }
}
