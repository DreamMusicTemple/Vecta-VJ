import Foundation

/// Fonts you import for text clips: stored inside the set (so a set opens with its fonts anywhere), listed after the
/// built-in fonts in the text clip's font picker, removable from there. Same behaviour as the web build.
extension VJStore {
    /// Once per frame: hands new or removed fonts to the text renderer (nothing to do when the list is unchanged).
    func syncFonts() {
        let keys = comp.fonts.map(\.key)
        guard keys != appliedFontKeys else { return }
        ImportedFontRegistry.sync(comp.fonts)
        appliedFontKeys = keys
    }
    public func importFont(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard ImportedFont.types.contains(ext) else { flash("Choose a TTF, OTF, WOFF or WOFF2 font file"); return }
        guard let data = try? Data(contentsOf: url) else { flash("Couldn't read that file"); return }
        importFont(data: data, fileName: url.deletingPathExtension().lastPathComponent, ext: ext)
    }
    public func importFont(data: Data, fileName: String, ext: String) {
        guard data.count <= ImportedFont.maxBytes else { flash("That font is larger than 5 MB"); return }
        guard comp.fonts.count < ImportedFont.maxCount else { flash("A set holds up to \(ImportedFont.maxCount) imported fonts: remove one first"); return }
        let key = ImportedFont.key(for: data)
        if let f = comp.fonts.first(where: { $0.key == key }) { flash("\(f.name) is already in this set"); return }
        guard ImportedFontRegistry.makeFont(data) != nil else { flash("That file isn't a font this iPad can use (TTF, OTF, WOFF or WOFF2)"); return }
        let name = String(fileName.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(40))
        comp.fonts.append(ImportedFont(key: key, name: name.isEmpty ? "Font" : name, fmt: ext, data: data))
        syncFonts()
        let l = sel.l, c = sel.c
        if let clip = comp.layers[safe: l]?.clips[safe: c] ?? nil, clip.kind == .text {
            comp.layers[l].clips[c]?.font = key   // the selected text clip uses it straight away
        }
        flash("Font imported — it is saved inside the set")
    }
    /// Removes an imported font; text clips that used it go back to the default font.
    public func removeFont(_ key: String) {
        comp.fonts.removeAll { $0.key == key }
        for l in comp.layers.indices { for c in comp.layers[l].clips.indices where comp.layers[l].clips[c]?.font == key { comp.layers[l].clips[c]?.font = nil } }
        syncFonts()
    }
}
