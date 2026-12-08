import Foundation

/// 🎲 Randomise a source's or effect's parameters, ↶ undo the last roll (same rules as web/perform.js):
/// stepped parameters (Variant, Style, Backdrop, Count…) land on whole numbers; Audio and Mix are left alone.
extension VJStore {
    static let randomStep: Set<String> = ["Variant", "Style", "Backdrop", "Mode", "Count", "Copies", "Sides", "Segments", "Levels", "Phosphor",
                                          "Input", "Shape", "Landscape", "Face", "Shape A", "Shape B", "Pattern", "Scheme", "Nodes", "Rings", "Moons", "Spokes", "Blocks"]
    static let randomKeep: Set<String> = ["Audio", "Mix"]

    public func randomize(_ o: ParamOwner, defs: [ParamDef]) {
        guard let before = paramsAndMods(o)?.params else { return }
        randomUndo = (owner: o, params: before)
        mutate(o) { p, _ in
            for d in defs where !VJStore.randomKeep.contains(d.name) {
                var v = Float.random(in: d.min...max(d.min, d.max))
                if VJStore.randomStep.contains(d.name) { v = v.rounded() }
                p[d.name] = v
            }
        }
    }
    public func canUndoRandomize(_ o: ParamOwner) -> Bool { randomUndo?.owner == o }
    public func undoRandomize() {
        guard let u = randomUndo else { return }
        mutate(u.owner) { p, _ in p = u.params }
        randomUndo = nil
    }
}
