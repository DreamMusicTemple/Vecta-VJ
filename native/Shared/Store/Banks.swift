import Foundation
import Compression
import UniformTypeIdentifiers

// Banks & media library. Same JSON and .vjbank format as the web build (web/banks.js), so banks move between the two.
//
// - Files you import (WAV, MP3, FLAC, AIFF, M4A · MOV, MP4, M4V · JPEG, PNG, HEIC · GIF · .fs/.isf/.glsl/.frag) are
//   sorted into categories and copied into the App Group's Media folder (shared with the AUv3).
// - Banks group them with saved clips, shaders and code scripts (modifiers): VJ Artist banks (the built-in
//   DMT Cymatics bank and artist packs you import) and your own user banks. Rename, re-categorise, export, import.

public struct BankItem: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case clip, video, image, gif, audio, shader, script, svg }
    public var id: String
    public var type: Kind
    public var name: String
    /// Stored file name (Media folder) for video / image / gif / audio.
    public var file: String?
    public var mime: String?
    public var size: Int?
    public var clip: Clip?
    public var entry: ShaderEntry?
    public var modifier: ModifierDef?
    /// SVG items: the file's text (like shaders, kept inside the bank).
    public var svg: String?
    /// Factory bank only: index into Library.presets.
    public var preset: Int?

    public init(type: Kind, name: String) { id = "i" + UID.make(); self.type = type; self.name = name }

    /// Library section: GIFs sit with images.
    public var section: BankSection {
        switch type {
        case .clip: return .clips
        case .video: return .video
        case .image, .gif, .svg: return .images
        case .audio: return .audio
        case .shader: return .shaders
        case .script: return .scripts
        }
    }
    public var detail: String {
        switch type {
        case .gif: return "GIF"
        case .svg: return "SVG"
        case .script: return "modifier"
        case .shader: return entry?.isShadertoy == true ? "GLSL" : "ISF"
        case .clip: return clip?.kind == .patch ? "patch" : "clip"
        default: return file.map { ($0 as NSString).pathExtension.uppercased() } ?? type.rawValue
        }
    }
}

public enum BankSection: String, CaseIterable, Sendable {
    case all, clips, video, images, audio, shaders, scripts
    public var label: String {
        switch self {
        case .all: return "All"
        case .clips: return "Clips"
        case .video: return "Video"
        case .images: return "Images & GIFs"
        case .audio: return "Audio"
        case .shaders: return "Shaders"
        case .scripts: return "Code scripts"
        }
    }
}

public struct Bank: Codable, Hashable, Identifiable, Sendable {
    public enum Category: String, Codable, Sendable {
        case artist, user
        public init(from d: Decoder) throws { self = Category(rawValue: try d.singleValueContainer().decode(String.self)) ?? .user }
    }
    public var id: String
    public var name: String
    public var category: Category
    public var artist: String
    public var items: [BankItem]
    public var created: Double
    /// Built-in bank (not stored, not editable).
    public var readonly: Bool?

    public init(name: String, category: Category = .user) {
        id = "b" + UID.make(); self.name = name; self.category = category; artist = ""; items = []; created = Date().timeIntervalSince1970 * 1000
    }
    enum CodingKeys: String, CodingKey { case id, name, category, artist, items, created, readonly }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? "b" + UID.make()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Bank"
        category = (try? c.decodeIfPresent(Category.self, forKey: .category)) ?? .user
        artist = (try? c.decodeIfPresent(String.self, forKey: .artist)) ?? ""
        items = (try? c.decodeIfPresent([BankItem].self, forKey: .items)) ?? []
        created = (try? c.decodeIfPresent(Double.self, forKey: .created)) ?? 0
        readonly = try? c.decodeIfPresent(Bool.self, forKey: .readonly)
    }
    public var isReadOnly: Bool { readonly == true }
}

/// Pending drag & drop between two grid slots.
public struct SlotDrop: Identifiable, Hashable, Sendable {
    public let from: SlotRef, to: SlotRef
    public var id: String { "\(from.l).\(from.c)>\(to.l).\(to.c)" }
}

