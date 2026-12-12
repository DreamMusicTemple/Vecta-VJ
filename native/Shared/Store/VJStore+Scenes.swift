import Foundation

/// Plays an imported music track. The standalone app implements it with AVAudioEngine
/// (`TrackPlayer`); the plug-in has none, because the host's timeline drives the scenes.
@MainActor
public protocol TrackTransport: AnyObject {
    var isPlaying: Bool { get }
    /// Playback position in seconds (already wrapped into the loop region when looping).
    var position: Double { get }
    func play(from seconds: Double)
    func pause()
    /// Moves the play position (keeps playing if it was playing).
    func seek(_ seconds: Double)
    /// Loops seconds `a`…`b` when `on`; playback continues seamlessly.
    func setLoop(_ a: Double, _ b: Double, on: Bool)
    /// When not looping a section: start again from the beginning at the end of the song.
    func setRepeat(_ on: Bool)
    /// Stops playback and forgets the file.
    func unload()
}

public struct TrackLoop: Equatable, Sendable {
    public var on = false
    public var a: Double = 0
    public var b: Double = 0
}

/// What the UI shows about the imported track (the audio itself lives in the TrackTransport).
public struct TrackInfo: Equatable, Sendable {
    public var loaded = false
    public var name = ""
    public var duration: Double = 0
    public var bpm: Double = 120
    /// Time of the first downbeat (seconds).
    public var offset: Double = 0
    public var confidence: Double = 0
    public var detecting = false
    /// 1600 peak values for the waveform overview.
    public var peaks: [Float] = []
    /// Energy envelope for song-section detection: bass, all, treble per 100 ms (Rust `vc_energy_envelope`).
    public var env: [Float] = []
    public var loop = TrackLoop()
    public var playing = false
    public init() {}

    public func beatToSec(_ b: Double) -> Double { offset + b * 60 / bpm }
    public func secToBeat(_ s: Double) -> Double { (s - offset) * bpm / 60 }
}

/// Scene sequencer + track timeline. Same rules as the web build:
/// - every scene lasts `bars` bars; Master Play runs them in order;
/// - layers with SEQ on follow (an empty slot keeps the previous clip playing);
/// - holding Play toggles the loop (loop end → loop start; default last → first);
/// - with a track playing (or the AUv3 host transport running in HOST sync) the scene is derived
///   from the song position, so looping a section of the song loops the matching scenes;
/// - when the song is longer than the scenes, the loop setting decides: loop on → scenes repeat
///   their loop range, loop off → the last scene holds.
@MainActor
public extension VJStore {

    // MARK: scene layout

    var sceneCount: Int { comp.scenes.count }
    func sceneBars(_ i: Int) -> Int { comp.scenes.indices.contains(i) ? max(1, comp.scenes[i].bars) : 4 }
    func sceneStartBeat(_ i: Int) -> Double {
        var b = 0
        for k in 0..<max(0, i) { b += sceneBars(k) * 4 }
        return Double(b)
    }
    var loopRange: (Int, Int) {
        let n = sceneCount
        var a = min(max(comp.seq.start, 0), n - 1)
        var b = comp.seq.end < 0 ? n - 1 : min(max(comp.seq.end, 0), n - 1)
        if b < a { swap(&a, &b) }
        return (a, b)
    }
    func loopLabel() -> String { let (a, b) = loopRange; return a == b ? "S\(a + 1)" : "S\(a + 1)–S\(b + 1)" }
    func sceneName(_ i: Int) -> String {
        guard comp.scenes.indices.contains(i) else { return "Scene \(i + 1)" }
        let n = comp.scenes[i].name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Scene \(i + 1)" : n
    }
    func isInLoop(_ i: Int) -> Bool { let (a, b) = loopRange; return comp.seq.loop && i >= a && i <= b }

    func sceneAtBeat(_ beat0: Double) -> Int {
        let n = sceneCount
        if beat0 < 0 { return 0 }
        var beat = beat0
        if comp.seq.loop {
            let (a, b) = loopRange
            let la = sceneStartBeat(a), lb = sceneStartBeat(b + 1)
            if beat >= lb && lb > la { beat = la + (beat - la).truncatingRemainder(dividingBy: lb - la) }
        }
        var acc = 0.0
        for k in 0..<n { acc += Double(sceneBars(k) * 4); if beat < acc { return k } }
        return n - 1 // past the last scene without looping: hold it
    }

