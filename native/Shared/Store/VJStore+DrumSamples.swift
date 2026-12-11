import AVFoundation
import Foundation

/// Samples on Vektur Pulse tracks (= the MPC pads): import a sound file, pick one from the sample library, or send one
/// from GENERATE; the track then plays it with its start / end, play mode, ADSR, tune, fine, reverse, tone, level, pan,
/// crush and sends. The files live in the set (`comp.drumSamples`); tracks and saved kits refer to them by key.
/// Normalise and crop make a new file (the original stays in the library); start / end and slices never change a file.
extension VJStore {
    public func drumSampleName(_ t: Int) -> String? {
        guard (0..<DrumParams.tracks).contains(t), let k = comp.drums.smp[t] else { return nil }
        return comp.drumSamples.first { $0.key == k }?.name
    }
    public func drumSampleFile(_ t: Int) -> DrumSampleFile? {
        guard (0..<DrumParams.tracks).contains(t), let k = comp.drums.smp[t] else { return nil }
        return comp.drumSamples.first { $0.key == k }
    }

    /// WAV and FLAC are kept as they are; AIFF, CAF, MP3 and M4A are converted to WAV (the set stores WAV / FLAC only).
    public func importDrumSample(_ t: Int, from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let (data, ext) = SampleTools.loadForSet(url) else { flash("Couldn't read that sound file"); return }
        importDrumSample(t, data: data, fileName: url.deletingPathExtension().lastPathComponent, ext: ext)
    }
    public func importDrumSample(_ t: Int, data: Data, fileName: String, ext: String) {
        guard (0..<DrumParams.tracks).contains(t) else { return }
        guard data.count <= DrumSampleFile.maxBytes else { flash("That file is larger than 20 MB"); return }
        let key = DrumSampleFile.key(for: data)
        let name = String(fileName.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(40))
        let file = comp.drumSamples.first { $0.key == key } ?? DrumSampleFile(key: key, name: name.isEmpty ? "Sample" : name, fmt: ext, data: data)
        guard DrumSampleDecoder.mono(for: file) != nil else { flash("That file isn't a sound this iPad can read"); return }
        assignDrumSample(t, file, resetRegion: true)
        flash("Pad \(t + 1) plays \(file.name) — saved inside the set")
    }
    /// Puts a file on a pad. `resetRegion`: start 0, end 1 and one shot (a new sound); off for slices.
    public func assignDrumSample(_ t: Int, _ file: DrumSampleFile, resetRegion: Bool) {
        guard (0..<DrumParams.tracks).contains(t) else { return }
        if !comp.drumSamples.contains(where: { $0.key == file.key }) { comp.drumSamples.append(file) }
        comp.drums.smp[t] = file.key
        comp.drums.preset = ""
        if resetRegion { setDrum("t\(t + 1).sstart", 0); setDrum("t\(t + 1).send", 1) }
        if !comp.drums.on { setDrumsOn(true) }
        pruneDrumSamples(); syncDrumSamples()
    }
    public func removeDrumSample(_ t: Int) {
        guard (0..<DrumParams.tracks).contains(t), comp.drums.smp[t] != nil else { return }
        comp.drums.smp[t] = nil
        pruneDrumSamples(); syncDrumSamples()
    }
    /// Keeps only files a track or one of your saved kits still uses.
    func pruneDrumSamples() {
        var used = Set(comp.drums.smp.compactMap { $0 })
        for pr in comp.drums.user { for k in pr?.smp ?? [] { if let k { used.insert(k) } } }
        comp.drumSamples.removeAll { !used.contains($0.key) }
        comp.drums.marks = comp.drums.marks.filter { used.contains($0.key) }
        DrumSampleDecoder.forget(except: used)
    }
    /// Once per frame (from syncDrums): sends tracks whose sample changed (a load, undo, preset) to the engine, and
    /// frees buffers the audio thread has let go of.
    func syncDrumSamples() {
        spectra.collectDrumSamples()
        let keys = comp.drums.smp
        guard keys != appliedDrumSamples else { return }
        for t in 0..<DrumParams.tracks where appliedDrumSamples.count != keys.count || appliedDrumSamples[t] != keys[t] {
            if let k = keys[t], let f = comp.drumSamples.first(where: { $0.key == k }), let m = DrumSampleDecoder.mono(for: f) {
                spectra.setDrumSample(t, m.frames, rate: m.rate)
            } else {
                spectra.setDrumSample(t, nil, rate: 0)
            }
        }
        appliedDrumSamples = keys
    }

