import Foundation

/// What the dice window can randomise. Each has its own die; rolling again keeps generating.
public enum DiceTarget: String, CaseIterable, Identifiable, Sendable {
    case sources, effects, synth, drums, patch
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .sources: return "Sources"
        case .effects: return "Effects"
        case .synth: return "Synth presets"
        case .drums: return "Drum presets"
        case .patch: return "Patch nodes"
        }
    }
    public var detail: String {
        switch self {
        case .sources: return "A new generator in each chosen layer's playing slot (its effects stay)."
        case .effects: return "A fresh chain of one or two effects on each chosen layer, with random settings."
        case .synth: return "Loads a random factory sound into Vektur Spectra."
        case .drums: return "Loads a random factory kit and patterns into the drum machine."
        case .patch: return "New sources and effects in each chosen layer's patch (a patch is made if the slot has none)."
        }
    }
    /// Synth and drum presets are the same for every layer.
    public var perLayer: Bool { self == .sources || self == .effects || self == .patch }
}

extension VJStore {
    /// Effects the dice never picks: ones that keep a history of frames (memory) — they can still be added by hand.
    private static func diceEffects() -> [FXDef] { Library.effects.filter { $0.state != .history && $0.state != .stutter } }

    /// Randomises `what` on `layers` (indices into comp.layers). Keeps the set as it was so the roll can be undone.
    public func rollDice(_ what: DiceTarget, layers: [Int]) {
        let targets = what.perLayer ? layers.filter { comp.layers.indices.contains($0) } : []
        if what.perLayer && targets.isEmpty { flash("Choose at least one layer"); return }
        diceUndo = comp
        switch what {
        case .sources: for l in targets { rollSource(l) }
        case .effects: for l in targets { rollEffects(l) }
        case .patch: for l in targets { rollPatch(l) }
        case .synth:
            let pool = SoundPresetsFactory.synth.filter { $0.name != comp.synth.preset }
            if let pr = pool.randomElement() ?? SoundPresetsFactory.synth.randomElement() { loadSynthPreset(pr) }
        case .drums:
            let pool = SoundPresetsFactory.drums.filter { $0.name != comp.drums.preset }
            if let pr = pool.randomElement() ?? SoundPresetsFactory.drums.randomElement() { loadDrumPreset(pr) }
        }
    }

    public func undoDice() {
        guard let before = diceUndo else { return }
        diceUndo = nil
        comp = before
        syncSynth(); syncDrums()
        flash("Roll undone")
    }

    /// The slot a layer's roll goes into: the one it is playing, otherwise the selected scene's slot.
    private func diceSlot(_ l: Int) -> Int {
        let L = comp.layers[l]
        return L.active >= 0 && L.active < L.clips.count ? L.active : min(max(0, sel.c), L.clips.count - 1)
    }

    private static func randomParams(_ defs: [ParamDef], keepDefaults: Bool = false) -> [String: Float] {
        var p: [String: Float] = [:]
        for d in defs {
            if keepDefaults || VJStore.randomKeep.contains(d.name) { p[d.name] = d.def; continue }
            // land near the middle of the range more often than at the extremes: rolls look like presets, not noise
            let t = (Float.random(in: 0...1) + Float.random(in: 0...1)) / 2
            var v = d.min + t * (d.max - d.min)
            if VJStore.randomStep.contains(d.name) { v = v.rounded() }
            p[d.name] = v
        }
        return p
    }

    private func rollSource(_ l: Int) {
        let c = diceSlot(l)
        guard c >= 0 else { return }
        let current = comp.layers[l].clips[c]
        let pool = Library.gens.filter { $0.key != current?.gen }
        guard let g = pool.randomElement() else { return }
        var clip = Clip.generator(g.key)
        clip.params = VJStore.randomParams(g.params)
        if let old = current { clip.fx = old.fx; clip.speed = old.speed }   // the source changes, its effects stay
        comp.layers[l].clips[c] = clip
        engine.requestThumbnail(clip.id)
        if comp.layers[l].active != c { trigger(l, c, now: true) }
    }

    private func rollEffects(_ l: Int) {
        let pool = VJStore.diceEffects()
        guard !pool.isEmpty else { return }
        let n = Int.random(in: 1...2)
        comp.layers[l].fx = (0..<n).compactMap { _ in
            guard let f = pool.randomElement() else { return nil }
            return EffectInstance(type: f.key, params: VJStore.randomParams(f.params))
        }
    }

    private func rollPatch(_ l: Int) {
        let c = diceSlot(l)
        guard c >= 0 else { return }
        var clip = comp.layers[l].clips[c]
        if clip?.kind != .patch { clip = Clip.patch() }
        guard var g = clip?.patch else { return }
        let gens = Library.gens, fxs = VJStore.diceEffects()
        for i in g.nodes.indices {
            switch g.nodes[i].type {
            case .gen:
                if let d = gens.randomElement() { g.nodes[i].key = d.key; g.nodes[i].params = VJStore.randomParams(d.params); g.nodes[i].mods = [:] }
            case .fx:
                if let d = fxs.randomElement() { g.nodes[i].key = d.key; g.nodes[i].params = VJStore.randomParams(d.params); g.nodes[i].mods = [:] }
            case .mix:
                g.nodes[i].mode = Int.random(in: 0..<BlendMode.names.count)
                g.nodes[i].params["Mix"] = Float.random(in: 0.3...0.8)
            case .feedback:
                g.nodes[i].params["Fade"] = Float.random(in: 0.7...0.95)
            default: break
            }
        }
        clip?.patch = g
        comp.layers[l].clips[c] = clip
        if let id = clip?.id { engine.requestThumbnail(id) }
        if comp.layers[l].active != c { trigger(l, c, now: true) }
    }
}
