import SwiftUI
import Combine
import UniformTypeIdentifiers

public enum InspectorTab: String, CaseIterable, Sendable { case clip, layer, master, audio, output }
public enum LibrarySection: String, CaseIterable, Sendable { case sources, effects, banks, presets, shaders, files }

public struct SlotRef: Hashable, Sendable, Identifiable { public var l: Int; public var c: Int; public var id: String { "\(l)-\(c)" } }

public struct Pads: Equatable, Sendable {
    public var strobe = false, freeze = false, reverse = false, blackout = false
    /// Pulsate: zoom in 20% and back every quarter beat. Warp: random psychedelic warp + chromatic aberration (new seed per press).
    public var pulsate = false
    public var warp = false { didSet { if warp && !oldValue { warpSeed = Float.random(in: 0..<1); warpStart = Date().timeIntervalSinceReferenceDate } } }
    public var warpSeed: Float = 0, warpStart: Double = 0
    /// Fish-eye: a lens bulge (eased in and out). Explode: the picture shatters into flying tiles (new pattern per press).
    public var fisheye = false
    public var explode = false { didSet { if explode && !oldValue { explodeSeed = Float.random(in: 0..<1) } } }
    public var explodeSeed: Float = 0
}

/// Which parameter set a slider edits.
public enum ParamOwner: Hashable, Sendable {
    case clip(Int, Int)
    case fx(FXOwner, Int)
    /// A node inside a patch clip (layer, slot, node id).
    case node(Int, Int, String)
}

public enum AudioInputChoice: String, Codable, CaseIterable, Sendable {
    case off, demo, mic, file, bridge, host, track
    public init(from d: Decoder) throws { self = AudioInputChoice(rawValue: try d.singleValueContainer().decode(String.self)) ?? .off }
    public var label: String {
        switch self {
        case .off: return "Off (no audio)"
        case .track: return "Track (timeline)"
        case .demo: return "Demo beat"
        case .mic: return "Microphone / audio interface"
        case .file: return "Audio file"
        case .bridge: return "Vektur VJ plug-in (AUv3 bridge)"
        case .host: return "Host track (AUv3)"
        }
    }
}

public struct Prefs: Codable, Equatable, Sendable {
    public var theme = "console"
    /// 0 = automatic (by iPad size), otherwise a fixed interface scale.
    public var scale: Double = 0
    public var outputRes = "1280x720"
    public var midiMap: [String: String] = [:]
    public var sensitivity: Float = 1.35
    public var gain: Float = 1
    public var audioInput: AudioInputChoice = .off
    public var hearDemo = true
    public var oscEnabled = false
    public var oscPort: UInt16 = 7000
    // ---- audio engine and power (Settings)
    /// Audio engine sample rate asked of the iPad: 44100, 48000 or 96000 (the hardware may grant another; everything follows it).
    public var sampleRate: Double = 48000
    /// Latency: buffer size while the synth or drums play — low 64 frames, balanced 128, stable 512 (fewer dropouts).
    public var latency: AudioLatency = .balanced
    /// Battery saving: visuals at 30 fps (monitors 15), longer audio buffers while only analysing.
    public var batterySaver = false
    /// Keeps the screen from dimming and locking while Vektur VJ is open.
    public var noSleep = true
    /// Keeps the synth, drums and audio input running when you switch to another app.
    public var backgroundAudio = true
    /// Listens to MIDI devices, network sessions and virtual ports (standalone app).
    public var midiInput = true
    /// Lets MIDI Learn be switched on (off: the learn button is hidden, so a stray tap can't remap a control mid-show).
    public var midiLearnEnabled = true
    /// Interface zoom (rail drop-up): 1, 0.75 or 0.5. Below 1 the whole interface is laid out on a larger canvas and
    /// drawn smaller, so 0.5 shows twice the width and height of controls.
    public var uiZoom: Double = 1
    /// Shows the welcome screen (and its guided tour) when the app opens.
    public var tourAtLaunch = true
    /// Perform channel (0 = off, else 1…16): MIDI notes on it hold the punch-ins (36–43: Pulsate, Warp, Fish-eye,
    /// Explode, Strobe, Freeze, Reverse, Blackout) and play the touch strips (44–46, velocity = position).
    public var performCh = 16

    public init() {}
    enum CodingKeys: String, CodingKey { case theme, scale, outputRes, midiMap, sensitivity, gain, audioInput, hearDemo, oscEnabled, oscPort, sampleRate, latency, batterySaver, noSleep, backgroundAudio, midiInput, midiLearnEnabled, uiZoom, tourAtLaunch, performCh }
    /// Every key is optional, so preferences saved by an older version still load (new settings take their defaults).
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), z = Prefs()
        theme = (try? c.decodeIfPresent(String.self, forKey: .theme)) ?? z.theme
        scale = (try? c.decodeIfPresent(Double.self, forKey: .scale)) ?? z.scale
        outputRes = (try? c.decodeIfPresent(String.self, forKey: .outputRes)) ?? z.outputRes
        midiMap = (try? c.decodeIfPresent([String: String].self, forKey: .midiMap)) ?? z.midiMap
        sensitivity = (try? c.decodeIfPresent(Float.self, forKey: .sensitivity)) ?? z.sensitivity
        gain = (try? c.decodeIfPresent(Float.self, forKey: .gain)) ?? z.gain
        audioInput = (try? c.decodeIfPresent(AudioInputChoice.self, forKey: .audioInput)) ?? z.audioInput
        hearDemo = (try? c.decodeIfPresent(Bool.self, forKey: .hearDemo)) ?? z.hearDemo
        oscEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .oscEnabled)) ?? z.oscEnabled
        oscPort = (try? c.decodeIfPresent(UInt16.self, forKey: .oscPort)) ?? z.oscPort
        let sr = (try? c.decodeIfPresent(Double.self, forKey: .sampleRate)) ?? z.sampleRate
        sampleRate = [44100, 48000, 96000].contains(sr) ? sr : 48000
        latency = (try? c.decodeIfPresent(AudioLatency.self, forKey: .latency)) ?? z.latency
        batterySaver = (try? c.decodeIfPresent(Bool.self, forKey: .batterySaver)) ?? z.batterySaver
        noSleep = (try? c.decodeIfPresent(Bool.self, forKey: .noSleep)) ?? z.noSleep
        backgroundAudio = (try? c.decodeIfPresent(Bool.self, forKey: .backgroundAudio)) ?? z.backgroundAudio
        midiInput = (try? c.decodeIfPresent(Bool.self, forKey: .midiInput)) ?? z.midiInput
        midiLearnEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .midiLearnEnabled)) ?? z.midiLearnEnabled
        let zoom = (try? c.decodeIfPresent(Double.self, forKey: .uiZoom)) ?? z.uiZoom
        uiZoom = [1, 0.75, 0.5].contains(zoom) ? zoom : 1
        tourAtLaunch = (try? c.decodeIfPresent(Bool.self, forKey: .tourAtLaunch)) ?? z.tourAtLaunch
        performCh = min(16, max(0, (try? c.decodeIfPresent(Int.self, forKey: .performCh)) ?? z.performCh))
    }
}

