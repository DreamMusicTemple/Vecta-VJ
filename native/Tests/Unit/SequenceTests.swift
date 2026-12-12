import XCTest
import AVFoundation
@testable import VectaVJKit

/// Three synths, their sequences, the perform lane and the offline video export.
@MainActor
final class SequenceTests: XCTestCase {
    func testSetsKeepThreeSynthsAndTheirSequences() throws {
        var c = Composition.empty()
        XCTAssertEqual(c.synths.count, 2)
        XCTAssertEqual(c.synths[0].value("midi.ch"), 2); XCTAssertEqual(c.synths[1].value("midi.ch"), 3)
        c.synths[1].on = true
        c.synths[1].seq.pats[2].bars = 2
        c.synths[1].seq.add(SeqNote(s: 1.5, l: 0.5, n: 64, v: 90), pattern: 2, quantize: nil)
        c.synths[1].seq.pats[2].fx = ["rev.mix": 0.7]
        c.synths[1].seq.chain = [2, 0]; c.synths[1].seq.chainOn = true
        c.drums.pats[0].lane = { var l = PerformLaneData(); l.strips[1][5] = 0.5; l.punch[2] = 0b1010; return l }()
        let back = try XCTUnwrap(Composition.decode(c.encoded()))
        XCTAssertEqual(back.synths, c.synths)
        XCTAssertEqual(back.drums.pats[0].lane, c.drums.pats[0].lane)
        // an older set (no synths 2–3, no sequences, no lanes) opens with the defaults
        let old = #"{"v":1,"name":"old","layers":[],"synth":{"on":true,"p":{"flt.cutoff":800}}}"#
        let o = try XCTUnwrap(Composition.decode(Data(old.utf8)))
        XCTAssertTrue(o.synth.on); XCTAssertFalse(o.synth.seq.hasNotes); XCTAssertEqual(o.synths.count, 2)
        XCTAssertNil(o.drums.pats[0].lane)
    }

    func testRecordedNotesQuantiseAndWrap() {
        var q = NoteSeq()
        q.add(SeqNote(s: 0.97, l: 0.3, n: 60), pattern: 0, quantize: 0.25)
        XCTAssertEqual(q.pats[0].notes.first?.s, 1.0); XCTAssertEqual(q.pats[0].notes.first?.l, 0.25)
        q.add(SeqNote(s: 3.99, l: 0.2, n: 62), pattern: 0, quantize: 0.25)    // just before the loop point: its start
        XCTAssertEqual(q.pats[0].notes.first?.s, 0)
        q.add(SeqNote(s: 1.01, l: 0.4, n: 60), pattern: 0, quantize: 0.25)    // overdub on the same pitch and step replaces
        XCTAssertEqual(q.pats[0].notes.filter { $0.n == 60 }.count, 1)
        for i in 0..<400 { q.add(SeqNote(s: Float(i % 16) * 0.25, l: 0.1, n: 30 + i % 90), pattern: 1, quantize: nil) }
        XCTAssertLessThanOrEqual(q.pats[1].notes.count, SeqPattern.maxNotes)
        XCTAssertEqual(q.pats[1].notes.map(\.s), q.pats[1].notes.map(\.s).sorted())
    }

    func testEditingTheSelectedSynthsSequence() {
        let s = VJStore(mode: .standalone)
        s.synthSel = 2
        s.toggleSeqNote(step: 0.5, note: 67, length: 0.25)
        XCTAssertEqual(s.comp.synths[1].seq.pats[0].notes.count, 1)
        XCTAssertTrue(s.comp.synths[1].on, "drawing a note switches its synth on")
        XCTAssertFalse(s.comp.synth.seq.hasNotes)
        s.toggleSeqNote(step: 0.5, note: 67, length: 0.25)
        XCTAssertTrue(s.comp.synths[1].seq.pats[0].notes.isEmpty, "tapping a note removes it")
        s.setSeqBars(2); s.toggleSeqNote(step: 6, note: 50, length: 1); s.setSeqBars(1)
        XCTAssertTrue(s.comp.synths[1].seq.pats[0].notes.isEmpty, "shortening a pattern drops notes past its end")
        s.setSynth("rev.mix", 0.6); s.captureSeqFx()
        XCTAssertEqual(s.comp.synths[1].seq.pats[0].fx?["rev.mix"], 0.6)
        XCTAssertEqual(s.comp.synths[1].value("rev.mix"), 0.6)
        XCTAssertEqual(s.comp.synth.value("rev.mix"), SpectraParams.byKey["rev.mix"]!.def, "synth 1 untouched")
        s.addToSeqChain(); s.selectSeqPattern(3); s.addToSeqChain()
        XCTAssertEqual(s.comp.synths[1].seq.chain, [0, 3])
    }

