import Foundation

/// Preset browser actions for Vektur Spectra and Vektur Pulse (same behaviour as the web build's presets.js):
/// load a factory or own preset, save the current sound / kit into one of 16 slots (saved with the set), rename,
/// delete, export to a file and import from one (into the empty slots). Loading never changes the MIDI channel.
public enum PresetKind: String, Sendable, Identifiable { case synth, drums; public var id: String { rawValue } }

extension VJStore {
    // ---- load
    /// Loads into the selected synth (1–3). Your preset slots are one library shared by the three synths.
    public func loadSynthPreset(_ pr: SynthPreset) {
        let ch = curSynth.p["midi.ch"]
        setSynthState(synthSel) { $0.p = pr.p; if let ch { $0.p["midi.ch"] = ch }; $0.preset = pr.name }
        syncSynth()   // panics the old sound's notes, sends the new one
        if !curSynth.on { setSynthOn(true) }
        flash(pr.name + " loaded" + (synthSel > 0 ? " on synth \(synthSel + 1)" : ""))
    }
    public func loadDrumPreset(_ pr: DrumPreset) {
        let ch = comp.drums.p["dr.ch"]
        comp.drums.p = pr.p
        if let ch { comp.drums.p["dr.ch"] = ch }
        comp.drums.pats = (0..<8).map { $0 < pr.pats.count ? pr.pats[$0] : DrumPattern() }
        comp.drums.chain = pr.chain; comp.drums.chainOn = pr.chainOn; comp.drums.sel = 0
        comp.drums.smp = pr.smp.map { k in k.flatMap { key in comp.drumSamples.contains { $0.key == key } ? key : nil } }   // factory kits: none
        comp.drums.preset = pr.name
        if comp.drums.on { syncDrums() } else { setDrumsOn(true) }
        flash(pr.name + " loaded")
    }

    // ---- your slots
    public func currentSynthPreset(_ name: String) -> SynthPreset {
        SynthPreset(name: Self.presetName(name, "My sound"), p: curSynth.p)
    }
    public func currentDrumPreset(_ name: String) -> DrumPreset {
        DrumPreset(name: Self.presetName(name, "My kit"), p: comp.drums.p, pats: comp.drums.pats, chain: comp.drums.chain, chainOn: comp.drums.chainOn, smp: comp.drums.smp)
    }
    static func presetName(_ n: String, _ fallback: String) -> String {
        let t = String(n.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)); return t.isEmpty ? fallback : t
    }
    public func saveUserPreset(_ kind: PresetKind, slot: Int, name: String) {
        guard (0..<SoundPresetSlots.count).contains(slot) else { return }
        switch kind {
        case .synth: let pr = currentSynthPreset(name); comp.synth.user[slot] = pr; setSynthState(synthSel) { $0.preset = pr.name }
        case .drums: let pr = currentDrumPreset(name); comp.drums.user[slot] = pr; comp.drums.preset = pr.name
        }
        flash("Saved to slot \(slot + 1) (saved with the set)")
    }
    public func renameUserPreset(_ kind: PresetKind, slot: Int, name: String) {
        guard (0..<SoundPresetSlots.count).contains(slot) else { return }
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)); guard !n.isEmpty else { return }
        switch kind {
        case .synth: comp.synth.user[slot]?.name = n
        case .drums: comp.drums.user[slot]?.name = n
        }
    }
    public func deleteUserPreset(_ kind: PresetKind, slot: Int) {
        guard (0..<SoundPresetSlots.count).contains(slot) else { return }
        switch kind {
        case .synth: comp.synth.user[slot] = nil
        case .drums: comp.drums.user[slot] = nil; pruneDrumSamples()
        }
    }
    public func firstEmptyPresetSlot(_ kind: PresetKind) -> Int? {
        kind == .synth ? comp.synth.user.firstIndex(where: { $0 == nil }) : comp.drums.user.firstIndex(where: { $0 == nil })
    }

    // ---- files
    /// Writes presets to a temporary .json file for the share sheet (Save to Files, AirDrop, Mail…).
    public func exportPresetsFile(_ kind: PresetKind, synth: [SynthPreset] = [], drums: [DrumPreset] = [], name: String) -> URL? {
        let keys = Set(drums.flatMap { $0.smp.compactMap { $0 } })
        let data = kind == .synth ? PresetFile.encode(.synth, synth) : PresetFile.encode(.drums, drums, samples: comp.drumSamples.filter { keys.contains($0.key) })
        let safe = name.replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "_", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((safe.isEmpty ? "presets" : safe) + (kind == .synth ? ".spectra.json" : ".pulse.json"))
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
    /// Reads a preset file into the empty slots, in order.
    public func importPresets(_ kind: PresetKind, from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { flash("Couldn't read that file"); return }
        importPresets(kind, data: data)
    }
    public func importPresets(_ kind: PresetKind, data: Data) {
        let other = kind == .synth ? DrumParams.name : SpectraParams.synthName
        func fail(_ f: PresetFile.Failure) {
            switch f {
            case .otherKind: flash("That file holds \(other) presets — import it in the \(other) preset browser.")
            case .empty: flash("That file has no presets in it.")
            case .notPresets: flash("That file is not a \(kind == .synth ? SpectraParams.synthName : DrumParams.name) preset file.")
            }
        }
        var added = 0, total = 0
        switch kind {
        case .synth:
            switch PresetFile.decode(.synth, data, as: SynthPreset.self) {
            case .failure(let f): fail(f); return
            case .success(let list):
                total = list.count
                for pr in list { guard let i = comp.synth.user.firstIndex(where: { $0 == nil }) else { break }; comp.synth.user[i] = pr; added += 1 }
            }
        case .drums:
            switch PresetFile.decode(.drums, data, as: DrumPreset.self) {
            case .failure(let f): fail(f); return
            case .success(let list):
                total = list.count
                let files = PresetFile.samples(in: data)
                for pr in list {
                    guard let i = comp.drums.user.firstIndex(where: { $0 == nil }) else { break }
                    var p = pr
                    p.smp = pr.smp.map { k in k.flatMap { key in files.contains { $0.key == key } || comp.drumSamples.contains { $0.key == key } ? key : nil } }
                    for k in p.smp.compactMap({ $0 }) where !comp.drumSamples.contains(where: { $0.key == k }) { if let f = files.first(where: { $0.key == k }) { comp.drumSamples.append(f) } }
                    comp.drums.user[i] = p; added += 1
                }
            }
        }
        let skipped = total - added
        flash(added == 0 ? "No empty slots: delete one of yours first"
              : "Imported \(added) preset\(added > 1 ? "s" : "")" + (skipped > 0 ? " · \(skipped) skipped: no empty slots" : ""))
    }
}
