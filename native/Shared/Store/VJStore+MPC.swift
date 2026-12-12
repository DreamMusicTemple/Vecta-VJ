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

/// Per-pad playback state for the clip rules (not saved).
struct PadRuntime {
    var cursor: [Int: Int] = [:]
    var bag: [Int: [Int]] = [:]
    var started: [Int: [SlotRef]] = [:]
    var hits: [Int: Int] = [:]        // hits seen (for "every Nth")
    var launches: [Int: Int] = [:]    // launches made (for "after N launches")
    var chokeOf: [Int: Int] = [:]     // the choke group each source last launched in
    var serial: [Int: Int] = [:]      // bumps on each launch, so an older timed stop leaves a newer launch alone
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
        padRuntime.cursor[t] = nil; padRuntime.bag[t] = nil
    }
    /// A clip dragged onto pad t (or added from its menu): joins the pad's list (up to 16); the pad starts launching if it was off.
    public func addClipToPad(_ t: Int, _ ref: SlotRef) {
        guard comp.drums.padClips.indices.contains(t), clip(ref.l, ref.c) != nil else { return }
        var pc = comp.drums.padClips[t]
        let r = PadClip.Ref(l: ref.l, c: ref.c)
        guard !pc.clips.contains(r) else { flash("That clip is already on pad \(t + 1)"); return }
        guard pc.clips.count < PadClip.maxClips else { flash("Pad \(t + 1) holds 16 clips already"); return }
        pc.clips.append(r)
        if pc.play == "off" { pc.play = "launch" }
        if pc.usesLayer { pc.pick = "order" }
        setPadClip(t, pc)
        flash("Pad \(t + 1): \(pc.clips.count) clip\(pc.clips.count == 1 ? "" : "s") — “\(clip(ref.l, ref.c)?.name ?? "clip")” added")
    }
    public func removeClipFromPad(_ t: Int, at i: Int) {
        guard comp.drums.padClips.indices.contains(t), comp.drums.padClips[t].clips.indices.contains(i) else { return }
        var pc = comp.drums.padClips[t]; pc.clips.remove(at: i); setPadClip(t, pc)
    }
    /// Once per frame: pads that played since the last frame (screen, MIDI or the sequencer) run their clips.
    func padHits(_ hits: [Float]) {
        defer { lastPadHits = hits }
        guard lastPadHits.count == hits.count else { return }
        for t in hits.indices where hits[t] > lastPadHits[t] { padFired(t, velocity: drumLive.levels.indices.contains(t) ? drumLive.levels[t] : 0.8) }
    }
    /// A clip added to synth i (0…2) from a clip's menu: it launches on that synth's notes.
    public func addClipToSynth(_ i: Int, _ ref: SlotRef) {
        guard (0..<VJStore.synthCount).contains(i), clip(ref.l, ref.c) != nil else { return }
        var pc = synthState(i).clips
        let r = PadClip.Ref(l: ref.l, c: ref.c)
        guard !pc.clips.contains(r) else { flash("That clip is already on synth \(i + 1)"); return }
        guard pc.clips.count < PadClip.maxClips else { flash("Synth \(i + 1) holds 16 clips already"); return }
        pc.clips.append(r)
        if pc.play == "off" { pc.play = "launch" }
        if pc.usesLayer { pc.pick = "order" }
        setSynthState(i) { $0.clips = pc }
        padRuntime.cursor[100 + i] = nil; padRuntime.bag[100 + i] = nil
        flash("Synth \(i + 1): \(pc.clips.count) clip\(pc.clips.count == 1 ? "" : "s") — “\(clip(ref.l, ref.c)?.name ?? "clip")” added (it launches on the synth's notes)")
    }
    public func clearSynthClips(_ i: Int) { setSynthState(i) { $0.clips.clips = [] } }
    /// Once per frame: each synth that started notes since the last frame runs its clips (once per frame at most).
    func synthClipFrame() {
        for i in 0..<VJStore.synthCount {
            let s = synthState(i)
            guard s.on, s.clips.play != "off", !s.clips.clips.isEmpty || s.clips.usesLayer else { continue }
            let n = synthEngine(i).noteOnCount
            if let last = lastSynthNotes[i], n > last { fireClips(s.clips, key: 100 + i, velocity: 0.8, seconds: 60 / Double(max(20, comp.bpm))) }
            lastSynthNotes[i] = n
        }
    }
    private func padFired(_ t: Int, velocity: Float) {
        guard comp.drums.padClips.indices.contains(t) else { return }
        fireClips(comp.drums.padClips[t], key: t, velocity: velocity, seconds: padSeconds(t))
    }
    /// Runs a clip rule set (a pad's or a synth's): picks the clip(s) and launches them. `key` keeps its own turn order.
    private func fireClips(_ pc: PadClip, key t: Int, velocity: Float, seconds holdFor: @autoclosure () -> Double) {
        guard pc.play != "off" else { return }
        // which hits launch: loud enough, every Nth, and by chance
        guard velocity + 0.0001 >= pc.minVel else { return }
        let h = (padRuntime.hits[t] ?? 0) + 1; padRuntime.hits[t] = h
        guard (h - 1) % max(1, pc.every) == 0 else { return }
        guard pc.chance >= 1 || Float.random(in: 0..<1) < pc.chance else { return }
        var targets: [SlotRef] = []
        if pc.usesLayer {
            guard comp.layers.indices.contains(pc.layer) else { return }
            let l = pc.layer, filled = comp.layers[l].clips.indices.filter { comp.layers[l].clips[$0] != nil }
            guard !filled.isEmpty else { return }
            if pc.pick == "layerRandom" {
                let others = filled.count > 1 ? filled.filter { $0 != comp.layers[l].active } : filled
                targets = [SlotRef(l: l, c: others.randomElement() ?? filled[0])]
            } else {
                let cur = comp.layers[l].active
                targets = [SlotRef(l: l, c: filled.first { $0 > cur } ?? filled[0])]
            }
        } else {
            let list = pc.clips.filter { clip($0.l, $0.c) != nil }.map { SlotRef(l: $0.l, c: $0.c) }
            guard !list.isEmpty else { return }
            switch pc.pick {
            case "all": targets = list
            case "random": targets = [list.randomElement()!]
            case "shuffle":
                var bag = padRuntime.bag[t] ?? []
                if bag.isEmpty { bag = Array(list.indices).shuffled() }
                let i = bag.removeLast(); padRuntime.bag[t] = bag
                targets = [list[min(i, list.count - 1)]]
            case "velocity":
                let i = min(list.count - 1, Int(min(max(velocity, 0), 0.999) * Float(list.count)))
                targets = [list[i]]
            default:
                let i = (padRuntime.cursor[t] ?? -1) + 1
                padRuntime.cursor[t] = i % list.count
                targets = [list[i % list.count]]
            }
        }
        // choke: this group's other sources lose the clips they started (unless this launch replaces them anyway)
        let group = pc.choke != 0 ? pc.choke : (t < DrumParams.tracks ? Int(comp.drums.value("t\(t + 1).choke").rounded()) : 0)
        if group > 0 {
            for (k, g) in padRuntime.chokeOf where k != t && g == group {
                for r in padRuntime.started[k] ?? [] where !targets.contains(where: { $0.l == r.l }) && comp.layers.indices.contains(r.l) && comp.layers[r.l].active == r.c { stopLayer(r.l) }
                padRuntime.started[k] = nil
            }
            padRuntime.chokeOf[t] = group
        } else { padRuntime.chokeOf[t] = nil }
        for r in targets { trigger(r.l, r.c, now: true) }
        padRuntime.started[t] = targets
        let serial = (padRuntime.serial[t] ?? 0) + 1; padRuntime.serial[t] = serial
        // how long it plays: a set length (beats), or for one shot the source's own length
        let beat = 60 / Double(max(20, comp.bpm))
        let secs: Double? = pc.play == "hold" ? nil : (pc.len > 0 ? pc.len * beat : (pc.play == "oneshot" ? holdFor() : nil))
        if let secs {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) { [weak self] in
                guard let self, self.padRuntime.serial[t] == serial else { return }
                for r in targets where self.comp.layers.indices.contains(r.l) && self.comp.layers[r.l].active == r.c { self.stopLayer(r.l) }
            }
        }
        // a punch-in held while it plays
        if pc.punch >= 0 {
            let j = pc.punch
            setPunch(j, true)
            DispatchQueue.main.asyncAfter(deadline: .now() + (secs ?? beat)) { [weak self] in
                guard let self, self.padRuntime.serial[t] == serial else { return }
                self.setPunch(j, false)
            }
        }
        // after N launches: the main behaviour
        let n = (padRuntime.launches[t] ?? 0) + 1; padRuntime.launches[t] = n
        if pc.count > 0 && n % pc.count == 0 {
            switch pc.action {
            case "next": triggerScene(nextSceneIndex(max(0, seqScene)) >= 0 ? nextSceneIndex(max(0, seqScene)) : 0)
            case "random": triggerScene(Int.random(in: 0..<max(1, sceneCount)))
            case "stop": for r in targets { stopLayer(r.l) }
            default: triggerScene(min(max(0, pc.scene), max(0, sceneCount - 1)))
            }
        }
    }
    /// Clip triggers screen: edit the rule set of a source (0…15 pads, 100…102 synths).
    public func triggerRules(_ key: Int) -> PadClip { key >= 100 ? synthState(key - 100).clips : (comp.drums.padClips.indices.contains(key) ? comp.drums.padClips[key] : PadClip()) }
    public func setTriggerRules(_ key: Int, _ pc: PadClip) {
        if key >= 100 { setSynthState(key - 100) { $0.clips = pc } } else { setPadClip(key, pc) }
        padRuntime.hits[key] = nil; padRuntime.launches[key] = nil
    }
    func padReleased(_ t: Int) {
        guard comp.drums.padClips.indices.contains(t), comp.drums.padClips[t].play == "hold" else { return }
        for r in padRuntime.started[t] ?? [] where comp.layers.indices.contains(r.l) && comp.layers[r.l].active == r.c { stopLayer(r.l) }
        padRuntime.started[t] = nil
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
