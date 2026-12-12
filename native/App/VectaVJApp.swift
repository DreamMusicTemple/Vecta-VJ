import SwiftUI
import Combine
import AVFoundation
import VectaVJKit

@main
struct VectaVJApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            LaunchGate { RootView(store: AppModel.shared.store) }
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .ignoresSafeArea(.keyboard)
        }
        // Separate output window (iPad multitasking): resize it, put it beside the app, or make it full screen.
        WindowGroup("Output", id: "output") {
            LaunchGate { OutputWindowView(store: AppModel.shared.store) }
        }
    }
}

/// Owns the long-lived standalone services.
@MainActor
final class AppModel {
    static let shared = AppModel()
    /// Whether `shared` has been built (the splash shows until it has).
    static private(set) var isBuilt = false

    let store = VJStore(mode: .standalone)
    let audio = StandaloneAudio()
    let track = TrackPlayer()
    private let recorder = OutputRecorder()
    private var recordTimer: Timer?
    private var recordStarted = Date()
    private var midi: MIDIInput?
    private let osc: OSCServer
    private var bag = Set<AnyCancellable>()
    private var audioFile: URL?

    private init() {
        LaunchClock.mark("app-model")
        defer {
            AppModel.isBuilt = true
            // running normally for a few seconds: the next launch is a normal one (see VJStore's safe start)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { AppModel.shared.store.launchSucceeded() }
        }
        // All stored properties must be set before `self` is used.
        osc = OSCServer { m in Task { @MainActor in AppModel.shared.store.handleOSC(m) } }
        let store = self.store
        store.connect(feed: .ring(audio.ring))
        // Vektur Spectra: the app plays the store's synth through its own audio engine and analyses it with the input
        audio.spectra = store.spectra
        store.connectSynthRing(audio.synthRing)
        // the synth's audio node runs while the synth or the drum machine is on (they share it)
        store.onSynthPower = { [weak self, weak store] _ in self?.audio.synthOn = (store?.anySynthOn ?? false) || (store?.comp.drums.on ?? false) }
        audio.synthOn = store.anySynthOn || store.comp.drums.on

        // Hardware MIDI: synth and drum notes go from the CoreMIDI thread straight to the audio engine's lock-free queue;
        // the rest reaches the store with one hop to the main thread (MIDIInput already delivers on it).
        // (created in applySystemSettings below, unless MIDI input is switched off in Settings)

        store.onAudioInputChange = { [weak self] choice in self?.applyInput(choice) }
        store.onDemoMonitorChange = { [weak self] on in self?.audio.hearDemo = on }
        store.onOSCChange = { [weak self] on, port in if on { self?.osc.start(port: port) } else { self?.osc.stop() } }
        store.onAudioFile = { [weak self] url in
            guard let self else { return }
            self.audioFile = self.copyToTemp(url)
            if store.prefs.audioInput == .file { self.applyInput(.file) } else { store.prefs.audioInput = .file }
        }

        // ---- imported track (scene timeline)
        let track = self.track
        store.trackTransport = track
        track.activate = { [weak self] in
            guard let self else { return }
            if store.prefs.audioInput == .track { self.applyInput(.track) } else { store.prefs.audioInput = .track }
        }
        audio.trackAttach = { engine in MainActor.assumeIsolated { track.attach(to: engine) } }
        audio.trackDetach = { MainActor.assumeIsolated { track.detach() } }
        audio.trackSampleRate = { MainActor.assumeIsolated { track.file?.processingFormat.sampleRate } }
        store.onTrackFile = { [weak self] url in self?.loadTrack(url) }
        store.onRecordToggle = { [weak self] in self?.toggleRecording() }
        store.onExportVideo = { [weak self] o in self?.exportVideo(o) }
        store.onExportCancel = { [weak self] in self?.exporter?.cancel() }

        audio.hearDemo = store.prefs.hearDemo
        store.$comp.map(\.bpm).removeDuplicates().sink { [weak self] b in self?.audio.bpm = Double(b) }.store(in: &bag)
        audio.onSampleRate = { sr in Task { @MainActor in store.setSampleRate(sr) } }
        store.onAudioRestart = { [weak self] in self?.audio.restart() }
        audio.onStatus = { msg in MainActor.assumeIsolated { store.audioStatus = msg } }   // after an interruption / device change

        // ---- Settings: audio engine, power, MIDI input
        audio.applySettings(rate: store.prefs.sampleRate, latency: store.prefs.latency, batterySaver: store.prefs.batterySaver)
        store.engine.setBatterySaver(store.prefs.batterySaver)
        store.onAudioEngineSettings = { [weak self, weak store] in
            guard let self, let store else { return }
            self.audio.applySettings(rate: store.prefs.sampleRate, latency: store.prefs.latency, batterySaver: store.prefs.batterySaver)
        }
        store.audioEngineInfo = { [weak self] in self?.audio.engineInfo ?? "" }
        store.onSystemSettings = { [weak self] in self?.applySystemSettings() }
        applySystemSettings()
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                AppModel.shared.store.launchSucceeded()   // sent away by the user, not a failed start
                AppModel.shared.store.engine.setPaused(true)
                AppModel.shared.audio.enterBackground(keepRunning: AppModel.shared.store.prefs.backgroundAudio)
            }
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                AppModel.shared.store.engine.setPaused(false)
                AppModel.shared.audio.enterForeground()
            }
        }

        // Vektur VJ starts silent: only a live input chosen last time (microphone, plug-in bridge) comes back by itself.
        if store.prefs.audioInput == .mic || store.prefs.audioInput == .bridge { applyInput(store.prefs.audioInput) } else { store.prefs.audioInput = .off; applyInput(.off) }
        if store.prefs.oscEnabled { osc.start(port: store.prefs.oscPort) }
    }

    /// Don't Sleep, MIDI input (background audio is applied when the app leaves the foreground).
    private func applySystemSettings() {
        UIApplication.shared.isIdleTimerDisabled = store.prefs.noSleep
        if store.prefs.midiInput {
            if midi == nil {
                let store = self.store, spectra = store.spectra
                midi = MIDIInput(fastPath: { s, d1, d2 in spectra.inputThreadMIDI(s, d1, d2) }) { s, d1, d2, time in
                    MainActor.assumeIsolated { store.handleMIDI(status: s, data1: d1, data2: d2, synthPlayed: true, time: time) }
                }
            }
        } else if midi != nil {
            midi = nil                    // closes the CoreMIDI client: nothing is listened to
            store.spectra.panic()         // no note is left hanging
        }
        // MIDI out of the MPC pads / drum sequencer: made the first time the drum machine's MIDI out is used
        if store.onMidiOut == nil {
            var out: MIDIOutput?
            store.onMidiOut = { s, d1, d2 in
                if out == nil { out = MIDIOutput() }
                out?.send(s, d1, d2)
            }
        }
    }

    private func applyInput(_ c: AudioInputChoice) {
        store.useBridgeFeed(c == .bridge, ring: audio.ring)
        switch c {
        case .bridge:
            audio.stop()
            store.audioStatus = "Reading audio analysis from Vektur VJ plug-ins running in an AUv3 host."
        case .file:
            guard let url = audioFile else { store.pickAudioFile = true; return }
            store.audioStatus = audio.start(.file, file: url)
        case .track:
            guard track.file != nil else { store.pickTrackFile = true; return }
            store.audioStatus = audio.start(.track, file: nil)
        default:
            store.audioStatus = audio.start(c, file: nil)
        }
    }

    /// Imports a song: decode → waveform peaks → tempo + downbeat detection (Rust) → timeline.
    private func loadTrack(_ picked: URL) {
        guard let copied = copyToTemp(picked) else { store.flash("Couldn't open that file"); return }
        let name = picked.deletingPathExtension().lastPathComponent
        Task { @MainActor in
            do {
                // MP4 / MOV / M4V: take the audio out of the video
                var url = copied
                if TrackPlayer.isVideo(copied) {
                    store.flash("Extracting the audio from \(picked.lastPathComponent)…")
                    url = try await TrackPlayer.extractAudio(from: copied)
                }
                let a = try await TrackPlayer.analyse(url)
                try track.setFile(url)
                store.trackLoaded(name: name, duration: track.duration, peaks: a.peaks)
                if store.prefs.audioInput == .track { applyInput(.track) } else { store.prefs.audioInput = .track }
                let mono = a.mono, sr = a.sampleRate
                let r = await Task.detached(priority: .userInitiated) { TempoDetector.detect(mono, sampleRate: sr) }.value
                store.trackTempoDetected(bpm: r.bpm, offset: r.offset, confidence: r.confidence)
                let env = await Task.detached(priority: .utility) { TempoDetector.envelope(mono, sampleRate: sr) }.value
                store.trackEnvelopeReady(env)
            } catch let e as TrackPlayer.ExtractError {
                store.flash(e.localizedDescription)
            } catch {
                store.flash("Couldn't decode that audio file")
            }
        }
    }

    // MARK: recording (output picture + what you hear → Documents/Recordings, then the share sheet)

    private func toggleRecording() {
        if store.recording { stopRecording() } else { startRecording() }
    }

    private func startRecording() {
        store.engine.prepareFullSize()
        let size = store.engine.outputPixelSize
        let silent = store.prefs.audioInput == .off || store.prefs.audioInput == .bridge
        do {
            try recorder.begin(width: size.width, height: size.height, audioFormat: silent ? nil : audio.recordFormat)
        } catch {
            store.flash("Recording couldn't start: \(error.localizedDescription)"); return
        }
        let rec = recorder
        store.engine.setFrameTap { tex, t in rec.appendVideo(tex, at: t) }
        if !silent { audio.recordSink = { b, w in rec.appendAudio(b, at: w) } }
        store.recording = true; store.recordingSeconds = 0; recordStarted = Date()
        recordTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { guard let self else { return }; self.store.recordingSeconds = Int(Date().timeIntervalSince(self.recordStarted)) }
        }
        store.flash(silent ? "Recording the picture (no audio input is on)" : "Recording picture and sound")
    }

    private func stopRecording() {
        recordTimer?.invalidate(); recordTimer = nil
        store.engine.setFrameTap(nil)
        audio.recordSink = nil
        let store = self.store
        recorder.finish { url in
            MainActor.assumeIsolated {
                store.recording = false
                if let url { store.recordedURL = url; store.flash("Recording finished: save or share it") }
                else { store.flash("Nothing was recorded") }
            }
        }
    }

    // MARK: video export (offline: every frame rendered, the sound with it)

    private var exporter: OfflineExporter?
    private func exportVideo(_ opts: ExportOptions) {
        guard exporter == nil, !store.recording else { return }
        var o = opts
        o.trackURL = store.track.loaded ? track.url : nil
        let hw = AVAudioSession.sharedInstance().sampleRate
        o.sampleRate = [44100, 48000, 96000].contains(hw) ? hw : 48000
        let wasPlaying = track.isPlaying
        if wasPlaying { track.pause() }
        audio.pauseForExport()
        let ex = OfflineExporter(store: store)
        exporter = ex
        store.exportProgress = 0
        let store = self.store
        Task { @MainActor in
            do {
                let url = try await ex.run(o) { p in store.exportProgress = p }
                store.showExport = false
                store.recordedURL = url
                store.flash("Export finished: save or share it")
            } catch {
                store.flash((error as? LocalizedError)?.errorDescription ?? "Export failed")
            }
            store.exportProgress = nil
            self.exporter = nil
            self.audio.restart()
        }
    }

    private func copyToTemp(_ url: URL) -> URL? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: dst)
        do { try FileManager.default.copyItem(at: url, to: dst); return dst } catch { return nil }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            let config = UISceneConfiguration(name: "External Display", sessionRole: session.role)
            config.delegateClass = ExternalDisplaySceneDelegate.self
            return config
        }
        return UISceneConfiguration(name: "Default Configuration", sessionRole: session.role)
    }
}

