import Foundation

/// Vektur Spectra in the store: the synth's settings live in `comp.synth` (saved with the set); this pushes them to
/// the audio engine. Panel edits go straight through `setSynth` (no frame of latency); anything else that changes
/// `comp.synth` — loading a set, undo, the plug-in restoring a project — is picked up by `syncSynth()` every frame.
extension VJStore {
    public func setSynth(_ key: String, _ value: Float) {
        guard let p = SpectraParams.byKey[key] else { return }
        var v = min(max(value, p.min), p.max)
        if p.kind != .cont { v = v.rounded() }
        comp.synth.p[key] = v
        spectra.set(key, v)
        appliedSynth?.p[key] = v
    }
    /// 0…1 → value, with the exponential taper used by the panel (times and frequencies). MIDI Learn and macros use this.
    public func setSynthNorm(_ key: String, _ t: Float) {
        guard let p = SpectraParams.byKey[key] else { return }
        setSynth(key, SpectraParams.denorm(p, t))
    }
    public func setSynthOn(_ on: Bool) {
        comp.synth.on = on
        spectra.enabled = on
        appliedSynth?.on = on
        onSynthPower?(on)
    }
    /// Standalone app: analyse the synth's ring together with the input ring.
    public func connectSynthRing(_ r: AudioRing) { engine.audio.auxRing = r }
    /// Linked preset: sound + Visual Link routes; `visual` also loads that factory visual into the selected clip slot.
    public func loadLinkedPreset(name: String, p: [String: Float], links: [VisualLink], visual: String?) {
        let ch = comp.synth.p["midi.ch"]   // your MIDI channel stays as it is
        comp.synth.p = p
        if let ch { comp.synth.p["midi.ch"] = ch }
        comp.synth.links = links
        syncSynth()
        if !comp.synth.on { setSynthOn(true) }
        if let v = visual, !v.isEmpty, let pr = Library.presets.first(where: { $0.name == v }) { loadPreset(pr) }
        flash(name + " loaded" + ((visual ?? "").isEmpty ? "" : " with " + (visual ?? "")))
    }
    public func saveLinkedPreset(_ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespaces).prefix(60))
        comp.synth.saved.append(SavedLinkedPreset(name: n.isEmpty ? "My linked preset" : n, p: comp.synth.p,
                                                  links: comp.synth.links.filter { !$0.src.isEmpty && !$0.dst.isEmpty }))
        flash("Linked preset saved with the set")
    }
    // ---- A/B/C/D morph pad (stage 4)
    public static let snapNames = ["A", "B", "C", "D"]
    public func storeSynthSnapshot(_ i: Int) {
        guard (0..<4).contains(i) else { return }
        var p: [String: Float] = [:]
        for q in SpectraParams.all where q.morph { if let v = comp.synth.p[q.key] { p[q.key] = v } }
        comp.synth.snaps[i] = SynthSnapshot(p: p)
        syncSynth(); flash("Sound stored in corner " + Self.snapNames[i])
    }
    /// Make corner i the current sound (keeps the performance settings: voices, MIDI channel, arpeggiator, pads, macros).
    public func recallSynthSnapshot(_ i: Int) {
        guard (0..<4).contains(i), let sn = comp.synth.snaps[i] else { return }
        var np = comp.synth.p.filter { SpectraParams.byKey[$0.key].map { !$0.morph } ?? false }
        for (k, v) in sn.p { np[k] = v }
        comp.synth.p = np
        syncSynth(); flash("Corner " + Self.snapNames[i] + " is now the current sound")
    }
    public func clearSynthSnapshot(_ i: Int) { guard (0..<4).contains(i) else { return }; comp.synth.snaps[i] = nil; syncSynth() }
    public func resetSynthSound() { comp.synth.p = [:]; syncSynth(); flash("Synth reset to the default sound") }
    func syncSynth() {
        // only the sound and power matter to the engine (Visual Link routes are read by the frame loop)
        if let a = appliedSynth, a.on == comp.synth.on, a.p == comp.synth.p, a.snaps == comp.synth.snaps { return }
        for i in 0..<4 where appliedSynth?.snaps[i] != comp.synth.snaps[i] || appliedSynth == nil { spectra.setSnapshot(i, comp.synth.snaps[i]) }
        if let a = appliedSynth, a.on == comp.synth.on, a.p == comp.synth.p { appliedSynth = comp.synth; return }   // only the morph corners changed
        if let old = appliedSynth, old.p != comp.synth.p, old.on && comp.synth.on { spectra.panic() }   // a new sound: no hanging notes
        spectra.apply(comp.synth)
        if appliedSynth?.on != comp.synth.on { onSynthPower?(comp.synth.on) }
        appliedSynth = comp.synth
    }
    /// On-screen keyboard and strips (channel = the synth's MIDI channel).
    var synthStatusChannel: UInt8 { UInt8(max(0, Int(comp.synth.value("midi.ch").rounded()) - 1)) }
    public func synthNoteOn(_ n: Int, velocity: Int) { spectra.midi(0x90 | synthStatusChannel, UInt8(clamping: n), UInt8(clamping: velocity)) }
    public func synthNoteOff(_ n: Int) { spectra.midi(0x80 | synthStatusChannel, UInt8(clamping: n), 0) }
    public func synthCC(_ cc: UInt8, _ v: Int) { spectra.midi(0xB0 | synthStatusChannel, cc, UInt8(clamping: v)) }
    public func synthBend(_ v: Float) { let b = Int((min(max(v, -1), 1) * 0.5 + 0.5) * 16383); spectra.midi(0xE0 | synthStatusChannel, UInt8(b & 127), UInt8(b >> 7)) }
}

extension SpectraParams {
    public static func norm(_ p: SpectraParam, _ v: Float) -> Float {
        if p.log { return p.min > 0 ? log(v / p.min) / log(p.max / p.min) : cbrt(min(max(v / p.max, 0), 1)) }
        return (v - p.min) / (p.max - p.min)
    }
    public static func denorm(_ p: SpectraParam, _ t: Float) -> Float {
        let t = min(max(t, 0), 1)
        if p.log { return p.min > 0 ? p.min * pow(p.max / p.min, t) : p.max * t * t * t }
        return p.min + t * (p.max - p.min)
    }
    public static func format(_ p: SpectraParam, _ v: Float) -> String {
        if p.kind == .int { return "\(Int(v.rounded()))" + (p.unit.isEmpty ? "" : " \(p.unit)") }
        switch p.unit {
        case "Hz": return v >= 1000 ? String(format: v >= 10000 ? "%.1f kHz" : "%.2f kHz", v / 1000) : String(format: v < 10 ? "%.2f Hz" : "%.0f Hz", v)
        case "s": return v < 1 ? String(format: v < 0.01 ? "%.1f ms" : "%.0f ms", v * 1000) : String(format: "%.2f s", v)
        case "ct": return String(format: "%+.0f ct", v)
        default: break
        }
        if p.name == "Pan" || p.name.hasSuffix(" pan") { return abs(v) < 0.01 ? "C" : (v < 0 ? "L " : "R ") + "\(Int((abs(v) * 100).rounded()))" }
        return String(format: "%.2f", v)
    }
}
