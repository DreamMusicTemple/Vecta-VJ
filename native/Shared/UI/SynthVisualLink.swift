import SwiftUI

/// Synth panel → Visual link tab: 8 routes (signal → visual target → amount) and live meters for every signal.
/// Same layout and wording as the web build's tab.
struct VisualLinkCards: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @ObservedObject var meters: LiveMeters

    var body: some View {
        VStack(alignment: .leading, spacing: m.s(8)) {
            presets
            routes
            signals
        }
        .alert("Save linked preset", isPresented: $naming) {
            TextField("Name", text: $draftName)
            Button("Save") { store.saveLinkedPreset(draftName) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Saves the synth's sound and its visual routes with the set.") }
    }
    @State private var naming = false
    @State private var draftName = "My linked preset"

    private var presets: some View {
        shell("Linked presets") {
            help("Each preset is a sound and its visual routes, made to play together. Load sets the synth and the routes; + Visual also puts the paired visual into the selected clip slot. Save your own sound and routes with the set below.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(320)), spacing: m.s(8))], alignment: .leading, spacing: m.s(6)) {
                ForEach(LinkedPreset.factory, id: \.name) { pr in
                    presetRow(pr.name, pr.blurb + " · Visual: " + pr.visual) {
                        SmallButton(title: "Load") { store.loadLinkedPreset(name: pr.name, p: pr.p, links: pr.links, visual: nil) }
                        SmallButton(title: "+ Visual") { store.loadLinkedPreset(name: pr.name, p: pr.p, links: pr.links, visual: pr.visual) }
                    }
                }
            }
            if !store.comp.synth.saved.isEmpty {
                Text("YOURS (SAVED WITH THE SET)").font(.system(size: m.s(10), weight: .semibold)).kerning(0.8).foregroundStyle(theme.muted).padding(.top, m.s(4))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(320)), spacing: m.s(8))], alignment: .leading, spacing: m.s(6)) {
                    ForEach(Array(store.comp.synth.saved.enumerated()), id: \.offset) { i, pr in
                        presetRow(pr.name, "\(pr.links.count) route\(pr.links.count == 1 ? "" : "s")") {
                            SmallButton(title: "Load") { store.loadLinkedPreset(name: pr.name, p: pr.p, links: pr.links, visual: pr.visual.isEmpty ? nil : pr.visual) }
                            SmallButton(title: "Delete") { if store.comp.synth.saved.indices.contains(i) { store.comp.synth.saved.remove(at: i) } }
                        }
                    }
                }
            }
            SmallButton(title: "Save current…") { draftName = "My linked preset"; naming = true }
        }
    }
    private func presetRow<B: View>(_ name: String, _ detail: String, @ViewBuilder _ buttons: () -> B) -> some View {
        HStack(spacing: m.s(6)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: m.s(13), weight: .semibold)).foregroundStyle(theme.text)
                Text(detail).font(.system(size: m.s(10))).foregroundStyle(theme.muted).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            buttons()
        }
        .padding(m.s(6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
    }

    private func shell<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: m.s(6)) {
            Text(title.uppercased()).font(.system(size: m.s(11), weight: .bold)).kerning(1).foregroundStyle(theme.accent)
            c()
        }
        .padding(m.s(8)).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
    }
    private func help(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    /// Route i, padded to 8 slots on demand.
    private func link(_ i: Int) -> Binding<VisualLink> {
        Binding(get: { i < store.comp.synth.links.count ? store.comp.synth.links[i] : VisualLink() },
                set: { v in
                    while store.comp.synth.links.count <= i { store.comp.synth.links.append(VisualLink()) }
                    store.comp.synth.links[i] = v
                })
    }

    private var routes: some View {
        shell("Visual routes") {
            help("Each route sends a synth or audio signal to a kind of visual control. It moves every playing clip and effect control of that kind (for example Scale moves Scale, Size, Zoom and Radius), or a master control. Amount sets how far; − turns it upside down. Routes add on top of what you have set and are never written into your clips. For one specific control, use its ~ button: while the synth is on, the synth signals are in its list too.")
            ForEach(0..<8, id: \.self) { i in row(i) }
            HStack(spacing: m.s(6)) {
                SmallButton(title: "Starter routes") { store.comp.synth.links = VisualLink.starter; store.flash("Starter visual routes loaded") }
                SmallButton(title: "Clear") { store.comp.synth.links = [] }
            }
        }
    }

    private func row(_ i: Int) -> some View {
        let l = link(i)
        return HStack(spacing: m.s(6)) {
            Text("\(i + 1)").font(.system(size: m.s(11)).monospacedDigit()).foregroundStyle(theme.muted).frame(width: m.s(16))
            PopMenu {
                Button("— off —") { l.wrappedValue.src = "" }
                PopSection("Synth") { ForEach(VisualLink.synthSignals, id: \.key) { s in Button(s.name) { l.wrappedValue.src = "syn:" + s.key } } }
                PopSection("Drums") { ForEach(VisualLink.drumSignals, id: \.key) { s in Button(s.name) { l.wrappedValue.src = "syn:" + s.key } } }
                PopSection("Audio (any input)") { ForEach(VisualLink.audioSignals, id: \.key) { s in Button(s.name) { l.wrappedValue.src = "aud:" + s.key } } }
            } label: { pill(l.wrappedValue.src.isEmpty ? "— off —" : VisualLink.signalName(l.wrappedValue.src)) }
            .accessibilityLabel("Route \(i + 1) signal")
            Image(systemName: "arrow.right").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            PopMenu {
                Button("— none —") { l.wrappedValue.dst = "" }
                ForEach(VisualLink.targets, id: \.key) { t in Button(t.name) { l.wrappedValue.dst = t.key } }
            } label: { pill(l.wrappedValue.dst.isEmpty ? "— none —" : VisualLink.targetName(l.wrappedValue.dst)) }
            .accessibilityLabel("Route \(i + 1) visual target")
            VJSlider(value: Binding(get: { l.wrappedValue.amt }, set: { l.wrappedValue.amt = $0 }), range: -1...1, def: 0.5, height: m.s(30), label: "Route \(i + 1) amount")
            Text("\(Int((l.wrappedValue.amt * 100).rounded()))%").font(.system(size: m.s(11)).monospacedDigit()).foregroundStyle(theme.text).frame(width: m.s(44), alignment: .trailing)
        }
    }
    private func pill(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.text).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, m.s(8)).frame(minHeight: m.s(32))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.line))
    }

    private var signals: some View {
        shell("Live signals") {
            help("What each signal is doing right now (0 to full). Play the synth or some audio to see them move.")
            let f = meters.features
            let all = (VisualLink.synthSignals + VisualLink.drumSignals).map { ("syn:" + $0.key, $0.name) } + VisualLink.audioSignals.map { ("aud:" + $0.key, $0.name) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: m.s(170)), spacing: m.s(10))], spacing: m.s(4)) {
                ForEach(all, id: \.0) { item in meter(item.0, item.1, f) }
            }
        }
    }
    private func meter(_ k: String, _ n: String, _ f: AudioFeatures) -> some View {
                    HStack(spacing: m.s(6)) {
                        Text(n).font(.system(size: m.s(11))).foregroundStyle(theme.muted).lineLimit(1).frame(width: m.s(100), alignment: .leading)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(theme.line)
                                Capsule().fill(theme.accent).frame(width: g.size.width * CGFloat(min(1, max(0, VisualLinkRuntime.signal(k, f)))))
                            }
                        }.frame(height: m.s(6))
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(n)
                    .accessibilityValue("\(Int((min(1, max(0, VisualLinkRuntime.signal(k, f))) * 100).rounded())) percent")
    }
}
