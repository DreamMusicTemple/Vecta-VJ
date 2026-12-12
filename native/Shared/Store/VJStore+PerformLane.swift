import Foundation

/// The perform lane (drum machine → FX page): on each 1/16 step of a drum pattern, the three touch strips (a value
/// each — played on the audio thread, Drums.h) and the eight visual punch-ins (held while their steps play — applied
/// here, once a frame, which is when the picture changes anyway). The same punch-ins and strips also answer MIDI
/// notes on the perform channel (Settings), e.g. from a DAW track or another app.
extension VJStore {
    // ---- the punch-ins as one list (lane rows and MIDI notes 36–43 share the order of PerformLane.punchNames)
    func punch(_ j: Int) -> Bool {
        switch j { case 0: return pads.pulsate; case 1: return pads.warp; case 2: return pads.fisheye; case 3: return pads.explode
        case 4: return pads.strobe; case 5: return pads.freeze; case 6: return pads.reverse; default: return pads.blackout }
    }
    func setPunch(_ j: Int, _ on: Bool) {
        guard punch(j) != on else { return }
        switch j { case 0: pads.pulsate = on; case 1: pads.warp = on; case 2: pads.fisheye = on; case 3: pads.explode = on
        case 4: pads.strobe = on; case 5: pads.freeze = on; case 6: pads.reverse = on; default: pads.blackout = on }
    }

    // ---- editing (the selected drum pattern)
    func editLane(_ f: (inout PerformLaneData) -> Void) {
        let p = comp.drums.sel
        var l = comp.drums.pats[p].lane ?? PerformLaneData()
        f(&l)
        comp.drums.pats[p].lane = l.isEmpty ? nil : l
        if !l.isEmpty && !comp.drums.on { setDrumsOn(true) }   // the lane runs with the drum pattern
    }
    public func setLaneStrip(_ strip: Int, step k: Int, value v: Float) {
        guard (0..<3).contains(strip), (0..<PerformLane.steps).contains(k) else { return }
        editLane { $0.strips[strip][k] = min(1, max(0, v)) }
    }
    public func setLanePunch(_ j: Int, step k: Int, on: Bool) {
        guard (0..<PerformLane.punchNames.count).contains(j), (0..<PerformLane.steps).contains(k) else { return }
        editLane { if on { $0.punch[j] |= (1 << UInt64(k)) } else { $0.punch[j] &= ~(1 << UInt64(k)) } }
    }
    public func clearLane() { editLane { $0 = PerformLaneData() }; flash("Perform lane of pattern \(comp.drums.sel + 1) cleared") }

    /// Once per frame while the drums play: the punch-ins on the current step. Only what the lane switched on is
    /// switched off again by it, so a punch-in you hold yourself is left alone.
    func laneFrame() {
        let pos = comp.drums.on ? spectra.drumPosition : -1
        guard pos >= 0 else {
            if !laneHeld.isEmpty { for j in laneHeld { setPunch(j, false) }; laneHeld = [] }
            seqLive.setLaneStep(-1)
            return
        }
        let k = Int(pos * 4)
        seqLive.setLaneStep(k)
        let p = drumLive.pattern
        let lane = comp.drums.pats.indices.contains(p) ? comp.drums.pats[p].lane : nil
        for j in 0..<PerformLane.punchNames.count {
            let want = k < PerformLane.steps && ((lane?.punch[j] ?? 0) >> UInt64(k)) & 1 == 1
            if want && !laneHeld.contains(j) { if !punch(j) { setPunch(j, true); laneHeld.insert(j) } }
            else if !want && laneHeld.contains(j) { setPunch(j, false); laneHeld.remove(j) }
        }
    }

    // ---- MIDI on the perform channel: 36–43 hold the punch-ins, 44–46 play the touch strips (velocity = position)
    /// True when the message was a perform-channel note (handled here, not passed on to clips or MIDI Learn).
    func performMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) -> Bool {
        let ch = prefs.performCh
        guard ch > 0, Int(status & 0x0F) == ch - 1 else { return false }
        let t = status & 0xF0
        guard t == 0x80 || t == 0x90 else { return false }
        let on = t == 0x90 && d2 > 0
        switch Int(d1) {
        case 36...43: setPunch(Int(d1) - 36, on); return true
        case 44...46:
            let i = Int(d1) - 44
            if on { setStrip(i, value: Float(d2) / 127, touched: true) } else { setStrip(i, value: strips.value[i], touched: false) }
            return true
        default: return false
        }
    }
}
