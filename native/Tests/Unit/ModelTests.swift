import XCTest
@testable import VectaVJKit

/// Saved sets: round trips, older formats, clamping. A broken decoder loses people's work, so these come first.
final class ModelTests: XCTestCase {
    func testEmptyAndDemoRoundTrip() throws {
        for c in [Composition.empty(), Library.demoComposition()] {
            let d = c.encoded()
            let back = try XCTUnwrap(Composition.decode(d))
            XCTAssertEqual(back.layers.count, c.layers.count)
            XCTAssertEqual(back.drums.pats.count, 8)
            XCTAssertEqual(back.drums.pats[0].tr.count, DrumParams.tracks)
            XCTAssertEqual(back.lfos.count, 4)
            XCTAssertEqual(back.encoded().count, d.count, "encoding is stable")
        }
    }

    func testOlderSixTrackDrumsOpenAsSixteen() throws {
        let json = #"{"on":true,"p":{"t1.tune":3},"pats":[{"bars":2,"tr":[{"len":8,"div":5,"s":[[0.9,0,0,1],null]}]}],"smp":["sabc",null,null,null,null,null]}"#
        let d = try JSONDecoder().decode(DrumState.self, from: Data(json.utf8))
        XCTAssertEqual(d.pats.count, 8)
        XCTAssertEqual(d.pats[0].tr.count, DrumParams.tracks)
        XCTAssertEqual(d.pats[0].bars, 2)
        XCTAssertEqual(d.pats[0].tr[0].len, 8)
        XCTAssertEqual(d.pats[0].tr[0].s[0]?.vel ?? 0, 0.9, accuracy: 1e-6)
        XCTAssertEqual(d.smp.count, DrumParams.tracks)
        XCTAssertEqual(d.smp[0], "sabc")
        XCTAssertEqual(d.padClips.count, DrumParams.tracks)
        XCTAssertEqual(d.strips, TouchStrips.defaults)
        XCTAssertEqual(d.value("t1.tune"), 3)
    }

    func testDrumStepClamps() throws {
        let s = try JSONDecoder().decode(DrumStep.self, from: Data("[7,-9,40,9,2,2,2,-1]".utf8))
        XCTAssertEqual(s.vel, 1); XCTAssertEqual(s.pan, -1); XCTAssertEqual(s.pitch, 12); XCTAssertEqual(s.rat, 4)
        XCTAssertEqual(s.crush, 1); XCTAssertEqual(s.prob, 0)
    }

    func testPadClipLegacyModesMigrate() throws {
        let a = try JSONDecoder().decode(PadClip.self, from: Data(#"{"mode":"oneshot","layer":2,"slot":5}"#.utf8))
        XCTAssertEqual(a.play, "oneshot"); XCTAssertEqual(a.clips, [PadClip.Ref(l: 2, c: 5)]); XCTAssertEqual(a.pick, "order")
        let b = try JSONDecoder().decode(PadClip.self, from: Data(#"{"mode":"random","layer":1}"#.utf8))
        XCTAssertEqual(b.pick, "layerRandom"); XCTAssertEqual(b.play, "launch"); XCTAssertEqual(b.layer, 1)
        var c = PadClip(); c.clips = (0..<20).map { PadClip.Ref(l: 0, c: $0) }
        let back = try JSONDecoder().decode(PadClip.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(back.clips.count, PadClip.maxClips, "a pad holds at most 16 clips")
    }

    func testLFOShapesStayInRangeAndCountedPlaysHold() {
        for (key, _) in LFODef.shapes {
            var d = LFODef(); d.shape = key
            for i in 0..<400 {
                let v = d.value(cycles: Double(i) * 0.013)
                XCTAssert(v.isFinite && v >= -1e-9 && v <= 1 + 1e-9, "\(key) gives \(v)")
            }
        }
        var d = LFODef(); d.shape = "saw"; d.plays = 2
        XCTAssertEqual(d.value(cycles: 2.5), d.value(cycles: 9.0), accuracy: 1e-9, "after its plays an LFO holds")
        let bad = try? JSONDecoder().decode(LFODef.self, from: Data(#"{"plays":7,"beats":-3,"drawn":[2,3]}"#.utf8))
        XCTAssertEqual(bad?.plays, 0); XCTAssertEqual(bad?.drawn.count, LFODef.pointCount); XCTAssertGreaterThan(bad?.beats ?? 0, 0)
    }

    func testLFOEngineFollowsTheClock() {
        let e = LFOEngine(); var f = AudioFeatures()
        var last: Float = -1, moved = false
        for i in 0..<64 { f.phase = Float(i) * 0.25; e.update(LFODef.defaults, features: &f); if last >= 0 && f.lfo != last { moved = true }; last = f.lfo
            for v in [f.lfo, f.lfo2, f.lfo3, f.lfo4] { XCTAssert(v >= 0 && v <= 1) } }
        XCTAssertTrue(moved)
    }

    func testMotionPathIsFiniteForEveryMode() {
        for mode in ["loop", "once", "pingpong"] {
            for closed in [true, false] {
                var p = MotionPath.starter; p.mode = mode; p.closed = closed; p.follow = true; p.ease = true
                for i in 0..<200 {
                    let t = p.transform(beats: Double(i) * 0.37)
                    XCTAssert(t.x.isFinite && t.y.isFinite && t.angle.isFinite && t.size > 0)
                }
            }
        }
        var one = MotionPath(points: [.init(x: 0.3, y: 0.3)]); one.mode = "loop"
        XCTAssert(one.transform(beats: 3).x.isFinite)
    }
}
