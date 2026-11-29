import AVFoundation
import Foundation

/// A WAV or FLAC file imported into a Vektur Pulse track. The file itself is stored in the set (`data` is base64 in
/// the JSON, the same as the web build), so the set opens with its samples anywhere. Tracks refer to it by `key`.
public struct DrumSampleFile: Codable, Hashable, Sendable, Identifiable {
    public static let maxBytes = 20_000_000
    public static let types = ["wav", "wave", "flac"]
    public var key: String      // "s" + FNV-1a of the bytes (same as the web build)
    public var name: String     // shown in place of the model name (Kick, Snare…)
    public var fmt: String
    public var data: Data
    public var id: String { key }
    public init(key: String, name: String, fmt: String, data: Data) { self.key = key; self.name = name; self.fmt = fmt; self.data = data }
    enum CodingKeys: String, CodingKey { case key, name, fmt, data }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        data = (try? c.decodeIfPresent(Data.self, forKey: .data)) ?? Data()
        key = (try? c.decodeIfPresent(String.self, forKey: .key)) ?? DrumSampleFile.key(for: data)
        name = String(((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Sample").prefix(40))
        fmt = (try? c.decodeIfPresent(String.self, forKey: .fmt)) ?? "wav"
    }
    public static func key(for data: Data) -> String {
        var h: UInt32 = 0x811C9DC5
        for b in data { h ^= UInt32(b); h = h &* 0x01000193 }
        return "s" + String(format: "%08x", h)
    }
}

/// Decodes sample files to mono float frames for the drum engine (cached per key, so switching kits doesn't decode again).
public enum DrumSampleDecoder {
    public struct Mono { public let frames: [Float]; public let rate: Double }
    public static let maxSeconds = 30.0   // the engine's limit too (VDR_SAMPLE_MAX_SECONDS)
    private static var cache: [String: Mono] = [:]
    private static let lock = NSLock()

    /// Any WAV or FLAC Core Audio reads; mixed to mono, at most 30 s. Nil if it can't be read.
    public static func decode(_ data: Data, fmt: String) -> Mono? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vektur-sample-\(UUID().uuidString).\(fmt == "flac" ? "flac" : "wav")")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? data.write(to: url)) != nil, let f = try? AVAudioFile(forReading: url) else { return nil }
        let fmtIn = f.processingFormat, rate = fmtIn.sampleRate
        let n = AVAudioFrameCount(min(Double(f.length), rate * maxSeconds))
        guard n >= 2, rate >= 1000, let buf = AVAudioPCMBuffer(pcmFormat: fmtIn, frameCapacity: n), (try? f.read(into: buf, frameCount: n)) != nil,
              let ch = buf.floatChannelData else { return nil }
        let frames = Int(buf.frameLength), chans = Int(fmtIn.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        for c in 0..<chans { let p = ch[c]; for i in 0..<frames { mono[i] += p[i] } }
        if chans > 1 { let g = 1 / Float(chans); for i in 0..<frames { mono[i] *= g } }
        return Mono(frames: mono, rate: rate)
    }
    public static func mono(for file: DrumSampleFile) -> Mono? {
        lock.lock(); if let m = cache[file.key] { lock.unlock(); return m }; lock.unlock()
        guard let m = decode(file.data, fmt: file.fmt) else { return nil }
        lock.lock(); cache[file.key] = m; lock.unlock()
        return m
    }
    public static func forget(except keys: Set<String>) { lock.lock(); cache = cache.filter { keys.contains($0.key) }; lock.unlock() }
}
