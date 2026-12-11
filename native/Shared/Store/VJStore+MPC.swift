import Foundation

/// Live position of the three touch strips (0…1, and whether a finger is on each). A separate object so a moving
/// finger redraws only the strips, never the whole interface. Strip values also drive visuals (ModSource .strip1…3):
/// 0 while the strip isn't touched, so a parameter linked to a strip rests at its own value.
public final class StripState: ObservableObject {
    @Published public private(set) var value: [Float] = [0.5, 0.5, 0.5]
    @Published public private(set) var touched: [Bool] = [false, false, false]
    func set(_ i: Int, _ v: Float, _ t: Bool) {
        guard (0..<3).contains(i) else { return }
        if value[i] != v { value[i] = v }
        if touched[i] != t { touched[i] = t }
    }
    /// The modulation value of strip i: its position while touched, 0 otherwise.
    public func mod(_ i: Int) -> Float { (0..<3).contains(i) && touched[i] ? value[i] : 0 }
}

/// The MPC side of the drum machine: pads launching clips, touch strips, MIDI out.
extension VJStore {
    // MARK: touch strips

    public func setStrip(_ i: Int, value: Float, touched: Bool) {
        let v = min(max(value, 0), 1)
        strips.set(i, v, touched)
        spectra.setStrip(i, value: v, touched: touched)
    }
    /// Ticks an effect on or off for strip i.
    public func toggleStripFx(_ i: Int, bit: Int) {
        guard (0..<3).contains(i) else { return }
        comp.drums.strips[i] ^= bit
        spectra.setStripFx(i, mask: comp.drums.strips[i])
        appliedDrums?.strips = comp.drums.strips
    }
    func syncStrips(_ masks: [Int]) { for (i, m) in masks.enumerated() { spectra.setStripFx(i, mask: m) } }

    // MARK: pads → clips

    public func setPadClip(_ t: Int, _ pc: PadClip) {
        guard comp.drums.padClips.indices.contains(t) else { return }
        comp.drums.padClips[t] = pc
        appliedDrums?.padClips = comp.drums.padClips
    }
    /// Once per frame: pads that played since the last frame (screen, MIDI or the sequencer) run their clip link.
    func padHits(_ hits: [Float]) {
        defer { lastPadHits = hits }
        guard lastPadHits.count == hits.count else { return }
        for t in hits.indices where hits[t] > lastPadHits[t] { padFired(t) }
    }
    private func padFired(_ t: Int) {
        guard comp.drums.padClips.indices.contains(t) else { return }
        let pc = comp.drums.padClips[t]
        guard pc.mode != "off", comp.layers.indices.contains(pc.layer) else { return }
        let l = pc.layer
        let filled = comp.layers[l].clips.indices.filter { comp.layers[l].clips[$0] != nil }
        switch pc.mode {
        case "random":
            guard !filled.isEmpty else { return }
            let choices = filled.count > 1 ? filled.filter { $0 != comp.layers[l].active } : filled
            trigger(l, choices.randomElement() ?? filled[0], now: true)
        case "next":
            guard !filled.isEmpty else { return }
            let cur = comp.layers[l].active
            trigger(l, filled.first { $0 > cur } ?? filled[0], now: true)
        default:
            guard clip(l, pc.slot) != nil else { return }
            trigger(l, pc.slot, now: true)
            if pc.mode == "oneshot" {
                // stays for the pad's sound (its start…end at its tune), or one beat for a drum model
                let secs = padSeconds(t)
                let slot = pc.slot
                DispatchQueue.main.asyncAfter(deadline: .now() + secs) { [weak self] in
                    guard let self, self.comp.layers.indices.contains(l), self.comp.layers[l].active == slot else { return }
                    self.stopLayer(l)
                }
            }
        }
    }
    func padReleased(_ t: Int) {
        guard comp.drums.padClips.indices.contains(t) else { return }
        let pc = comp.drums.padClips[t]
        if pc.mode == "hold", comp.layers.indices.contains(pc.layer), comp.layers[pc.layer].active == pc.slot { stopLayer(pc.layer) }
    }
    /// How long pad t's sound lasts: its sample region at its tune, or one beat.
    func padSeconds(_ t: Int) -> Double {
        let beat = 60 / Double(max(20, comp.bpm))
        guard let f = drumSampleFile(t), let m = DrumSampleDecoder.mono(for: f) else { return beat }
        let k = "t\(t + 1)", d = comp.drums
        let len = Double(m.frames.count) * Double(max(0.001, d.value(k + ".send") - d.value(k + ".sstart"))) / m.rate
        let pitch = Double(d.value(k + ".tune")) + Double(d.value(k + ".sfine")) / 100
        return min(30, max(0.05, len / pow(2, pitch / 12)))
    }

    // MARK: MIDI out (standalone app; the plug-in's render block sends to its host)

    func drainMidiOut() {
        guard mode == .standalone else { return }
        while let m = spectra.popMidiOut() { onMidiOut?(m.0, m.1, m.2) }
    }
}