    func testPerformChannelDrivesPunchInsAndStrips() {
        let s = VJStore(mode: .standalone)
        s.prefs.performCh = 16
        s.handleMIDI(status: 0x9F, data1: 38, data2: 100)       // fish-eye on
        XCTAssertTrue(s.pads.fisheye)
        s.handleMIDI(status: 0x8F, data1: 38, data2: 0)
        XCTAssertFalse(s.pads.fisheye)
        s.handleMIDI(status: 0x9F, data1: 45, data2: 64)        // strip 2 at about half
        XCTAssertTrue(s.strips.touched[1]); XCTAssertEqual(s.strips.value[1], 64.0 / 127, accuracy: 1e-4)
        s.handleMIDI(status: 0x8F, data1: 45, data2: 0)
        XCTAssertFalse(s.strips.touched[1])
        s.handleMIDI(status: 0x9E, data1: 38, data2: 100)       // another channel: not a punch-in
        XCTAssertFalse(s.pads.fisheye)
    }

    func testLaneEditing() {
        let s = VJStore(mode: .standalone)
        s.setLanePunch(1, step: 3, on: true); s.setLaneStrip(0, step: 4, value: 0.75)
        XCTAssertTrue(s.comp.drums.on, "a lane step switches the drums on")
        XCTAssertEqual((s.comp.drums.pats[0].lane?.punch[1] ?? 0) >> 3 & 1, 1)
        XCTAssertEqual(s.comp.drums.pats[0].lane?.strips[0][4], 0.75)
        s.clearLane()
        XCTAssertNil(s.comp.drums.pats[0].lane)
    }

    /// Offline export: 2 s at 30 fps of a set whose drums play — the file has the right length, frames and sound.
    func testOfflineExportRendersEveryFrameWithSound() async throws {
        let s = VJStore(mode: .standalone)
        s.replaceComposition(Library.demoComposition())
        guard s.engine.isGPUAvailable else { throw XCTSkip("no GPU in this environment") }
        s.setDrumsOn(true)
        var o = ExportOptions(seconds: 2)
        o.fps = 30; o.width = 640; o.height = 360; o.sampleRate = 48_000
        let ex = OfflineExporter(store: s)
        OfflineExporter.trace = true
        var last = 0.0
        let t0 = Date()
        let url = try await ex.run(o) { last = $0 }
        print(String(format: "VJ-EXPORT-SECONDS %.2f for 2 s of video", Date().timeIntervalSince(t0)))
        XCTAssertEqual(last, 1, accuracy: 1e-9)
        let asset = AVURLAsset(url: url)
        let dur = try await asset.load(.duration).seconds
        XCTAssertEqual(dur, 2, accuracy: 0.1)
        let v = try await asset.loadTracks(withMediaType: .video), a = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(v.count, 1); XCTAssertEqual(a.count, 1)
        let size = try await v[0].load(.naturalSize)
        XCTAssertEqual(size.width, 640); XCTAssertEqual(size.height, 360)
        // the soundtrack isn't silent (the drum pattern played)
        let r = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: a[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false])
        r.add(out); XCTAssertTrue(r.startReading())
        var peak: Float = 0
        while let sb = out.copyNextSampleBuffer(), let bb = CMSampleBufferGetDataBuffer(sb) {
            var len = 0, ptr: UnsafeMutablePointer<CChar>?
            CMBlockBufferGetDataPointer(bb, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &len, dataPointerOut: &ptr)
            if let p = ptr { p.withMemoryRebound(to: Float.self, capacity: len / 4) { f in for i in 0..<(len / 4) { peak = max(peak, abs(f[i])) } } }
        }
        XCTAssertGreaterThan(peak, 0.01)
        try? FileManager.default.removeItem(at: url)
        XCTAssertFalse(s.engine.offline, "the live display comes back")
    }
}