    func nextSceneIndex(_ i: Int) -> Int {
        if comp.seq.loop {
            let (a, b) = loopRange
            if i < a { return i + 1 }
            return i >= b ? a : i + 1
        }
        return i + 1 < sceneCount ? i + 1 : -1
    }

    // MARK: transport

    func gotoScene(_ i: Int, force: Bool = false) {
        guard comp.scenes.indices.contains(i), force || i != seqScene else { return }
        // (seqScene is -1 when scenes have just started following the track)
        seqScene = i
        for (li, L) in comp.layers.enumerated() where L.seq {
            if clip(li, i) != nil { trigger(li, i, now: true) } else if L.active >= 0 { stopLayer(li) }
        }
    }

    func seqPlay(from: Int? = nil) {
        seqPlaying = true
        seqStartBeat = floor(engine.currentPhase)
        let start = from ?? (comp.seq.loop ? loopRange.0 : min(sel.c, sceneCount - 1))
        if track.playing { trackSeek(sceneBeatToSec(sceneStartBeat(start))) }
        gotoScene(start, force: true)
    }
    func seqStop() { seqPlaying = false }
    func seqToggle() { if seqPlaying { seqStop() } else { seqPlay() } }

    func toggleSeqLoop() {
        comp.seq.loop.toggle()
        flash(comp.seq.loop ? "Loop on: \(loopLabel()) (end → start)" : "Loop off")
    }

    /// Scene header tap: jump the running sequence there, or trigger the scene.
    func sceneTapped(_ c: Int) {
        if seqPlaying {
            seqStartBeat = floor(engine.currentPhase)
            if track.playing { trackSeek(sceneBeatToSec(sceneStartBeat(c))) }
            gotoScene(c, force: true)
        } else { triggerScene(c) }
    }

    /// Called by the engine every frame. `phase` = free-running tempo clock (beats);
    /// `songBeat` = song position (track or host transport) when one is running.
    internal func seqTick(phase: Double, songBeat: Double?) {
        if track.loaded, let t = trackTransport {
            let playing = t.isPlaying || engine.offlineTrackBeat != nil   // (an offline export plays the track itself)
            if track.playing != playing {
                track.playing = playing
                // "Scenes follow the track": scenes start and stop with it
                if comp.seq.follow {
                    if playing && !seqPlaying { seqPlaying = true; seqScene = -1 }
                    else if !playing && seqPlaying { seqStop() }
                }
            }
        }
        launchTick(phase: phase)
        guard seqPlaying else { return }
        if let sb = songBeat {
            seqBeat = sb - sceneStartBeat(seqScene)
            let i = sceneAtBeat(sb)
            if i != seqScene { gotoScene(i) }
            return
        }
        var len = Double(sceneBars(seqScene) * 4)
        var guardCount = 0
        while phase - seqStartBeat >= len && guardCount < 64 {
            guardCount += 1
            let nx = nextSceneIndex(seqScene)
            if nx < 0 { seqStop(); flash("Last scene reached"); return }
            seqStartBeat += len
            gotoScene(nx)
            len = Double(sceneBars(seqScene) * 4)
        }
        seqBeat = phase - seqStartBeat
    }

    var seqStatus: String {
        if !seqPlaying { return comp.seq.loop ? "⟲ " + loopLabel() : "Scenes" }
        let bars = sceneBars(seqScene)
        let bar = min(max(Int(max(0, seqBeat) / 4) + 1, 1), bars)
        return "S\(seqScene + 1) · \(bar)/\(bars)\(comp.seq.loop ? " ⟲" : "")"
    }

    // MARK: editing scenes

