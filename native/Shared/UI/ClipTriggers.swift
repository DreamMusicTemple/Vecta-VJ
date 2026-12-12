import SwiftUI

/// Clip triggers: every source that launches clips — the 16 drum pads and the three synths — in one screen, with its
/// clips, how a hit picks and plays them, how long they play, which hits count, what happens after N launches, its
/// choke group and a punch-in held while the clip plays.
struct ClipTriggersSheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var open: Int?

    private var keys: [Int] { Array(0..<DrumParams.tracks) + (0..<VJStore.synthCount).map { 100 + $0 } }
    private func title(_ k: Int) -> String {
        k >= 100 ? "Synth \(k - 99)" : "Pad \(k + 1) · \(store.drumSampleName(k) ?? DrumParams.models[min(7, max(0, Int(store.comp.drums.value("t\(k + 1).model").rounded())))])"
    }
    private func summary(_ pc: PadClip) -> String {
        if pc.play == "off" || (pc.clips.isEmpty && !pc.usesLayer) { return "no clips" }
        var s = "\(pc.usesLayer ? "layer \(pc.layer + 1)" : "\(pc.clips.count) clip\(pc.clips.count == 1 ? "" : "s")") · \(PadClip.plays.first { $0.0 == pc.play }?.1 ?? pc.play)"
        if pc.len > 0 { s += " · " + (PadClip.lengths.first { $0.0 == pc.len }?.1 ?? "") }
        if pc.hasBehaviour { s += " · rules" }
        return s
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    Text("Drag clips onto MPC pads, or hold a clip → Attach to a drum pad / synth. A source launches one of its clips each time it plays (pad hit, sequencer step, MIDI, or a synth note).")
                        .font(.footnote).foregroundStyle(theme.muted).padding(.horizontal, 4)
                    ForEach(keys, id: \.self) { k in
                        let pc = store.triggerRules(k)
                        VStack(alignment: .leading, spacing: 0) {
                            Button { open = open == k ? nil : k } label: {
                                HStack {
                                    Circle().fill(k >= 100 ? theme.accent2 : DrumPanel.laneColors[k % DrumPanel.laneColors.count]).frame(width: 10, height: 10)
                                    Text(title(k)).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text).lineLimit(1)
                                    Spacer()
                                    Text(summary(pc)).font(.system(size: 12)).foregroundStyle(pc.play == "off" || pc.clips.isEmpty && !pc.usesLayer ? theme.muted : theme.accent)
                                    Image(systemName: open == k ? "chevron.down" : "chevron.right").foregroundStyle(theme.muted)
                                }
                                .padding(12).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if open == k {
                                TriggerRulesEditor(key: k).padding([.horizontal, .bottom], 12)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                }
                .padding(12)
            }
            .background(theme.panel)
            .navigationTitle("Clip triggers")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// One source's rules (also shown on the MPC page for the selected pad).
struct TriggerRulesEditor: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    let key: Int

    private func label(_ t: String) -> some View {
        Text(t).font(.system(size: 10, weight: .heavy)).kerning(1.2).foregroundStyle(theme.muted).padding(.top, 6)
    }
    private func set(_ f: (inout PadClip) -> Void) { var n = store.triggerRules(key); f(&n); store.setTriggerRules(key, n) }

    var body: some View {
        let pc = store.triggerRules(key)
        let layers = store.comp.layers
        VStack(alignment: .leading, spacing: 6) {
            if !pc.usesLayer {
                if pc.clips.isEmpty {
                    Text("No clips yet.").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted)
                } else {
                    FlowChips {
                        ForEach(Array(pc.clips.enumerated()), id: \.offset) { i, r in
                            Button { set { $0.clips.remove(at: i) } } label: {
                                HStack(spacing: 4) {
                                    Text("\(i + 1)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(theme.muted)
                                    Text(store.clip(r.l, r.c)?.name ?? "missing").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.muted)
                                }
                                .padding(.horizontal, 8).frame(minHeight: 32).foregroundStyle(theme.text)
                                .background(Capsule().fill(theme.bg)).overlay(Capsule().stroke(theme.line))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clip \(i + 1), \(store.clip(r.l, r.c)?.name ?? "missing"). Tap to remove it")
                        }
                    }
                }
                if let sel = store.selectedClip {
                    Chip(title: "Add the selected clip (“\(sel.name)”)") {
                        if key >= 100 { store.addClipToSynth(key - 100, store.sel) } else { store.addClipToPad(key, store.sel) }
                    }
                }
            }
            label("WHICH CLIP")
            FlowChips { ForEach(PadClip.picks, id: \.0) { p in Chip(title: p.1, on: pc.pick == p.0) { set { $0.pick = p.0; if $0.play == "off" { $0.play = "launch" } } } } }
            if pc.usesLayer {
                PopMenu {
                    ForEach(layers.indices, id: \.self) { l in Button("Layer \(l + 1) · \(layers[l].name)") { set { $0.layer = l } } }
                } label: { Text("Layer \(pc.layer + 1)").font(.system(size: 13, weight: .semibold)) }
            }
            label("HOW IT PLAYS")
            FlowChips { ForEach(PadClip.plays, id: \.0) { p in Chip(title: p.1, on: pc.play == p.0) { set { $0.play = p.0 } } } }
            label("LENGTH")
            FlowChips { ForEach(PadClip.lengths, id: \.0) { l in Chip(title: l.0 == 0 && pc.play == "oneshot" ? "Sound's length" : l.1, on: pc.len == l.0) { set { $0.len = l.0; if l.0 > 0 && $0.play == "off" { $0.play = "launch" } } } } }
            label("WHICH HITS LAUNCH")
            HStack(spacing: 8) {
                Text("Every").font(.system(size: 13))
                Stepper("\(pc.every == 1 ? "hit" : "\(ordinal(pc.every)) hit")", value: Binding(get: { pc.every }, set: { v in set { $0.every = v } }), in: 1...32).font(.system(size: 13, weight: .semibold))
            }
            HStack(spacing: 8) {
                Text("Chance \(Int((pc.chance * 100).rounded()))%").font(.system(size: 13)).frame(width: 110, alignment: .leading)
                VJSlider(value: Binding(get: { pc.chance }, set: { v in set { $0.chance = v } }), range: 0...1, def: 1, height: 30, label: "Chance")
            }
            HStack(spacing: 8) {
                Text("Softest \(Int((pc.minVel * 127).rounded()))").font(.system(size: 13)).frame(width: 110, alignment: .leading)
                VJSlider(value: Binding(get: { pc.minVel }, set: { v in set { $0.minVel = v } }), range: 0...1, def: 0, height: 30, label: "Minimum velocity")
            }
            label("AFTER A NUMBER OF LAUNCHES")
            HStack(spacing: 8) {
                Stepper(pc.count == 0 ? "Off" : "After \(pc.count) launch\(pc.count == 1 ? "" : "es")", value: Binding(get: { pc.count }, set: { v in set { $0.count = v } }), in: 0...64)
                    .font(.system(size: 13, weight: .semibold))
            }
            if pc.count > 0 {
                FlowChips { ForEach(PadClip.actions, id: \.0) { a in Chip(title: a.1, on: pc.action == a.0) { set { $0.action = a.0 } } } }
                if pc.action == "scene" {
                    PopMenu {
                        ForEach(0..<store.sceneCount, id: \.self) { i in Button(store.sceneName(i)) { set { $0.scene = i } } }
                    } label: { Text("Scene: \(store.sceneName(min(pc.scene, max(0, store.sceneCount - 1))))").font(.system(size: 13, weight: .semibold)) }
                }
            }
            label("CHOKE GROUP")
            FlowChips {
                Chip(title: key < 100 ? "Pad's drum group" : "None", on: pc.choke == 0) { set { $0.choke = 0 } }
                ForEach(1...8, id: \.self) { g in Chip(title: "\(g)", on: pc.choke == g) { set { $0.choke = g } } }
            }
            Text("Sources in the same group stop each other's clips — like an open and a closed hi-hat.").font(.system(size: 11)).foregroundStyle(theme.muted)
            label("PUNCH-IN WHILE IT PLAYS")
            FlowChips {
                Chip(title: "None", on: pc.punch < 0) { set { $0.punch = -1 } }
                ForEach(PerformLane.punchNames.indices, id: \.self) { j in Chip(title: PerformLane.punchNames[j], on: pc.punch == j) { set { $0.punch = j } } }
            }
        }
    }
    private func ordinal(_ n: Int) -> String { n == 2 ? "2nd" : n == 3 ? "3rd" : "\(n)th" }
}
