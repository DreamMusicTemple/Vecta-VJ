import XCTest
import AVFoundation
@testable import VectaVJKit

/// The synth / drum engine through its Swift API (the C++ itself is tested on every push by Shared/DSP/tests),
/// the sample tools, and the GENERATE sound designer.
final class AudioTests: XCTestCase {
    private func render(_ e: SpectraEngine, seconds: Double, block: Int = 256) -> (peak: Float, finite: Bool) {
        var l = [Float](repeating: 0, count: block), r = l, peak: Float = 0, finite = true
        for _ in 0..<Int(seconds * 48_000) / block {
            for i in 0..<block { l[i] = 0; r[i] = 0 }
            l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in e.render(lp.baseAddress!, rp.baseAddress!, frames: block) } }
            for i in 0..<block { if !l[i].isFinite || !r[i].isFinite { finite = false }; peak = max(peak, abs(l[i]), abs(r[i])) }
        }
        return (peak, finite)
    }

    func testDrumPadsPlayAllSixteenTracks() {
        let e = SpectraEngine(); e.prepare(sampleRate: 48_000, maxFrames: 1024); e.drumsEnabled = true
        e.setTempo(120, beat: 0)
        for t in 0..<DrumParams.tracks {
            e.drumPad(t, velocity: 0.9)
            let r = render(e, seconds: 0.25)
            XCTAssertTrue(r.finite); XCTAssertGreaterThan(r.peak, 0.001, "pad \(t + 1) is silent"); XCTAssertLessThanOrEqual(r.peak, 1)
        }
    }

    func testMidiOutIsOffByDefaultThenSendsNoteOnAndOff() {
        let e = SpectraEngine(); e.prepare(sampleRate: 48_000, maxFrames: 1024); e.drumsEnabled = true
        e.drumPad(0, velocity: 1); _ = render(e, seconds: 0.2)
        XCTAssertNil(e.popMidiOut())
        e.setDrum("dr.mout", 1); e.setDrum("dr.moch", 10)
        e.drumPad(2, velocity: 1); _ = render(e, seconds: 0.2)
        let on = e.popMidiOut(), off = e.popMidiOut()
        XCTAssertEqual(on?.0, 0x99); XCTAssertEqual(on?.1, 42)
        XCTAssertEqual(off?.0, 0x89)
    }

    func testTouchStripsNeverBlowUp() {
        let e = SpectraEngine(); e.prepare(sampleRate: 48_000, maxFrames: 1024); e.drumsEnabled = true
        for (bit, _, _) in TouchStrips.fx {
            e.setStripFx(0, mask: bit)
            for v: Float in [0, 0.25, 0.5, 0.75, 1] {
                e.setStrip(0, value: v, touched: true); e.drumPad(Int(v * 10), velocity: 1)
                let r = render(e, seconds: 0.1); XCTAssertTrue(r.finite); XCTAssertLessThanOrEqual(r.peak, 1)
            }
            e.setStrip(0, value: 0.5, touched: false)
        }
    }

    func testWavWriterAndDecoderAgree() throws {
        let x = (0..<4800).map { Float(sin(Double($0) * 0.05) * 0.5) }
        let wav = SampleTools.wav16(x, rate: 44_100)
        XCTAssertEqual(wav.count, 44 + x.count * 2)
        let m = try XCTUnwrap(DrumSampleDecoder.decode(wav, fmt: "wav"))
        XCTAssertEqual(m.rate, 44_100); XCTAssertEqual(m.frames.count, x.count)
        for i in stride(from: 0, to: x.count, by: 97) { XCTAssertEqual(m.frames[i], x[i], accuracy: 1.0 / 16_000) }
    }

    func testTransientsFindEachHit() {
        let rate = 48_000.0
        var x = [Float](repeating: 0, count: Int(rate * 2))
        let hits = [0.0, 0.25, 0.5, 0.875, 1.25, 1.5]
        for h in hits { let s = Int(h * rate); for i in 0..<3000 where s + i < x.count { x[s + i] += Float(sin(Double(i) * 0.3) * exp(-Double(i) / 500)) * 0.8 } }
        let found = SampleTools.transients(x, rate: rate, sensitivity: 0.5, max: 16)
        XCTAssertEqual(found.count, hits.count, "found \(found)")
        for (f, h) in zip(found, hits) { XCTAssertEqual(Double(f) * 2, h, accuracy: 0.02) }
        XCTAssertLessThanOrEqual(SampleTools.transients(x, rate: rate, sensitivity: 1, max: 3).count, 3)
    }

    func testPeaksHaveOnePairPerBin() {
        let p = SampleTools.peaks((0..<10_000).map { Float($0 % 100) / 100 - 0.5 }, bins: 300)
        XCTAssertEqual(p.count, 300); XCTAssert(p.allSatisfy { $0.0 <= $0.1 })
        XCTAssertTrue(SampleTools.peaks([], bins: 10).isEmpty)
    }

    func testEngineRenderCostIsSmall() {
        let e = SpectraEngine(); e.prepare(sampleRate: 48_000, maxFrames: 1024); e.drumsEnabled = true
        for t in 0..<DrumParams.tracks { e.drumPad(t, velocity: 1) }
        measure(metrics: [XCTClockMetric(), XCTCPUMetric()]) { _ = render(e, seconds: 1) }
    }
}
