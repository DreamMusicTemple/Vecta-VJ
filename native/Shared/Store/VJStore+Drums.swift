import Foundation

/// Live state of the drum machine for the panel: published only when something visible changes (a playhead moves,
/// a pad lights, the pattern changes) — never every frame, so an idle panel costs nothing.
public final class DrumLive: ObservableObject {
    @Published public private(set) var playing: Float = 0          // 0 stopped, 0.5 waiting for the beat, 1 playing
    @Published public private(set) var pattern = 0
    @Published public private(set) var chainPos = 0
    @Published public private(set) var steps: [Int] = Array(repeating: -1, count: DrumParams.tracks)
    @Published public private(set) var lit: [Bool] = Array(repeating: false, count: DrumParams.tracks)
    /// Hit counters per track (any source: screen, MIDI, sequencer): the pads' clip links watch these.
    public private(set) var hits: [Float] = Array(repeating: 0, count: DrumParams.tracks)
    /// Each pad's level right now (its velocity just after a hit), for "By velocity" clip rules.
    public private(set) var levels: [Float] = Array(repeating: 0, count: DrumParams.tracks)
    func update(_ t: [Float]) {
        let T = DrumParams.tracks
        guard t.count >= 4 + 3 * T else { return }
        if playing != t[0] { playing = t[0] }
        let p = Int(t[1]), c = Int(t[2]); if pattern != p { pattern = p }; if chainPos != c { chainPos = c }
        let st = (0..<T).map { t[0] == 1 ? Int(t[4 + $0]) : -1 }; if st != steps { steps = st }
        let l = (0..<T).map { t[4 + 2 * T + $0] > 0.08 }; if l != lit { lit = l }
        hits = (0..<T).map { t[4 + T + $0] }
        levels = (0..<T).map { t[4 + 2 * T + $0] }
    }
}

/// Vektur Pulse in the store: the drum data lives in `comp.drums` (saved with the set); panel edits go straight to the
/// engine, anything else that changes `comp.drums` (loading a set, undo, the plug-in restoring a project) is picked up
/// by `syncDrums()` once per frame, which only sends what changed.
extension VJStore {
    /// While a slider is dragged: straight to the engine; the set catches up at a lower rate.
    public func setDrumLive(_ key: String, _ value: Float) {
        guard let p = DrumParams.byKey[key] else { return }
        spectra.setDrum(key, min(max(value, p.min), p.max))
    }
    public func setDrum(_ key: String, _ value: Float) {
        guard let p = DrumParams.byKey[key] else { return }
        var v = min(max(value, p.min), p.max)
        if p.kind != .cont { v = v.rounded() }
        comp.drums.p[key] = v
        spectra.setDrum(key, v)
        appliedDrums?.p[key] = v
    }
    public func setDrumNorm(_ key: String, _ t: Float) {
        guard let p = DrumParams.byKey[key] else { return }
        setDrum(key, DrumParams.denorm(p, t))
    }
    public func setDrumsOn(_ on: Bool) {
        comp.drums.on = on
        syncDrums()
        if !on { spectra.drumPlay(false) }
    }
    func syncDrums() {
        let d = comp.drums
        if let a = appliedDrums, a == d { spectra.collectDrumSamples(); return }
        let a = appliedDrums
        if a == nil || a!.p != d.p { spectra.applyDrums(d) }
        for i in 0..<8 where a == nil || a!.pats[i] != d.pats[i] { spectra.setDrumPattern(i, d.pats[i]) }
        if a == nil || a!.chain != d.chain || a!.chainOn != d.chainOn { spectra.setDrumChain(d.chain, on: d.chainOn) }
        if a == nil || a!.sel != d.sel { spectra.selectDrumPattern(d.sel) }
        if a == nil || a!.strips != d.strips { syncStrips(d.strips) }
        if a?.on != d.on { spectra.drumsEnabled = d.on; onSynthPower?(anySynthOn) }   // the shared audio node follows synth || drums
        appliedDrums = d
        syncDrumSamples()
    }
    /// Once per frame while the drums are on: LEDs for the panel, and steps written by recording.
    func drumFrame(_ tel: [Float]) {
        drumLive.update(tel)
        padHits(drumLive.hits)
        drainMidiOut()
        var any = false
        while let r = spectra.popDrumRecord() {
            let (p, t, s, v) = r
            guard (0..<8).contains(p), (0..<DrumParams.tracks).contains(t), (0..<16).contains(s) else { continue }
            comp.drums.pats[p].tr[t].s[s] = DrumStep(vel: v)
            any = true
        }
        if any { appliedDrums?.pats = comp.drums.pats }   // already playing in the engine: nothing to resend
    }

    // ---- performance
    var drumStatusChannel: UInt8 { let ch = Int(comp.drums.value("dr.ch").rounded()); return UInt8(ch > 0 ? ch - 1 : 9) }
    /// A pad: goes through the synth's MIDI queue like any note on the drum channel (records while REC is lit).
    public func drumHit(_ track: Int, velocity: Int) {
        guard (0..<DrumParams.tracks).contains(track) else { return }
        if !comp.drums.on { setDrumsOn(true) }
        spectra.drumPad(track, velocity: Float(min(127, max(1, velocity))) / 127)
    }
    /// A pad let go on the screen: looping and held samples release; a "Hold clip" pad stops its clip.
    public func drumRelease(_ track: Int) {
        guard (0..<DrumParams.tracks).contains(track) else { return }
        spectra.drumPad(track, velocity: 0)
        padReleased(track)
    }
    /// The drum machine's PLAY is the transport: the drums and every synth sequence start together on the next beat.
    public func drumPlay(_ on: Bool) { if on && !comp.drums.on { setDrumsOn(true) }; setTransport(on) }
    public func setDrumRecord(_ on: Bool) { drumRec = on; spectra.drumRecord(on) }