/// The three latency settings: hardware buffer frames while the synth / drums play, and while only analysing audio.
public enum AudioLatency: String, Codable, CaseIterable, Sendable {
    case low, balanced, stable
    public var label: String { switch self { case .low: return "Low"; case .balanced: return "Balanced"; case .stable: return "Stable" } }
    public var playFrames: Int { switch self { case .low: return 64; case .balanced: return 128; case .stable: return 512 } }
    public var idleFrames: Int { switch self { case .low: return 128; case .balanced: return 256; case .stable: return 1024 } }
    public var detail: String { switch self { case .low: return "64 frames — tightest feel, needs a recent iPad"; case .balanced: return "128 frames — the default"; case .stable: return "512 frames — fewest dropouts with heavy sets" } }
}

@MainActor
public final class VJStore: ObservableObject {
    public enum Mode: Sendable { case standalone, plugin }

    public let mode: Mode
    @Published public var comp: Composition { didSet { scheduleSave() } }
    @Published public var sel = SlotRef(l: 0, c: 0)
    @Published public var tab: InspectorTab = .clip
    @Published public var library: LibrarySection?
    @Published public var showSettings = false
    /// Dice window (rail): what to randomise, and the set as it was before the last roll (one level of undo).
    @Published public var showDice = false
    /// Which Vektur VJ Send numbers (index 0…7 = Send 1…8) are playing right now; published only when it changes.
    @Published public internal(set) var sendsLive = [Bool](repeating: false, count: 8)
    /// Generate window (top of Sources).
    @Published public var showGenerate = false
    /// About sheet (DMT CYMATICS logo in the top bar).
    @Published public var showAbout = false
    @Published public var diceUndo: Composition?
    /// Welcome screen and guided tour (WelcomeTour.swift). `tourStep` nil = no tour running.
    @Published public var showWelcome = false
    @Published public var tourStep: Int?
    /// The set that was open when the tour started; offered back when the tour ends.
    public var tourSavedSet: Composition?
    @Published public var prefs: Prefs { didSet { if prefs != oldValue { savePrefs(); prefsChanged(oldValue) } } }
    @Published public var pads = Pads()
    @Published public var thumbs: [String: CGImage] = [:]
    @Published public var midiLearn = false { didSet { if learn.midiLearn != midiLearn { learn.midiLearn = midiLearn } } }
    /// The learn modes on their own, for the controls: hundreds of sliders and knobs watch these instead of the whole
    /// store, so a set change (a clip launched by a drum hit, the next scene) doesn't re-evaluate every one of them.
    public let learn = LearnState()
    /// The store the controls act on (they don't observe it; see `learn`).
    public static weak var current: VJStore?
    @Published public var learnPath: String? { didSet { if learn.learnPath != learnPath { learn.learnPath = learnPath } } }
    @Published public var toast: String?
    /// Find boxes at the top of the Sources and Effects lists (kept while the app runs).
    @Published public var libraryFind: [LibrarySection: String] = [:]
    /// Text fields that have keyboard focus: while > 0 the hardware-keyboard shortcuts stay out of the way of typing.
    @Published public var textFieldsFocused = 0
    /// Vektur Spectra (built-in synth). The app owns its own; the plug-in swaps in the one inside its realtime kernel.
    public internal(set) var spectra = SpectraEngine()
    /// What was last pushed to each synth engine (nil = push everything on the next sync).
    var appliedSynths: [SynthState?] = [nil, nil, nil]
    var appliedSynth: SynthState? { get { appliedSynths[0] } set { appliedSynths[0] = newValue } }
    /// Synths 2 and 3 (handles into `spectra`, rebuilt when the plug-in swaps the engine).
    var synthKids: [SpectraEngine] = []
    weak var synthKidsOwner: SpectraEngine?
    /// Which synth (0…2) the panel shows and the on-screen keyboard plays.
    @Published public var synthSel = 0
    /// Synth sequence editor: record on, quantise grid (index into SeqGrid), new-note length (SeqGrid index).
    @Published public var seqRec = false
    public var seqQuant: Int? = SeqGrid.defaultIndex
    /// The standalone app starts / stops its synth audio node with this.
    public var onSynthPower: ((Bool) -> Void)?
    @Published public var showSynth = false
    // Vektur Pulse (VJStore+Drums.swift)
    var appliedDrums: DrumState?
    /// Imported fonts already handed to the text renderer (VJStore+Fonts.swift).
    var appliedFontKeys: [String] = []
    /// Track samples already in the drum engine (VJStore+DrumSamples.swift).
    var appliedDrumSamples: [String?] = []
    @Published public var pickFontFile = false
    @Published public var showDrums = false
    @Published public var drumRec = false
    public let drumLive = DrumLive()
    /// Parameters before the last 🎲 Randomise (for ↶).
    @Published var randomUndo: (owner: ParamOwner, params: [String: Float])?
    @Published public var audioStatus = ""
    /// Standalone: shows the audio-file picker; the app installs `onAudioFile`.
    @Published public var pickAudioFile = false
    public var onAudioFile: ((URL) -> Void)?
    public let meters = LiveMeters()
    /// The three touch strips (MPC page): position and touch, for the strips' own view and as visual modulation sources.
    public let strips = StripState()
    /// Synth sequencer playheads (published per 1/16 step, not per frame).
    public let seqLive = SeqLive()
    /// Video export (standalone): the app installs this; nil hides the button.
    public var onExportVideo: ((ExportOptions) -> Void)?
    public var onExportCancel: (() -> Void)?
    @Published public var showExport = false
    /// Set when this launch was a safe start (the last one didn't finish starting): where the earlier set was kept.
    @Published public var safeStartBackup: URL?
    /// 0…1 while an export renders, nil otherwise.
    @Published public var exportProgress: Double?
    /// Punch-ins the perform lane switched on (it switches off only these).
    var laneHeld: Set<Int> = []
    /// Last note-on count of each synth (its clips launch on new notes).
    var lastSynthNotes: [Float?] = [nil, nil, nil]
    /// "Move or swap…" from a clip's menu: the next slot tapped is where it goes.
    @Published public var movingSlot: SlotRef?
    /// The Clip triggers screen (pads and synths launching clips).
    @Published public var showTriggers = false
    var lastPadHits: [Float] = []
    var padRuntime = PadRuntime()
    /// Standalone app: sends the drum machine's MIDI out (set by the app, which owns the CoreMIDI output).
    public var onMidiOut: ((UInt8, UInt8, UInt8) -> Void)?
    /// Performance panel (tap the fps readout on the Output monitor).
    public let perf = PerfStats()