/// A rename prompt shown by RootView.
public struct RenameRequest: Identifiable {
    public let id = UUID()
    public let title: String
    public let text: String
    public let apply: (String) -> Void
}
/// "Pick a bank" prompt shown by RootView (save / copy / move to a bank).
public struct BankPickRequest: Identifiable {
    public let id = UUID()
    public let title: String
    public let pick: (String) -> Void
}

public enum MediaKinds {
    public static let audio = ["wav", "mp3", "flac", "aif", "aiff", "m4a", "aac", "caf"]
    public static let video = ["mov", "mp4", "m4v"]
    public static let image = ["jpg", "jpeg", "png", "heic", "webp"]
    public static let gif = ["gif"]
    public static let shader = ["fs", "isf", "glsl", "frag"]
    public static let svg = ["svg"]
    public static let bankType = UTType(exportedAs: "com.dreammusictemple.vekturvj.bank", conformingTo: .zip)
    /// File types the bank importer accepts.
    public static var importTypes: [UTType] {
        var t: [UTType] = [.audio, .movie, .video, .image, .gif, .svg, .mp3, .wav, .mpeg4Movie, .quickTimeMovie, .jpeg, .png, .heic, bankType]
        for e in audio + shader + ["flac"] { if let u = UTType(filenameExtension: e) { t.append(u) } }
        return t
    }
    public static func classify(_ name: String) -> BankItem.Kind? {
        let e = (name as NSString).pathExtension.lowercased()
        if audio.contains(e) { return .audio }
        if video.contains(e) { return .video }
        if gif.contains(e) { return .gif }
        if svg.contains(e) { return .svg }
        if image.contains(e) { return .image }
        if shader.contains(e) { return .shader }
        return nil
    }
}

// MARK: - store

@MainActor
public extension VJStore {
    static var banksFolder: URL? { AppGroup.container?.appendingPathComponent("Banks", isDirectory: true) }

