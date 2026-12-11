import SwiftUI

/// Vektur Spectra panel: every synth parameter by section (generated from SpectraParams, the same table the C++ engine
/// and the web build use), live envelope shapes, and a playable keyboard with octave, velocity, hold, sustain, pitch
/// bend and mod wheel. Opens docked (60 %) so the output and grid stay visible; drag up for full screen.
struct SynthPanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) private var dismiss
    @State private var collapsed: Set<String> = []
    @State private var voices = 0
    @State private var peak: Float = 0
    @State private var tab = "Sound"
    @State private var showPresets = false
    private let tabs: [(String, [String])] = [
        ("Sound", ["Osc 1", "Osc 2", "Oscillators", "Sub", "Noise", "Mixer", "Filter", "Amp envelope", "Filter envelope", "Mod envelope"]),
        ("Modulation", ["LFO 1", "LFO 2", "LFO 3", "Mod matrix"]),
        ("Perform", ["XY pad", "Morph pad", "Arpeggiator", "Voices", "Macros"]),
        ("Effects", ["Chorus", "Phaser", "Delay", "Reverb"]),
        ("Visual link", []),
    ]
    private let meterTimer = Timer.publish(every: 1.0 / 15, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: m.s(6)) {
            header
            HStack(spacing: m.s(6)) {
                ForEach(tabs, id: \.0) { t in Chip(title: t.0, on: tab == t.0) { tab = t.0 } }
                Spacer()
            }
            ScrollView(.vertical) {
                let secs = tabs.first { $0.0 == tab }?.1 ?? []
                LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(300)), spacing: m.s(8), alignment: .top)], spacing: m.s(8)) {
                    ForEach(secs.filter { $0 != "Mod matrix" && $0 != "Macros" }, id: \.self) { sec in sec == "XY pad" ? AnyView(xyCard) : sec == "Morph pad" ? AnyView(morphCard) : AnyView(card(sec)) }
                }
                if secs.contains("Mod matrix") { matrixCard.padding(.top, m.s(8)) }
                if secs.contains("Macros") { macrosCard.padding(.top, m.s(8)) }
                if tab == "Visual link" { VisualLinkCards(meters: store.meters) }
            }
            SynthKeyboardBar()
        }
        .padding(m.s(10))
        .background(theme.panel)
        .onReceive(meterTimer) { _ in
            voices = store.comp.synth.on ? store.spectra.activeVoices : 0
            peak = max(peak * 0.7, store.spectra.takePeak())
        }
    }

    private var header: some View {
        HStack(spacing: m.s(8)) {
            Text(SpectraParams.synthName.uppercased()).font(.system(size: m.s(15), weight: .bold)).kerning(1.5).foregroundStyle(theme.accent)
            Chip(title: store.comp.synth.on ? "ON" : "OFF", on: store.comp.synth.on) { store.setSynthOn(!store.comp.synth.on) }
                .accessibilityLabel("Synth power")
            ZStack(alignment: .leading) {
                Capsule().fill(theme.line)
                Capsule().fill(theme.accent2).frame(width: m.s(80) * CGFloat(min(1, peak * 1.25)))
            }.frame(width: m.s(80), height: m.s(6))
            Text("\(voices) voice\(voices == 1 ? "" : "s")").font(.system(size: m.s(11))).foregroundStyle(theme.muted).monospacedDigit()
            Spacer()
            SmallButton(title: store.comp.synth.preset.isEmpty ? "Presets" : "Presets · " + store.comp.synth.preset, a11y: "Synth presets") { showPresets = true }
                .lineLimit(1)
                .sheet(isPresented: $showPresets) {
                    PresetBrowser(kind: .synth).environmentObject(store).environment(\.vjTheme, store.theme).environment(\.vjMetrics, m)
                }
            SmallButton(title: "Panic") { store.spectra.panic() }
            SmallButton(title: "Init") { store.resetSynthSound() }
            SmallButton(title: "Close") { store.showSynth = false }
        }
    }

    private func card(_ sec: String) -> some View {
        let params = SpectraParams.all.filter { $0.section == sec }
        let shut = collapsed.contains(sec)
        return VStack(alignment: .leading, spacing: m.s(4)) {
            Button { if shut { collapsed.remove(sec) } else { collapsed.insert(sec) } } label: {
                HStack {
                    Text(sec.uppercased()).font(.system(size: m.s(11), weight: .bold)).kerning(1).foregroundStyle(theme.accent)
                    Spacer(); Image(systemName: shut ? "chevron.right" : "chevron.down").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !shut {
                if sec.hasSuffix("envelope") { EnvelopeShape(prefix: sec == "Amp envelope" ? "aenv" : sec == "Filter envelope" ? "fenv" : "menv").frame(height: m.s(48)) }
                if sec.hasPrefix("LFO ") { LfoScope(k: Int(sec.dropFirst(4)) ?? 1).frame(height: m.s(48)) }
                ForEach(params, id: \.key) { p in control(p) }
                if sec == "Arpeggiator" { help("Hold a chord and the arpeggiator plays it as a pattern, in time with the set’s tempo (or the host’s). Latch keeps it going after you let go; a new chord replaces it. Every step is a new note, so the note-on pulse in Visual link fires on each one.") }
                if sec == "Delay" { help("Tempo sync on: the delay uses Division at the set’s tempo. Off: it uses Time.") }
                if sec == "Voices" {
                    Text("MIDI: notes on the synth's channel play it while it is on, instead of launching clips. Pitch bend, mod wheel (vibrato) and sustain pedal work too. With MIDI Learn on, touch a slider to map a knob.")
                        .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(m.s(8))
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
    }

    @ViewBuilder private func control(_ p: SpectraParam) -> some View {
        switch p.kind {
        case .choice, .toggle:
            let opts = p.kind == .toggle ? ["Off", "On"] : p.choices
            let cur = Int(store.comp.synth.value(p.key).rounded())
            HStack(alignment: .firstTextBaseline, spacing: m.s(6)) {
                Text(p.name).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(86), alignment: .trailing)
                if opts.count > 12 || opts.joined().count > 64 {
                    Menu {
                        ForEach(opts.indices, id: \.self) { i in Button(opts[i]) { store.setSynth(p.key, Float(i)) } }
                    } label: { Text(opts[min(max(cur, 0), opts.count - 1)]).font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.text)
                        .padding(.horizontal, m.s(10)).frame(minHeight: m.s(34)).overlay(Capsule().stroke(theme.line)) }
                } else {
                    FlowChips { ForEach(opts.indices, id: \.self) { i in Chip(title: opts[i], on: cur == i) { store.setSynth(p.key, Float(i)) } } }
                }
            }
        case .cont, .int:
            HStack(spacing: m.s(6)) {
                Text(p.name).font(.system(size: m.s(12))).foregroundStyle(theme.muted).frame(width: m.s(86), alignment: .trailing).lineLimit(1)
                VJSlider(value: Binding(get: { SpectraParams.norm(p, store.comp.synth.value(p.key)) },
                                        set: { store.setSynth(p.key, SpectraParams.denorm(p, $0)) }),
                         range: 0...1, def: SpectraParams.norm(p, p.def), path: "synth:\(p.key)", height: m.s(32), label: p.name)
                Text(SpectraParams.format(p, store.comp.synth.value(p.key))).font(.system(size: m.s(11)).monospacedDigit())
                    .foregroundStyle(theme.text).frame(width: m.s(66), alignment: .trailing)
            }
        }
    }
}

extension SynthPanel {
    /// A compact dropdown for one choice parameter.
    func menu(_ key: String) -> some View {
        let p = SpectraParams.byKey[key]!
        let cur = min(max(Int(store.comp.synth.value(key).rounded()), 0), p.choices.count - 1)
        return Menu {
            ForEach(p.choices.indices, id: \.self) { i in Button(p.choices[i]) { store.setSynth(key, Float(i)) } }
        } label: {
            Text(p.choices[cur]).font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, m.s(8)).frame(minHeight: m.s(32))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.line))
        }
        .accessibilityLabel(p.name)
    }
    /// A bare slider for one continuous parameter (value shown at the right).
    func mini(_ key: String) -> some View {
        let p = SpectraParams.byKey[key]!
        return HStack(spacing: m.s(4)) {
            VJSlider(value: Binding(get: { SpectraParams.norm(p, store.comp.synth.value(key)) }, set: { store.setSynth(key, SpectraParams.denorm(p, $0)) }),
                     range: 0...1, def: SpectraParams.norm(p, p.def), path: "synth:\(key)", height: m.s(30), label: p.name)
            Text(SpectraParams.format(p, store.comp.synth.value(key))).font(.system(size: m.s(11)).monospacedDigit()).foregroundStyle(theme.text).frame(width: m.s(44), alignment: .trailing)
        }
    }
    func shell<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: m.s(6)) {
            Text(title.uppercased()).font(.system(size: m.s(11), weight: .bold)).kerning(1).foregroundStyle(theme.accent)
            content()
        }
        .padding(m.s(8)).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2)).overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
    }
    var matrixCard: some View {
        shell("Mod matrix") {
            Text("Each slot sends a source to a destination. Amount sets how far (− turns it upside down); Curve shapes the response.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            Grid(alignment: .leading, horizontalSpacing: m.s(6), verticalSpacing: m.s(5)) {
                GridRow { Text(""); Text("Source"); Text(""); Text("Destination"); Text("Amount"); Text("Curve") }
                    .font(.system(size: m.s(10), weight: .semibold)).foregroundStyle(theme.muted)
                ForEach(1...8, id: \.self) { i in
                    GridRow {
                        Text("\(i)").font(.system(size: m.s(12), weight: .bold)).foregroundStyle(theme.accent)
                        menu("mm\(i).src")
                        Text("→").foregroundStyle(theme.muted)
                        menu("mm\(i).dst")
                        mini("mm\(i).amt").frame(minWidth: m.s(150))
                        menu("mm\(i).curve")
                    }
                }
            }
        }
    }
    var macrosCard: some View {
        shell("Macros") {
            Text("Each macro moves up to three targets at once. They can also be Mod matrix sources, MIDI-learned, or automated from the host.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(220)), spacing: m.s(8), alignment: .top)], spacing: m.s(8)) {
                ForEach(0..<SpectraParams.macroNames.count, id: \.self) { i in
                    VStack(alignment: .leading, spacing: m.s(5)) {
                        Text(SpectraParams.macroNames[i].uppercased()).font(.system(size: m.s(12), weight: .bold)).kerning(1.2).foregroundStyle(theme.accent)
                        mini("mac\(i + 1).val")
                        ForEach(1...3, id: \.self) { j in
                            HStack(spacing: m.s(4)) { menu("mac\(i + 1).d\(j)").frame(maxWidth: .infinity); mini("mac\(i + 1).a\(j)").frame(maxWidth: .infinity) }
                        }
                    }
                    .padding(m.s(6)).overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.line))
                }
            }
        }
    }
    private func help(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    /// A/B/C/D morph pad (stage 4): four stored sounds in the corners, blended by the dot.
    var morphCard: some View {
        let snaps = store.comp.synth.snaps
        let on = store.comp.synth.value("abcd.on") > 0.5
        return shell("Morph pad") {
            HStack(spacing: m.s(6)) {
                Text("Morph").font(.system(size: m.s(12))).foregroundStyle(theme.muted)
                Chip(title: "Off", on: !on) { store.setSynth("abcd.on", 0) }
                Chip(title: "On", on: on) { store.setSynth("abcd.on", 1) }
            }
            GeometryReader { g in
                let side = min(g.size.width, m.s(220))
                let x = CGFloat(store.comp.synth.value("abcd.x")), y = CGFloat(store.comp.synth.value("abcd.y"))
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 6).fill(theme.bg).overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                    Path { p in p.move(to: CGPoint(x: side / 2, y: 0)); p.addLine(to: CGPoint(x: side / 2, y: side)); p.move(to: CGPoint(x: 0, y: side / 2)); p.addLine(to: CGPoint(x: side, y: side / 2)) }
                        .stroke(theme.line)
                    ForEach(0..<4, id: \.self) { i in
                        Text(VJStore.snapNames[i]).font(.system(size: m.s(11), weight: .bold))
                            .foregroundStyle(snaps[i] != nil ? Color.black : theme.muted)
                            .padding(.horizontal, m.s(5)).padding(.vertical, m.s(2))
                            .background(RoundedRectangle(cornerRadius: 4).fill(snaps[i] != nil ? theme.accent : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(snaps[i] != nil ? Color.clear : theme.line))
                            .position(x: i % 2 == 0 ? m.s(14) : side - m.s(14), y: i < 2 ? m.s(14) : side - m.s(14))
                    }
                    Circle().fill(theme.accent).frame(width: m.s(22), height: m.s(22)).shadow(color: theme.accent, radius: 8)
                        .position(x: x * side, y: (1 - y) * side)
                }
                .frame(width: side, height: side)
                .opacity(on ? 1 : 0.55)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                    store.setSynth("abcd.x", Float(min(max(e.location.x / side, 0), 1)))
                    store.setSynth("abcd.y", Float(min(max(1 - e.location.y / side, 0), 1)))
                })
                .onTapGesture(count: 2) { store.setSynth("abcd.x", 0.5); store.setSynth("abcd.y", 0.5) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Morph pad")
                .accessibilityValue("X \(Int(x * 100)) percent, Y \(Int(y * 100)) percent")
                .frame(maxWidth: .infinity)
            }
            .frame(height: m.s(220))
            ForEach(0..<4, id: \.self) { i in
                HStack(spacing: m.s(6)) {
                    Text(VJStore.snapNames[i]).font(.system(size: m.s(13), weight: .bold)).foregroundStyle(theme.text).frame(width: m.s(16))
                    Text(snaps[i] != nil ? "stored" : "empty — follows the current sound").font(.system(size: m.s(10))).foregroundStyle(theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SmallButton(title: "Store") { store.storeSynthSnapshot(i) }
                    SmallButton(title: "Recall") { store.recallSynthSnapshot(i) }.disabled(snaps[i] == nil)
                    SmallButton(title: "Clear") { store.clearSynthSnapshot(i) }.disabled(snaps[i] == nil)
                }
            }
            help("Shape a sound and Store it in a corner; do the same for the others, then switch Morph on and drag between them. While Morph is on you hear the blend, not the panel’s sliders — Recall a corner to edit it. The pad position can be mapped to MIDI, automated by a host, and used as a Visual link signal.")
            mini("abcd.x"); mini("abcd.y")
        }
    }

    var xyCard: some View {
        shell("XY pad") {
            GeometryReader { g in
                let side = min(g.size.width, m.s(220))
                let x = CGFloat(store.comp.synth.value("xy.x")), y = CGFloat(store.comp.synth.value("xy.y"))
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 6).fill(theme.bg).overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                    Path { p in p.move(to: CGPoint(x: side / 2, y: 0)); p.addLine(to: CGPoint(x: side / 2, y: side)); p.move(to: CGPoint(x: 0, y: side / 2)); p.addLine(to: CGPoint(x: side, y: side / 2)) }
                        .stroke(theme.line)
                    Circle().fill(theme.accent).frame(width: m.s(22), height: m.s(22)).shadow(color: theme.accent, radius: 8)
                        .position(x: x * side, y: (1 - y) * side)
                }
                .frame(width: side, height: side)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                    store.setSynth("xy.x", Float(min(max(e.location.x / side, 0), 1)))
                    store.setSynth("xy.y", Float(min(max(1 - e.location.y / side, 0), 1)))
                })
                .onTapGesture(count: 2) { store.setSynth("xy.x", 0.5); store.setSynth("xy.y", 0.5) }
                .accessibilityLabel("XY pad")
                .frame(maxWidth: .infinity)
            }
            .frame(height: m.s(220))
            Text("The centre is “no change”; double-tap to return there.").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            HStack { Text("X →").font(.system(size: m.s(12))).foregroundStyle(theme.muted); menu("xy.xdst") }
            mini("xy.xamt")
            HStack { Text("Y →").font(.system(size: m.s(12))).foregroundStyle(theme.muted); menu("xy.ydst") }
            mini("xy.yamt")
        }
    }
}

