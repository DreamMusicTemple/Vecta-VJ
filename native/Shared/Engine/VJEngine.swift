import UIKit
import Foundation
import QuartzCore
import MetalKit

/// Drives everything once per display refresh: audio analysis (Rust), host/MIDI input,
/// clip clocks, and the Metal render. Lives on the main thread.
@MainActor
public final class VJEngine {
    unowned let store: VJStore
    let renderer: Renderer?
    let audio = AudioCore()
    let midiClock = MIDIClock()
    let modifierEngine = ModifierEngine()
    let lfoEngine = LFOEngine()
    /// Beat each clip was last launched on (its motion path counts from there).
    private var launchBeat: [String: Double] = [:]
    /// Vektur VJ Send plug-ins on other channels of the host (per-layer audio).
    let sends = SendReceiver()
    let visualLink = VisualLinkRuntime()
    let media: MediaManager?
    private var link: CADisplayLink?
    private var backgroundTimer: DispatchSourceTimer?
    private var lastTime: CFTimeInterval = 0
    private var clipTime: [String: Double] = [:]
    private var lastBeatCount: UInt32 = 0
    private var warpEnv: Double = 0
    private var fisheyeEnv = 0.0, explodeEnv = 0.0
    private var lastBPMWrite: CFTimeInterval = 0
    private var lastPushedBPM: Float = -1
    private var lastSync: TempoSync?
    private var frameCount = 0
    private var fpsAccum: Double = 0, fpsFrames = 0
    private var thumbQueue: [String] = []
    private var synced: [UInt32: Float] = [:]
    private var lastScene: Float = 0
    public private(set) var renderingEnabled = true
    /// Tempo-clock position in beats (what the scene sequencer counts in when free-running).
    public private(set) var currentPhase: Double = 0
    /// This frame's audio features (SVG clips draw on the CPU and need them for modulation).
    private var lastFeatures: AudioFeatures?
    var pluginKernel: PluginKernel?
    /// AUv3: push UI changes to host-automatable parameters.
    public var hostParamSink: ((UInt32, Float) -> Void)?

