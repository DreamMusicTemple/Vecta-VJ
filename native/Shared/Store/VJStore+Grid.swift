import Foundation

/// Clip grid editing: hold-menu actions (Copy, Cut, Paste, Duplicate, Rename, Delete) and drag & drop between slots
/// (Replace / Swap / Copy, or Move / Copy onto an empty slot). Same behaviour as web/gridmenu.js.
@MainActor
public extension VJStore {
    enum DropMode: Sendable { case replace, swap, copy, move }

    /// Copy with fresh ids (clip, effects, patch nodes); shares the thumbnail of the original.
    internal func cloneClip(_ c: Clip) -> Clip {
        var d = c.duplicated()
        d.missing = c.missing
        if let t = thumbs[c.id] { thumbs[d.id] = t }
        return d
    }

    /// Layers whose playing slot is now empty stop.
    internal func fixActiveSlots() {
        for l in comp.layers.indices where comp.layers[l].active >= 0 {
            let a = comp.layers[l].active
            if !comp.layers[l].clips.indices.contains(a) || comp.layers[l].clips[a] == nil { comp.layers[l].active = -1 }
        }
    }

    func clipCopy(_ l: Int, _ c: Int) {
        guard let k = clip(l, c) else { return }
        clipboard = cloneClip(k)
        flash("Copied \(k.name)")
    }
    func clipCut(_ l: Int, _ c: Int) {
        guard let k = clip(l, c) else { return }
        clipboard = cloneClip(k)
        comp.layers[l].clips[c] = nil
        fixActiveSlots()
        flash("Cut \(k.name)")
    }
    /// Pastes the clipboard into a slot (the hold menu asks before pasting over a clip).
    func clipPaste(_ l: Int, _ c: Int) {
        guard let k = clipboard, comp.layers.indices.contains(l), comp.layers[l].clips.indices.contains(c) else { return }
        let d = cloneClip(k)
        comp.layers[l].clips[c] = d
        select(l, c, tab: .clip)
        requestThumbnail(d.id)
    }
    func clipDelete(_ l: Int, _ c: Int) {
        guard clip(l, c) != nil else { return }
        comp.layers[l].clips[c] = nil
        fixActiveSlots()
    }
    func clipDuplicate(_ l: Int, _ c: Int) {
        guard let k = clip(l, c) else { return }
        guard let j = comp.layers[l].clips.indices.first(where: { $0 > c && comp.layers[l].clips[$0] == nil }) else { flash("No empty slot to the right"); return }
        comp.layers[l].clips[j] = cloneClip(k)
    }
    func clipRename(_ l: Int, _ c: Int) {
        guard let k = clip(l, c) else { return }
        renameRequest = RenameRequest(title: "Clip name", text: k.name) { [weak self] n in
            guard let self, self.clip(l, c) != nil else { return }
            let t = n.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { self.comp.layers[l].clips[c]!.name = String(t.prefix(40)) }
        }
    }

    /// Drop from slot `a` onto slot `b`.
    func clipDrop(_ a: SlotRef, _ b: SlotRef, _ mode: DropMode) {
        guard a != b, let ka = clip(a.l, a.c), comp.layers.indices.contains(b.l), comp.layers[b.l].clips.indices.contains(b.c) else { return }
        let kb = clip(b.l, b.c)
        let wasPlaying = comp.layers[a.l].active == a.c
        var cp = comp
        switch mode {
        case .copy:
            cp.layers[b.l].clips[b.c] = cloneClip(ka)
        case .swap:
            cp.layers[b.l].clips[b.c] = ka
            cp.layers[a.l].clips[a.c] = kb
            if a.l == b.l {
                if wasPlaying { cp.layers[a.l].active = b.c } else if comp.layers[b.l].active == b.c { cp.layers[a.l].active = a.c }
            }
        case .replace, .move:
            cp.layers[b.l].clips[b.c] = ka
            cp.layers[a.l].clips[a.c] = nil
            if wasPlaying {
                if a.l == b.l { cp.layers[a.l].active = b.c } else { cp.layers[a.l].active = -1; cp.layers[b.l].active = b.c }
            }
        }
        comp = cp
        fixActiveSlots()
        select(b.l, b.c, tab: .clip)
    }

    /// Parses the drag payload of a grid slot ("vjslot:l:c").
    static func slot(fromDragPayload s: String) -> SlotRef? {
        let p = s.split(separator: ":")
        guard p.count == 3, p[0] == "vjslot", let l = Int(p[1]), let c = Int(p[2]) else { return nil }
        return SlotRef(l: l, c: c)
    }
}