/// One cycle of an LFO's shape with a dot running at its real rate (synced ones follow the beat).
private struct LfoScope: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    let k: Int
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            let s = store.comp.synth
            let wave = Int(s.value("lfo\(k).wave").rounded()), ph = Double(s.value("lfo\(k).phase"))
            let uni = s.value("lfo\(k).pol") > 0.5, sync = s.value("lfo\(k).sync") > 0.5
            let divs: [Double] = [16, 8, 4, 2, 4.0 / 3, 1.5, 1, 2.0 / 3, 0.75, 0.5, 1.0 / 3, 0.25, 1.0 / 6, 0.125]
            let div = divs[min(max(Int(s.value("lfo\(k).div").rounded()), 0), divs.count - 1)]
            let rate = sync ? Double(store.comp.bpm) / 60 / div : Double(s.value("lfo\(k).rate"))
            let t = (sync ? store.engine.currentPhase / div : ctx.date.timeIntervalSinceReferenceDate * rate).truncatingRemainder(dividingBy: 1)
            Canvas { g, size in
                func shape(_ q: Double) -> Double {
                    let p = q - floor(q)
                    switch wave {
                    case 0: return sin(2 * .pi * p)
                    case 1: return p < 0.25 ? 4 * p : (p < 0.75 ? 2 - 4 * p : 4 * p - 4)
                    case 2: return 2 * p - 1
                    case 3: return 1 - 2 * p
                    case 4: return p < 0.5 ? 1 : -1
                    case 5: return p < 0.25 ? 1 : -1
                    default:
                        let seg = floor(p * 6), f = p * 6 - seg
                        func r(_ i: Double) -> Double { let v = sin(i * 12.9898 + Double(k) * 7.1) * 43758.5453; return (v - floor(v)) * 2 - 1 }
                        let a = r(seg), b = r(seg + 1)
                        return wave == 7 || wave == 9 ? a + (b - a) * f * f * (3 - 2 * f) : a
                    }
                }
                func y(_ v: Double) -> CGFloat {
                    let n: Double = uni ? 1 - (v * 0.5 + 0.5) : 0.5 - v * 0.5  // same mapping as web/synth.js
                    let h: CGFloat = size.height - 8
                    return CGFloat(n) * h + 4
                }
                var path = Path()
                for i in 0...90 { let p = Double(i) / 90; let pt = CGPoint(x: CGFloat(p) * size.width, y: y(shape(p + ph))); if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) } }
                g.stroke(path, with: .color(theme.accent), lineWidth: 2)
                let dot = CGPoint(x: CGFloat(t) * size.width, y: y(shape(t + ph)))
                g.fill(Path(ellipseIn: CGRect(x: dot.x - 5, y: dot.y - 5, width: 10, height: 10)), with: .color(theme.accent2))
            }
        }
        .accessibilityLabel("LFO \(k) shape")
    }
}

