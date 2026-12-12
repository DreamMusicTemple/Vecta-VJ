import Foundation

/// Vektur Spectra in the store: the synth's settings live in `comp.synth` (saved with the set); this pushes them to
/// the audio engine. Panel edits go straight through `setSynth` (no frame of latency); anything else that changes
/// `comp.synth` — loading a set, undo, the plug-in restoring a project — is picked up by `syncSynth()` every frame.
extension VJStore {
    // ---- three synths: synth 1 is `comp.synth` (and `spectra`); synths 2 and 3 are `comp.synths[0…1]`, rendered
    // inside synth 1's engine. The panel, keyboard, presets and sequence edit the selected one (`synthSel`).
    public static let synthCount = 3
    public func synthState(_ i: Int) -> SynthState { i <= 0 ? comp.synth : comp.synths[min(i, 2) - 1] }
    func setSynthState(_ i: Int, _ f: (inout SynthState) -> Void) {
        if i <= 0 { f(&comp.synth) } else { f(&comp.synths[min(i, 2) - 1]) }
    }
    /// The engine of synth i (0…2).
    public func synthEngine(_ i: Int) -> SpectraEngine {
        if i <= 0 { return spectra }
        if synthKidsOwner !== spectra { synthKids = [spectra.child(1), spectra.child(2)].compactMap { $0 }; synthKidsOwner = spectra; appliedSynths = [nil, nil, nil] }
        return synthKids.indices.contains(i - 1) ? synthKids[i - 1] : spectra
    }
    /// MIDI Learn / macro path of a parameter of the selected synth.
    public func synthPath(_ key: String) -> String { synthSel == 0 ? "synth:" + key : "synth\(synthSel + 1):" + key }
    /// The synth the panel shows and the keyboard plays.
    public var curSynth: SynthState { synthState(synthSel) }
    public var curEngine: SpectraEngine { synthEngine(synthSel) }
    /// Any of the three synths is on (the standalone app's audio node runs while a synth or the drums are on).
    public var anySynthOn: Bool { comp.synth.on || comp.synths.contains { $0.on } }