    func loadBanks() {
        guard let dir = VJStore.banksFolder else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        banks = files.filter { $0.pathExtension == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(Bank.self, from: $0) } }
            .sorted { $0.created < $1.created }
    }
    internal func saveBank(_ b: Bank) {
        guard let dir = VJStore.banksFolder, !b.isReadOnly else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(b) { try? d.write(to: dir.appendingPathComponent(b.id + ".json"), options: .atomic) }
        if let i = banks.firstIndex(where: { $0.id == b.id }) { banks[i] = b } else { banks.append(b) }
    }

    /// Built-in, read-only VJ Artist bank: DMT Cymatics presets, ISF examples, Code Lab templates and modifier types.
    var factoryBank: Bank {
        var b = Bank(name: "DMT Cymatics", category: .artist)
        b.id = "factory-dmt"; b.artist = "DMT Cymatics"; b.readonly = true
        for (i, p) in Library.presets.enumerated() { var it = BankItem(type: .clip, name: p.name); it.id = "fp\(i)"; it.preset = i; b.items.append(it) }
        for x in ISFExamples.all { var it = BankItem(type: .shader, name: x.name); it.id = "fx-" + x.id; it.entry = ShaderEntry(name: x.name, src: x.src); b.items.append(it) }
        for t in CodeTemplates.all where !t.key.hasPrefix("blank") && t.lang == "shadertoy" {
            var it = BankItem(type: .shader, name: t.name); it.id = "ft-" + t.key; it.entry = VJStore.entry(from: t); b.items.append(it)
        }
        for k in ModifierDef.Kind.allCases { var it = BankItem(type: .script, name: k.label); it.id = "fm-" + k.rawValue; var m = ModifierDef(kind: k, index: 0); m.name = k.label; it.modifier = m; b.items.append(it) }
        return b
    }
    var allBanks: [Bank] { [factoryBank] + banks }
    var userBanks: [Bank] { banks.filter { $0.category == .user } }
    func bank(_ id: String?) -> Bank? { id.flatMap { i in allBanks.first { $0.id == i } } }

    @discardableResult
    func newBank(_ name: String, category: Bank.Category = .user) -> Bank {
        let b = Bank(name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "My bank" : name, category: category)
        saveBank(b)
        return b
    }
    func updateBank(_ id: String, _ body: (inout Bank) -> Void) {
        guard var b = banks.first(where: { $0.id == id }) else { return }
        body(&b); saveBank(b)
    }
    func deleteBank(_ id: String) {
        guard let b = banks.first(where: { $0.id == id }) else { return }
        banks.removeAll { $0.id == id }
        if let dir = VJStore.banksFolder { try? FileManager.default.removeItem(at: dir.appendingPathComponent(id + ".json")) }
        for it in b.items { deleteFileIfUnused(it.file) }
        if bankView == id { bankView = nil }
    }
    /// Removes a media file once no bank item and no clip in the set refers to it.
    internal func deleteFileIfUnused(_ file: String?) {
        guard let f = file else { return }
        if banks.contains(where: { $0.items.contains { $0.file == f } }) { return }
        if comp.layers.contains(where: { $0.clips.contains { $0?.file == f } }) { return }
        if let u = MediaManager.url(for: f) { try? FileManager.default.removeItem(at: u) }
    }

    func addItem(_ item: BankItem, to bankID: String) {
        guard banks.contains(where: { $0.id == bankID }) else { flash("That bank is read-only — save to one of your banks"); return }
        var it = item; it.id = "i" + UID.make()
        updateBank(bankID) { $0.items.append(it) }
    }
    func removeItem(_ itemID: String, from bankID: String) {
        var removed: BankItem?
        updateBank(bankID) { b in removed = b.items.first { $0.id == itemID }; b.items.removeAll { $0.id == itemID } }
        deleteFileIfUnused(removed?.file)
    }
    func renameItem(_ itemID: String, in bankID: String, to name: String) {
        updateBank(bankID) { b in if let i = b.items.firstIndex(where: { $0.id == itemID }) { b.items[i].name = String(name.prefix(60)) } }
    }

    /// The bank new imports go to: the open user bank, else the first user bank, else a new "My media" bank.
    var defaultBankID: String {
        if let v = bankView, banks.contains(where: { $0.id == v }) { return v }
        return userBanks.first?.id ?? newBank("My media").id
    }

    /// Imports files (any mix of media, shaders and .vjbank files) into a bank, sorted by type.
    func importIntoBank(_ urls: [URL], bankID: String? = nil) {
        let target = bankID ?? defaultBankID
        var n = 0, skipped = 0
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if url.pathExtension.lowercased() == "vjbank" { importBankFile(url); continue }
            guard let kind = MediaKinds.classify(url.lastPathComponent) else { skipped += 1; continue }
            let name = String(url.deletingPathExtension().lastPathComponent.prefix(40))
            var it = BankItem(type: kind, name: name)
            if kind == .svg {
                guard let src = VJStore.readText(url), SVGParser.parse(src) != nil else { skipped += 1; continue }
                it.svg = src
            } else if kind == .shader {
                guard let src = try? String(contentsOf: url, encoding: .utf8) else { skipped += 1; continue }
                let isISF = src.range(of: #"^\s*/\*\s*\{"#, options: .regularExpression) != nil
                it.entry = isISF ? ShaderEntry(name: name, src: src)
                    : ShaderEntry(name: name, src: src, kind: src.range(of: #"\biChannel0\b"#, options: .regularExpression) != nil ? "filter" : "generator", lang: "shadertoy")
            } else {
                guard let stored = try? MediaManager.importFile(url) else { skipped += 1; continue }
                it.file = stored
                it.mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
                it.size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? nil
            }
            addItem(it, to: target); n += 1
        }
        if n > 0 || skipped > 0 {
            flash("\(n) item\(n == 1 ? "" : "s") added to “\(bank(target)?.name ?? "bank")”" + (skipped > 0 ? " · \(skipped) unsupported file\(skipped == 1 ? "" : "s") skipped" : ""))
        }
        bankView = target
        library = .banks
    }

    /// Uses an item: clips load into the selected slot, media becomes a clip, audio loads as the track (or the
    /// audio-file input), shaders go into Code Lab, modifiers into the set.
    func useBankItem(_ it: BankItem, audioAsInput: Bool = false) {
        switch it.type {
        case .clip:
            if let p = it.preset, Library.presets.indices.contains(p) { loadPreset(Library.presets[p]); return }
            if let c = it.clip { load(c.duplicated()) }
        case .video, .image, .gif:
            guard let f = it.file, let u = MediaManager.url(for: f), FileManager.default.fileExists(atPath: u.path) else { flash("That file is no longer on this iPad"); return }
            load(.media(file: f, name: it.name))
        case .audio:
            guard let f = it.file, let u = MediaManager.url(for: f), FileManager.default.fileExists(atPath: u.path) else { flash("That file is no longer on this iPad"); return }
            if mode == .plugin { flash("In the plug-in, audio comes from the host — open the Vektur VJ app to use tracks"); return }
            if audioAsInput { onAudioFile?(u) } else { onTrackFile?(u) }
        case .svg:
            guard let t = it.svg else { return }
            load(.svg(t, name: it.name))
        case .shader:
            guard let e = it.entry else { return }
            var en = e; en.name = it.name
            let id = "isf-" + UID.make()
            if addShaderToSet(id: id, entry: en) != nil { shaderEditor = .existing(id) } else { useShader(id) }
        case .script:
            guard var m = it.modifier else { return }
            m.id = "m" + UID.make(); m.name = it.name
            comp.modifiers.append(m)
            modifierEditor = m.id
            flash("\(it.name) added — pick it from any parameter's ~ button")
        }
    }

    /// A video item's soundtrack on the track lane (the app extracts the audio).
    func useVideoAudioAsTrack(_ it: BankItem) {
        guard let f = it.file, let u = MediaManager.url(for: f), FileManager.default.fileExists(atPath: u.path) else { flash("That file is no longer on this iPad"); return }
        onTrackFile?(u)
    }

    func saveClipToBank(_ clip: Clip) {
        bankPicker = BankPickRequest(title: "Save “\(clip.name)” to…") { [weak self] id in
            var it = BankItem(type: .clip, name: clip.name)
            var c = clip; c.missing = nil; it.clip = c
            self?.addItem(it, to: id)
            self?.flash("Saved to \(self?.bank(id)?.name ?? "bank")")
        }
    }
    func addSetShaderToBank(_ shaderID: String, bankID: String) {
        guard let e = comp.shaders[shaderID] else { return }
        var it = BankItem(type: .shader, name: e.name); it.entry = e
        addItem(it, to: bankID)
    }
    func addModifierToBank(_ modID: String, bankID: String) {
        guard let m = modifier(modID) else { return }
        var it = BankItem(type: .script, name: m.name); it.modifier = m
        addItem(it, to: bankID)
    }

    // MARK: .vjbank files (ZIP: bank.json + files/…)

    /// Writes the bank (and its media files) to a temporary .vjbank file for the share sheet.
    func exportBank(_ id: String) -> URL? {
        guard var b = bank(id) else { return nil }
        b.readonly = nil
        var entries: [(String, Data)] = []
        for it in b.items { if let f = it.file, let u = MediaManager.url(for: f), let d = try? Data(contentsOf: u) { entries.append(("files/" + f, d)) } }
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        var json = (try? enc.encode(b)) ?? Data()
        if var o = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] {
            o["format"] = "vectavj-bank"; o["version"] = 1
            json = (try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys])) ?? json
        }
        entries.insert(("bank.json", json), at: 0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(VJStore.fileSafe(b.name) + ".vjbank")
        do { try StoredZip.make(data: entries).write(to: url); return url } catch { flash("Couldn't export the bank"); return nil }
    }

    func importBankFile(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let files = try ZipReader.read(try Data(contentsOf: url))
            guard let j = files["bank.json"] else { throw ZipReader.Failure.message("bank.json missing") }
            let src = try JSONDecoder().decode(Bank.self, from: j)
            var b = Bank(name: src.name, category: src.category)
            if !banks.contains(where: { $0.id == src.id }) { b.id = src.id }
            b.artist = src.artist
            AppGroup.ensureFolders()
            for var it in src.items {
                if let f = it.file {
                    guard let data = files["files/" + f], let dir = AppGroup.media else { continue }
                    var name = f
                    if FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path) { name = UID.make() + "-" + f }
                    try data.write(to: dir.appendingPathComponent(name))
                    it.file = name
                }
                it.id = "i" + UID.make()
                b.items.append(it)
            }
            saveBank(b)
            bankView = b.id; library = .banks
            flash("Imported \(b.category == .artist ? "VJ Artist bank" : "bank") “\(b.name)” (\(b.items.count) items)")
        } catch {
            flash("Couldn't import: \(error.localizedDescription)")
        }
    }

    /// Files opened from the Files app / share sheet: banks, sets, media, shaders.
    func openIncoming(_ url: URL) {
        switch url.pathExtension.lowercased() {
        case "vjbank": importBankFile(url)
        case "json", "vectavj": importComposition(url)
        default: importIntoBank([url])
        }
    }
}

