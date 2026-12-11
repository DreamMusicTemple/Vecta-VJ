import Foundation

/// Presets for Vektur Spectra (a sound) and Vektur Pulse (a kit with its patterns and chain): 16 factory presets each
/// (SoundPresets.generated.swift, from tools/soundpresets.py) and 16 slots of your own each, saved with the set.
/// Same JSON as the web build, in the set and in exported files. Presets never carry the MIDI channel.
public enum SoundPresetSlots {
    public static let count = 16
    static func fit<T>(_ a: [T?]) -> [T?] { (0..<count).map { $0 < a.count ? a[$0] : nil } }
}

/// Only known parameters, clamped to their range (anything read from a file or an older set).
enum PresetClean {
    static func synth(_ p: [String: Float]) -> [String: Float] {
        var out: [String: Float] = [:]
        for (k, v) in p where k != "midi.ch" && v.isFinite {
            guard let q = SpectraParams.byKey[k] else { continue }
            let c = min(max(v, q.min), q.max); out[k] = q.kind == .cont ? c : c.rounded()
        }
        return out
    }
    static func drums(_ p: [String: Float]) -> [String: Float] {
        var out: [String: Float] = [:]
        for (k, v) in p where k != "dr.ch" && v.isFinite {
            guard let q = DrumParams.byKey[k] else { continue }
            let c = min(max(v, q.min), q.max); out[k] = q.kind == .cont ? c : c.rounded()
        }
        return out
    }
}

public struct SynthPreset: Codable, Hashable, Sendable {
    public var name: String
    public var cat: String
    public var p: [String: Float]
    public init(name: String, cat: String = "", p: [String: Float]) {
        self.name = String(name.prefix(60)); self.cat = String(cat.prefix(30)); self.p = PresetClean.synth(p)
    }
    enum CodingKeys: String, CodingKey { case name, cat, p }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = String(((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Preset").prefix(60))
        cat = String(((try? c.decodeIfPresent(String.self, forKey: .cat)) ?? "").prefix(30))
        p = PresetClean.synth((try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:])
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name); if !cat.isEmpty { try c.encode(cat, forKey: .cat) }; try c.encode(p, forKey: .p)
    }
}

public struct DrumPreset: Codable, Hashable, Sendable {
    public var name: String
    public var cat: String
    public var p: [String: Float]
    public var pats: [DrumPattern]
    public var chain: [Int]
    public var chainOn: Bool
    /// The tracks' samples (keys into the set's drumSamples); none for the factory kits, so loading one goes back to the models.
    public var smp: [String?] = Array(repeating: nil, count: DrumParams.tracks)
    public init(name: String, cat: String = "", p: [String: Float], pats: [DrumPattern], chain: [Int], chainOn: Bool, smp: [String?] = Array(repeating: nil, count: DrumParams.tracks)) {
        self.smp = (0..<DrumParams.tracks).map { $0 < smp.count ? smp[$0] : nil }
        self.name = String(name.prefix(60)); self.cat = String(cat.prefix(30)); self.p = PresetClean.drums(p)
        self.pats = Array(pats.prefix(8)); if self.pats.isEmpty { self.pats = [DrumPattern()] }
        self.chain = Array(chain.prefix(16).map { min(7, max(0, $0)) }); self.chainOn = chainOn
    }
    enum CodingKeys: String, CodingKey { case name, cat, p, pats, chain, chainOn, smp }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(name: (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Preset",
                  cat: (try? c.decodeIfPresent(String.self, forKey: .cat)) ?? "",
                  p: (try? c.decodeIfPresent([String: Float].self, forKey: .p)) ?? [:],
                  pats: (try? c.decodeIfPresent([DrumPattern].self, forKey: .pats)) ?? [],
                  chain: (try? c.decodeIfPresent([Int].self, forKey: .chain)) ?? [],
                  chainOn: (try? c.decodeIfPresent(Bool.self, forKey: .chainOn)) ?? false,
                  smp: (try? c.decodeIfPresent([String?].self, forKey: .smp)) ?? [])
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name); if !cat.isEmpty { try c.encode(cat, forKey: .cat) }
        try c.encode(p, forKey: .p); try c.encode(pats, forKey: .pats); try c.encode(chain, forKey: .chain); try c.encode(chainOn, forKey: .chainOn)
        if smp.contains(where: { $0 != nil }) { try c.encode(smp, forKey: .smp) }
    }
}

/// The exported file: `{ "format": "vektur-spectra-presets" | "vektur-pulse-presets", "version": 1, "presets": [...] }`.
/// A single preset object on its own (`{ "name", "p", ... }`) is accepted on import too.
public enum PresetFile {
    public enum Kind: String, Sendable { case synth = "vektur-spectra-presets", drums = "vektur-pulse-presets" }
    struct Wrapper<T: Codable>: Codable { var format: String; var version: Int; var presets: [T]; var samples: [DrumSampleFile]? = nil }
    struct Head: Decodable { var format: String? }

    /// `samples`: drum presets' sample files, carried inside the exported file.
    public static func encode<T: Codable>(_ kind: Kind, _ presets: [T], samples: [DrumSampleFile] = []) -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? e.encode(Wrapper(format: kind.rawValue, version: 1, presets: presets, samples: samples.isEmpty ? nil : samples))) ?? Data()
    }
    /// The sample files carried in an exported drum preset file.
    public static func samples(in data: Data) -> [DrumSampleFile] {
        struct S: Decodable { var samples: [DrumSampleFile?]? }
        return ((try? JSONDecoder().decode(S.self, from: data))?.samples ?? []).compactMap { $0 }.filter { !$0.data.isEmpty }
    }
    public enum Failure: Error { case notPresets, otherKind, empty }
    public static func decode<T: Codable>(_ kind: Kind, _ data: Data, as: T.Type) -> Result<[T], Failure> {
        let other: Kind = kind == .synth ? .drums : .synth
        if let h = try? JSONDecoder().decode(Head.self, from: data), let f = h.format {
            if f == other.rawValue { return .failure(.otherKind) }
            guard f == kind.rawValue, let w = try? JSONDecoder().decode(Wrapper<T>.self, from: data) else { return .failure(.notPresets) }
            return w.presets.isEmpty ? .failure(.empty) : .success(w.presets)
        }
        if let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], o["p"] is [String: Any],
           let one = try? JSONDecoder().decode(T.self, from: data) { return .success([one]) }
        return .failure(.notPresets)
    }
}