    public func setSynth(_ key: String, _ value: Float) { setSynth(key, value, synth: synthSel) }
    public func setSynth(_ key: String, _ value: Float, synth i: Int) {
        guard let p = SpectraParams.byKey[key] else { return }
        var v = min(max(value, p.min), p.max)
        if p.kind != .cont { v = v.rounded() }
        setSynthState(i) { $0.p[key] = v }
        synthEngine(i).set(key, v)
        appliedSynths[i]?.p[key] = v
    }
    /// While a slider is dragged: straight to the engine (every touch event), the set catches up at a lower rate.
    public func setSynthLive(_ key: String, _ value: Float) {
        guard let p = SpectraParams.byKey[key] else { return }
        synthEngine(synthSel).set(key, min(max(value, p.min), p.max))
    }
    /// 0…1 → value, with the exponential taper used by the panel (times and frequencies). MIDI Learn and macros use this.
    public func setSynthNorm(_ key: String, _ t: Float, synth i: Int = 0) {
        guard let p = SpectraParams.byKey[key] else { return }
        setSynth(key, SpectraParams.denorm(p, t), synth: i)
    }
    public func setSynthOn(_ on: Bool) { setSynthOn(on, synth: synthSel) }
    public func setSynthOn(_ on: Bool, synth i: Int) {
        setSynthState(i) { $0.on = on }
        synthEngine(i).enabled = on
        appliedSynths[i]?.on = on
        onSynthPower?(anySynthOn)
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
        if !comp.synth.on { setSynthOn(true, synth: 0) }
        if let v = visual, !v.isEmpty, let pr = Library.presets.first(where: { $0.name == v }) { loadPreset(pr) }
        flash(name + " loaded" + ((visual ?? "").isEmpty ? "" : " with " + (visual ?? "")))
    }
    public func saveLinkedPreset(_ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespaces).prefix(60))
        comp.synth.saved.append(SavedLinkedPreset(name: n.isEmpty ? "My linked preset" : n, p: comp.synth.p,
                                                  links: comp.synth.links.filter { !$0.src.isEmpty && !$0.dst.isEmpty }))
        flash("Linked preset saved with the set")
    }
    // ---- A/B/C/D morph pad (stage 4) — on the selected synth
    public static let snapNames = ["A", "B", "C", "D"]
    public func storeSynthSnapshot(_ i: Int) {
        guard (0..<4).contains(i) else { return }
        var p: [String: Float] = [:]
        let cur = curSynth
        for q in SpectraParams.all where q.morph { if let v = cur.p[q.key] { p[q.key] = v } }
        setSynthState(synthSel) { $0.snaps[i] = SynthSnapshot(p: p) }
        syncSynth(); flash("Sound stored in corner " + Self.snapNames[i])
    }
    /// Make corner i the current sound (keeps the performance settings: voices, MIDI channel, arpeggiator, pads, macros).
    public func recallSynthSnapshot(_ i: Int) {
        guard (0..<4).contains(i), let sn = curSynth.snaps[i] else { return }
        var np = curSynth.p.filter { SpectraParams.byKey[$0.key].map { !$0.morph } ?? false }
        for (k, v) in sn.p { np[k] = v }
        setSynthState(synthSel) { $0.p = np }
        syncSynth(); flash("Corner " + Self.snapNames[i] + " is now the current sound")
    }
    public func clearSynthSnapshot(_ i: Int) { guard (0..<4).contains(i) else { return }; setSynthState(synthSel) { $0.snaps[i] = nil }; syncSynth() }
    public func resetSynthSound() {
        let ch = curSynth.p["midi.ch"]
        setSynthState(synthSel) { $0.p = [:]; if let ch { $0.p["midi.ch"] = ch } }
        syncSynth(); flash("Synth \(synthSel + 1) reset to the default sound")
    }
    /// Every frame: pushes whatever changed in any of the three synths (sound, power, morph corners, sequence).
    func syncSynth() {
        _ = synthEngine(1)   // (re)builds the child handles if the engine changed (plug-in)
        spectra.reserveChannel(prefs.performCh)
        for i in 0..<Self.synthCount { syncOneSynth(i) }
        for i in 0..<Self.synthCount { synthEngine(i).collectSequence() }
    }
    private func syncOneSynth(_ i: Int) {
        let s = synthState(i), e = synthEngine(i), a = appliedSynths[i]
        if let a, a == s { return }
        if a?.seq != s.seq { e.setSequence(s.seq) }
        if let a, a.on == s.on, a.p == s.p, a.snaps == s.snaps { appliedSynths[i] = s; return }
        for k in 0..<4 where a?.snaps[k] != s.snaps[k] || a == nil { e.setSnapshot(k, s.snaps[k]) }
        if let a, a.on == s.on, a.p == s.p { appliedSynths[i] = s; return }   // only the morph corners changed
        if let old = a, old.p != s.p, old.on && s.on { e.panic() }   // a new sound: no hanging notes
        e.apply(s)
        if a?.on != s.on { onSynthPower?(anySynthOn) }
        appliedSynths[i] = s
    }
    /// On-screen keyboard and strips: the selected synth, on its MIDI channel.
    var synthStatusChannel: UInt8 { UInt8(max(0, Int(curSynth.value("midi.ch").rounded()) - 1)) }
    public func synthNoteOn(_ n: Int, velocity: Int) { curEngine.midi(0x90 | synthStatusChannel, UInt8(clamping: n), UInt8(clamping: velocity)) }
    public func synthNoteOff(_ n: Int) { curEngine.midi(0x80 | synthStatusChannel, UInt8(clamping: n), 0) }
    public func synthNoteOff(_ n: Int, synth i: Int) {
        let ch = UInt8(max(0, Int(synthState(i).value("midi.ch").rounded()) - 1))
        synthEngine(i).midi(0x80 | ch, UInt8(clamping: n), 0)
    }
    public func synthCC(_ cc: UInt8, _ v: Int) { curEngine.midi(0xB0 | synthStatusChannel, cc, UInt8(clamping: v)) }
    public func synthBend(_ v: Float) { let b = Int((min(max(v, -1), 1) * 0.5 + 0.5) * 16383); curEngine.midi(0xE0 | synthStatusChannel, UInt8(b & 127), UInt8(b >> 7)) }
    func drumChannelTakes(_ status: UInt8) -> Bool {
        let t = status & 0xF0, ch = Int(comp.drums.value("dr.ch").rounded())
        return (t == 0x80 || t == 0x90) && (ch == 0 || Int(status & 0x0F) == ch - 1)
    }
    /// Main-thread MIDI (standalone): to every synth listening on the message's channel. True if one took it.
    func synthsMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) -> Bool {
        var took = false
        for i in 0..<Self.synthCount {
            let s = synthState(i)
            guard s.on else { continue }
            let ch = Int(s.value("midi.ch").rounded())
            if ch == 0 || Int(status & 0x0F) == ch - 1 { synthEngine(i).midi(status, d1, d2); took = true }
        }
        return took
    }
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