/// ADSR drawn with the engine's own curve law (curve 0 ≈ linear … 1 strongly exponential).
private struct EnvelopeShape: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    let prefix: String
    var body: some View {
        let s = store.comp.synth
        let a = Double(s.value("\(prefix).a")), d = Double(s.value("\(prefix).d")), su = Double(s.value("\(prefix).s"))
        let r = Double(s.value("\(prefix).r")), cu = Double(s.value("\(prefix).curve"))
        Canvas { ctx, size in
            let hold = max(0.25, (a + d + r) * 0.35), tot = a + d + r + hold
            let x = { (t: Double) in 4 + t / tot * (size.width - 8) }, y = { (v: Double) in size.height - 4 - v * (size.height - 8) }
            let ra = pow(10, 2 - 2.5 * cu), rd = pow(10, 2 - 5.5 * cu)
            func shape(_ f: Double, _ ratio: Double) -> Double { (1 + ratio) * (1 - exp(-f * log((1 + ratio) / ratio))) }
            var path = Path(); path.move(to: CGPoint(x: x(0), y: y(0)))
            for i in 0...30 { let f = Double(i) / 30; path.addLine(to: CGPoint(x: x(f * a), y: y(min(1, shape(f, ra))))) }
            for i in 0...30 { let f = Double(i) / 30; path.addLine(to: CGPoint(x: x(a + f * d), y: y(su + (1 - su) * max(0, 1 - shape(f, rd))))) }
            path.addLine(to: CGPoint(x: x(a + d + hold), y: y(su)))
            for i in 0...30 { let f = Double(i) / 30; path.addLine(to: CGPoint(x: x(a + d + hold + f * r), y: y(su * max(0, 1 - shape(f, rd))))) }
            ctx.stroke(path, with: .color(theme.accent), lineWidth: 2)
        }
        .accessibilityLabel("Envelope shape")
    }
}

