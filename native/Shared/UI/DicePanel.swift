import SwiftUI

/// The dice window (rail → Dice): choose All layers or pick layers, then roll any of the five dice as often as you
/// like. Undo returns the set to how it was before the last roll.
struct DicePanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var allLayers = true
    @State private var picked: Set<Int> = []
    @State private var spins: [DiceTarget: Int] = [:]
    private let m = VJMetrics()

    private var layers: [Int] { allLayers ? Array(store.comp.layers.indices) : picked.sorted() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(text: "Randomise on")
                    HStack(spacing: 8) {
                        Chip(title: "All layers", on: allLayers) { allLayers = true }
                        Chip(title: "Selected layers", on: !allLayers) {
                            allLayers = false
                            if picked.isEmpty, store.comp.layers.indices.contains(store.sel.l) { picked = [store.sel.l] }
                        }
                    }
                    if !allLayers {
                        FlowChips {
                            ForEach(Array(store.comp.layers.indices.reversed()), id: \.self) { l in
                                Chip(title: store.comp.layers[l].name, on: picked.contains(l)) {
                                    if picked.contains(l) { picked.remove(l) } else { picked.insert(l) }
                                }
                                .accessibilityValue(picked.contains(l) ? "chosen" : "not chosen")
                            }
                        }
                    }

                    SectionLabel(text: "Roll")
                    ForEach(DiceTarget.allCases) { t in dieRow(t) }

                    HStack(spacing: 10) {
                        Button { roll(DiceTarget.allCases) } label: {
                            Label("Roll everything", systemImage: "sparkles")
                                .font(.system(size: 14, weight: .bold)).padding(.horizontal, 14).frame(minHeight: 44)
                                .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 8).fill(theme.accent))
                        }
                        .buttonStyle(.plain)
                        Button { store.undoDice() } label: {
                            Label("Undo last roll", systemImage: "arrow.uturn.backward")
                                .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                                .foregroundStyle(store.diceUndo == nil ? theme.muted : theme.text)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.line))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.diceUndo == nil)
                    }
                    .padding(.top, 4)
                    Text("Each die can be rolled again and again. Undo goes back one roll. The dice skip effects that keep a history of frames, so a roll never adds a large memory load.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
            }
            .background(theme.panel)
            .navigationTitle("Dice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .environment(\.vjMetrics, m)
    }

    private func dieRow(_ t: DiceTarget) -> some View {
        let blocked = t.perLayer && layers.isEmpty
        return HStack(spacing: 12) {
            Button { roll([t]) } label: {
                DiceCubeIcon(color: blocked ? theme.muted : theme.accent, pips: theme.accent2)
                    .frame(width: 34, height: 34)
                    .rotationEffect(.degrees(Double(spins[t, default: 0]) * 90))
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: spins[t, default: 0])
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 10).fill(theme.panel2))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.line))
            }
            .buttonStyle(.plain)
            .disabled(blocked)
            .accessibilityLabel("Roll \(t.title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text)
                Text(t.perLayer ? t.detail : t.detail + " (all layers)").font(.system(size: 12)).foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func roll(_ ts: [DiceTarget]) {
        // one undo step for "Roll everything": keep the set from before the first die
        let before = store.comp
        for t in ts where !(t.perLayer && layers.isEmpty) {
            store.rollDice(t, layers: layers)
            spins[t, default: 0] += 1
        }
        if ts.count > 1 { store.diceUndo = before }
    }
}
