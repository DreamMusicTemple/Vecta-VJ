import Foundation

/// Samples on Vektur Pulse tracks: long-press a track name or pad → import a WAV or FLAC file; the track then plays it
/// (tune, decay, tone, level, pan, crush and sends still apply) and shows its name in place of Kick, Snare… The files
/// live in the set (`comp.drumSamples`); tracks and saved kits refer to them by key. Same behaviour as the web build.
extension VJStore {
    public func drumSampleName(_ t: Int) -> String? {
        guard (0..<6).contains(t), let k = comp.drums.smp[t] else { return nil }
        return comp.drumSamples.first { $0.key == k }?.name
    }
    public func importDrumSample(_ t: Int, from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard DrumSampleFile.types.contains(ext) else { flash("Choose a WAV or FLAC file"); return }
        guard let data = try? Data(contentsOf: url) else { flash("Couldn't read that file"); return }
        importDrumSample(t, data: data, fileName: url.deletingPathExtension().lastPathComponent, ext: ext == "wave" ? "wav" : ext)
    }
    public func importDrumSample(_ t: Int, data: Data, fileName: String, ext: String) {
        guard (0..<6).contains(t) else { return }
        guard data.count <= DrumSampleFile.maxBytes else { flash("That file is larger than 20 MB"); return }
        let key = DrumSampleFile.key(for: data)
        let name = String(fileName.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(40))
        let file = comp.drumSamples.first { $0.key == key } ?? DrumSampleFile(key: key, name: name.isEmpty ? "Sample" : name, fmt: ext, data: data)
        guard DrumSampleDecoder.mono(for: file) != nil else { flash("That file isn't a WAV or FLAC this iPad can read"); return }
        if !comp.drumSamples.contains(where: { $0.key == key }) { comp.drumSamples.append(file) }
        comp.drums.smp[t] = key
        comp.drums.preset = ""
        pruneDrumSamples(); syncDrumSamples()
        flash("Track \(t + 1) plays \(file.name) — saved inside the set")
    }
    public func removeDrumSample(_ t: Int) {
        guard (0..<6).contains(t), comp.drums.smp[t] != nil else { return }
        comp.drums.smp[t] = nil
        pruneDrumSamples(); syncDrumSamples()
    }
    /// Keeps only files a track or one of your saved kits still uses.
    func pruneDrumSamples() {
        var used = Set(comp.drums.smp.compactMap { $0 })
        for pr in comp.drums.user { for k in pr?.smp ?? [] { if let k { used.insert(k) } } }
        comp.drumSamples.removeAll { !used.contains($0.key) }
        DrumSampleDecoder.forget(except: used)
    }
    /// Once per frame (from syncDrums): sends tracks whose sample changed (a load, undo, preset) to the engine, and
    /// frees buffers the audio thread has let go of.
    func syncDrumSamples() {
        spectra.collectDrumSamples()
        let keys = comp.drums.smp
        guard keys != appliedDrumSamples else { return }
        for t in 0..<6 where appliedDrumSamples.count != 6 || appliedDrumSamples[t] != keys[t] {
            if let k = keys[t], let f = comp.drumSamples.first(where: { $0.key == k }), let m = DrumSampleDecoder.mono(for: f) {
                spectra.setDrumSample(t, m.frames, rate: m.rate)
            } else {
                spectra.setDrumSample(t, nil, rate: 0)
            }
        }
        appliedDrumSamples = keys
    }
}