    func addScene(at index: Int? = nil) {
        guard sceneCount < Composition.maxScenes else { flash("Up to \(Composition.maxScenes) scenes"); return }
        let i = min(max(index ?? sceneCount, 0), sceneCount)
        var c = comp
        c.scenes.insert(SceneInfo(name: "", bars: c.scenes.indices.contains(i - 1) ? c.scenes[i - 1].bars : 4), at: i)
        for l in c.layers.indices {
            c.layers[l].clips.insert(nil, at: min(i, c.layers[l].clips.count))
            if c.layers[l].active >= i { c.layers[l].active += 1 }
        }
        if c.seq.end >= i { c.seq.end += 1 }
        comp = c
    }

    func deleteScene(_ i: Int) {
        guard sceneCount > 1, comp.scenes.indices.contains(i) else { return }
        var c = comp
        c.scenes.remove(at: i)
        for l in c.layers.indices {
            if c.layers[l].clips.indices.contains(i) { c.layers[l].clips.remove(at: i) }
            if c.layers[l].active == i { c.layers[l].active = -1 } else if c.layers[l].active > i { c.layers[l].active -= 1 }
        }
        if c.seq.end >= c.scenes.count { c.seq.end = -1 }
        if c.seq.start >= c.scenes.count { c.seq.start = 0 }
        comp = c
        if sel.c >= sceneCount { sel.c = sceneCount - 1 }
        if seqScene >= sceneCount { seqScene = 0 }
    }

    func setSceneBars(_ i: Int, _ bars: Int) { if comp.scenes.indices.contains(i) { comp.scenes[i].bars = max(1, min(256, bars)) } }
    func setSceneName(_ i: Int, _ name: String) { if comp.scenes.indices.contains(i) { comp.scenes[i].name = String(name.prefix(32)) } }
    func setLoopStart(_ i: Int) { comp.seq.start = i; if comp.seq.end >= 0 && comp.seq.end < i { comp.seq.end = i }; comp.seq.loop = true }
    func setLoopEnd(_ i: Int) { comp.seq.end = i; if comp.seq.start > i { comp.seq.start = i }; comp.seq.loop = true }
    func loopOnly(_ i: Int) { comp.seq.start = i; comp.seq.end = i; comp.seq.loop = true }
    func loopAllScenes() { comp.seq.start = 0; comp.seq.end = -1; comp.seq.loop = true }
    func toggleLayerSeq(_ l: Int) { if comp.layers.indices.contains(l) { comp.layers[l].seq.toggle() } }

    // MARK: track

    /// Song position in beats while a track plays, nil otherwise.
    var trackBeatIfPlaying: Double? {
        guard track.loaded, let t = trackTransport, t.isPlaying else { return nil }
        return track.secToBeat(t.position)
    }
    var trackPosition: Double { trackTransport?.position ?? 0 }

    func trackToggle() {
        guard track.loaded, let t = trackTransport else { pickTrackFile = true; return }
        if t.isPlaying { t.pause() } else { t.play(from: t.position) }
        track.playing = t.isPlaying
    }
    func trackSeek(_ s: Double) {
        guard let t = trackTransport, track.loaded else { return }
        let pos = min(max(s, 0), max(0, track.duration - 0.01))
        t.seek(pos)
    }
    func setTrackLoop(_ a: Double, _ b: Double, on: Bool = true) {
        let lo = min(max(min(a, b), 0), track.duration), hi = min(max(max(a, b), 0), track.duration)
        track.loop = TrackLoop(on: on && hi - lo > 0.05, a: lo, b: hi)
        trackTransport?.setLoop(track.loop.a, track.loop.b, on: track.loop.on)
    }
    // MARK: track loop modes (same as the web build)

    /// Track bar (0-based) where the synced scene range starts.
    var trackStartBar: Double { comp.trackLoop.startBar ?? sceneStartBeat(comp.trackLoop.from) / 4 }
    /// Beats added to the track position to get the scene position (non-zero only in `scenes` mode).
    var trackShift: Double { comp.trackLoop.mode == .scenes ? sceneStartBeat(comp.trackLoop.from) - trackStartBar * 4 : 0 }
    func sceneBeatToSec(_ beat: Double) -> Double { track.beatToSec(beat - trackShift) }