    // MARK: - editing (each makes a new file; pads using the old one keep it)

    /// Normalise: the loudest point to −0.3 dBFS.
    public func normaliseDrumSample(_ t: Int) {
        guard let f = drumSampleFile(t), let m = DrumSampleDecoder.mono(for: f) else { return }
        let peak = m.frames.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0.0001 else { flash("That sample is silent"); return }
        let g = 0.966 / peak
        replaceDrumSample(t, frames: m.frames.map { $0 * g }, rate: m.rate, name: f.name, keepRegion: true)
        flash("Normalised")
    }
    /// Crop: keeps only the start…end region; start and end then cover the whole (shorter) sample.
    public func cropDrumSample(_ t: Int) {
        guard let f = drumSampleFile(t), let m = DrumSampleDecoder.mono(for: f) else { return }
        let n = m.frames.count
        let a = Int(Float(n) * comp.drums.value("t\(t + 1).sstart")), b = Int(Float(n) * comp.drums.value("t\(t + 1).send"))
        guard b - a >= 64 else { flash("Move start and end apart first"); return }
        replaceDrumSample(t, frames: Array(m.frames[max(0, a)..<min(n, b)]), rate: m.rate, name: f.name + " crop", keepRegion: false)
        flash("Cropped to the start…end region")
    }
    private func replaceDrumSample(_ t: Int, frames: [Float], rate: Double, name: String, keepRegion: Bool) {
        let data = SampleTools.wav16(frames, rate: rate)
        let file = DrumSampleFile(key: DrumSampleFile.key(for: data), name: String(name.prefix(40)), fmt: "wav", data: data)
        assignDrumSample(t, file, resetRegion: !keepRegion)
    }

    // MARK: - transients and slices

    public func drumMarks(_ t: Int) -> [Float] { comp.drums.smp[t].flatMap { comp.drums.marks[$0] } ?? [] }
    /// Finds the hits in pad t's sample (a drum break, say): up to 16 markers. `sensitivity` 0…1: higher finds more.
    public func detectTransients(_ t: Int, sensitivity: Float) {
        guard let f = drumSampleFile(t), let m = DrumSampleDecoder.mono(for: f) else { flash("Put a sample on this pad first"); return }
        let found = SampleTools.transients(m.frames, rate: m.rate, sensitivity: sensitivity, max: 16)
        comp.drums.marks[f.key] = found
        flash(found.isEmpty ? "No clear hits found: try a higher sensitivity" : "\(found.count) hits found: drag to move, double-tap to add, touch and hold to delete")
    }
    public func setDrumMarks(_ t: Int, _ marks: [Float]) {
        guard let k = comp.drums.smp[t] else { return }
        comp.drums.marks[k] = Array(marks.map { min(max($0, 0), 1) }.sorted().prefix(16))
    }
    /// Each slice (marker to marker) of pad t's sample onto its own pad, from `firstPad` on: the same file, its own
    /// start and end, one shot. Nothing is copied, so a 16-slice break costs no more than the break itself.
    public func sliceToPads(_ t: Int, firstPad: Int) {
        guard let f = drumSampleFile(t) else { return }
        var cuts = drumMarks(t).sorted()
        if cuts.first.map({ $0 > 0.002 }) ?? true { cuts.insert(0, at: 0) }
        let slices = zip(cuts, cuts.dropFirst() + [1]).filter { $1 - $0 > 0.001 }
        let n = min(slices.count, DrumParams.tracks - firstPad)
        guard n > 0 else { flash("Detect or add markers first"); return }
        for (i, s) in slices.prefix(n).enumerated() {
            let p = firstPad + i, k = "t\(p + 1)"
            assignDrumSample(p, f, resetRegion: false)
            setDrum(k + ".sstart", s.0); setDrum(k + ".send", s.1); setDrum(k + ".smode", 0); setDrum(k + ".srev", 0)
        }
        flash("\(n) slices on pads \(firstPad + 1)–\(firstPad + n)")
    }
}

/// Offline sample helpers (main thread or a background task; never the audio thread).
public enum SampleTools {
    public static let importTypes = ["wav", "wave", "flac", "aif", "aiff", "caf", "mp3", "m4a"]

