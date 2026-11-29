import Foundation
import JavaScriptCore

/// What Code Lab is editing.
public enum ShaderEditorTarget: Identifiable, Hashable, Sendable {
    /// A new shader started from a template (`CodeTemplates.all` key).
    case new(String)
    case existing(String)
    public var id: String {
        switch self {
        case .new(let k): return "new:" + k
        case .existing(let s): return s
        }
    }
    public static var blank: ShaderEditorTarget { .new(CodeTemplates.all.first?.key ?? "raymarch") }
}

/// A shader in the user's personal library (kept across sets, like the web build's library).
public struct LibraryShader: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var src: String
    public var lang: String?
    public var kind: String?
    public var channels: [String]?
    public init(id: String, name: String, src: String, lang: String? = nil, kind: String? = nil, channels: [String]? = nil) {
        self.id = id; self.name = name; self.src = src; self.lang = lang; self.kind = kind; self.channels = channels
    }
    public init(id: String, _ e: ShaderEntry) { self.init(id: id, name: e.name, src: e.src, lang: e.lang, kind: e.kind, channels: e.channels) }
    public var entry: ShaderEntry { VJStore.normalised(ShaderEntry(name: name, src: src, kind: kind, lang: lang, channels: channels)) }
}

/// Code Lab shader management: Shadertoy-style GLSL and ISF (from Drambo, VDMX, isf.video…), as sources or
/// effects. New / template / import / edit with live coding / use / remove / export (.fs, .glsl, FFGL source).
/// The set's shaders live in the composition (`comp.shaders`) so a set always carries the shaders it uses.
/// Same behaviour as web/codelab.js.
@MainActor
public extension VJStore {
    static let shaderLibraryKey = "vectavj.isf"

    static func loadShaderLibrary() -> [LibraryShader] {
        let d = UserDefaults(suiteName: AppGroup.identifier) ?? .standard
        guard let data = d.data(forKey: shaderLibraryKey) else { return [] }
        return (try? JSONDecoder().decode([LibraryShader].self, from: data)) ?? []
    }
    internal func saveShaderLibrary() {
        let d = UserDefaults(suiteName: AppGroup.identifier) ?? .standard
        if let data = try? JSONEncoder().encode(Array(shaderLibrary.prefix(100))) { d.set(data, forKey: VJStore.shaderLibraryKey) }
    }

    /// Same as the web build's `shaderEntry`: Shadertoy entries always carry a kind and four channels.
    nonisolated static func normalised(_ e: ShaderEntry) -> ShaderEntry {
        guard e.isShadertoy else { return ShaderEntry(name: e.name, src: e.src, kind: (try? ISFShader.parse(e.src))?.kind) }
        var ch = e.channels ?? ISFShader.defaultChannels
        while ch.count < 4 { ch.append("none") }
        return ShaderEntry(name: e.name, src: e.src, kind: e.kind == "filter" ? "filter" : "generator", lang: "shadertoy", channels: Array(ch.prefix(4)))
    }

    nonisolated static func entry(from t: CodeTemplate) -> ShaderEntry {
        normalised(ShaderEntry(name: t.name, src: t.src, kind: t.kind, lang: t.lang == "shadertoy" ? "shadertoy" : nil))
    }

    /// Rebuilds the set's shaders (unchanged ones are skipped) and republishes them to the Library.
    func refreshShaders() {
        shaderErrors = engine.renderer?.updateShaders(comp.shaders) ?? [:]
        var changed = false
        var sh = comp.shaders
        for (id, e) in sh where !e.isShadertoy {
            let k = (try? ISFShader.parse(e.src))?.kind
            if e.kind != k { sh[id]?.kind = k; changed = true }
        }
        if changed { comp.shaders = sh }
    }

    func shaderKind(_ id: String) -> String { comp.shaders[id]?.kind ?? ISFRegistry.shared.shader(id)?.kind ?? "generator" }

    /// Adds or replaces a shader in the set and builds it. Returns the compile error, if any; the shader stays in the
    /// set either way so it can be fixed in Code Lab.
    @discardableResult
    func addShaderToSet(id: String, entry: ShaderEntry) -> String? {
        let e = VJStore.normalised(entry)
        comp.shaders[id] = e
        let errs = engine.renderer?.updateShaders(comp.shaders) ?? [id: "Metal is unavailable on this device."]
        shaderErrors = errs
        if let err = errs[id] { return err }
        shaderLibrary.removeAll { $0.id == id }
        shaderLibrary.insert(LibraryShader(id: id, e), at: 0)
        saveShaderLibrary()
        return nil
    }