    /// Applies `comp.trackLoop` to the player. In `scenes` mode the scene loop is set to the same range.
    func applyTrackLoop(seek: Bool) {
        var T = comp.trackLoop
        T.from = min(max(T.from, 0), sceneCount - 1); T.to = min(max(T.to, T.from), sceneCount - 1)
        if T != comp.trackLoop { comp.trackLoop = T }
        guard track.loaded else { return }
        trackTransport?.setRepeat(T.mode == .all)
        switch T.mode {
        case .once, .all: setTrackLoop(0, 0, on: false)
        case .section: setTrackLoop(T.a, T.b, on: T.b - T.a > 0.05)
        case .scenes:
            let a = max(0, track.beatToSec(trackStartBar * 4))
            let len = (sceneStartBeat(T.to + 1) - sceneStartBeat(T.from)) * 60 / track.bpm
            setTrackLoop(a, min(track.duration, a + len), on: true)
            comp.seq.loop = true; comp.seq.start = T.from; comp.seq.end = T.to
            if seek { trackSeek(a); if track.playing && !seqPlaying { seqPlay(from: T.from) } }
        }
    }

    var trackLoopLabel: String {
        let T = comp.trackLoop
        switch T.mode {
        case .once: return "Play once"
        case .all: return "Whole track"
        case .section: return "Section \(Int(track.secToBeat(T.a) / 4) + 1)–\(Int(track.secToBeat(T.b) / 4))"
        case .scenes:
            let bars = Int((sceneStartBeat(T.to + 1) - sceneStartBeat(T.from)) / 4), sb = Int(trackStartBar)
            return (T.from == T.to ? "S\(T.from + 1)" : "S\(T.from + 1)–S\(T.to + 1)") + " ↔ bars \(sb + 1)–\(sb + bars)"
        }
    }

    func setTrackLoopMode(_ m: TrackSync.Mode) {
        comp.trackLoop.mode = m
        if m == .section && !(comp.trackLoop.b > comp.trackLoop.a) { comp.trackLoop.a = 0; comp.trackLoop.b = min(track.duration, track.beatToSec(16)) }
        applyTrackLoop(seek: m == .scenes)
    }

    /// Loops scenes i0…i1 against the track; `startBar` = track bar (0-based) the section starts at (nil = natural position).
    /// Example: Scenes 1–2 of 2 bars, startBar 4 → the track loops bars 5–8 while Scenes 1–2 loop.
    func loopScenesOnTrack(_ i0: Int, _ i1: Int, startBar: Double? = nil) {
        comp.trackLoop.mode = .scenes
        comp.trackLoop.from = min(i0, i1); comp.trackLoop.to = max(i0, i1); comp.trackLoop.startBar = startBar
        applyTrackLoop(seek: true)
        if track.loaded { flash("Track " + trackLoopLabel) }
    }
    func nudgeTrackStartBar(_ d: Double) { comp.trackLoop.startBar = max(0, trackStartBar + d); applyTrackLoop(seek: true) }
    func matchTrackStartBar() { comp.trackLoop.startBar = nil; applyTrackLoop(seek: true) }

    /// Stop: halts the track and rewinds to the start of the loop (or the song); stops the scene player.
    func trackStop() {
        guard let t = trackTransport, track.loaded else { return }
        t.pause()
        t.seek(track.loop.on && comp.trackLoop.mode != .all ? track.loop.a : 0)
        track.playing = false
        if seqPlaying { seqStop() }
    }
    /// Removes the track; the set keeps its scenes and loop settings.
    func trackEject() {
        trackStop()
        trackTransport?.unload()
        track = TrackInfo()
        if prefs.audioInput == .track { prefs.audioInput = .off }
    }
    func toggleTrackLoop() { trackSheet = true }
    func snapToBar(_ s: Double) -> Double { track.beatToSec((track.secToBeat(s) / 4).rounded() * 4) }
    func snapToBeat(_ s: Double) -> Double { track.beatToSec(track.secToBeat(s).rounded()) }

    func scaleTrackTempo(_ k: Double) {
        guard track.loaded else { return }
        track.bpm = ((track.bpm * k) * 10).rounded() / 10
        comp.bpm = Float(track.bpm)
    }
    /// Moves the downbeat by ⅛ beat.
    func nudgeTrackDownbeat(_ dir: Double) { guard track.loaded else { return }; track.offset += dir * 60 / track.bpm / 8 }