    init(store: VJStore, camerasAllowed: Bool) {
        self.store = store
        renderer = Renderer()
        LaunchClock.mark("renderer")
        media = renderer.map { MediaManager(device: $0.device, camerasAllowed: camerasAllowed) }
        renderer?.warmUp()
        LaunchClock.mark("warm-up")
        // iOS asks for memory back (likely inside a DAW, where plug-ins get less): drop every target not drawn this frame
        thermalObserver = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.thermalChanged() }
        }
        memoryObserver = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.renderer?.trim(idleFrames: 1)
                self?.media?.flushCaches()
            }
        }
    }
    private var memoryObserver: NSObjectProtocol?

    public var isGPUAvailable: Bool { renderer != nil }

    public func start() {
        guard link == nil else { return }
        lastTime = CACurrentMediaTime()
        let l = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.step(_:)))
        l.preferredFrameRateRange = frameRange
        l.add(to: .main, forMode: .common)
        link = l
    }

    /// Battery saving mode: the visuals run at 30 fps instead of 60 (and the Metal views follow, see MetalView).
    public private(set) var batterySaver = false
    private var frameRange: CAFrameRateRange { batterySaver || thermalHot ? CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) }
    /// The iPad reports it is hot (thermal state serious or critical): the visuals drop to 30 fps until it cools, so
    /// the system doesn't throttle the CPU the audio runs on. Sound is unchanged.
    public private(set) var thermalHot = false
    private var thermalObserver: NSObjectProtocol?
    private func thermalChanged() {
        let s = ProcessInfo.processInfo.thermalState, hot = s == .serious || s == .critical
        guard hot != thermalHot else { return }
        thermalHot = hot
        link?.preferredFrameRateRange = frameRange
        store.flash(hot ? "The iPad is hot: visuals run at 30 fps until it cools (the sound is unchanged)" : "Cooled down: visuals back to 60 fps")
    }
    /// The app is in the background: no drawing at all (iOS doesn't allow GPU work there); audio carries on.
    public func setPaused(_ p: Bool) { link?.isPaused = p }
    public func setBatterySaver(_ on: Bool) { batterySaver = on; link?.preferredFrameRateRange = frameRange }

    public func stop() { link?.invalidate(); link = nil; stopBackground() }

    /// When the plug-in's view is hidden, keep analysing (for the audio bridge and
    /// autopilot) without drawing.
    public func setRenderingEnabled(_ on: Bool) {
        renderingEnabled = on
        if on { stopBackground(); start() }
        else {
            link?.invalidate(); link = nil
            guard backgroundTimer == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: .main)
            t.schedule(deadline: .now(), repeating: 1.0 / 60.0)
            t.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.frame(now: CACurrentMediaTime(), draw: false) }
            }
            t.resume()
            backgroundTimer = t
            lastTime = CACurrentMediaTime()
        }
    }
    private func stopBackground() { backgroundTimer?.cancel(); backgroundTimer = nil }

    fileprivate func step(_ link: CADisplayLink) { if !offline { frame(now: link.timestamp, draw: true) } }

    // MARK: offline (export) — frames on a fixed clock, as fast as the GPU and encoder allow

    /// While true the display link draws nothing: the exporter calls `offlineFrame` itself.
    public private(set) var offline = false
    /// Song position for offline frames (the imported track's beat at that moment), instead of the track player's.
    var offlineTrackBeat: Double?
    public func beginOffline() { offline = true; lastTime = 0; lastBPMWrite = -10; media?.offlineFrame = 0 }
    public func endOffline() { offline = false; offlineTrackBeat = nil; media?.offlineFrame = nil; lastTime = CACurrentMediaTime() }
    /// One frame at time `t` (seconds from the start of the export), `dt` after the previous one.
    func offlineFrame(t: Double, dt: Double) {
        lastTime = t - dt
        media?.offlineFrame = (media?.offlineFrame ?? 0) + 1
        media?.offlineDt = dt
        frame(now: t, draw: true)
    }
    var offlineRenderer: Renderer? { renderer }

    // MARK: adaptive resolution — when the GPU can't keep up, the set renders smaller (and scales up), so the frame
    // rate holds; it climbs back when there is room again. Never while recording or exporting (those keep full size).
    private var requestedSize = (w: 1280, h: 720)
    public private(set) var renderScale = 1.0
    private var gpuSlow = 0, gpuFast = 0, lastScaleChange: CFTimeInterval = 0
    func setOutputSize(_ w: Int, _ h: Int) {
        requestedSize = (w, h)
        applyScale(fullSizeNeeded ? 1 : renderScale)
    }
    /// The size the set asked for (what maps, recordings and exports use), whatever the live scale is.
    public var requestedOutputSize: (width: Int, height: Int) { (requestedSize.w, requestedSize.h) }
    /// Back to full size now (before a recording reads the output size).
    public func prepareFullSize() { gpuSlow = 0; lastScaleChange = CACurrentMediaTime(); applyScale(1) }
    private func applyScale(_ s: Double) {
        renderScale = s
        let w = max(320, Int((Double(requestedSize.w) * s / 8).rounded()) * 8), h = max(180, Int((Double(requestedSize.h) * s / 8).rounded()) * 8)
        if renderer?.outW != w || renderer?.outH != h { renderer?.resize(width: w, height: h) }
    }
    /// Recording (app or plug-in: anything tapping the frames) and offline export always render the full size.
    private var fullSizeNeeded: Bool { offline || store.recording || renderer?.recordHook != nil }
    private func adaptResolution(now: CFTimeInterval, gpuMs: Double) {
        if fullSizeNeeded { if renderScale != 1 { applyScale(1) }; return }
        let budget = 1000.0 / ((batterySaver || thermalHot) ? 30 : 60)
        if gpuMs > budget * 0.85 { gpuSlow += 1; gpuFast = 0 } else if gpuMs < budget * 0.4 { gpuFast += 1; gpuSlow = 0 } else { gpuSlow = max(0, gpuSlow - 1); gpuFast = max(0, gpuFast - 1) }
        guard now - lastScaleChange > 2.5 else { return }
        let steps = [1.0, 0.85, 0.7, 0.55]
        let i = steps.firstIndex(where: { abs($0 - renderScale) < 0.01 }) ?? 0
        if gpuSlow > 45, i < steps.count - 1 { applyScale(steps[i + 1]); lastScaleChange = now; gpuSlow = 0 }
        else if gpuFast > 240, i > 0 { applyScale(steps[i - 1]); lastScaleChange = now; gpuFast = 0 }
    }

    /// Output size in pixels (what a recording is made at).
    public var outputPixelSize: (width: Int, height: Int) { (renderer?.outW ?? 1280, renderer?.outH ?? 720) }
    /// Recording: called on a background thread with each finished output frame (BGRA, CPU-readable) and its host
    /// time. Pass nil to stop.
    public func setFrameTap(_ hook: (@Sendable (MTLTexture, CFTimeInterval) -> Void)?) { renderer?.recordHook = hook }

    func requestThumbnail(_ clipID: String) { if !thumbQueue.contains(clipID) { thumbQueue.append(clipID) } }

    func tapTempo() { audio.tap() }

    func scratch(clipID: String, by amount: Double) {
        clipTime[clipID, default: 0] += amount
        media?.scrub(clipID: clipID, by: amount * 0.6)
    }
    func restart(clipID: String) {
        clipTime[clipID] = 0; media?.restart(clipID: clipID)
        launchBeat[clipID] = currentPhase   // motion paths start from the launch
        lfoEngine.restart(onLaunch: true, defs: store.comp.lfos)
    }

    // MARK: per frame

    private func frame(now: CFTimeInterval, draw: Bool) {
        // `realDt` drives the tempo clock so scenes keep time even if frames drop;
        // `dt` (clamped) drives animation so a stall doesn't make clips jump.
        let realDt = min(1.0, max(0, now - lastTime))
        let dt = min(0.1, realDt)
        lastTime = now
        frameCount += 1

        // ---- host parameters + MIDI (plug-in)
        if let k = pluginKernel {
            syncHostParameters(k)
            k.readMIDI { [unowned store] s, d1, d2 in store.handleMIDI(status: s, data1: d1, data2: d2) }
        }

        // ---- audio analysis + tempo
        if lastSync != store.comp.sync { audio.setSync(store.comp.sync); lastSync = store.comp.sync }
        if store.comp.bpm != lastPushedBPM { audio.setBPM(store.comp.bpm); lastPushedBPM = store.comp.bpm }
        // song position: an imported track (standalone) or the AUv3 host transport in HOST sync
        var songBeat: Double?
        if let tb = offlineTrackBeat ?? store.trackBeatIfPlaying {
            songBeat = tb + store.trackShift   // scene position (shifted when the track is synced to a scene range)
            audio.externalBeat = (tb, store.track.bpm)
        } else if store.comp.sync == .midi, let mc = midiClock.beat() {
            // MIDI clock from a drum machine, DAW or another app drives the tempo clock and the scene sequencer
            songBeat = mc.beat
            audio.externalBeat = mc
        } else {
            audio.externalBeat = nil
            if store.comp.sync == .host, let k = pluginKernel, let h = k.hostTransport(), h.playing { songBeat = h.beat }
        }
        store.syncSynth(); store.syncDrums(); store.syncFonts(); store.seqFrame()
        var f = audio.tick(dt: Float(realDt))
        let drumTel: [Float]? = store.comp.drums.on ? store.spectra.drumTelemetry() : nil
        if let t = drumTel { store.drumFrame(t) }   // LEDs / playhead (published only on change) and recorded steps
        store.laneFrame()                            // the perform lane's punch-ins on the current step
        if store.anySynthOn || store.comp.drums.on {   // tempo for synced LFOs, the arpeggiator and the drum sequencer; the analysis as modulation sources
            store.spectra.setTempo(f.bpm, beat: Double(f.phase))
            store.spectra.setAudioFeatures(level: f.level, bass: f.low, mid: f.mid, high: f.high, transient: f.onset)
        }
        // custom modifiers (envelopes, LFOs, step sequencers, pitch, expressions) → f.custom[id]
        lfoEngine.update(store.comp.lfos, features: &f)
        f.strip1 = store.strips.mod(0); f.strip2 = store.strips.mod(1); f.strip3 = store.strips.mod(2)
        modifierEngine.update(store.comp.modifiers, features: &f, dt: realDt, bpm: f.bpm, time: now)
        // Visual Link (Vektur Spectra): synth signals, centroid / flux, route offsets → f.synth, f.link
        visualLink.update(&f, synth: store.comp.synth, tel: store.comp.synth.on ? store.spectra.telemetry() : nil, drums: drumTel, dt: Float(min(0.1, realDt)))
        currentPhase = Double(f.phase)
        lastFeatures = f
        if let r = renderer { media?.outputAspect = Double(r.outW) / Double(max(1, r.outH)) }
        store.seqTick(phase: currentPhase, songBeat: songBeat)
        // Vektur VJ Send plug-ins on other channels: analyse the ones a layer listens to
        let wantedSends = Set(store.comp.layers.map(\.audioFrom).filter { $0 > 0 })
        if sends.onMIDI == nil { sends.onMIDI = { [unowned store] st, d1, d2 in store.handleMIDI(status: st, data1: d1, data2: d2) } }
        sends.tick(wanted: wantedSends, dt: Float(min(0.1, realDt)), main: f, gain: store.prefs.gain, sensitivity: store.prefs.sensitivity)
        if sends.live != store.sendsLive { store.sendsLive = sends.live }
        // a detected / followed tempo is written to the set at most twice a second: each write re-checks every view
        // (every write to the set re-checks the interface: small drifts wait 2 s, a real tempo change goes at once)
        if abs(f.bpm - store.comp.bpm) > 0.05, (now - lastBPMWrite > 2 && abs(f.bpm - store.comp.bpm) >= 0.2) || abs(f.bpm - store.comp.bpm) > 2 {
            let b = (f.bpm * 10).rounded() / 10
            store.comp.bpm = b; lastPushedBPM = b; lastBPMWrite = now
        }
        if f.beatCount != lastBeatCount { lastBeatCount = f.beatCount; store.onBeat(Int(f.beatCount)) }
        fpsAccum += dt; fpsFrames += 1
        if fpsAccum >= 0.05 {
            store.meters.update(f, fps: Double(fpsFrames) / fpsAccum, bridgeAlive: audio.bridgeAlive)
            store.meters.updateSends(sends.analysed)
            fpsAccum = 0; fpsFrames = 0
        }

        // ---- clip clocks
        let comp = store.comp
        let dir: Double = store.pads.reverse ? -1 : 1
        let ms = Double(effMasterSpeed)
        var playing = Set<String>()
        // transitions: progress per layer; finished ones are dropped. The outgoing clip keeps running while it fades.
        var transFrom: [String: (clip: Clip?, progress: Float, style: Int)] = [:]
        for L in comp.layers {
            guard let tr = store.transitions[L.id] else { continue }
            let k = (currentPhase - tr.start) / max(tr.len, 0.001)
            let from = tr.fromID.flatMap { id in L.clips.compactMap { $0 }.first { $0.id == id } }
            if k >= 1 || k < -0.01 || L.activeClip == nil || (tr.fromID != nil && from == nil) { store.transitions[L.id] = nil; continue }
            transFrom[L.id] = (from, Float(max(0, k)), tr.style)
        }
        for L in comp.layers {
            let ls = Double(L.speed) * ms
            if let c = L.activeClip { clipTime[c.id, default: Double.random(in: 0...20)] += dt * Double(c.speed) * ls * dir; playing.insert(c.id) }
            if let f = transFrom[L.id]?.clip, !playing.contains(f.id) { clipTime[f.id, default: 0] += dt * Double(f.speed) * ls * dir; playing.insert(f.id) }
        }
        let cueClip = store.selectedClip
        if let c = cueClip, !playing.contains(c.id) { clipTime[c.id, default: Double.random(in: 0...20)] += dt * Double(c.speed) * ms * dir; playing.insert(c.id) }

        if frameCount % 60 == 0 {
            var live = Set<String>()
            for L in comp.layers { for c in L.clips.compactMap({ $0 }) { live.insert(c.id) } }
            media?.retain(liveClipIDs: live, playing: playing)
            renderer?.forget(clipIDs: live)
            clipTime = clipTime.filter { live.contains($0.key) }
            var fxIDs = Set<String>(comp.master.fx.map(\.id))
            for L in comp.layers {
                fxIDs.formUnion(L.fx.map(\.id))
                for c in L.clips.compactMap({ $0 }) { fxIDs.formUnion(c.fx.map(\.id)); fxIDs.formUnion(c.patch?.nodes.map(\.id) ?? []) }
            }
            renderer?.forget(effectIDs: fxIDs)
        }

        guard draw, let renderer else { return }

        // ---- render
        let anySolo = comp.layers.contains { $0.solo }
        var inputs: [Renderer.LayerInput] = []
        var cueLayerIndex: Int?
        for (i, L) in comp.layers.enumerated() {
            var src: Renderer.SourceInput?
            if let c = L.activeClip, !L.mute, !(anySolo && !L.solo) {
                src = source(c, layerSpeed: L.speed)
                if store.sel.l == i && store.sel.c == L.active { cueLayerIndex = inputs.count }
            }
            var li = Renderer.LayerInput(layer: L, source: src, weight: weight(L, min(1, max(0, comp.xf + f.linkMaster("m.xf")))))
            if L.audioFrom > 0 { li.features = sends.features(send: L.audioFrom, main: f) }
            if src != nil, let tr = transFrom[L.id] {
                li.from = tr.clip.map { source($0, layerSpeed: L.speed) }
                li.transition = (tr.progress, tr.style)
            }
            inputs.append(li)
        }
        renderer.outputMap = comp.output
        renderer.monitorShowsInput = comp.output.active && store.tab == .output && comp.output.edit == .input && !store.recording
        var input = Renderer.FrameInput(
            frame: .init(time: Float(now.truncatingRemainder(dividingBy: 10_000)), features: f, bpm: store.comp.bpm),
            layers: inputs, masterFX: comp.master.fx, masterOpacity: min(1, max(0, comp.master.opacity + f.linkMaster("m.bright"))), masterHue: comp.master.hue + f.linkMaster("m.hue"),
            masterSat: min(2, max(0, comp.master.sat + f.linkMaster("m.sat") * 2)),
            strobe: store.pads.strobe, freeze: store.pads.freeze, blackout: store.pads.blackout,
            cue: cueClip.map { source($0) }, cueIsActiveLayer: cueLayerIndex)
        // punch-ins: Pulsate (quarter-beat zoom) and Warp (eased in fast, out a little slower)
        warpEnv = store.pads.warp ? min(1, warpEnv + dt / 0.08) : max(0, warpEnv - dt / 0.25)
        let ph = Double(f.phase) * 4
        input.pulse = store.pads.pulsate ? Float(0.2 * sin(Double.pi * (ph - floor(ph)))) : 0
        input.warp = Float(warpEnv * warpEnv * (3 - 2 * warpEnv))
        input.warpSeed = store.pads.warpSeed
        // Fish-eye eases in and out; Explode bursts out fast and pulls back together a little slower
        fisheyeEnv = store.pads.fisheye ? min(1, fisheyeEnv + dt / 0.12) : max(0, fisheyeEnv - dt / 0.2)
        explodeEnv = store.pads.explode ? min(1, explodeEnv + dt / 0.35) : max(0, explodeEnv - dt / 0.25)
        input.fisheye = Float(fisheyeEnv * fisheyeEnv * (3 - 2 * fisheyeEnv))
        input.explode = Float(1 - pow(1 - explodeEnv, 3))
        input.explodeSeed = store.pads.explodeSeed
        input.warpTime = Float((Date().timeIntervalSinceReferenceDate - store.pads.warpStart) * Double(comp.bpm) / 120)
        renderer.renderFrame(input)
        store.perf.frame(now: now, gpuMs: renderer.gpuTime.value * 1000)
        adaptResolution(now: now, gpuMs: renderer.gpuTime.value * 1000)

        // ---- one thumbnail per frame
        if !thumbQueue.isEmpty {
            let id = thumbQueue.removeFirst()
            if let c = store.clip(withID: id) {
                if c.kind == .media {
                    Task { [weak store] in
                        if let img = await MediaManager.thumbnail(for: c) { store?.thumbs[id] = img }
                    }
                } else if let img = renderer.thumbnail(for: source(c, time: 2), features: f) {
                    store.thumbs[id] = img
                }
            }
        }
    }

    /// Master speed plus the Visual Link "Master speed" route (amount 1 = +2×), 0…4.
    private var effMasterSpeed: Float { min(4, max(0, store.comp.master.speed + (lastFeatures?.linkMaster("m.speed") ?? 0) * 2)) }

    private func source(_ c: Clip, time: Double? = nil, layerSpeed: Float = 1) -> Renderer.SourceInput {
        let t = time ?? clipTime[c.id] ?? 0
        let sp = c.speed * layerSpeed * effMasterSpeed * (store.pads.reverse ? -1 : 1)
        let m = (c.kind == .gen || c.kind == .patch) ? nil : media?.texture(for: c, speed: sp, time: t, beat: currentPhase, features: lastFeatures)
        var s = Renderer.SourceInput(clip: c, time: Float(t.truncatingRemainder(dividingBy: 100_000)), media: m)
        if let mp = c.motion, mp.on, mp.points.count > 1 {
            s.motion = mp.transform(beats: currentPhase - (launchBeat[c.id] ?? 0))
        }
        return s
    }

    private func weight(_ L: Layer, _ xf: Float) -> Float {
        switch L.xf {
        case .a: return min(1, 2 * (1 - xf))
        case .b: return min(1, 2 * xf)
        case .both: return 1
        }
    }

    // MARK: AUv3 parameter sync (host automation ↔ UI)

    private func syncHostParameters(_ k: PluginKernel) {
        typealias PP = PluginKernel.Param
        func sync(_ addr: UInt32, ui: Float, apply: (Float) -> Void) {
            let host = k.param(addr)
            let last = synced[addr] ?? host
            if host != last { apply(host); synced[addr] = host }
            else if ui != last { hostParamSink?(addr, ui); synced[addr] = ui }
            else { synced[addr] = host }
        }
        sync(PP.crossfader, ui: store.comp.xf) { store.comp.xf = $0 }
        sync(PP.master, ui: store.comp.master.opacity) { store.comp.master.opacity = $0 }
        sync(PP.blackout, ui: store.pads.blackout ? 1 : 0) { store.pads.blackout = $0 > 0.5 }
        sync(PP.strobe, ui: store.pads.strobe ? 1 : 0) { store.pads.strobe = $0 > 0.5 }
        for i in 0..<min(8, store.comp.layers.count) {
            sync(PP.layer(i), ui: store.comp.layers[i].opacity) { v in if i < store.comp.layers.count { store.comp.layers[i].opacity = v } }
        }
        for i in 0..<min(Composition.macroCount, store.comp.macros.count) {
            sync(PP.macro(i), ui: store.comp.macros[i].v) { v in store.setMacro(i, v) }
        }
        sync(PP.masterSpeed, ui: store.comp.master.speed) { store.comp.master.speed = $0 }
        for (i, key) in ["xy.x", "xy.y", "mac1.val", "mac2.val", "mac3.val", "mac4.val", "abcd.x", "abcd.y"].enumerated() {
            sync(PP.synth(i), ui: store.comp.synth.value(key)) { v in store.setSynth(key, v, synth: 0) }
        }
        sync(PP.hue, ui: store.comp.master.hue) { store.comp.master.hue = $0 }
        sync(PP.saturation, ui: store.comp.master.sat) { store.comp.master.sat = $0 }
        for i in 0..<min(8, store.comp.layers.count) {
            sync(PP.layerSpeed(i), ui: store.comp.layers[i].speed) { v in if i < store.comp.layers.count { store.comp.layers[i].speed = v } }
            let on: Float = store.comp.layers[i].fx.contains { $0.on } || store.comp.layers[i].fx.isEmpty ? 1 : 0
            sync(PP.layerFX(i), ui: on) { v in
                guard i < store.comp.layers.count else { return }
                for k in store.comp.layers[i].fx.indices { store.comp.layers[i].fx[k].on = v > 0.5 }
            }
        }
        let scene = k.param(PP.scene)
        if scene != lastScene {
            lastScene = scene
            let s = Int(scene.rounded())
            if s >= 1 { store.sceneTapped(s - 1) }
        }
    }
}