    /// Live coding: builds `entry` in the background. If it compiles it replaces the running shader (and is saved
    /// to the set); if not, the last working version keeps running and the error comes back.
    func liveUpdateShader(id: String, entry: ShaderEntry, completion: @escaping (String?) -> Void) {
        var e = VJStore.normalised(entry)
        if let prev = comp.shaders[id], e.isShadertoy, let k = prev.kind, isShaderInUse(id) { e.kind = k }   // kind is fixed once used
        guard let r = engine.renderer else { completion("Metal is unavailable on this device."); return }
        r.liveCompile(id: id, entry: e) { [weak self] err in
            guard let self else { return }
            if err == nil {
                self.comp.shaders[id] = e
                self.shaderErrors[id] = nil
            }
            completion(err)
        }
    }

    func isShaderInUse(_ id: String) -> Bool {
        let key = "isf:" + id
        if comp.master.fx.contains(where: { $0.type == key }) { return true }
        for L in comp.layers {
            if L.fx.contains(where: { $0.type == key }) { return true }
            for c in L.clips.compactMap({ $0 }) {
                if c.gen == key || c.fx.contains(where: { $0.type == key }) { return true }
                if c.patch?.nodes.contains(where: { $0.key == key }) == true { return true }
            }
        }
        return false
    }

    /// Sources load into the selected slot; effects are added to the current effect target.
    func useShader(_ id: String) {
        guard let e = comp.shaders[id] else { return }
        if shaderErrors[id] != nil, engine.renderer?.codeHost?.hasProgram(id) != true { shaderEditor = .existing(id); return }
        if shaderKind(id) == "filter" {
            addEffect("isf:" + id)
        } else {
            load(Clip.generator("isf:" + id, name: e.name))
        }
    }

    /// Adds a shader from the personal library (or a built-in example) to the set and uses it.
    func useLibraryShader(_ s: LibraryShader) {
        if comp.shaders[s.id] == nil, addShaderToSet(id: s.id, entry: s.entry) != nil {
            flash("Shader has errors — opened in Code Lab"); shaderEditor = .existing(s.id); return
        }
        useShader(s.id)
    }
    func installExample(_ i: Int) {
        guard ISFExamples.all.indices.contains(i) else { return }
        let ex = ISFExamples.all[i]
        useLibraryShader(LibraryShader(id: ex.id, name: ex.name, src: ex.src))
    }
    func forgetLibraryShader(_ id: String) { shaderLibrary.removeAll { $0.id == id }; saveShaderLibrary() }

    /// Removes the shader and every clip, effect and patch node that uses it.
    func removeShader(_ id: String) {
        var c = comp
        c.shaders[id] = nil
        let key = "isf:" + id
        c.master.fx.removeAll { $0.type == key }
        for l in c.layers.indices {
            c.layers[l].fx.removeAll { $0.type == key }
            for k in c.layers[l].clips.indices {
                guard var clip = c.layers[l].clips[k] else { continue }
                if clip.gen == key { c.layers[l].clips[k] = nil; if c.layers[l].active == k { c.layers[l].active = -1 }; continue }
                clip.fx.removeAll { $0.type == key }
                if var g = clip.patch { for n in g.nodes where n.key == key { g.remove(n.id) }; clip.patch = g }
                c.layers[l].clips[k] = clip
            }
        }
        comp = c
        refreshShaders()
    }

    /// .fs / .isf (or any file starting with an ISF JSON header) → ISF; .glsl / .frag / .txt without one →
    /// Shadertoy-style GLSL (an effect if it reads iChannel0). Shaders with errors open in Code Lab.
    func importShader(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let src = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            flash("Couldn't read that file"); return
        }
        var name = url.deletingPathExtension().lastPathComponent
        let entry: ShaderEntry
        if src.range(of: #"^\s*/\*\s*\{"#, options: .regularExpression) != nil {
            if let p = try? ISFShader.parse(src), let d = p.meta["DESCRIPTION"], !d.isEmpty, d.count < 40 { name = d }
            entry = ShaderEntry(name: name, src: src)
        } else {
            let fx = src.range(of: #"\biChannel0\b"#, options: .regularExpression) != nil
            entry = ShaderEntry(name: name, src: src, kind: fx ? "filter" : "generator", lang: "shadertoy")
        }
        let id = "isf-" + UID.make()
        if addShaderToSet(id: id, entry: entry) != nil {
            flash("Shader has errors — opened in Code Lab")
            shaderEditor = .existing(id)
            return
        }
        flash("\(name) imported (\(shaderKind(id) == "filter" ? "effect" : "source"))")
        useShader(id)
    }

    /// Code Lab "Save": builds and stores the shader. Returns (id, error).
    func saveShaderFromEditor(id: String?, entry: ShaderEntry) -> (String, String?) {
        let sid = id ?? ("isf-" + UID.make())
        var e = entry
        if e.name.trimmingCharacters(in: .whitespaces).isEmpty { e.name = e.isShadertoy ? "GLSL shader" : "ISF shader" }
        let err = addShaderToSet(id: sid, entry: e)
        return (sid, err)
    }

    // MARK: export