    /// Bytes for the set: WAV / FLAC as they are; any other format Core Audio reads becomes a 16-bit WAV.
    public static func loadForSet(_ url: URL) -> (Data, String)? {
        let ext = url.pathExtension.lowercased()
        if ext == "wav" || ext == "wave" || ext == "flac" { return (try? Data(contentsOf: url)).map { ($0, ext == "flac" ? "flac" : "wav") } }
        guard let f = try? AVAudioFile(forReading: url) else { return nil }
        let fmt = f.processingFormat, n = AVAudioFrameCount(min(Double(f.length), fmt.sampleRate * DrumSampleDecoder.maxSeconds))
        guard n > 1, let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: n), (try? f.read(into: buf, frameCount: n)) != nil, let ch = buf.floatChannelData else { return nil }
        let frames = Int(buf.frameLength), chans = Int(fmt.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        for c in 0..<chans { for i in 0..<frames { mono[i] += ch[c][i] } }
        if chans > 1 { let g = 1 / Float(chans); for i in 0..<frames { mono[i] *= g } }
        return (wav16(mono, rate: fmt.sampleRate), "wav")
    }

    /// Mono 16-bit PCM WAV.
    public static func wav16(_ x: [Float], rate: Double) -> Data {
        var d = Data(capacity: 44 + x.count * 2)
        func u32(_ v: UInt32) { var l = v.littleEndian; withUnsafeBytes(of: &l) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var l = v.littleEndian; withUnsafeBytes(of: &l) { d.append(contentsOf: $0) } }
        let sr = UInt32(max(8000, min(192_000, rate.rounded()))), bytes = UInt32(x.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(bytes)
        var pcm = [Int16](repeating: 0, count: x.count)
        for i in x.indices { pcm[i] = Int16(max(-32767, min(32767, (x[i] * 32767).rounded()))) }
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }

    /// Min / max pairs for drawing a waveform in `bins` columns.
    public static func peaks(_ x: [Float], bins: Int) -> [(Float, Float)] {
        guard !x.isEmpty, bins > 0 else { return [] }
        let step = max(1, x.count / bins)
        return (0..<bins).map { b in
            let a = min(x.count - 1, b * x.count / bins), e = min(x.count, a + step)
            var lo: Float = 0, hi: Float = 0
            for i in a..<e { lo = min(lo, x[i]); hi = max(hi, x[i]) }
            return (lo, hi)
        }
    }

    /// Onsets (positions 0…1) of the hits in a sound: high-passed energy in 5 ms hops, rises above a moving threshold,
    /// at least 60 ms apart, the strongest `max` kept. A hit at the very start is included.
    public static func transients(_ x: [Float], rate: Double, sensitivity: Float, max limit: Int) -> [Float] {
        let hop = max(64, Int(rate * 0.005)), n = x.count / hop
        guard n > 4 else { return [] }
        var e = [Float](repeating: 0, count: n), prev: Float = 0
        for h in 0..<n {
            var s: Float = 0
            for i in h * hop..<min(x.count, (h + 1) * hop) { let d = x[i] - prev; prev = x[i]; s += d * d + 0.25 * x[i] * x[i] }
            e[h] = log10(1e-7 + s / Float(hop))
        }
        var flux = [Float](repeating: 0, count: n)
        flux[0] = max(0, e[0] - log10(Float(1e-7)))   // silence before the sample: a sound that starts at once is a hit
        for h in 1..<n { flux[h] = max(0, e[h] - e[h - 1]) }
        let k = 2.6 - 2.2 * min(max(sensitivity, 0), 1)   // lower threshold multiplier = more hits
        let win = 40, gap = max(1, Int(0.06 * rate) / hop)
        var cands: [(Int, Float)] = []
        for h in 0..<n - 1 where flux[h] > 0 && (h == 0 || flux[h] >= flux[h - 1]) && flux[h] >= flux[h + 1] {
            let lo = max(0, h - win), hi = min(n, h + win)
            let mean = flux[lo..<hi].reduce(0, +) / Float(hi - lo)
            if flux[h] > mean * k + 0.08 { cands.append((h, flux[h])) }
        }
        var picked: [(Int, Float)] = []
        for c in cands.sorted(by: { $0.1 > $1.1 }) where !picked.contains(where: { abs($0.0 - c.0) < gap }) {
            picked.append(c); if picked.count >= limit { break }
        }
        // the onset sits a little before the flux peak: step back to the start of the rise
        return picked.map { c -> Float in
            var h = c.0; while h > 0 && flux[h - 1] > 0.02 && c.0 - h < 4 { h -= 1 }
            return Float(h * hop) / Float(x.count)
        }.sorted()
    }
}
