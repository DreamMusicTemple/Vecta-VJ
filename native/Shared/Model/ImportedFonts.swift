import CoreText
import Foundation

/// A font you imported for text clips (TTF, OTF, WOFF or WOFF2). The file itself is stored inside the set —
/// `data` is base64 in the JSON, the same as the web build — so a set opens with its fonts on any iPad.
/// Only import fonts you are licensed to use and share.
public struct ImportedFont: Codable, Hashable, Sendable, Identifiable {
    public static let maxCount = 24
    public static let maxBytes = 5_000_000
    public static let types = ["ttf", "otf", "woff", "woff2"]
    public var key: String      // "u" + FNV-1a of the bytes (same as the web build), so the same file is never added twice
    public var name: String
    public var fmt: String
    public var data: Data
    public var id: String { key }
    public init(key: String, name: String, fmt: String, data: Data) { self.key = key; self.name = name; self.fmt = fmt; self.data = data }
    enum CodingKeys: String, CodingKey { case key, name, fmt, data }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        data = (try? c.decodeIfPresent(Data.self, forKey: .data)) ?? Data()
        key = (try? c.decodeIfPresent(String.self, forKey: .key)) ?? ImportedFont.key(for: data)
        name = String(((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Font").prefix(40))
        fmt = (try? c.decodeIfPresent(String.self, forKey: .fmt)) ?? "ttf"
    }
    /// FNV-1a (32-bit) of the file, as 8 hex digits after "u".
    public static func key(for data: Data) -> String {
        var h: UInt32 = 0x811C9DC5
        for b in data { h ^= UInt32(b); h = h &* 0x01000193 }
        return "u" + String(format: "%08x", h)
    }
}

/// Turns imported fonts into Core Text fonts for the text renderer (no system-wide registration: each font is used
/// straight from its bytes, so it never leaks into other apps and disappears with the set).
public enum ImportedFontRegistry {
    private static let lock = NSLock()
    private static var fonts: [String: CGFont] = [:]
    private static var names: [String: String] = [:]

    /// Makes a CGFont from a font file's bytes; nil if Core Text can't read it.
    public static func makeFont(_ data: Data) -> CGFont? {
        if let descs = CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor], let d = descs.first {
            let ct = CTFontCreateWithFontDescriptor(d, 64, nil)
            return CTFontCopyGraphicsFont(ct, nil)
        }
        guard let p = CGDataProvider(data: data as CFData) else { return nil }
        return CGFont(p)
    }
    /// Keeps the registry in step with the set's fonts (cheap when nothing changed).
    public static func sync(_ list: [ImportedFont]) {
        lock.lock(); defer { lock.unlock() }
        let keys = Set(list.map(\.key))
        for k in fonts.keys where !keys.contains(k) { fonts[k] = nil; names[k] = nil }
        for f in list where fonts[f.key] == nil && !f.data.isEmpty {
            if let cg = makeFont(f.data) { fonts[f.key] = cg; names[f.key] = f.name }
        }
    }
    public static func font(_ key: String) -> CGFont? { lock.lock(); defer { lock.unlock() }; return fonts[key] }
    public static func name(_ key: String) -> String? { lock.lock(); defer { lock.unlock() }; return names[key] }
}