    /// Writes the shader as a file other apps open: ISF → .fs, Shadertoy-style GLSL → .glsl.
    func exportShaderFile(_ id: String) -> URL? {
        guard let e = comp.shaders[id] else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(VJStore.fileSafe(e.name) + (e.isShadertoy ? ".glsl" : ".fs"))
        do { try e.src.write(to: url, atomically: true, encoding: .utf8); return url } catch { flash("Couldn't export"); return nil }
    }

    /// FFGL plugin source (C++ for the FFGL 2 SDK, built on a Mac or PC for Resolume and other FFGL hosts).
    /// Runs the same exporter as the web build (web/codelab.js, bundled) in JavaScriptCore, then zips the files.
    func exportFFGL(_ id: String) -> URL? {
        guard let e = comp.shaders[id] else { return nil }
        do {
            let pkg = try FFGLExporter.package(e)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(pkg.zipName)
            try StoredZip.make(pkg.files).write(to: url)
            return url
        } catch {
            flash(error.localizedDescription)
            return nil
        }
    }

    internal static func fileSafe(_ s: String) -> String {
        let t = s.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "shader" : String(t.prefix(60))
    }
}

/// Runs `ffglExport` from the bundled web/codelab.js in JavaScriptCore (Apple's interpreter; the script ships
/// inside the app and is never downloaded). Same output as the web build's "Export FFGL".
enum FFGLExporter {
    enum Failure: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }

    @MainActor private static var context: JSContext?

    @MainActor
    static func package(_ e: ShaderEntry) throws -> (zipName: String, files: [(String, String)]) {
        if context == nil {
            guard let url = Bundle(for: MetalShaderHost.self).url(forResource: "CodeLab", withExtension: "js"),
                  let src = try? String(contentsOf: url, encoding: .utf8), let ctx = JSContext() else {
                throw Failure.message("FFGL exporter missing from the app bundle")
            }
            ctx.evaluateScript(src)
            context = ctx
        }
        guard let ctx = context else { throw Failure.message("FFGL exporter unavailable") }
        var obj: [String: Any] = ["name": e.name, "src": e.src]
        if e.isShadertoy { obj["lang"] = "shadertoy"; obj["kind"] = e.kind ?? "generator"; obj["channels"] = e.channels ?? ISFShader.defaultChannels }
        let json = String(data: try JSONSerialization.data(withJSONObject: obj), encoding: .utf8) ?? "{}"
        ctx.exception = nil
        let out = ctx.evaluateScript("(function(){ try { return JSON.stringify(ffglExport(\(json))); } catch (e) { return 'ERR:' + e.message; } })()")?.toString() ?? ""
        if out.hasPrefix("ERR:") { throw Failure.message(String(out.dropFirst(4))) }
        guard let d = out.data(using: .utf8), let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              let zipName = o["zipName"] as? String, let files = o["files"] as? [[String]] else { throw Failure.message("FFGL export failed") }
        return (zipName, files.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil })
    }
}

/// Minimal ZIP writer (stored, no compression) — same as the web build's `makeZip`.
enum StoredZip {
    private static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }
    static func crc32(_ d: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for x in d { c = table[Int((c ^ UInt32(x)) & 255)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
    static func make(_ files: [(String, String)]) -> Data {
        var out = Data(), central = Data()
        func u16(_ v: Int, _ d: inout Data) { d.append(UInt8(v & 255)); d.append(UInt8((v >> 8) & 255)) }
        func u32(_ v: UInt32, _ d: inout Data) { for i in 0..<4 { d.append(UInt8((v >> (8 * UInt32(i))) & 255)) } }
        for (name, text) in files {
            let data = Array(text.utf8), nb = Array(name.utf8), c = crc32(data), off = UInt32(out.count)
            u32(0x04034b50, &out); u16(20, &out); u16(0, &out); u16(0, &out); u16(0, &out); u16(0, &out)
            u32(c, &out); u32(UInt32(data.count), &out); u32(UInt32(data.count), &out); u16(nb.count, &out); u16(0, &out)
            out.append(contentsOf: nb); out.append(contentsOf: data)
            u32(0x02014b50, &central); u16(20, &central); u16(20, &central); u16(0, &central); u16(0, &central); u16(0, &central); u16(0, &central)
            u32(c, &central); u32(UInt32(data.count), &central); u32(UInt32(data.count), &central); u16(nb.count, &central)
            u16(0, &central); u16(0, &central); u16(0, &central); u16(0, &central); u32(0, &central); u32(off, &central)
            central.append(contentsOf: nb)
        }
        let cstart = UInt32(out.count)
        out.append(central)
        u32(0x06054b50, &out); u16(0, &out); u16(0, &out); u16(files.count, &out); u16(files.count, &out)
        u32(UInt32(central.count), &out); u32(cstart, &out); u16(0, &out)
        return out
    }
}
