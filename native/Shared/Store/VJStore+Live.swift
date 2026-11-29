import Foundation

/// Live-performance building blocks: custom audio-reactive modifiers, the 8 macro sliders
/// (also AUv3 parameters 32…39) and node-patch editing. Same behaviour as web/modifiers.js and web/patch.js.
@MainActor
public extension VJStore {

    // MARK: - modifiers

    /// Creates a modifier and opens its editor. Returns its id.
    @discardableResult
    func addModifier(_ kind: ModifierDef.Kind = .env) -> String {
        let m = ModifierDef(kind: kind, index: comp.modifiers.count + 1)
        comp.modifiers.append(m)
        modifierEditor = m.id
        return m.id
    }

    func modifier(_ id: String) -> ModifierDef? { comp.modifiers.first { $0.id == id } }

    func updateModifier(_ id: String, _ body: (inout ModifierDef) -> Void) {
        guard let i = comp.modifiers.firstIndex(where: { $0.id == id }) else { return }
        var m = comp.modifiers[i]
        body(&m)
        comp.modifiers[i] = m
    }

    /// Switching type keeps the id and name and resets everything else to that type's defaults.
    func setModifierKind(_ id: String, _ kind: ModifierDef.Kind) {
        updateModifier(id) { m in
            var fresh = ModifierDef(kind: kind, index: 0)
            fresh.id = m.id; fresh.name = m.name
            m = fresh
        }
    }

    /// Deletes a modifier; every parameter that used it goes back to manual.
    func deleteModifier(_ id: String) {
        var c = comp
        c.modifiers.removeAll { $0.id == id }
        func strip(_ mods: inout [String: Modulation]) { for (k, m) in mods where m.src == .custom && m.mod == id { mods[k] = nil } }
        for i in c.master.fx.indices { strip(&c.master.fx[i].mods) }
        for l in c.layers.indices {
            for i in c.layers[l].fx.indices { strip(&c.layers[l].fx[i].mods) }
            for k in c.layers[l].clips.indices {
                guard var clip = c.layers[l].clips[k] else { continue }
                strip(&clip.mods)
                for i in clip.fx.indices { strip(&clip.fx[i].mods) }
                if var g = clip.patch { for i in g.nodes.indices { strip(&g.nodes[i].mods) }; clip.patch = g }
                c.layers[l].clips[k] = clip
            }
        }
        comp = c
        if modifierEditor == id { modifierEditor = nil }
    }

    /// Assigns a modifier straight to a parameter (long-press on the ~ button creates one and links it).
    func linkNewModifier(_ o: ParamOwner, _ name: String) {
        let id = addModifier(.env)
        mutate(o) { _, m in m[name] = Modulation(src: .custom, amt: m[name]?.amt ?? 0.5, mod: id) }
    }

    /// Validates an expression without changing anything. Returns nil when it parses.
    nonisolated static func checkExpression(_ src: String) -> String? {
        do { _ = try Expr(src); return nil } catch { return error.localizedDescription }
    }

    // MARK: - macros

    func setMacro(_ i: Int, _ v: Float) {
        guard comp.macros.indices.contains(i) else { return }
        let x = min(max(v, 0), 1)
        comp.macros[i].v = x
        if let p = comp.macros[i].path, !p.hasPrefix("macro:") { applyPath(p, x) }
    }

    func macroBinding(_ i: Int) -> (get: () -> Float, set: (Float) -> Void) {
        ({ [weak self] in self?.comp.macros[safe: i]?.v ?? 0 }, { [weak self] v in self?.setMacro(i, v) })
    }

    /// Starts / cancels assigning macro `i`: the next slider touched becomes its target.
    func toggleMacroLearn(_ i: Int) {
        macroLearn = macroLearn == i ? nil : i
        flash(macroLearn == i ? "Touch the slider Macro \(i + 1) should control" : "Cancelled")
    }

    func clearMacro(_ i: Int) { if comp.macros.indices.contains(i) { comp.macros[i].path = nil } }
    func renameMacro(_ i: Int, _ name: String) { if comp.macros.indices.contains(i) { comp.macros[i].name = name.isEmpty ? "Macro \(i + 1)" : name } }

    /// Called when any slider is touched. Returns true if a waiting macro took this slider as its target.
    @discardableResult
    func catchMacro(_ path: String?) -> Bool {
        guard let i = macroLearn, let p = path, !p.hasPrefix("macro:"), comp.macros.indices.contains(i) else { return false }
        comp.macros[i].path = p
        macroLearn = nil
        flash("Macro \(i + 1) → \(p)")
        return true
    }

    // MARK: - node patches

    func patchGraph(_ s: SlotRef) -> PatchGraph? { clip(s.l, s.c)?.patch }

    func updatePatch(_ s: SlotRef, _ body: (inout PatchGraph) -> Void) {
        guard var c = clip(s.l, s.c), var g = c.patch else { return }
        body(&g)
        c.patch = g
        comp.layers[s.l].clips[s.c] = c
    }

    /// Adds a node near the others and selects it.
    func addPatchNode(_ s: SlotRef, _ type: PatchNode.Kind, key: String? = nil) {
        updatePatch(s) { g in
            if type == .out, g.nodes.contains(where: { $0.type == .out }) { return }
            let k = g.nodes.count
            let n = PatchNode(type, key: key, x: 20 + Double((k * 37) % 300), y: 20 + Double((k * 53) % 200))
            g.nodes.append(n)
            patchSelection = n.id
        }
    }

    /// Connects an output to an input port. Refuses loops that don't pass through a Feedback node.
    @discardableResult
    func connectPatch(_ s: SlotRef, from: String, to: String, port: Int) -> Bool {
        var ok = false
        updatePatch(s) { g in ok = g.connect(from: from, to: to, port: port) }
        if !ok { flash("That makes a loop — put a Feedback node in it") }
        return ok
    }

    func disconnectPatch(_ s: SlotRef, to: String, port: Int) { updatePatch(s) { $0.disconnect(to: to, port: port) } }

    func removePatchNode(_ s: SlotRef, _ id: String) {
        updatePatch(s) { $0.remove(id) }
        if patchSelection == id { patchSelection = nil }
    }

    func movePatchNode(_ s: SlotRef, _ id: String, x: Double, y: Double) {
        updatePatch(s) { g in
            if let i = g.nodes.firstIndex(where: { $0.id == id }) { g.nodes[i].x = max(0, x); g.nodes[i].y = max(0, y) }
        }
    }

    func setPatchNode(_ s: SlotRef, _ id: String, _ body: (inout PatchNode) -> Void) {
        updatePatch(s) { g in if let i = g.nodes.firstIndex(where: { $0.id == id }) { body(&g.nodes[i]) } }
    }

    /// Loads a new patch clip (starter graph) into the selected slot.
    func newPatchClip() {
        load(Clip.patch())
        patchEditor = sel
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
