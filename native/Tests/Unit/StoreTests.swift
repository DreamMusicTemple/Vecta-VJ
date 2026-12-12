import XCTest
@testable import VectaVJKit

/// The store: pads launching clips by their rules, touch strips as modulation, sets loading. Runs on the main actor
/// like the app.
@MainActor
final class StoreTests: XCTestCase {
    private func storeWithDemo() -> VJStore {
        let s = VJStore(mode: .standalone)
        s.replaceComposition(Library.demoComposition())
        return s
    }
    private func filledSlots(_ s: VJStore) -> [SlotRef] {
        s.comp.layers.indices.flatMap { l in s.comp.layers[l].clips.indices.compactMap { c in s.clip(l, c) != nil ? SlotRef(l: l, c: c) : nil } }
    }

    func testClipsDragOntoPadsUpToSixteen() {
        let s = storeWithDemo(), slots = filledSlots(s)
        XCTAssertFalse(slots.isEmpty)
        s.addClipToPad(3, slots[0])
        XCTAssertEqual(s.comp.drums.padClips[3].clips.count, 1)
        XCTAssertEqual(s.comp.drums.padClips[3].play, "launch", "a pad given a clip starts launching")
        s.addClipToPad(3, slots[0])
        XCTAssertEqual(s.comp.drums.padClips[3].clips.count, 1, "the same clip isn't added twice")
        s.removeClipFromPad(3, at: 0)
        XCTAssertTrue(s.comp.drums.padClips[3].clips.isEmpty)
    }

    func testTriggerRulesEveryNthChokeAndAfterN() {
        let s = storeWithDemo(), all = filledSlots(s)
        let l0 = all[0].l, row = all.filter { $0.l == l0 }
        guard row.count >= 2, let other = all.first(where: { $0.l != l0 }) else { return }
        // pad 0: every 2nd hit launches the next of two clips; after 2 launches, go to scene 3
        var pc = PadClip(); pc.clips = row.prefix(2).map { PadClip.Ref(l: $0.l, c: $0.c) }; pc.play = "launch"; pc.every = 2
        pc.count = 2; pc.action = "scene"; pc.scene = 2; pc.choke = 1
        s.setTriggerRules(0, pc)
        var hits = [Float](repeating: 0, count: DrumParams.tracks)
        s.padHits(hits)
        s.stopLayer(l0)
        hits[0] += 1; s.padHits(hits)
        XCTAssertEqual(s.comp.layers[l0].active, row[0].c, "hit 1 launches")
        s.stopLayer(l0)
        hits[0] += 1; s.padHits(hits)
        XCTAssertEqual(s.comp.layers[l0].active, -1, "hit 2 is skipped (every 2nd)")
        // pad 1 in the same choke group, on another layer: its launch stops pad 0's clip
        hits[0] += 1; s.padHits(hits)
        XCTAssertEqual(s.comp.layers[l0].active, row[1].c)
        var p1 = PadClip(); p1.clips = [PadClip.Ref(l: other.l, c: other.c)]; p1.play = "launch"; p1.choke = 1
        s.setTriggerRules(1, p1)
        hits[1] += 1; s.padHits(hits)
        XCTAssertEqual(s.comp.layers[l0].active, -1, "choked by pad 2")
        XCTAssertEqual(s.comp.layers[other.l].active, other.c)
        // synth clips: rules stored per synth
        s.addClipToSynth(1, row[0])
        XCTAssertEqual(s.comp.synths[0].clips.clips.count, 1)
        XCTAssertEqual(s.triggerRules(101).clips.count, 1)
        // lengths include the short divisions
        XCTAssertTrue(PadClip.lengths.contains { $0.0 == 0.25 } && PadClip.lengths.contains { $0.0 == 2 })
    }

    func testPadHitsLaunchByRule() {
        let s = storeWithDemo(), slots = filledSlots(s).filter { $0.l == filledSlots(s)[0].l }
        guard slots.count >= 2 else { return }
        for r in slots.prefix(3) { s.addClipToPad(0, r) }
        var pc = s.comp.drums.padClips[0]; pc.pick = "order"; s.setPadClip(0, pc)
        var hits = [Float](repeating: 0, count: DrumParams.tracks)
        s.padHits(hits)
        var seen: [Int] = []
        for _ in 0..<3 { hits[0] += 1; s.padHits(hits); seen.append(s.comp.layers[slots[0].l].active) }
        XCTAssertEqual(seen, slots.prefix(3).map(\.c), "In order plays the list in turn")
    }

    func testStripsModulateOnlyWhileTouched() {
        let s = VJStore(mode: .standalone)
        s.setStrip(1, value: 0.7, touched: true)
        XCTAssertEqual(s.strips.mod(1), 0.7, accuracy: 1e-6)
        s.setStrip(1, value: 0.5, touched: false)
        XCTAssertEqual(s.strips.mod(1), 0)
        var f = AudioFeatures(); f.strip2 = 0.4
        XCTAssertEqual(f.value(Modulation(src: .strip2, amt: 1)), 0.4, accuracy: 1e-6)
    }

    func testLoadingTheDemoIsFast() {
        let d = Library.demoComposition().encoded()
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()]) {
            for _ in 0..<20 { _ = Composition.decode(d) }
        }
    }
}