/// Projector / HDMI / AirPlay screen: shows the live output full-screen.
final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        MainActor.assumeIsolated {
            let w = UIWindow(windowScene: ws)
            w.rootViewController = OutputViewController(store: AppModel.shared.store)
            w.isHidden = false
            window = w
            AppModel.shared.store.flash("External display connected")
        }
    }
    func sceneDidDisconnect(_ scene: UIScene) { window = nil }
}


// MARK: - launch

/// Shows the splash (the same logo and colour as the system launch screen, so the hand-over is seamless) while the
/// app builds its engine, audio and saved set, then the app. The splash is drawn first: the build starts only after
/// it is on screen, and its spinner is a system one that keeps turning even while the build is busy.
struct LaunchGate<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var ready = AppModel.isBuilt
    var body: some View {
        ZStack {
            if ready { content().transition(.opacity) } else { SplashView() }
        }
        .task {
            guard !ready else { return }
            // let the splash reach the screen before the main thread gets busy
            await Task.yield()
            try? await Task.sleep(nanoseconds: 80_000_000)
            _ = AppModel.shared
            withAnimation(.easeOut(duration: 0.25)) { ready = true }
        }
    }
}

private struct SplashView: View {
    var body: some View {
        ZStack {
            Color(red: 0x12 / 255, green: 0x14 / 255, blue: 0x10 / 255).ignoresSafeArea()
            VStack(spacing: 22) {
                if let img = UIImage(named: "LaunchLogo") {
                    Image(uiImage: img).resizable().interpolation(.high).frame(width: 200, height: 200)
                }
                SystemSpinner()
                Text("Loading Vektur VJ…").font(.system(size: 14, weight: .medium)).foregroundStyle(Color(white: 0.66))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading Vektur VJ")
    }
}

/// UIKit's spinner: Core Animation turns it, so it keeps moving while the main thread builds the app.
private struct SystemSpinner: UIViewRepresentable {
    func makeUIView(context: Context) -> UIActivityIndicatorView {
        let v = UIActivityIndicatorView(style: .medium)
        v.color = UIColor(red: 1, green: 0.48, blue: 0.1, alpha: 1)
        v.startAnimating()
        return v
    }
    func updateUIView(_ v: UIActivityIndicatorView, context: Context) {}
}
