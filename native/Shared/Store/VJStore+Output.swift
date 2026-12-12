import Foundation

/// SVG clips and Advanced Output (same behaviour as web/svg.js and web/mapping.js).
extension VJStore {
    static func readText(_ url: URL) -> String? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url) else { return nil }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
    }

    // MARK: SVG clips

    /// Loads an SVG file into the selected slot as an SVG clip.
    public func importSVG(_ url: URL) {
        guard let t = VJStore.readText(url), SVGParser.parse(t) != nil else { flash("No paths found in that SVG"); return }
        load(.svg(t, name: String(url.deletingPathExtension().lastPathComponent.prefix(24))))
    }
    public func loadSVGSample() { load(.svg(SVGParser.sample, name: "SVG Sample")) }

    /// Replaces the SVG of the clip in a slot (keeps its settings).
    public func replaceSVG(_ l: Int, _ c: Int, url: URL) {
        guard let t = VJStore.readText(url), SVGParser.parse(t) != nil else { flash("No paths found in that SVG"); return }
        guard comp.layers.indices.contains(l), comp.layers[l].clips.indices.contains(c), comp.layers[l].clips[c]?.kind == .svg else { return }
        comp.layers[l].clips[c]!.svg = t
        thumbs[comp.layers[l].clips[c]!.id] = nil
    }

    /// "Use as mask": white shapes on black and the layer set to Multiply, so lower layers show only through them.
    public func toggleSVGMask(_ l: Int, _ c: Int, invert: Bool = false) {
        guard comp.layers.indices.contains(l), let clip = comp.layers[l].clips[c], clip.kind == .svg else { return }
        let cur = Int((clip.params["Mask"] ?? 0).rounded())
        let next: Float = invert ? (cur == 2 ? 1 : 2) : (cur >= 1 ? 0 : 1)
        comp.layers[l].clips[c]!.params["Mask"] = next
        if next >= 1 {
            comp.layers[l].clips[c]!.params["Fill"] = max(clip.params["Fill"] ?? 0, invert ? (clip.params["Fill"] ?? 0) : 1)
            comp.layers[l].blend = 3
        }
    }

    // MARK: presets with Code Lab GLSL

    /// A preset's shader ("glsl:<key>") → its id in this set (added once, reused while the code is unchanged).
    func presetShaderID(_ key: String) -> String? {
        guard let sh = PresetShaders.all[key] else { return nil }
        if let have = comp.shaders.first(where: { $0.value.src == sh.src && shaderErrors[$0.key] == nil })?.key { return have }
        let id = "isf-" + UID.make()
        if let err = addShaderToSet(id: id, entry: ShaderEntry(name: sh.name, src: sh.src, kind: sh.kind, lang: "shadertoy")) {
            flash("\(sh.name): \(err)")
            return nil
        }
        return id
    }
    public func presetClip(_ p: Preset) -> Clip {
        p.makeClip { k in k.hasPrefix("glsl:") ? presetShaderID(String(k.dropFirst(5))).map { "isf:" + $0 } : k }
    }
    public func loadPreset(_ p: Preset) { load(presetClip(p)) }

    // MARK: Advanced Output

    /// A slice for every closed shape of an SVG. Returns how many were added.
    @discardableResult
    public func svgToSlices(_ text: String, name: String) -> Int {
        let rings = MapGeometry.svgRings(text)
        guard !rings.isEmpty else { return 0 }
        let base = String(name.prefix(24))
        let first = comp.output.slices.count
        for (i, r) in rings.enumerated() { comp.output.slices.append(OutputSlice(name: rings.count > 1 ? "\(base) \(i + 1)" : base, points: r)) }
        comp.output.on = true
        comp.output.sel = first
        return rings.count
    }
    public func importSlicesFromSVG(_ url: URL) {
        guard let t = VJStore.readText(url) else { flash("Couldn't read that file"); return }
        let name = url.deletingPathExtension().lastPathComponent
        let n = svgToSlices(t, name: name)
        flash(n > 0 ? "\(n) slice\(n == 1 ? "" : "s") from \(name)" : "No closed shapes found in that SVG")
    }
    public func addSlice(_ points: [[Double]], name: String? = nil) {
        comp.output.slices.append(OutputSlice(name: name ?? "Slice \(comp.output.slices.count + 1)", points: points))
        comp.output.sel = comp.output.slices.count - 1
        comp.output.on = true
    }
    public func importOutputMap(_ url: URL) {
        guard let t = VJStore.readText(url), let m = MapGeometry.parseXML(t) else { flash("Not a Vektur VJ output map"); return }
        comp.output = m
        flash("\(m.slices.count) slices imported")
    }
    public func outputMapURL() -> URL? {
        let (w, h) = engine.requestedOutputSize
        let safe = comp.name.replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "_", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe) output map.xml")
        do { try MapGeometry.xml(comp.output, width: w, height: h).write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
    var selectedSliceIndex: Int? { comp.output.slices.indices.contains(comp.output.sel) ? comp.output.sel : nil }
    public func deleteSelectedSlice() {
        guard let i = selectedSliceIndex else { return }
        comp.output.slices.remove(at: i)
        comp.output.sel = max(0, i - 1)
    }
    public func duplicateSelectedSlice() {
        guard let i = selectedSliceIndex else { return }
        var s = comp.output.slices[i]
        s.id = UID.make(); s.name += " copy"; s.x += 0.03
        comp.output.slices.insert(s, at: i + 1)
        comp.output.sel = i + 1
    }
    public func moveSelectedSliceUp() {
        guard let i = selectedSliceIndex, i > 0 else { return }
        comp.output.slices.swapAt(i, i - 1)
        comp.output.sel = i - 1
    }
    public func resetSelectedSliceOutput() {
        guard let i = selectedSliceIndex else { return }
        comp.output.slices[i].output = comp.output.slices[i].input
        comp.output.slices[i].x = 0; comp.output.slices[i].y = 0; comp.output.slices[i].rot = 0; comp.output.slices[i].scale = 1
    }
}