    // MARK: scene sequencer (see VJStore+Scenes.swift)
    @Published public var seqPlaying = false
    @Published public var seqScene = 0
    /// Beat (tempo-clock phase) at which the current scene started, when free-running.
    var seqStartBeat: Double = 0
    /// Last beat position seen by the sequencer (for the status readout).
    /// Beat within the playing scene. Set every frame while the scene sequencer runs, so it is NOT published (that
    /// would re-evaluate the whole interface 60 times a second); `seqBar` publishes only when the bar shown changes.
    public internal(set) var seqBeat: Double = 0 {
        didSet { let b = Int(max(0, seqBeat) / 4); if b != seqBar { seqBar = b } }
    }
    public internal(set) var seqBar = 0   // not published: nothing on screen reads it, and publishing it redrew every view once a bar
    /// Scene editor sheet (scene index).
    @Published public var sceneSheet: Int?
    /// Clip whose motion path editor is open (long-press a clip → Motion path…).
    @Published public var motionEditor: SlotRef?

    // MARK: imported track (standalone)
    @Published public var track = TrackInfo()
    /// The app installs its audio player here; nil in the plug-in (the host timeline drives scenes).
    public var trackTransport: TrackTransport?
    @Published public var pickTrackFile = false
    public var onTrackFile: ((URL) -> Void)?

    // MARK: ISF shaders (see VJStore+Shaders.swift)
    @Published public var shaderErrors: [String: String] = [:]
    @Published public var shaderEditor: ShaderEditorTarget?
    @Published public var pickShaderFile = false
    @Published public internal(set) var shaderLibrary: [LibraryShader] = []

    // MARK: modifiers, macros, patches (see VJStore+Live.swift)
    @Published public var modifierEditor: String?
    @Published public var macroLearn: Int? { didSet { if learn.macroLearn != macroLearn { learn.macroLearn = macroLearn } } }
    @Published public var patchEditor: SlotRef?
    @Published public var patchSelection: String?
    /// Floating, resizable output window over the interface, and its full-screen state.
    @Published public var floatingOutput = false
    /// Clips waiting for a quantised launch, by layer index (shown blinking on the grid).
    @Published public internal(set) var queued: [Int: Int] = [:]
    var pendingLaunch: [Int: (c: Int, at: Double)] = [:]
    /// Running clip transitions by layer id (read by the engine every frame).
    struct LayerTransition { var fromID: String?; var start: Double; var len: Double; var style: Int }
    var transitions: [String: LayerTransition] = [:]
    /// Recording the output (standalone app); the app installs the recorder.
    @Published public var recording = false
    @Published public var recordingSeconds = 0
    /// The last finished recording (the UI offers to share or save it).
    @Published public var recordedURL: URL?
    public var onRecordToggle: (() -> Void)?
    /// Plug-in: its own recorder (VJStore+PluginRecord.swift).
    var pluginRecorder: PluginRecorder?
    var recordClock: Timer?
    @Published public var outputFullscreen = false
    /// Track sheet (transport, replace / remove, loop modes).
    @Published public var trackSheet = false
    /// Grid clipboard (Copy / Cut / Paste).
    @Published public var clipboard: Clip?
    /// Drag & drop between slots waiting for Replace / Swap / Copy.
    @Published public var pendingDrop: SlotDrop?
    /// Banks shown in the library (user + imported VJ Artist banks; the factory bank is added on top).
    @Published public internal(set) var banks: [Bank] = []
    /// Bank open in the library (nil = list of banks) and the section filter.
    @Published public var bankView: String?
    @Published public var bankFilter: BankSection = .all
    /// Prompts presented by RootView.
    @Published public var bankPicker: BankPickRequest?
    @Published public var renameRequest: RenameRequest?
    @Published public var pickBankFiles = false
    /// Shows Apple's photo picker; the chosen photo or video loads into the selected slot (PhotosImport.swift).
    @Published public var pickPhotos = false
    /// The welcome screen has been offered this launch (Skip must stick even when "Don't show again" is off).
    var welcomeOffered = false
    public private(set) var engine: VJEngine!

    /// Standalone-only hooks the app target installs (audio input changes, OSC).
    public var onAudioInputChange: ((AudioInputChoice) -> Void)?
    /// Standalone app: stop and start the audio engine again (PANIC!). The plug-in leaves this nil — the host owns its audio.
    public var onAudioRestart: (() -> Void)?
    /// Standalone app: apply sample rate / latency / battery settings to the audio engine; and the system settings
    /// (don't sleep, background audio, MIDI input). The plug-in leaves these nil — the host decides.
    public var onAudioEngineSettings: (() -> Void)?
    public var onSystemSettings: (() -> Void)?
    /// What the audio engine is actually running at (rate, buffer), for Settings.
    public var audioEngineInfo: (() -> String)?

    /// PANIC! (top bar, left of the audio chip): silences everything at once — every synth voice, hanging MIDI notes,
    /// the sustain pedal, the arpeggiator, the drum sequencer, recording and all effect tails — then restarts the audio
    /// engine in the app, so sound comes back even if it had stopped. Same behaviour as the web build.
    public func panic() {
        spectra.panic()                                  // hard all-notes-off on the audio thread (synth + drums + tails)
        synthEngine(1).panic(); synthEngine(2).panic()   // synths 2 and 3
        if drumRec { setDrumRecord(false) }
        if seqRec { setSeqRecord(false) }
        spectra.transport(false)
        onAudioRestart?()
        flash(onAudioRestart == nil ? "Panic: all notes off" : "Panic: all notes off · audio restarted")
    }
    public var onDemoMonitorChange: ((Bool) -> Void)?
    public var onOSCChange: ((Bool, UInt16) -> Void)?
    /// Plug-in: called whenever the composition should be stored with the host project.
    public var onStateChange: ((Data) -> Void)?

    private var saveWork: DispatchWorkItem?
    private let prefsKey: String
    /// Launched by the UI tests (argument -vj-uitest): a clean start, no welcome screen, nothing written over your session.
    public static let uiTesting = ProcessInfo.processInfo.arguments.contains("-vj-uitest")

