import SwiftUI

/// Welcome screen and guided tour. The tour works in its own four-layer set (the set you had open is kept and offered
/// back at the end), adding one source per step:
///   1 Starfield on layer 1 · 2 Polygon Tunnel on layer 2 (change its shape) · 3 Spirograph on layer 3 (shape + LFO)
///   4 a Text layer reading "VEKTUR VJ" on layer 4 (change the words and style) · 5 finish.
/// Skip leaves the tour at any point; "Don't show again" (welcome and tour) and Settings → Welcome & guided tour
/// decide whether the welcome screen appears at start-up.
struct TourStep {
    let title: String
    let body: String
    let layer: Int?
}

enum Tour {
    static let steps: [TourStep] = [
        TourStep(title: "Layer 1 · Starfield",
                 body: "Starfield is playing on layer 1. Each row of the clip grid is a layer (layer 1 is at the bottom) and each column is a scene. Tap a slot to play it; touch and hold for its menu. New sources come from Sources in the left rail.",
                 layer: 0),
        TourStep(title: "Layer 2 · Polygon Tunnel",
                 body: "Polygon Tunnel now plays on layer 2, over the stars. Its settings are in the panel at the bottom (Clip tab, Source card). Drag Sides to change the shape: 3 is a triangle, 4 a square, up to 12 for a near-circle. Twist bends the tunnel.",
                 layer: 1),
        TourStep(title: "Layer 3 · Spirograph",
                 body: "Spirograph is on layer 3. In the Source card, drag Ratio to change the curve's shape. Then tap the ~ beside Ratio and choose LFO: the shape now morphs by itself. Use the amount slider that appears to set how far it moves.",
                 layer: 2),
        TourStep(title: "Layer 4 · Text",
                 body: "A Text layer reading VEKTUR VJ is on layer 4. In the Source card, tap the text and type your own words. In the Text style card, pick a font, then an animation style.",
                 layer: 3),
        TourStep(title: "You're ready",
                 body: "That's the core of Vektur VJ: layers, sources and their settings, and modulation. Explore Drums and Synth in the left rail, the Dice to randomise, and the zoom below it for more room. Settings → User guide explains everything.",
                 layer: nil),
    ]
}

extension VJStore {
    func startTour() {
        tourSavedSet = comp
        var layers = (0..<4).map { Layer(index: $0) }
        layers[0].name = "Stars"; layers[1].name = "Tunnel"; layers[2].name = "Spiro"; layers[3].name = "Text"
        replaceComposition(Composition(name: "Vektur VJ Tour", layers: layers))
        showWelcome = false
        goTourStep(0)
    }

    func goTourStep(_ i: Int) {
        let i = min(max(0, i), Tour.steps.count - 1)
        tourStep = i
        // add every source up to this step (going back keeps what is already there)
        for s in 0...i { if let l = Tour.steps[s].layer { placeTourSource(l) } }
        if let l = Tour.steps[i].layer, comp.layers.indices.contains(l) { select(l, 0, tab: .clip) }
    }

    private func placeTourSource(_ l: Int) {
        while comp.layers.count <= l { addLayer() }
        let want = ["stars", "polytunnel", "spirograph"]
        let existing = comp.layers[l].clips.first ?? nil
        if l < 3 {
            if existing?.gen != want[l] { comp.layers[l].clips[0] = .generator(want[l]); engine.requestThumbnail(comp.layers[l].clips[0]!.id) }
        } else if existing?.kind != .text {
            var t = Clip.text("VEKTUR VJ"); t.name = "Vektur VJ"
            comp.layers[l].clips[0] = t
            engine.requestThumbnail(t.id)
        }
        if comp.layers[l].active != 0 { trigger(l, 0, now: true) }
    }

    /// Ends the tour: keep the tour set, or go back to the set that was open before it.
    func endTour(keepTourSet: Bool) {
        if !keepTourSet, let s = tourSavedSet { replaceComposition(s) }
        tourSavedSet = nil
        tourStep = nil
    }
}