    // ---- pattern editing (each edit goes to the engine at once; syncDrums then finds nothing to do)
    private func editPattern(_ p: Int, _ f: (inout DrumPattern) -> Void) {
        f(&comp.drums.pats[p]); spectra.setDrumPattern(p, comp.drums.pats[p]); appliedDrums?.pats[p] = comp.drums.pats[p]
    }
    public func toggleDrumStep(_ t: Int, _ s: Int) {
        let p = comp.drums.sel
        editPattern(p) { $0.tr[t].s[s] = $0.tr[t].s[s] == nil ? DrumStep() : nil }
    }
    public func setDrumStep(_ t: Int, _ s: Int, _ f: (inout DrumStep) -> Void) {
        let p = comp.drums.sel
        editPattern(p) { var st = $0.tr[t].s[s] ?? DrumStep(); f(&st); $0.tr[t].s[s] = st }
    }
    public func clearDrumStep(_ t: Int, _ s: Int) { editPattern(comp.drums.sel) { $0.tr[t].s[s] = nil } }
    public func setDrumLength(_ t: Int, _ len: Int) { editPattern(comp.drums.sel) { $0.tr[t].len = min(16, max(1, len)) } }
    public func setDrumDivision(_ t: Int, _ div: Int) { editPattern(comp.drums.sel) { $0.tr[t].div = min(DrumParams.divNames.count - 1, max(0, div)) } }
    public func setDrumBars(_ bars: Int) { editPattern(comp.drums.sel) { $0.bars = bars } }
    public func clearDrumPattern() { editPattern(comp.drums.sel) { $0 = DrumPattern() } }
    public func pasteDrumPattern(_ pt: DrumPattern) { editPattern(comp.drums.sel) { $0 = pt } }
    // ---- lane tools (Vektur VJ's own drum panel)
    /// Spreads `hits` steps as evenly as possible over the lane's length (a Euclidean rhythm), rotated by `rotate`.
    /// Steps that were already on keep their velocity and settings.
    public func euclidDrumLane(_ t: Int, hits: Int, rotate: Int = 0) {
        editPattern(comp.drums.sel) { pt in
            let len = pt.tr[t].len, k = min(max(0, hits), len)
            var on = [Bool](repeating: false, count: len)
            if k > 0 { for i in 0..<len { on[i] = (i * k) % len < k } }   // Bresenham spacing: hits fall on the beat
            for i in 0..<len {
                let src = ((i - rotate) % len + len) % len
                if on[src] { if pt.tr[t].s[i] == nil { pt.tr[t].s[i] = DrumStep() } } else { pt.tr[t].s[i] = nil }
            }
        }
    }
    /// Moves every step of a lane one place left (-1) or right (+1), wrapping within the lane's length.
    public func shiftDrumLane(_ t: Int, by d: Int) {
        editPattern(comp.drums.sel) { pt in
            let len = pt.tr[t].len
            guard len > 1 else { return }
            let old = Array(pt.tr[t].s[0..<len])
            for i in 0..<len { pt.tr[t].s[i] = old[((i - d) % len + len) % len] }
        }
    }
    public func clearDrumLane(_ t: Int) { editPattern(comp.drums.sel) { pt in for i in 0..<16 { pt.tr[t].s[i] = nil } } }
    /// Sets a step on or off (painting across the grid).
    public func setDrumStepOn(_ t: Int, _ s: Int, _ on: Bool) {
        let p = comp.drums.sel
        let isOn = comp.drums.pats[p].tr[t].s[s] != nil
        if on != isOn { editPattern(p) { $0.tr[t].s[s] = on ? DrumStep() : nil } }
    }

    public func selectDrumPattern(_ p: Int) { comp.drums.sel = p; syncDrums() }
    public func setDrumChainOn(_ on: Bool) { comp.drums.chainOn = on; syncDrums() }
    public func addToDrumChain() { if comp.drums.chain.count < 16 { comp.drums.chain.append(comp.drums.sel); syncDrums() } }
    public func dropFromDrumChain() { if !comp.drums.chain.isEmpty { comp.drums.chain.removeLast(); syncDrums() } }
}

extension DrumParams {
    /// 0…1 ↔ value, with the panel's exponential taper for log parameters (decay, rate) — MIDI Learn and macros use it.
    public static func norm(_ p: DrumParam, _ v: Float) -> Float {
        if p.log { return p.min > 0 ? log(v / p.min) / log(p.max / p.min) : cbrt(min(max(v / p.max, 0), 1)) }
        return (v - p.min) / (p.max - p.min)
    }
    public static func denorm(_ p: DrumParam, _ t: Float) -> Float {
        let t = min(max(t, 0), 1)
        if p.log { return p.min > 0 ? p.min * pow(p.max / p.min, t) : p.max * t * t * t }
        return p.min + t * (p.max - p.min)
    }
    public static func format(_ p: DrumParam, _ v: Float) -> String {
        switch p.unit {
        case "st": return (v > 0 ? "+" : "") + String(format: abs(v) < 10 ? "%.1f" : "%.0f", v)
        case "s": return v < 1 ? "\(Int((v * 1000).rounded())) ms" : String(format: "%.2f s", v)
        case "Hz": return v >= 1000 ? String(format: "%.1f kHz", v / 1000) : (v < 100 ? String(format: "%.1f Hz", v) : "\(Int(v)) Hz")
        default:
            if p.kind == .int { return "\(Int(v.rounded()))" }
            if p.name == "Pan" { return abs(v) < 0.01 ? "C" : (v < 0 ? "L" : "R") + "\(Int((abs(v) * 100).rounded()))" }
            return String(format: "%.2f", v)
        }
    }
}