    public init(mode: Mode) {
        LaunchClock.mark("store-begin")
        self.mode = mode
        prefsKey = mode == .plugin ? "vectavj.prefs.plugin" : "vectavj.prefs"
        let defaults = UserDefaults(suiteName: AppGroup.identifier) ?? .standard
        var p = (defaults.data(forKey: prefsKey)).flatMap { try? JSONDecoder().decode(Prefs.self, from: $0) } ?? Prefs()
        if mode == .plugin { p.audioInput = .host } else if p.audioInput == .host { p.audioInput = .off }
        // Safe start: a launch that never reached "running" (crashed or froze while starting) leaves its flag set. The
        // next launch then opens an empty set with no live input, after keeping the last set aside to restore by hand.
        var safeBackup: URL?
        if mode == .standalone && !VJStore.uiTesting {
            if defaults.bool(forKey: VJStore.launchingKey), let url = VJStore.autosaveURL, let backup = VJStore.safeStartBackupURL,
               FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: backup)
                if (try? FileManager.default.copyItem(at: url, to: backup)) != nil { safeBackup = backup; p.audioInput = .off }
            }
            defaults.set(true, forKey: VJStore.launchingKey)
        }
        prefs = p
        if VJStore.uiTesting { p = Prefs(); prefs = p }   // UI tests: default settings, no saved session, no welcome
        if safeBackup != nil {
            comp = .empty()
        } else if mode == .standalone, !VJStore.uiTesting, let url = VJStore.autosaveURL, let d = try? Data(contentsOf: url), let c = Composition.decode(d) {
            comp = c
        } else {
            // a fresh start is a blank composition; the last session (app) or the host project's state (plug-in,
            // restoreState) replaces it, and the demo set stays one tap away (Files → Load demo)
            comp = .empty()
        }
        sel = SlotRef(l: min(2, comp.layers.count - 1), c: 1)
        LaunchClock.mark("comp")
        engine = VJEngine(store: self, camerasAllowed: mode == .standalone)
        LaunchClock.mark("engine")
        applyOutputResolution()
        shaderLibrary = VJStore.loadShaderLibrary()
        refreshShaders()
        LaunchClock.mark("shaders")
        loadBanks()
        LaunchClock.mark("banks")
        VJStore.current = self
        safeStartBackup = safeBackup
    }

    // MARK: - lookup

    public var theme: VJTheme { VJTheme.named(prefs.theme) }
    public var selectedLayer: Layer? { comp.layers.indices.contains(sel.l) ? comp.layers[sel.l] : nil }
    public var selectedClip: Clip? { clip(sel.l, sel.c) }
    public func clip(_ l: Int, _ c: Int) -> Clip? {
        guard comp.layers.indices.contains(l), comp.layers[l].clips.indices.contains(c) else { return nil }
        return comp.layers[l].clips[c]
    }
    func clip(withID id: String) -> Clip? {
        for L in comp.layers { for c in L.clips.compactMap({ $0 }) where c.id == id { return c } }
        return nil
    }

    // MARK: - performing

    public func select(_ l: Int, _ c: Int, tab: InspectorTab? = nil) {
        sel = SlotRef(l: l, c: c)
        if let t = tab { self.tab = t }
    }

    /// Starts clip `c` on layer `l`. With launch quantise on, a tap waits for the next beat / bar (`now` skips that:
    /// the scene sequencer already runs on its own bar grid). With a transition length, the layer blends from its
    /// previous clip (same rules as the web build's `trigger`).
    public func trigger(_ l: Int, _ c: Int, now: Bool = false) {
        guard let next = clip(l, c) else { return }
        let q = comp.launch.quant
        if !now && q > 0 {
            let at = ceil((engine.currentPhase - 0.02) / q) * q
            pendingLaunch[l] = (c, at); queued[l] = c
            return
        }
        pendingLaunch[l] = nil
        if queued[l] != nil { queued[l] = nil }
        let prev = comp.layers[l].activeClip
        if comp.launch.trans > 0, prev?.id != next.id {
            transitions[comp.layers[l].id] = LayerTransition(fromID: prev?.id, start: engine.currentPhase, len: comp.launch.trans, style: comp.launch.style)
        }
        comp.layers[l].active = c
        engine.restart(clipID: next.id)
    }

    /// Fires quantised launches whose time has come (called every frame by the scene clock).
    func launchTick(phase: Double) {
        guard !pendingLaunch.isEmpty else { return }
        for (l, p) in pendingLaunch where phase >= p.at - 1e-3 { if p.c < 0 { stopLayer(l) } else { trigger(l, p.c, now: true) } }
    }

    /// A scene is the whole picture: its clips start, and layers with an empty slot in that scene stop (quantised alike).
    public func triggerScene(_ c: Int, now: Bool = false) {
        let q = comp.launch.quant
        for i in comp.layers.indices {
            if clip(i, c) != nil { trigger(i, c, now: now) }
            else if comp.layers[i].active >= 0 || pendingLaunch[i] != nil {
                if !now && q > 0 { pendingLaunch[i] = (-1, ceil((engine.currentPhase - 0.02) / q) * q); queued[i] = nil }
                else { stopLayer(i) }
            }
        }
    }

    private func cancelLaunch(_ l: Int) {
        pendingLaunch[l] = nil
        if queued[l] != nil { queued[l] = nil }
        if comp.layers.indices.contains(l) { transitions[comp.layers[l].id] = nil }
    }

    public func stopLayer(_ l: Int) { if comp.layers.indices.contains(l) { cancelLaunch(l); comp.layers[l].active = -1 } }
    /// Stop one clip if it is the one playing on its layer (the other layers keep playing).
    public func stopClip(_ l: Int, _ c: Int) {
        guard comp.layers.indices.contains(l), comp.layers[l].active == c else { return }
        let name = clip(l, c)?.name ?? "clip"
        cancelLaunch(l)
        comp.layers[l].active = -1
        flash("Stopped “\(name)”")
    }

    public func tapTempo() { engine.tapTempo() }
    public func nudgeBPM(_ d: Float) { comp.bpm = min(220, max(40, ((comp.bpm + d) * 10).rounded() / 10)) }
    public func cycleSync() {
        let order: [TempoSync] = mode == .plugin ? [.int, .audio, .midi, .host] : [.int, .audio, .midi]
        let i = order.firstIndex(of: comp.sync) ?? 0
        comp.sync = order[(i + 1) % order.count]
    }

    /// Autopilot: called by the engine on every beat.
    func onBeat(_ n: Int) {
        for i in comp.layers.indices {
            let L = comp.layers[i]
            let cols = L.clips.count
            guard L.auto > 0, L.active >= 0, cols > 0, n % (L.auto * 4) == 0 else { continue }
            // layers following the scene sequencer are driven by it, not by autopilot
            if seqPlaying && L.seq { continue }
            for k in 1...cols {
                let j = (L.active + k) % cols
                if L.clips[j] != nil { comp.layers[i].active = j; break }
            }
        }
    }

    public func scratch(by radians: Double) {
        guard let c = selectedClip else { return }
        engine.scratch(clipID: c.id, by: radians * 0.8)
    }
    public func restartSelected() { if let c = selectedClip { engine.restart(clipID: c.id) } }

    // MARK: - editing the grid

    public func addLayer() {
        guard comp.layers.count < Composition.maxLayers else { flash("Up to \(Composition.maxLayers) layers"); return }
        comp.layers.append(Layer(index: comp.layers.count, scenes: comp.scenes.count))
    }

    public func deleteSelectedLayer() {
        guard comp.layers.count > 1, comp.layers.indices.contains(sel.l) else { return }
        let id = comp.layers[sel.l].id
        comp.layers.remove(at: sel.l)
        engine.renderer?.forget(layerID: id)
        sel.l = max(0, min(sel.l, comp.layers.count - 1))
    }

    public func load(_ clip: Clip) {
        guard comp.layers.indices.contains(sel.l) else { return }
        comp.layers[sel.l].clips[sel.c] = clip
        tab = .clip
        engine.requestThumbnail(clip.id)
        if library == .sources || library == .presets { library = nil }   // the source is in its slot: the list closes
    }

    public func clearSelectedSlot() {
        guard selectedClip != nil else { return }
        if comp.layers[sel.l].active == sel.c { comp.layers[sel.l].active = -1 }
        comp.layers[sel.l].clips[sel.c] = nil
    }

    public func duplicateSelected() {
        guard let c = selectedClip else { return }
        guard let j = comp.layers[sel.l].clips.indices.first(where: { $0 > sel.c && comp.layers[sel.l].clips[$0] == nil }) else {
            flash("No empty slot to the right"); return
        }
        let d = c.duplicated()
        comp.layers[sel.l].clips[j] = d
        engine.requestThumbnail(d.id)
    }

    /// "Audio from" of the layer a parameter belongs to (0 = the main input; master effects always use it).
    public func audioFrom(_ o: ParamOwner) -> Int {
        let l: Int?
        switch o {
        case .clip(let a, _), .node(let a, _, _): l = a
        case .fx(.clip(let a, _), _), .fx(.layer(let a), _): l = a
        case .fx(.master, _): l = nil
        }
        guard let l, comp.layers.indices.contains(l) else { return 0 }
        return comp.layers[l].audioFrom
    }

    // MARK: - motion paths

    public func updateMotion(_ r: SlotRef, _ change: (inout MotionPath) -> Void) {
        guard comp.layers.indices.contains(r.l), comp.layers[r.l].clips.indices.contains(r.c), var clip = comp.layers[r.l].clips[r.c] else { return }
        var mp = clip.motion ?? .starter
        change(&mp)
        clip.motion = mp
        comp.layers[r.l].clips[r.c] = clip
    }
    public func removeMotion(_ r: SlotRef) {
        guard comp.layers.indices.contains(r.l), comp.layers[r.l].clips.indices.contains(r.c), comp.layers[r.l].clips[r.c] != nil else { return }
        comp.layers[r.l].clips[r.c]?.motion = nil
    }

    // MARK: - LFOs

    public func updateLFO(_ i: Int, _ change: (inout LFODef) -> Void) {
        guard comp.lfos.indices.contains(i) else { return }
        change(&comp.lfos[i])
    }
    /// ↻: every LFO starts its cycle (and its count) again now.
    public func restartLFOs() { engine.lfoEngine.restart(onLaunch: false, defs: comp.lfos) }

    /// Copies the file into the media library off the main thread (a long video can take seconds), then loads it into
    /// the slot that was selected when the import started. `removeAfter`: delete `url` once copied (a temporary file).
    public func importMedia(_ url: URL, name display: String? = nil, removeAfter: Bool = false) {
        let target = sel, title = (display ?? url.deletingPathExtension().lastPathComponent).prefix(24).description
        flash("Importing “\(title)”…")
        Task.detached(priority: .userInitiated) {
            let name = try? MediaManager.importFile(url)
            if removeAfter { try? FileManager.default.removeItem(at: url) }
            await MainActor.run { [weak self] in
                guard let self else { return }
                guard let name else { self.flash("Couldn't import that file"); return }
                let keep = self.sel
                self.sel = target
                self.load(.media(file: name, name: title))
                if keep != target { self.sel = keep }
            }
        }
    }

    public func requestThumbnail(_ id: String) { if thumbs[id] == nil { engine.requestThumbnail(id) } }

    // MARK: - effects

    public var effectTarget: (owner: FXOwner, label: String)? {
        let l = sel.l, c = sel.c
        switch tab {
        case .master: return (owner: FXOwner.master, label: "Master")
        case .layer:
            guard let L = selectedLayer else { return nil }
            return (owner: FXOwner.layer(l), label: "Layer ‘\(L.name)’")
        default:
            if let clip = selectedClip { return (owner: FXOwner.clip(l, c), label: "Clip ‘\(clip.name)’") }
            guard let L = selectedLayer else { return nil }
            return (owner: FXOwner.layer(l), label: "Layer ‘\(L.name)’")
        }
    }

    public func fxList(_ o: FXOwner) -> [EffectInstance] {
        switch o {
        case .master: return comp.master.fx
        case .layer(let l): return comp.layers.indices.contains(l) ? comp.layers[l].fx : []
        case .clip(let l, let c): return clip(l, c)?.fx ?? []
        }
    }

    func setFXList(_ o: FXOwner, _ list: [EffectInstance]) {
        switch o {
        case .master: comp.master.fx = list
        case .layer(let l): if comp.layers.indices.contains(l) { comp.layers[l].fx = list }
        case .clip(let l, let c): if clip(l, c) != nil { comp.layers[l].clips[c]!.fx = list }
        }
    }

    public func addEffect(_ type: String) {
        guard let t = effectTarget else { flash("Select a clip or layer first"); return }
        var list = fxList(t.owner)
        list.append(EffectInstance(type: type))
        setFXList(t.owner, list)
        flash("\(Library.fx(type)?.name ?? type) → \(t.label)")
    }

    public func removeEffect(_ o: FXOwner, _ i: Int) {
        var list = fxList(o); guard list.indices.contains(i) else { return }
        list.remove(at: i); setFXList(o, list)
    }

    public func moveEffect(_ o: FXOwner, _ i: Int, by d: Int) {
        var list = fxList(o); let j = i + d
        guard list.indices.contains(i), list.indices.contains(j) else { return }
        list.swapAt(i, j); setFXList(o, list)
    }

    public func toggleEffect(_ o: FXOwner, _ i: Int) {
        var list = fxList(o); guard list.indices.contains(i) else { return }
        list[i].on.toggle(); setFXList(o, list)
    }

    // MARK: - parameters & modulation

    func paramsAndMods(_ o: ParamOwner) -> (params: [String: Float], mods: [String: Modulation])? {
        switch o {
        case .clip(let l, let c):
            guard let cl = clip(l, c) else { return nil }
            return (params: cl.params, mods: cl.mods)
        case .fx(let owner, let i):
            let list = fxList(owner)
            guard list.indices.contains(i) else { return nil }
            return (params: list[i].params, mods: list[i].mods)
        case .node(let l, let c, let id):
            guard let n = clip(l, c)?.patch?.node(id) else { return nil }
            return (params: n.params, mods: n.mods)
        }
    }

    func mutate(_ o: ParamOwner, _ body: (inout [String: Float], inout [String: Modulation]) -> Void) {
        switch o {
        case .clip(let l, let c):
            guard var cl = clip(l, c) else { return }
            body(&cl.params, &cl.mods)
            comp.layers[l].clips[c] = cl
        case .fx(let owner, let i):
            var list = fxList(owner); guard list.indices.contains(i) else { return }
            var f = list[i]
            body(&f.params, &f.mods)
            list[i] = f
            setFXList(owner, list)
        case .node(let l, let c, let id):
            guard var cl = clip(l, c), var g = cl.patch, let k = g.nodes.firstIndex(where: { $0.id == id }) else { return }
            var n = g.nodes[k]
            body(&n.params, &n.mods)
            g.nodes[k] = n
            cl.patch = g
            comp.layers[l].clips[c] = cl
        }
    }

    public func param(_ o: ParamOwner, _ d: ParamDef) -> Binding<Float> {
        Binding(get: { [weak self] in self?.paramsAndMods(o)?.params[d.name] ?? d.def },
                set: { [weak self] v in self?.mutate(o) { p, _ in p[d.name] = v } })
    }

    public func modulation(_ o: ParamOwner, _ name: String) -> Modulation? { paramsAndMods(o)?.mods[name] }

    /// ~ button: none → built-in sources → synth signals (while Vektur Spectra is on) → the set's custom modifiers → none.
    public func cycleModulation(_ o: ParamOwner, _ name: String) {
        let ids = comp.modifiers.map(\.id)
        let syn = (anySynthOn ? VisualLink.synthSignals.map(\.key) : []) + (comp.drums.on ? VisualLink.drumSignals.map(\.key) : [])
        mutate(o) { _, m in
            let cur = m[name] ?? Modulation(src: .none, amt: 0.5)
            var cycle: [Modulation] = ModSource.builtIns.map { Modulation(src: $0, amt: cur.amt) }
            cycle += syn.map { Modulation(src: .synth, amt: cur.amt, mod: $0) }
            cycle += ids.map { Modulation(src: .custom, amt: cur.amt, mod: $0) }
            let keyed = cur.src == .custom || cur.src == .synth
            let i = cycle.firstIndex { $0.src == cur.src && (!keyed || $0.mod == cur.mod) } ?? 0
            let next = cycle[(i + 1) % cycle.count]
            if next.src == .none { m[name] = nil } else { m[name] = next }
        }
    }

    /// Pick one source for a parameter (the ~ menu). Keeps its amount; `.none` removes the modulation.
    public func setModulation(_ o: ParamOwner, _ name: String, src: ModSource, mod: String? = nil) {
        mutate(o) { _, m in
            let amt = m[name]?.amt ?? 0.5
            m[name] = src == .none ? nil : Modulation(src: src, amt: amt, mod: mod)
        }
    }
    /// Full name of a source, for VoiceOver and menus.
    public func modSourceName(_ m: Modulation?) -> String {
        guard let m, m.src != .none else { return "None" }
        if m.src == .custom { return comp.modifiers.first { $0.id == m.mod }?.name ?? "Modifier" }
        if m.src == .synth { return (VisualLink.synthSignals + VisualLink.drumSignals).first { $0.key == m.mod }?.name ?? "Synth" }
        return ModSourceMenu.audioNames[m.src] ?? m.src.label
    }

    /// Short label for the ~ button.
    public func modLabel(_ m: Modulation?) -> String {
        guard let m, m.src != .none else { return "~" }
        if m.src == .custom { return comp.modifiers.first { $0.id == m.mod }.map { String($0.name.prefix(6)).uppercased() } ?? "MOD?" }
        if m.src == .synth { return (VisualLink.synthSignals + VisualLink.drumSignals).first { $0.key == m.mod }?.short ?? "SYN?" }
        return m.src.label
    }

    public func modAmount(_ o: ParamOwner, _ name: String) -> Binding<Float> {
        Binding(get: { [weak self] in self?.paramsAndMods(o)?.mods[name]?.amt ?? 0.5 },
                set: { [weak self] v in self?.mutate(o) { _, m in m[name]?.amt = v } })
    }

    public func clipSpeed(_ l: Int, _ c: Int) -> Binding<Float> {
        Binding(get: { [weak self] in self?.clip(l, c)?.speed ?? 1 },
                set: { [weak self] v in guard let self, self.clip(l, c) != nil else { return }; self.comp.layers[l].clips[c]!.speed = v })
    }

    public func layerOpacity(_ l: Int) -> Binding<Float> {
        Binding(get: { [weak self] in guard let self, self.comp.layers.indices.contains(l) else { return 0 }; return self.comp.layers[l].opacity },
                set: { [weak self] v in guard let self, self.comp.layers.indices.contains(l) else { return }; self.comp.layers[l].opacity = v })
    }

    public func paramPath(_ o: ParamOwner, _ name: String) -> String {
        switch o {
        case .clip(let l, let c): return "L\(l).C\(c).p.\(name)"
        case .fx(let owner, let i): return "\(owner.pathPrefix()).fx\(i).\(name)"
        case .node(let l, let c, let id): return "L\(l).C\(c).n.\(id).\(name)"
        }
    }

    /// Every modulation in the set, for the Audio React overview.
    public var allModulations: [String] {
        var rows: [String] = []
        func walk(_ mods: [String: Modulation], _ label: String) {
            for (k, m) in mods.sorted(by: { $0.key < $1.key }) { rows.append("\(label) · \(k) ← \(modLabel(m)) \(Int(m.amt * 100))%") }
        }
        for L in comp.layers {
            for c in L.clips.compactMap({ $0 }) {
                walk(c.mods, c.name)
                for f in c.fx { walk(f.mods, "\(c.name) › \(Library.fx(f.type)?.name ?? f.type)") }
            }
            for f in L.fx { walk(f.mods, "\(L.name) › \(Library.fx(f.type)?.name ?? f.type)") }
        }
        for f in comp.master.fx { walk(f.mods, "Master › \(Library.fx(f.type)?.name ?? f.type)") }
        return rows
    }

    // MARK: - MIDI / OSC / keyboard control paths (same strings as the web build)

    /// `synthPlayed`: the CoreMIDI thread already gave this message to the synth (the standalone fast path), so it is
    /// only here for MIDI Learn and mappings.
    /// `time`: when the message arrived (systemUptime seconds), if known — MIDI clock uses it for a steadier tempo.
    public func handleMIDI(status: UInt8, data1: UInt8, data2: UInt8, synthPlayed: Bool = false, time: Double? = nil) {
        if status >= 0xF0 {
            if let t = time { engine.midiClock.receive(status: status, data1: data1, data2: data2, time: t) }
            else { engine.midiClock.receive(status: status, data1: data1, data2: data2) }
            return
        }
        let type = status & 0xF0, ch = status & 0x0F
        if performMIDI(status, data1, data2) { return }   // the perform channel: punch-ins and touch strips
        // Vektur Spectra: notes on its channel play the synth (not clips) while it is on; bend, mod wheel, sustain and
        // all-notes-off reach it too and still pass on to MIDI Learn. (The plug-in does this on its render thread; the
        // standalone app's hardware MIDI does it on the CoreMIDI thread — see MIDIInput's fast path.)
        if mode == .standalone && !synthPlayed && (anySynthOn || comp.drums.on) {
            if spectra.wantsNote(status) {   // a synth's channel, or the drum channel (Vektur Pulse)
                if comp.drums.on && drumChannelTakes(status) { spectra.midi(status, data1, data2) } else { _ = synthsMIDI(status, data1, data2) }
                return
            }
            if type == 0xE0 || (type == 0xB0 && [1, 64, 120, 123].contains(data1)) { _ = synthsMIDI(status, data1, data2) }
        }
        var key: String?, value: Float = 0
        if type == 0xB0 { key = "cc:\(ch):\(data1)"; value = Float(data2) / 127 }
        else if type == 0x90 && data2 > 0 { key = "note:\(ch):\(data1)"; value = 1 }
        else if type == 0xC0 { key = "pc:\(ch)"; value = Float(data1) }
        guard let k = key else { return }
        if midiLearn, let p = learnPath {
            prefs.midiMap[k] = p; learnPath = nil; flash("\(k) → \(p)"); return
        }
        if let p = prefs.midiMap[k] { applyPath(p, value) }
    }

    public func beginLearn(_ path: String) { learnPath = path; flash("Move a MIDI control to map") }

    /// MIDI trigger template (same map as the web build). Channels are 1-based in the text, 0-based in the keys.
    public static let midiTemplateText = "Ch 1 notes 36–67 (C1–G3) → Scenes 1–32 · Ch 2–16 notes 36–67 → Layer 1–15 clips 1–32, note 35 stops that layer · Ch 1 Program Change → scene · Ch 1 CC 20–27 layer 1–8 opacity, 28 crossfader, 29 master, 30 master speed, 31 hue, 102–109 layer speed, 110 saturation, 111 scenes ▶/■, 112 track ▶/❚❚, 70–85 macros 1–16."
    public static func midiTemplateMap() -> [String: String] {
        var m: [String: String] = [:]
        for c in 0..<32 { m["note:0:\(36 + c)"] = "scene:\(c)" }
        for l in 0..<15 {
            for c in 0..<32 { m["note:\(l + 1):\(36 + c)"] = "trig:\(l):\(c)" }
            m["note:\(l + 1):35"] = "stop:\(l)"
        }
        for l in 0..<8 {
            m["cc:0:\(20 + l)"] = "L\(l).opacity"
            m["cc:0:\(102 + l)"] = "L\(l).speed"
        }
        m["pc:0"] = "scene:pc"
        for (k, v) in [("cc:0:28", "xf"), ("cc:0:29", "master.opacity"), ("cc:0:30", "master.speed"), ("cc:0:31", "master.hue"),
                       ("cc:0:110", "master.sat"), ("cc:0:111", "seq.play"), ("cc:0:112", "track.play")] { m[k] = v }
        for i in 0..<16 { m["cc:0:\(70 + i)"] = "macro:\(i)" }
        return m
    }
    public func applyMidiTemplate() {
        prefs.midiMap.merge(VJStore.midiTemplateMap()) { _, new in new }
        flash("MIDI trigger template loaded")
    }

    /// Sets a parameter from a normalised 0…1 value (MIDI, OSC).
    public func applyPath(_ path: String, _ v: Float) {
        let parts = path.split(separator: ":").map(String.init)
        if parts.count == 3, parts[0] == "trig", let l = Int(parts[1]), let c = Int(parts[2]) { trigger(l, c); return }
        if path == "scene:pc" { sceneTapped(Int(v.rounded())); return }
        if parts.count == 2, parts[0] == "scene", let c = Int(parts[1]) { sceneTapped(c); return }
        if parts.count == 2, parts[0] == "stop", let l = Int(parts[1]) { stopLayer(l); return }
        if parts.count == 2, parts[0] == "macro", let i = Int(parts[1]) { setMacro(i, v); return }
        if path.hasPrefix("synth:") { setSynthNorm(String(path.dropFirst(6)), v, synth: 0); return }
        if path.hasPrefix("synth2:") || path.hasPrefix("synth3:") { setSynthNorm(String(path.dropFirst(7)), v, synth: path.hasPrefix("synth2:") ? 1 : 2); return }
        if path.hasPrefix("drums:") { setDrumNorm(String(path.dropFirst(6)), v); return }
        if path == "seq.play" { if v > 0.5 { seqToggle() }; return }
        if path == "seq.loop" { if v > 0.5 { toggleSeqLoop() }; return }
        if path == "track.play" { if v > 0.5 { trackToggle() }; return }
        func scaled(_ lo: Float, _ hi: Float) -> Float { lo + min(max(v, 0), 1) * (hi - lo) }
        switch path {
        case "xf": comp.xf = scaled(0, 1); return
        case "bpm": comp.bpm = (scaled(60, 200) * 10).rounded() / 10; return
        case "master.opacity": comp.master.opacity = scaled(0, 1); return
        case "master.speed": comp.master.speed = scaled(0, 4); return
        case "master.hue": comp.master.hue = scaled(0, 1); return
        case "master.sat": comp.master.sat = scaled(0, 2); return
        default: break
        }
        let seg = path.split(separator: ".").map(String.init)
        guard let first = seg.first else { return }
        if first.hasPrefix("L"), let l = Int(first.dropFirst()), comp.layers.indices.contains(l) {
            if seg.count == 2, seg[1] == "opacity" { comp.layers[l].opacity = scaled(0, 1); return }
            if seg.count == 2, seg[1] == "speed" { comp.layers[l].speed = scaled(0, 4); return }
            if seg.count == 2, seg[1] == "fxon" { for i in comp.layers[l].fx.indices { comp.layers[l].fx[i].on = v > 0.5 }; return }
            if seg.count >= 5, seg[1].hasPrefix("C"), let c = Int(seg[1].dropFirst()), seg[2] == "n", let n = clip(l, c)?.patch?.node(seg[3]) {
                let name = seg[4...].joined(separator: ".")
                if let d = n.paramDefs.first(where: { $0.name == name }) { mutate(.node(l, c, n.id)) { p, _ in p[name] = scaled(d.min, d.max) } }
                return
            }
            if seg.count >= 3, seg[1].hasPrefix("C"), let c = Int(seg[1].dropFirst()), let cl = clip(l, c) {
                if seg[2] == "speed" { comp.layers[l].clips[c]!.speed = scaled(-4, 4); return }
                if seg[2] == "p", seg.count >= 4 {
                    let name = seg[3...].joined(separator: ".")
                    if let d = cl.paramDefs.first(where: { $0.name == name }) { mutate(.clip(l, c)) { p, _ in p[name] = scaled(d.min, d.max) } }
                    return
                }
                if seg[2].hasPrefix("fx"), let i = Int(seg[2].dropFirst(2)), seg.count >= 4 {
                    setFXParam(.clip(l, c), i, seg[3...].joined(separator: "."), v); return
                }
            }
            if seg.count >= 3, seg[1].hasPrefix("fx"), let i = Int(seg[1].dropFirst(2)) {
                setFXParam(.layer(l), i, seg[2...].joined(separator: "."), v); return
            }
        }
        if first == "M", seg.count >= 3, seg[1].hasPrefix("fx"), let i = Int(seg[1].dropFirst(2)) {
            setFXParam(.master, i, seg[2...].joined(separator: "."), v)
        }
    }

    private func setFXParam(_ o: FXOwner, _ i: Int, _ name: String, _ v: Float) {
        let list = fxList(o)
        guard list.indices.contains(i), let d = Library.fx(list[i].type)?.params.first(where: { $0.name == name }) else { return }
        mutate(.fx(o, i)) { p, _ in p[name] = d.min + min(max(v, 0), 1) * (d.max - d.min) }
    }

    // MARK: - files

    static var autosaveURL: URL? { AppGroup.compositions?.appendingPathComponent("current-app.vectavj.json") }
    static var safeStartBackupURL: URL? { AppGroup.compositions?.appendingPathComponent("before-safe-start.vectavj.json") }
    static let launchingKey = "vectavj.launching"
    /// The app has been running normally for a few seconds (or went to the background): the next launch is a normal one.
    public func launchSucceeded() {
        guard mode == .standalone, !VJStore.uiTesting else { return }
        (UserDefaults(suiteName: AppGroup.identifier) ?? .standard).set(false, forKey: VJStore.launchingKey)
    }
    /// After a safe start: bring back the set that was open before.
    public func restoreSafeStartSet() {
        defer { safeStartBackup = nil }
        guard let u = safeStartBackup, let d = try? Data(contentsOf: u), let c = Composition.decode(d) else { flash("The earlier set couldn't be read"); return }
        replaceComposition(c)
        flash("Earlier set restored")
    }

    /// The set encoded now, cancelling a pending debounced save (the plug-in calls this when the host saves its
    /// project, so an edit made just before saving is never lost).
    public func flushState() -> Data {
        saveWork?.cancel(); saveWork = nil
        let data = comp.encoded()
        onStateChange?(data)
        return data
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let data = self.comp.encoded()
            if self.mode == .standalone, !VJStore.uiTesting, let url = VJStore.autosaveURL { try? data.write(to: url, options: .atomic) }
            self.onStateChange?(data)
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
    }

    public func exportURL() -> URL? {
        let safe = comp.name.replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "_", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).vectavj.json")
        do { try comp.encoded().write(to: url, options: .atomic); return url } catch { return nil }
    }

    public func importComposition(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url), let c = Composition.decode(d) else { flash("Not a Vektur VJ composition"); return }
        replaceComposition(c)
        flash("Composition loaded")
    }

    public func replaceComposition(_ c: Composition) {
        for L in comp.layers { engine.renderer?.forget(layerID: L.id) }
        seqStop()
        comp = c
        thumbs.removeAll()
        sel = SlotRef(l: 0, c: 0)
        seqScene = 0
        refreshShaders()
        syncSynth()      // also covers the plug-in restoring a host project (restoreState → here)
        syncDrums()
    }

    public func newComposition() { replaceComposition(.empty()) }
    public func loadDemo() { replaceComposition(Library.demoComposition()) }

    /// Plug-in: state restored from the host project.
    public func restoreState(_ data: Data) {
        if let c = Composition.decode(data) { replaceComposition(c) }
    }

    // MARK: - prefs

    private func savePrefs() {
        let defaults = UserDefaults(suiteName: AppGroup.identifier) ?? .standard
        if let d = try? JSONEncoder().encode(prefs) { defaults.set(d, forKey: prefsKey) }
    }

    private func prefsChanged(_ old: Prefs) {
        if prefs.outputRes != old.outputRes { applyOutputResolution() }
        if prefs.gain != old.gain { engine.audio.setGain(prefs.gain) }
        if prefs.sensitivity != old.sensitivity { engine.audio.setSensitivity(prefs.sensitivity) }
        if prefs.audioInput != old.audioInput { onAudioInputChange?(prefs.audioInput) }
        if prefs.hearDemo != old.hearDemo { onDemoMonitorChange?(prefs.hearDemo) }
        if prefs.oscEnabled != old.oscEnabled || prefs.oscPort != old.oscPort { onOSCChange?(prefs.oscEnabled, prefs.oscPort) }
        if prefs.sampleRate != old.sampleRate || prefs.latency != old.latency || prefs.batterySaver != old.batterySaver { onAudioEngineSettings?() }
        if prefs.batterySaver != old.batterySaver { engine.setBatterySaver(prefs.batterySaver) }
        if prefs.noSleep != old.noSleep || prefs.backgroundAudio != old.backgroundAudio || prefs.midiInput != old.midiInput { onSystemSettings?() }
        if !prefs.midiLearnEnabled && midiLearn { midiLearn = false; learnPath = nil }
    }

    private func applyOutputResolution() {
        let parts = prefs.outputRes.split(separator: "x").compactMap { Int($0) }
        if parts.count == 2 { engine.setOutputSize(parts[0], parts[1]) }
    }

    public func flash(_ s: String) {
        toast = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in if self?.toast == s { self?.toast = nil } }
    }

    /// Plug-in / app: connect an audio feed. The engine starts drawing as soon as a view appears.
    public func connect(feed: AudioFeed) {
        engine.audio.feed = feed
        if case .pluginKernel(let k) = feed {
            engine.pluginKernel = k; engine.audio.publishToBridge = true
            spectra = SpectraEngine(kernel: k); appliedSynth = nil; appliedDrums = nil   // the plug-in's synth lives in its realtime kernel
            syncSynth(); syncDrums()
            if pluginRecorder == nil { installPluginRecorder(kernel: k) }
        }
        engine.audio.setGain(prefs.gain)
        engine.audio.setSensitivity(prefs.sensitivity)
    }

    public func setSampleRate(_ sr: Double) { engine.audio.setSampleRate(sr) }

    /// Picks an audio input. "Audio file" first asks for the file.
    public func chooseInput(_ c: AudioInputChoice) {
        if c == .file { pickAudioFile = true }
        else if c == .track && !track.loaded { pickTrackFile = true }
        else { prefs.audioInput = c }
    }

    /// Standalone: switch the analysis feed between the app's own audio and the plug-in bridge.
    public func useBridgeFeed(_ on: Bool, ring: AudioRing) {
        engine.audio.feed = on ? .bridge : .ring(ring)
    }
}


/// MIDI-learn / macro-learn state, published on its own (see `VJStore.learn`).
public final class LearnState: ObservableObject {
    @Published public var midiLearn = false
    @Published public var learnPath: String?
    @Published public var macroLearn: Int?
    /// Whether a control at `path` shows the dashed "learn" ring.
    public func marks(_ path: String?) -> Bool {
        (midiLearn && learnPath != nil && learnPath == path) || (macroLearn != nil && path != nil && !(path?.hasPrefix("macro:") ?? true))
    }
}