/// Shown over the interface: the welcome card, or the tour card (the interface stays usable behind the tour card).
struct WelcomeTourOverlay: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    var body: some View {
        if store.showWelcome { WelcomeCard() }
        else if let i = store.tourStep { TourCard(index: i) }
    }
}

private struct WelcomeCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                if let img = DMTBrand.logo { Image(uiImage: img).resizable().scaledToFit().frame(width: 110, height: 110).accessibilityHidden(true) }
                Text("Welcome to Vektur VJ").font(.system(size: 24, weight: .bold)).foregroundStyle(theme.text)
                Text("A live visual instrument: layers of generators, video and text, mixed and played like music, driven by sound, a synth and a drum machine.")
                    .font(.system(size: 14)).foregroundStyle(theme.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text("The guided tour builds a four-layer set step by step (your current set is kept and offered back at the end).")
                    .font(.system(size: 13)).foregroundStyle(theme.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button { store.startTour() } label: {
                    Text("Start the guided tour").font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 10).fill(theme.accent))
                }
                .buttonStyle(.plain)
                Button { store.showWelcome = false } label: {
                    Text("Skip").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(theme.text).overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.line))
                }
                .buttonStyle(.plain)
                DontShowAgainToggle()
            }
            .padding(24)
            .frame(maxWidth: 440)
            .background(RoundedRectangle(cornerRadius: 16).fill(theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.line))
            .shadow(color: .black.opacity(0.5), radius: 24)
            .padding(24)
        }
        .accessibilityAddTraits(.isModal)
    }
}

private struct DontShowAgainToggle: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    var body: some View {
        Button { store.prefs.tourAtLaunch.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: store.prefs.tourAtLaunch ? "square" : "checkmark.square.fill")
                    .foregroundStyle(store.prefs.tourAtLaunch ? theme.muted : theme.accent)
                Text("Don't show this at start-up").font(.system(size: 13)).foregroundStyle(theme.text)
            }
            .frame(minHeight: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Don't show the welcome screen at start-up")
        .accessibilityValue(store.prefs.tourAtLaunch ? "off" : "on")
    }
}

private struct TourCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    let index: Int
    @State private var drag: CGSize = .zero
    @State private var settled: CGSize = .zero
    var body: some View {
        let step = Tour.steps[index], last = index == Tour.steps.count - 1
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Capsule().fill(theme.line).frame(width: 36, height: 5).frame(maxWidth: .infinity)   // drag handle
            }
            HStack {
                Text("TOUR \(index + 1) / \(Tour.steps.count)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(theme.accent)
                Spacer()
                if !last {
                    Button("Skip tour") { store.endTour(keepTourSet: true) }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.muted)
                }
            }
            Text(step.title).font(.system(size: 18, weight: .bold)).foregroundStyle(theme.text)
            Text(step.body).font(.system(size: 14)).foregroundStyle(theme.text).fixedSize(horizontal: false, vertical: true)
            if last {
                HStack(spacing: 8) {
                    button("Keep this set", primary: true) { store.endTour(keepTourSet: true) }
                    if store.tourSavedSet != nil { button("Back to my set", primary: false) { store.endTour(keepTourSet: false) } }
                }
                DontShowAgainToggle()
            } else {
                HStack(spacing: 8) {
                    if index > 0 { button("Back", primary: false) { store.goTourStep(index - 1) } }
                    button("Next", primary: true) { store.goTourStep(index + 1) }
                }
            }
        }
        .padding(16)
        .frame(width: 380)
        .background(RoundedRectangle(cornerRadius: 14).fill(theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.accent.opacity(0.7), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.45), radius: 18)
        .offset(x: settled.width + drag.width, y: settled.height + drag.height)
        .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { v in
            settled.width += v.translation.width; settled.height += v.translation.height; drag = .zero
        })
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 70)
        .accessibilityElement(children: .contain)
    }

    private func button(_ title: String, primary: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .bold)).padding(.horizontal, 16).frame(minHeight: 42)
                .foregroundStyle(primary ? theme.accentText : theme.text)
                .background(RoundedRectangle(cornerRadius: 8).fill(primary ? theme.accent : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(primary ? theme.accent : theme.line))
        }
        .buttonStyle(.plain)
    }
}