/// Keyboard with octave, velocity, hold (latch), sustain, pitch-bend and mod-wheel strips. Each key has its own touch,
/// so chords work with several fingers.
struct SynthKeyboardBar: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var octave = 4
    @State private var velocity: Float = 100
    @State private var hold = false
    @State private var sustain = false
    @State private var down: Set<Int> = []
    @State private var latched: Set<Int> = []
    @State private var bend: Float = 0
    @State private var wheel: Float = 0

    var body: some View {
        HStack(alignment: .top, spacing: m.s(6)) {
            VStack(spacing: m.s(5)) {
                HStack(spacing: m.s(5)) {
                    SmallButton(title: "Oct −") { shiftOctave(-1) }
                    SmallButton(title: "Oct +") { shiftOctave(1) }
                }
                HStack(spacing: m.s(5)) {
                    Chip(title: "Hold", on: hold) { hold.toggle(); if !hold { latched.forEach { store.synthNoteOff($0) }; latched = [] } }
                    Chip(title: "Sustain", on: sustain) { sustain.toggle(); store.synthCC(64, sustain ? 127 : 0) }
                }
                HStack(spacing: m.s(4)) {
                    Text("Vel").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                    VJSlider(value: $velocity, range: 1...127, def: 100, height: m.s(28), label: "Velocity")
                    Text("\(Int(velocity))").font(.system(size: m.s(11)).monospacedDigit()).foregroundStyle(theme.text).frame(width: m.s(26))
                }
                Text("C\(octave)").font(.system(size: m.s(11))).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: m.s(170))
            strip("Bend", value: bend * 0.5 + 0.5, spring: true) { v in bend = v * 2 - 1; store.synthBend(bend) }
            strip("Mod", value: wheel, spring: false) { v in wheel = v; store.synthCC(1, Int(v * 127)) }
            keys
        }
        .frame(height: m.s(124))
        .onDisappear { (down.union(latched)).forEach { store.synthNoteOff($0) }; down = []; latched = [] }
    }

    private func shiftOctave(_ d: Int) {
        down.forEach { store.synthNoteOff($0) }; down = []   // never leave a note hanging when the range moves
        octave = min(8, max(0, octave + d))
    }

    private func strip(_ name: String, value: Float, spring: Bool, set: @escaping (Float) -> Void) -> some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 5).fill(theme.bg).overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.line))
                Text(name).font(.system(size: m.s(9))).foregroundStyle(theme.muted).padding(.top, 3)
                RoundedRectangle(cornerRadius: 3).fill(theme.accent).frame(height: m.s(8)).padding(.horizontal, 3)
                    .offset(y: CGFloat(1 - value) * (g.size.height - m.s(8)))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { e in set(Float(min(max(1 - e.location.y / g.size.height, 0), 1))) }
                .onEnded { _ in if spring { set(0.5) } })
        }
        .frame(width: m.s(38))
        .accessibilityLabel(name)
    }

    private var keys: some View {
        GeometryReader { g in
            let span = g.size.width > 900 ? 3 : 2
            let base = 12 * (octave + 1)
            let whites = (0...(span * 12)).map { base + $0 }.filter { ![1, 3, 6, 8, 10].contains($0 % 12) }
            let ww = g.size.width / CGFloat(whites.count)
            ZStack(alignment: .topLeading) {
                ForEach(whites, id: \.self) { n in
                    let i = whites.firstIndex(of: n)!
                    key(n, black: false).frame(width: ww - 1, height: g.size.height).offset(x: CGFloat(i) * ww)
                }
                ForEach(whites, id: \.self) { n in
                    if [0, 2, 5, 7, 9].contains(n % 12), n + 1 <= base + span * 12 {
                        let i = whites.firstIndex(of: n)!
                        key(n + 1, black: true).frame(width: ww * 0.6, height: g.size.height * 0.6).offset(x: CGFloat(i + 1) * ww - ww * 0.3)
                    }
                }
            }
        }
    }

    private func key(_ n: Int, black: Bool) -> some View {
        let lit = down.contains(n) || latched.contains(n)
        return RoundedRectangle(cornerRadius: 4)
            .fill(lit ? theme.accent : (black ? Color(white: 0.07) : Color(white: 0.92)))
            .overlay(alignment: .bottom) {
                if !black && n % 12 == 0 { Text("C\(n / 12 - 1)").font(.system(size: m.s(9), weight: .semibold)).foregroundStyle(.gray).padding(.bottom, 3) }
            }
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.6)))
            .zIndex(black ? 1 : 0)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down.contains(n) else { return }
                    if !store.comp.synth.on { store.setSynthOn(true) }
                    down.insert(n)
                    if hold { if latched.contains(n) { latched.remove(n); store.synthNoteOff(n) } else { latched.insert(n); store.synthNoteOn(n, velocity: Int(velocity)) } }
                    else { store.synthNoteOn(n, velocity: Int(velocity)) }
                }
                .onEnded { _ in down.remove(n); if !hold { store.synthNoteOff(n) } })
            .accessibilityLabel("Note \(n)")
            .accessibilityAddTraits(.isButton)
    }
}
