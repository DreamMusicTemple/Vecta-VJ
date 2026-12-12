import SwiftUI

/// The selected synth's sequencer (Synth panel → Sequence): 8 patterns of 1 to 8 bars, chained like the drum
/// machine's, recorded from the keyboard or MIDI while the transport plays, and edited on a piano roll (tap to add or
/// remove, drag a note to move it, drag its right edge to change its length). Each pattern can bring its own effects.
struct SynthSeqEditor: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var live: SeqLive
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var lowNote = 48          // bottom row of the roll
    @State private var newLen = 1            // SeqGrid index for drawn notes (1/16)
    @State private var quant = SeqGrid.defaultIndex
    @State private var rows = 24

    var body: some View {
        let q = store.curSeq, si = store.synthSel
        VStack(alignment: .leading, spacing: m.s(8)) {
            transportRow(q, si)
            patternRow(q, si)
            toolsRow(q)
            PianoRoll(live: live, synth: si, pattern: q.sel, pat: q.pats[q.sel], lowNote: lowNote, rows: rows, newLen: SeqGrid.beats[newLen])
                .frame(height: m.s(CGFloat(rows) * 15))
            Text("Synth \(si + 1) plays its sequence on MIDI channel \(Int(store.curSynth.value("midi.ch")) == 0 ? "all" : String(Int(store.curSynth.value("midi.ch")))) of its own sound. PLAY here or on the drum machine starts the drums and every synth's sequence together on the next beat. With REC on, what you play on the keyboard (or a MIDI keyboard) goes into the playing pattern\(quant >= 0 ? ", snapped to \(SeqGrid.names[quant])" : ""). A pattern can carry its own effects: set the Effects tab, then Capture.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(m.s(8))
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
        .onAppear { store.seqQuant = quant >= 0 ? quant : nil }
        .onChange(of: quant) { _, v in store.seqQuant = v >= 0 ? v : nil }
    }

    private func transportRow(_ q: NoteSeq, _ si: Int) -> some View {
        HStack(spacing: m.s(6)) {
            Text("SEQUENCE · SYNTH \(si + 1)").font(.system(size: m.s(11), weight: .bold)).kerning(1).foregroundStyle(theme.accent)
            SmallButton(title: live.transport ? "■ Stop" : "▶ Play", a11y: live.transport ? "Stop the transport" : "Play: drums and every sequence") { store.setTransport(!live.transport) }
            Chip(title: "● REC", on: store.seqRec) { store.setSeqRecord(!store.seqRec) }.accessibilityLabel("Record notes into the pattern")
            Chip(title: q.on ? "Plays" : "Muted", on: q.on) { store.setSeqOn(!q.on) }.accessibilityLabel("This synth's sequence plays with the transport")
            Spacer(minLength: m.s(4))
            Text("Snap").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            PopMenu {
                Button("Off (as played)") { quant = -1 }
                ForEach(SeqGrid.names.indices, id: \.self) { i in Button(SeqGrid.names[i]) { quant = i } }
            } label: { pill(quant >= 0 ? SeqGrid.names[quant] : "Off") }.accessibilityLabel("Recording snaps to")
            Text("Draw").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            PopMenu { ForEach(SeqGrid.names.indices, id: \.self) { i in Button(SeqGrid.names[i]) { newLen = i } } } label: { pill(SeqGrid.names[newLen]) }
                .accessibilityLabel("Length of drawn notes")
        }
    }

    private func patternRow(_ q: NoteSeq, _ si: Int) -> some View {
        HStack(spacing: m.s(4)) {
            ForEach(0..<NoteSeq.patterns, id: \.self) { p in
                let playing = live.playing[si] >= 1 && live.pattern[si] == p
                Button { store.selectSeqPattern(p) } label: {
                    Text("\(p + 1)").font(.system(size: m.s(13), weight: .bold)).monospacedDigit()
                        .frame(width: m.s(30), height: m.s(30))
                        .foregroundStyle(q.sel == p ? theme.bg : theme.text)
                        .background(RoundedRectangle(cornerRadius: 5).fill(q.sel == p ? theme.accent : theme.bg))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(playing ? theme.accent2 : (q.pats[p].notes.isEmpty ? theme.line : theme.muted), lineWidth: playing ? 2 : 1))
                        .overlay(alignment: .topTrailing) { if q.pats[p].fx != nil { Circle().fill(theme.accent2).frame(width: m.s(5), height: m.s(5)).padding(3) } }
                }.buttonStyle(.plain)
                .accessibilityLabel("Pattern \(p + 1)\(q.pats[p].notes.isEmpty ? ", empty" : ", \(q.pats[p].notes.count) notes")\(playing ? ", playing" : "")")
                .accessibilityAddTraits(q.sel == p ? .isSelected : [])
            }
            Divider().frame(height: m.s(24))
            Text("Bars").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            ForEach(1...8, id: \.self) { b in Chip(title: "\(b)", on: q.pats[q.sel].bars == b) { store.setSeqBars(b) }.accessibilityLabel("\(b) bar\(b > 1 ? "s" : "")") }
            Divider().frame(height: m.s(24))
            Chip(title: "CHAIN", on: q.chainOn) { store.setSeqChainOn(!q.chainOn) }
            SmallButton(title: "+\(q.sel + 1)", a11y: "Add pattern \(q.sel + 1) to the chain") { store.addToSeqChain() }
            SmallButton(title: "⌫", a11y: "Remove the last pattern from the chain") { store.dropFromSeqChain() }
            Text(q.chain.isEmpty ? "no chain" : q.chain.map { String($0 + 1) }.joined(separator: "·"))
                .font(.system(size: m.s(11), design: .monospaced)).foregroundStyle(q.chainOn ? theme.text : theme.muted).lineLimit(1)
        }
    }

    private func toolsRow(_ q: NoteSeq) -> some View {
        HStack(spacing: m.s(6)) {
            SmallButton(title: "▲", a11y: "Show higher notes") { lowNote = min(127 - rows, lowNote + 12) }
            SmallButton(title: "▼", a11y: "Show lower notes") { lowNote = max(0, lowNote - 12) }
            Text("C\(lowNote / 12 - 1)–C\((lowNote + rows) / 12 - 1)").font(.system(size: m.s(11)).monospacedDigit()).foregroundStyle(theme.muted)
            Divider().frame(height: m.s(24))
            SmallButton(title: "−12", a11y: "Transpose down an octave") { store.transposeSeqPattern(-12) }
            SmallButton(title: "−1", a11y: "Transpose down a semitone") { store.transposeSeqPattern(-1) }
            SmallButton(title: "+1", a11y: "Transpose up a semitone") { store.transposeSeqPattern(1) }
            SmallButton(title: "+12", a11y: "Transpose up an octave") { store.transposeSeqPattern(12) }
            SmallButton(title: "Quantise", a11y: "Snap the pattern's notes to the grid") { store.quantizeSeqPattern(SeqGrid.beats[max(0, quant)]) }
            PopMenu { ForEach(0..<NoteSeq.patterns, id: \.self) { p in if p != q.sel { Button("To pattern \(p + 1)") { store.copySeqPattern(to: p) } } } } label: { pill("Copy…") }
            SmallButton(title: "Clear", a11y: "Clear the pattern") { store.clearSeqPattern() }
            Spacer(minLength: m.s(4))
            Text("Effects").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            SmallButton(title: q.pats[q.sel].fx == nil ? "Capture" : "Re-capture", a11y: "This pattern plays with the synth's current effects") { store.captureSeqFx() }
            if q.pats[q.sel].fx != nil { SmallButton(title: "Own → off", a11y: "This pattern uses the synth's own effects") { store.clearSeqFx() } }
        }
    }

    private func pill(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(12), weight: .semibold)).foregroundStyle(theme.text)
            .padding(.horizontal, m.s(9)).frame(minHeight: m.s(30)).overlay(Capsule().stroke(theme.line))
    }
}