// MARK: - ZIP

extension StoredZip {
    /// Stored (uncompressed) ZIP of binary entries — the .vjbank container.
    static func make(data files: [(String, Data)]) -> Data {
        var out = Data(), central = Data()
        func u16(_ v: Int, _ d: inout Data) { d.append(UInt8(v & 255)); d.append(UInt8((v >> 8) & 255)) }
        func u32(_ v: UInt32, _ d: inout Data) { for i in 0..<4 { d.append(UInt8((v >> (8 * UInt32(i))) & 255)) } }
        for (name, data) in files {
            let bytes = [UInt8](data), nb = Array(name.utf8), c = crc32(bytes), off = UInt32(out.count)
            u32(0x04034b50, &out); u16(20, &out); u16(0, &out); u16(0, &out); u16(0, &out); u16(0, &out)
            u32(c, &out); u32(UInt32(bytes.count), &out); u32(UInt32(bytes.count), &out); u16(nb.count, &out); u16(0, &out)
            out.append(contentsOf: nb); out.append(data)
            u32(0x02014b50, &central); u16(20, &central); u16(20, &central); u16(0, &central); u16(0, &central); u16(0, &central); u16(0, &central)
            u32(c, &central); u32(UInt32(bytes.count), &central); u32(UInt32(bytes.count), &central); u16(nb.count, &central)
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

/// Minimal ZIP reader: stored and deflated entries (raw DEFLATE through Apple's Compression framework).
enum ZipReader {
    enum Failure: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }
    static func read(_ data: Data) throws -> [String: Data] {
        let u = [UInt8](data)
        func r16(_ p: Int) -> Int { Int(u[p]) | Int(u[p + 1]) << 8 }
        func r32(_ p: Int) -> Int { r16(p) | r16(p + 2) << 16 }
        guard u.count >= 22 else { throw Failure.message("Not a .vjbank / zip file") }
        var e = u.count - 22
        while e >= 0 && r32(e) != 0x06054b50 { e -= 1 }
        guard e >= 0 else { throw Failure.message("Not a .vjbank / zip file") }
        let n = r16(e + 10)
        var p = r32(e + 16)
        var out: [String: Data] = [:]
        for _ in 0..<n {
            guard p + 46 <= u.count, r32(p) == 0x02014b50 else { throw Failure.message("Damaged zip") }
            let method = r16(p + 10), csize = r32(p + 20), usize = r32(p + 24), nl = r16(p + 28), xl = r16(p + 30), cl = r16(p + 32), lo = r32(p + 42)
            let name = String(decoding: u[(p + 46)..<(p + 46 + nl)], as: UTF8.self)
            p += 46 + nl + xl + cl
            if name.hasSuffix("/") { continue }
            let ds = lo + 30 + r16(lo + 26) + r16(lo + 28)
            guard ds + csize <= u.count else { throw Failure.message("Damaged zip") }
            let raw = Array(u[ds..<(ds + csize)])
            if method == 0 { out[name] = Data(raw) }
            else if method == 8 {
                var dst = [UInt8](repeating: 0, count: max(usize, 1))
                let got = compression_decode_buffer(&dst, dst.count, raw, raw.count, nil, COMPRESSION_ZLIB)
                guard got == usize else { throw Failure.message("Couldn't unpack \(name)") }
                out[name] = Data(dst.prefix(got))
            }
        }
        return out
    }
}
