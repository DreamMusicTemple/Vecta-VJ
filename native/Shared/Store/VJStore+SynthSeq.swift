import Foundation

/// What the sequencer editor shows while it runs: published only when a 1/16 step, a pattern or the playing state
/// changes (not every frame), so the rest of the interface isn't re-checked 60 times a second.
public final class SeqLive: ObservableObject {
    @Published public private(set) var playing: [Float] = [0, 0, 0]     // per synth: 0 stopped, 0.5 waiting, 1 playing
    @Published public private(set) var pattern: [Int] = [0, 0, 0]
    @Published public private(set) var step: [Int] = [-1, -1, -1]      // 1/16 step inside the pattern (-1 stopped)
    @Published public private(set) var transport = false
    @Published public private(set) var laneStep = -1                     // the perform lane's step (drum pattern)
    func update(_ i: Int, _ st: (playing: Float, pattern: Int, beat: Float, beats: Float)) {
        let s = st.playing >= 1 ? Int(st.beat * 4) : -1
        if playing[i] != st.playing { playing[i] = st.playing }
        if pattern[i] != st.pattern { pattern[i] = st.pattern }
        if step[i] != s { step[i] = s }
    }
    func setTransport(_ on: Bool) { if transport != on { transport = on } }
    func setLaneStep(_ s: Int) { if laneStep != s { laneStep = s } }
}

extension VJStore {
    // ---- transport: one PLAY for the drums and every synth's sequence (all start on the next beat, together)
    public var transportPlaying: Bool { seqLive.transport }
    public func setTransport(_ on: Bool) {
        if on && !comp.drums.on && !(0..<Self.synthCount).contains(where: { synthState($0).on && synthState($0).seq.hasNotes }) {
            setDrumsOn(true)   // nothing else to play: PLAY means the drums, as before
        }
        syncSynth(); syncDrums()
        spectra.transport(on)
        if !on, seqRec { setSeqRecord(false) }
    }

    // ---- editing the selected synth's sequence
    func editSeq(_ f: (inout NoteSeq) -> Void) { setSynthState(synthSel) { f(&$0.seq) } }
    public var curSeq: NoteSeq { curSynth.seq }
    public func selectSeqPattern(_ p: Int) { editSeq { $0.sel = min(NoteSeq.patterns - 1, max(0, p)) } }
    public func setSeqBars(_ b: Int) {
        editSeq { q in
            q.pats[q.sel].bars = b >= 4 ? 4 : (b >= 2 ? 2 : 1)
            let len = q.pats[q.sel].beats
            q.pats[q.sel].notes.removeAll { $0.s >= len }
        }
    }
    public func setSeqOn(_ on: Bool) { editSeq { $0.on = on } }
    /// Adds a note in the selected pattern (the editor's grid), or removes the note already there at that pitch.
    public func toggleSeqNote(step s: Float, note n: Int, length l: Float) {
        editSeq { q in
            let p = q.sel
            if let i = q.pats[p].notes.firstIndex(where: { $0.n == n && s >= $0.s - 0.001 && s < $0.end - 0.001 }) { q.pats[p].notes.remove(at: i); return }
            q.add(SeqNote(s: s, l: min(l, q.pats[p].beats - s), n: n), pattern: p, quantize: nil)
        }
        if !curSynth.on { setSynthOn(true) }
    }
    public func moveSeqNote(pattern p: Int, from old: SeqNote, start s: Float, note n: Int) {
        editSeq { q in
            guard let i = q.pats[p].notes.firstIndex(of: old) else { return }
            var e = old; e.s = min(max(0, s), q.pats[p].beats - 0.01); e.n = min(127, max(0, n))
            q.pats[p].notes[i] = e; q.pats[p].notes.sort { $0.s < $1.s }
        }
    }
    public func resizeSeqNote(pattern p: Int, _ old: SeqNote, length l: Float) {
        editSeq { q in
            guard let i = q.pats[p].notes.firstIndex(of: old) else { return }
            q.pats[p].notes[i].l = min(64, max(0.0625, l))
        }
    }
    public func setSeqNoteVelocity(pattern p: Int, _ old: SeqNote, velocity v: Int) {
        editSeq { q in if let i = q.pats[p].notes.firstIndex(of: old) { q.pats[p].notes[i].v = min(127, max(1, v)) } }
    }
    public func clearSeqPattern() { editSeq { $0.pats[$0.sel].notes = [] }; flash("Pattern \(curSeq.sel + 1) cleared") }
    public func copySeqPattern(to dst: Int) {
        guard (0..<NoteSeq.patterns).contains(dst) else { return }
        editSeq { $0.pats[dst] = $0.pats[$0.sel] }
        flash("Pattern \(curSeq.sel + 1) copied to \(dst + 1)")
    }
    public func transposeSeqPattern(_ semis: Int) {
        editSeq { q in for i in q.pats[q.sel].notes.indices { q.pats[q.sel].notes[i].n = min(127, max(0, q.pats[q.sel].notes[i].n + semis)) } }
    }
    public func quantizeSeqPattern(_ grid: Float) {
        editSeq { q in
            let notes = q.pats[q.sel].notes
            q.pats[q.sel].notes = []
            for n in notes { q.add(n, pattern: q.sel, quantize: grid) }
        }
        flash("Pattern \(curSeq.sel + 1) quantised")
    }
    // chain
    public func addToSeqChain() { editSeq { q in if q.chain.count < 16 { q.chain.append(q.sel) } } }
    public func dropFromSeqChain() { editSeq { q in if !q.chain.isEmpty { q.chain.removeLast() } } }
    public func setSeqChainOn(_ on: Bool) { editSeq { $0.chainOn = on } }
    // the pattern's own effects
    public func captureSeqFx() {
        let cur = curSynth
        editSeq { q in q.pats[q.sel].fx = Dictionary(uniqueKeysWithValues: SeqPattern.fxKeys.map { ($0, cur.value($0)) }) }
        flash("Pattern \(curSeq.sel + 1) now plays with these effects")
    }
    public func clearSeqFx() { editSeq { $0.pats[$0.sel].fx = nil }; flash("Pattern \(curSeq.sel + 1) uses the synth's own effects") }

    // ---- recording: notes you play (keyboard, MIDI) while the transport runs go into the playing pattern
    public func setSeqRecord(_ on: Bool) {
        seqRec = on
        for i in 0..<Self.synthCount { synthEngine(i).sequenceRecord(on && i == synthSel) }
        if on {
            if !curSynth.on { setSynthOn(true) }
            if !curSeq.on { setSeqOn(true) }
            if !transportPlaying { setTransport(true) }
        }
    }

    /// Once per frame: recorded notes into the set, and the editor's playheads.
    func seqFrame() {
        for i in 0..<Self.synthCount {
            let e = synthEngine(i)
            var got = false
            while let r = e.popRecordedNote() {
                let (p, st, ln, n, v) = r
                let q = seqQuant.map { SeqGrid.beats[$0] }
                setSynthState(i) { $0.seq.add(SeqNote(s: st, l: ln, n: n, v: v), pattern: p, quantize: q) }
                got = true
            }
            _ = got
            if synthState(i).on { seqLive.update(i, e.sequenceState()) } else { seqLive.update(i, (0, 0, -1, 4)) }
        }
        seqLive.setTransport(spectra.transportRunning)
        synthClipFrame()
    }
}
