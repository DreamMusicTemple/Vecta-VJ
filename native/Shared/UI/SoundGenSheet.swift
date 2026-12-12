import SwiftUI
@_implementationOnly import VectaCBridge

/// GENERATE (from Vektur Vortex): describe a sound, or pick a type, and it is synthesised on the iPad (rule-based,
/// no network, the same seed gives the same sound) and put straight on the pad, which plays it. GENERATE AGAIN makes
/// a variation; SAVE keeps it in the library's Generated bank.
struct SoundGenSheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    @State var pad: Int
    @State private var prompt = ""
    @State private var kind = -1
    @State private var seconds: Float = 1.0
    @State private var bright: Float = 0.5
    @State private var transient: Float = 0.5
    @State private var decay: Float = 0.5
    @State private var pitch: Float = 0
    @State private var variation: Float = 0.5
    @State private var wet: Float = 0.2
    @State private var autoWet = true
    @State private var reverse = false
    @State private var seed: UInt32 = 1
    @State private var busy = false
    @State private var info = ""
    @State private var last: (data: Data, name: String)?
    @State private var pickKind = false
    @State private var pickPad = false
    @State private var openCat: String?

    static let ideas = ["punchy kick", "tight snare crack", "crisp closed hat", "808 sub drop", "metal clank", "glass shatter",
                        "laser zap", "deep cinematic hit", "water droplet", "whip crack", "vinyl noise burst", "robot voice",
                        "neuro bass", "talking bass yoy", "jump up bass", "reese bass", "fm growl", "dnb snare crack", "dnb kick", "neuro hit", "resampled monster bass"]

    private static let kinds: [(category: String, items: [(Int, String)])] = {
        var cats: [String: [(Int, String)]] = [:], order: [String] = []
        for k in 0..<Int(vsg_kind_count()) {
            let c = String(cString: vsg_category_name(vsg_kind_category(Int32(k))))
            if cats[c] == nil { order.append(c) }
            cats[c, default: []].append((k, String(cString: vsg_kind_name(Int32(k)))))
        }
        return order.map { ($0, cats[$0] ?? []) }
    }()
    private var kindName: String { kind < 0 ? "From the description" : String(cString: vsg_kind_name(Int32(kind))) }

    private var kindList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                kindRow("From the description", -1)
                ForEach(Self.kinds, id: \.category) { c in
                    Button { openCat = openCat == c.category ? nil : c.category } label: {
                        HStack {
                            Text(c.category).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text)
                            Spacer()
                            Image(systemName: openCat == c.category ? "chevron.down" : "chevron.right").foregroundStyle(theme.muted)
                        }.padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if openCat == c.category { ForEach(c.items, id: \.0) { k in kindRow(k.1, k.0, indent: 14) } }
                }
            }.padding(.vertical, 6)
        }
        .frame(width: 300).frame(minHeight: 300, idealHeight: 560, maxHeight: 700)
        .background(theme.panel)
        .onAppear { if kind >= 0 { openCat = Self.kinds.first { $0.items.contains { $0.0 == kind } }?.category } }
    }
    private func kindRow(_ t: String, _ k: Int, indent: CGFloat = 0) -> some View {
        Button { kind = k; pickKind = false } label: {
            HStack { Text(t).foregroundStyle(theme.text); Spacer(); if kind == k { Image(systemName: "checkmark").foregroundStyle(theme.accent) } }
                .padding(.leading, 14 + indent).padding(.trailing, 14).frame(minHeight: 40).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("Describe the sound: “punchy kick”, “glass shatter”, “laser zap”…", text: $prompt, axis: .vertical)
                        .textFieldStyle(.roundedBorder).font(.system(size: 16)).lineLimit(1...3)
                    FlowChips { ForEach(Self.ideas, id: \.self) { i in Chip(title: i, on: prompt == i) { prompt = i } } }
                    HStack {
                        Text("Sound type").foregroundStyle(theme.muted)
                        // popovers, not system menus: they scroll and don't blur the live output behind them
                        Button { pickKind = true } label: { Text(kindName).font(.system(size: 15, weight: .semibold)) }
                            .popover(isPresented: $pickKind) { kindList }
                        Spacer()
                        Text("Pad").foregroundStyle(theme.muted)
                        Button { pickPad = true } label: { Text("\(pad + 1)").font(.system(size: 15, weight: .semibold, design: .monospaced)) }
                            .popover(isPresented: $pickPad) {
                                LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 6), count: 4), spacing: 6) {
                                    ForEach(0..<DrumParams.tracks, id: \.self) { p in
                                        Button { pad = p; pickPad = false } label: {
                                            Text("\(p + 1)").font(.system(size: 16, weight: .bold)).frame(width: 56, height: 48)
                                                .foregroundStyle(pad == p ? theme.bg : theme.text)
                                                .background(RoundedRectangle(cornerRadius: 6).fill(pad == p ? theme.accent : theme.panel2))
                                        }.buttonStyle(.plain).accessibilityLabel("Pad \(p + 1)")
                                    }
                                }
                                .padding(12).background(theme.panel)
                            }
                    }
                    slider("Length", String(format: "%.2f s", seconds), $seconds, 0.1...8, 1)
                    slider("Brightness", pct(bright), $bright, 0...1, 0.5)
                    slider("Attack", pct(transient), $transient, 0...1, 0.5)
                    slider("Decay", pct(decay), $decay, 0...1, 0.5)
                    slider("Pitch", String(format: "%+.0f st", pitch), $pitch, -24...24, 0)
                    slider("Variation", pct(variation), $variation, 0...1, 0.5)
                    HStack {
                        Toggle("Reverb from the words", isOn: $autoWet).tint(theme.accent)
                        Toggle("Reverse", isOn: $reverse).tint(theme.accent)
                    }
                    if !autoWet { slider("Reverb", pct(wet), $wet, 0...1, 0.2) }
                    HStack(spacing: 10) {
                        Button { generate(newSeed: false) } label: {
                            Label(busy ? "Generating…" : "GENERATE → pad \(pad + 1)", systemImage: "wand.and.stars")
                                .font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent).tint(theme.accent).disabled(busy)
                        Button { generate(newSeed: true) } label: {
                            Label("AGAIN", systemImage: "dice").font(.system(size: 15, weight: .semibold)).frame(minHeight: 48)
                        }
                        .buttonStyle(.bordered).disabled(busy || last == nil)
                        .accessibilityHint("A variation with a new seed")
                    }
                    HStack {
                        Text(info.isEmpty ? "Seed \(seed)" : "\(info) · seed \(seed)").font(.system(size: 13, design: .monospaced)).foregroundStyle(theme.muted)
                        Spacer()
                        Button { store.drumHit(pad, velocity: 110) } label: { Label("Play", systemImage: "play.fill") }.disabled(last == nil)
                        Button { save() } label: { Label("Save to library", systemImage: "tray.and.arrow.down") }.disabled(last == nil)
                    }
                    Text("Sounds are made on this iPad by Vektur Vortex's sound designer: oscillators, noise, filters and resonators — no recordings and no network. The same description and seed always give the same sound.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)
                }
                .padding(16)
            }
            .background(theme.panel)
            .navigationTitle("Generate a sound")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func pct(_ v: Float) -> String { "\(Int((v * 100).rounded()))%" }
    private func slider(_ t: String, _ text: String, _ v: Binding<Float>, _ r: ClosedRange<Float>, _ def: Float) -> some View {
        HStack(spacing: 8) {
            Text(t).font(.system(size: 13)).foregroundStyle(theme.muted).frame(width: 84, alignment: .leading)
            VJSlider(value: v, range: r, def: def, label: t)
            Text(text).font(.system(size: 13, design: .monospaced)).frame(width: 64, alignment: .trailing)
        }
        .frame(height: 40)
    }

    private func generate(newSeed: Bool) {
        if newSeed { seed = UInt32.random(in: 1...999_999) }
        busy = true
        let p = prompt, k = kind, secs = Double(seconds), sd = seed, sr = 48_000
        var controls = [Double](repeating: 0.5, count: 23)
        controls[0] = Double(bright); controls[3] = Double(transient); controls[17] = Double(decay); controls[8] = Double(pitch)
        controls[19] = Double(variation); controls[9] = 0; controls[10] = 0.5; controls[11] = 0.3; controls[12] = 0
        controls[20] = 2; controls[21] = autoWet ? -1 : Double(wet); controls[22] = reverse ? 1 : 0
        let target = pad, ctl = controls
        Task.detached(priority: .userInitiated) {
            var buf = [CChar](repeating: 0, count: 128)
            let a = ctl.withUnsafeBufferPointer { c in
                buf.withUnsafeMutableBufferPointer { b in vsg_render(p, c.baseAddress, Int32(c.count), Int32(k), secs, sd, Int32(sr), nil, b.baseAddress, 128) }
            }
            var result: (Data, String, String)?
            if let a {
                let n = Int(vsg_frames(a)), rate = Double(vsg_rate(a))
                if n > 1, let l = vsg_left(a), let r = vsg_right(a) {
                    var mono = [Float](repeating: 0, count: n)
                    for i in 0..<n { mono[i] = (l[i] + r[i]) * 0.5 }
                    let kindText = String(cString: buf)
                    let name = (p.trimmingCharacters(in: .whitespaces).isEmpty ? kindText : String(p.prefix(30))) + " \(sd)"
                    result = (SampleTools.wav16(mono, rate: rate), name, kindText)
                }
                vsg_free(a)
            }
            let finalResult = result
            await MainActor.run {
                busy = false
                guard let res = finalResult else { store.flash("Nothing was generated: try another description"); return }
                info = res.2; last = (res.0, res.1)
                store.importDrumSample(target, data: res.0, fileName: res.1, ext: "wav")
                store.drumHit(target, velocity: 110)
            }
        }
    }
    private func save() {
        guard let l = last else { return }
        store.flash(SampleLibrary.save(l.data, name: l.name) != nil ? "Saved to the library's Generated bank" : "Couldn't save")
    }
}