/// The piano roll: one Canvas (not a view per cell) and one gesture, so a 4-bar pattern stays cheap to draw.
private struct PianoRoll: View {
    @EnvironmentObject var store: VJStore
    @ObservedObject var live: SeqLive
    @Environment(\.vjTheme) var theme
    let synth: Int, pattern: Int
    let pat: SeqPattern
    let lowNote: Int, rows: Int
    let newLen: Float
    @State private var drag: (note: SeqNote, resize: Bool, start: CGPoint)?
    @State private var ghost: SeqNote?
    private let keyW: CGFloat = 34

    var body: some View {
        GeometryReader { g in
            let steps = CGFloat(pat.beats * 4)
            let cw = (g.size.width - keyW) / steps, rh = g.size.height / CGFloat(rows)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    for r in 0..<rows {
                        let n = lowNote + rows - 1 - r, y = CGFloat(r) * rh
                        let black = [1, 3, 6, 8, 10].contains(n % 12)
                        ctx.fill(Path(CGRect(x: keyW, y: y, width: size.width - keyW, height: rh)), with: .color(black ? theme.bg.opacity(0.55) : theme.bg))
                        ctx.fill(Path(CGRect(x: 0, y: y, width: keyW - 2, height: rh - 0.5)), with: .color(black ? Color(white: 0.12) : Color(white: 0.85)))
                        if n % 12 == 0 { ctx.draw(Text("C\(n / 12 - 1)").font(.system(size: 8, weight: .semibold)).foregroundColor(.gray), at: CGPoint(x: keyW / 2, y: y + rh / 2)) }
                        ctx.fill(Path(CGRect(x: keyW, y: y + rh - 0.5, width: size.width - keyW, height: 0.5)), with: .color(theme.line.opacity(0.5)))
                    }
                    for k in 0...Int(steps) {
                        let x = keyW + CGFloat(k) * cw
                        ctx.fill(Path(CGRect(x: x, y: 0, width: k % 16 == 0 ? 1.5 : (k % 4 == 0 ? 1 : 0.5), height: size.height)), with: .color(k % 4 == 0 ? theme.line : theme.line.opacity(0.4)))
                    }
                    for n in pat.notes + (ghost.map { [$0] } ?? []) where n.n >= lowNote && n.n < lowNote + rows {
                        let r = CGFloat(lowNote + rows - 1 - n.n)
                        let rect = CGRect(x: keyW + CGFloat(n.s * 4) * cw + 1, y: r * rh + 1, width: max(4, CGFloat(n.l * 4) * cw - 2), height: rh - 2)
                        let isGhost = ghost == n && !pat.notes.contains(n)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(theme.accent.opacity(isGhost ? 0.45 : 0.35 + 0.65 * Double(n.v) / 127)))
                        ctx.fill(Path(CGRect(x: rect.maxX - 3, y: rect.minY + 2, width: 2, height: rect.height - 4)), with: .color(theme.bg.opacity(0.6)))
                    }
                }
                // playhead (its own small view: only it redraws each 1/16 step)
                if live.playing[synth] >= 1 && live.pattern[synth] == pattern && live.step[synth] >= 0 {
                    Rectangle().fill(theme.accent2.opacity(0.35)).frame(width: max(2, cw), height: g.size.height)
                        .offset(x: keyW + CGFloat(live.step[synth]) * cw).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in onDrag(v, cw: cw, rh: rh) }
                .onEnded { v in onEnd(v, cw: cw, rh: rh) })
            .accessibilityElement()
            .accessibilityLabel("Piano roll, pattern \(pattern + 1), \(pat.notes.count) notes")
            .accessibilityHint("Tap a cell to add a note or remove one; drag a note to move it, its right edge to change its length")
        }
    }

    private func cell(_ p: CGPoint, cw: CGFloat, rh: CGFloat) -> (step: Float, note: Int)? {
        guard p.x >= keyW else { return nil }
        let k = Float(Int((p.x - keyW) / cw)), r = Int(p.y / rh)
        guard k >= 0, k < pat.beats * 4, r >= 0, r < rows else { return nil }
        return (k / 4, lowNote + rows - 1 - r)
    }
    private func noteAt(_ p: CGPoint, cw: CGFloat, rh: CGFloat) -> (SeqNote, Bool)? {
        for n in pat.notes.reversed() where n.n >= lowNote && n.n < lowNote + rows {
            let r = CGFloat(lowNote + rows - 1 - n.n)
            let rect = CGRect(x: keyW + CGFloat(n.s * 4) * cw, y: r * rh, width: max(6, CGFloat(n.l * 4) * cw), height: rh)
            if rect.contains(p) { return (n, p.x > rect.maxX - max(10, rect.width * 0.25)) }
        }
        return nil
    }
    private func onDrag(_ v: DragGesture.Value, cw: CGFloat, rh: CGFloat) {
        if drag == nil {
            if let hit = noteAt(v.startLocation, cw: cw, rh: rh) { drag = (hit.0, hit.1, v.startLocation) } else { return }
        }
        guard let d = drag else { return }
        var e = d.note
        if d.resize {
            let steps = max(1, ((CGFloat(d.note.l * 4) * cw + v.translation.width) / cw).rounded())
            e.l = Float(steps) / 4
        } else {
            let ds = (v.translation.width / cw).rounded(), dn = -(v.translation.height / rh).rounded()
            e.s = min(max(0, d.note.s + Float(ds) / 4), pat.beats - 0.25); e.n = min(127, max(0, d.note.n + Int(dn)))
        }
        ghost = e
    }
    private func onEnd(_ v: DragGesture.Value, cw: CGFloat, rh: CGFloat) {
        defer { drag = nil; ghost = nil }
        let moved = abs(v.translation.width) > 4 || abs(v.translation.height) > 4
        if let d = drag, moved, let e = ghost {
            if d.resize { store.resizeSeqNote(pattern: pattern, d.note, length: e.l) } else { store.moveSeqNote(pattern: pattern, from: d.note, start: e.s, note: e.n) }
            return
        }
        guard !moved, let c = cell(v.location, cw: cw, rh: rh) else { return }
        store.toggleSeqNote(step: c.step, note: c.note, length: newLen)
        // hear the note you drew
        if !pat.notes.contains(where: { $0.n == c.note && c.step >= $0.s && c.step < $0.end }) {
            store.synthNoteOn(c.note, velocity: 100)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { store.synthNoteOff(c.note) }
        }
    }
}