    /// Called by the app when a track has been decoded (before tempo detection finishes).
    func trackLoaded(name: String, duration: Double, peaks: [Float]) {
        seqStop()
        var t = TrackInfo()
        t.loaded = true; t.name = name; t.duration = duration; t.peaks = peaks; t.detecting = true; t.bpm = Double(comp.bpm)
        track = t
        flash("Detecting tempo…")
    }
    /// Called by the app with the tempo detection result.
    func trackTempoDetected(bpm: Double, offset: Double, confidence: Double) {
        track.bpm = bpm; track.offset = offset; track.confidence = confidence; track.detecting = false
        comp.bpm = Float(bpm)
        applyTrackLoop(seek: false)
        flash("\(bpm.formatted(.number.precision(.fractionLength(0...1)))) BPM detected" + (confidence < 1.5 ? " (low confidence — check with ÷2 / ×2)" : ""))
    }

    /// Called by the app with the track's energy envelope (for song-section detection).
    func trackEnvelopeReady(_ env: [Float]) { track.env = env }

    /// Splits the song into scenes at its section changes (`count` 0 = automatic): each scene lasts its section.
    /// Scenes holding clips are never deleted. Same as the web build's `sectionsToScenes`.
    func sectionsToScenes(_ count: Int) {
        guard track.loaded, !track.env.isEmpty else { flash(track.loaded ? "Still analysing the track…" : "Load a track first"); return }
        let starts = Array(AudioCore.detectSections(track.env, bpm: track.bpm, offset: track.offset, count: count).prefix(Composition.maxScenes))
        let totalBars = max(1, Int(track.secToBeat(track.duration) / 4))
        let lens = starts.enumerated().map { i, b in max(1, (i + 1 < starts.count ? starts[i + 1] : totalBars) - b) }
        let n = lens.count
        while sceneCount < n { addScene() }
        var c = comp
        while c.scenes.count > n, c.layers.allSatisfy({ $0.clips.last.map { $0 == nil } ?? true }) {
            c.scenes.removeLast()
            for l in c.layers.indices { c.layers[l].clips.removeLast(); if c.layers[l].active >= c.scenes.count { c.layers[l].active = -1 } }
        }
        for i in c.scenes.indices where i < n { c.scenes[i].bars = lens[i] }
        c.seq.start = 0; c.seq.end = -1; c.trackLoop.mode = .all
        comp = c
        applyTrackLoop(seek: false)
        if sel.c >= sceneCount { sel.c = sceneCount - 1 }
        let msg = "\(n) section\(n == 1 ? "" : "s") → scenes: " + lens.map { "\($0) bars" }.joined(separator: " · ")
        flash(String(msg.prefix(160)))
    }
    func toggleFollowTrack() { comp.seq.follow.toggle() }

    /// Sizes the scenes to cover the whole song: 8-bar scenes, longer if it would need more than 32.
    /// Scenes holding clips are never deleted.
    func fitScenesToTrack() {
        guard track.loaded else { flash("Load a track first"); return }
        let bars = max(1, Int(track.secToBeat(track.duration) / 4))
        var per = 8, n = Int(ceil(Double(bars) / Double(per)))
        if n > Composition.maxScenes { per = Int(ceil(Double(bars) / Double(Composition.maxScenes) / 4)) * 4; n = Int(ceil(Double(bars) / Double(per))) }
        while sceneCount < n { addScene() }
        var c = comp
        while c.scenes.count > n, c.layers.allSatisfy({ $0.clips.last.map { $0 == nil } ?? true }) {
            c.scenes.removeLast()
            for l in c.layers.indices { c.layers[l].clips.removeLast(); if c.layers[l].active >= c.scenes.count { c.layers[l].active = -1 } }
        }
        for i in c.scenes.indices { c.scenes[i].bars = per }
        c.seq.start = 0; c.seq.end = -1
        comp = c
        if sel.c >= sceneCount { sel.c = sceneCount - 1 }
        flash("\(bars) bars → \(sceneCount) scenes × \(per) bars")
    }
}