/// CADisplayLink retains its target; the proxy keeps the engine free to deallocate.
private final class DisplayLinkProxy: NSObject {
    weak var engine: VJEngine?
    init(_ e: VJEngine) { engine = e }
    @objc func step(_ link: CADisplayLink) { MainActor.assumeIsolated { engine?.step(link) } }
}

/// Frequently-changing values for meters, kept apart from the composition so the
/// whole UI doesn't re-render 60 times a second.
@MainActor
public final class LiveMeters: ObservableObject {
    @Published public private(set) var features = AudioFeatures()
    @Published public private(set) var fps: Double = 0
    @Published public private(set) var bridgeAlive = false
    /// Analysis of each Vektur VJ Send a layer listens to (index 0…7), for the live markers of that layer's sliders.
    public private(set) var sends = [AudioFeatures?](repeating: nil, count: 8)
    func updateSends(_ s: [AudioFeatures?]) { if s.contains(where: { $0 != nil }) || sends.contains(where: { $0 != nil }) { sends = s } }
    /// What a layer reacts to: its Send (1…8) when "Audio from" picks one (silent while that Send isn't playing), else the main input.
    public func features(audioFrom: Int) -> AudioFeatures {
        guard audioFrom > 0 else { return features }
        if audioFrom <= sends.count, let f = sends[audioFrom - 1] { return f }
        var q = features
        q.low = 0; q.mid = 0; q.high = 0; q.level = 0; q.onset = 0; q.pitchN = 0; q.centroid = 0; q.flux = 0
        return q
    }
    func update(_ f: AudioFeatures, fps: Double, bridgeAlive: Bool) {
        features = f
        self.fps = fps
        if self.bridgeAlive != bridgeAlive { self.bridgeAlive = bridgeAlive }
    }
}
