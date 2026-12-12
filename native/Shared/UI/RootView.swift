import SwiftUI
import UniformTypeIdentifiers

/// The whole Vektur VJ interface. Used by the standalone app and the AUv3 plug-in view.
/// Adapts to iPad mini, 11″ and 13″ screens, both orientations, Split View and Stage Manager.
public struct RootView: View {
    @ObservedObject var store: VJStore
    @FocusState private var keyboardFocus: Bool
    @State private var launchSeconds: Double?
    @State private var renameText = ""

    public init(store: VJStore) { self.store = store }

    public var body: some View {
        GeometryReader { geo in
            // Zoom: the interface is laid out on a canvas 1/z the size of the window and drawn at z, so nothing is
            // dropped when the window is small (a plug-in window, Split View, Stage Manager) and 50 % shows twice the room.
            let z = VJMetrics.zoom(user: store.prefs.uiZoom, for: geo.size)
            let inner = CGSize(width: geo.size.width / z, height: geo.size.height / z)
            let m = metrics(for: inner)
            ZStack(alignment: .topLeading) {
                store.theme.bg
                if m.portrait { portrait(m) } else { landscape(m) }
                if store.library != nil && !m.dockLibrary {
                    LibraryPanel()
                        .frame(width: min(m.libraryW, geo.size.width * 0.8))
                        .frame(maxHeight: .infinity)
                        .padding(.leading, m.railW + 2)
                        .padding(.top, m.topH + 2)
                        .background(ZStack(alignment: .leading) { Rectangle().fill(Color.black.opacity(0.25)).padding(.trailing, -6); Rectangle().fill(Color.black) }.padding(.leading, m.railW + 2).padding(.top, m.topH + 2))
                        .transition(.move(edge: .leading))
                }
                if let t = store.toast {
                    Text(t).font(.system(size: m.s(14), weight: .bold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .foregroundStyle(store.theme.accentText)
                        .background(RoundedRectangle(cornerRadius: 8).fill(store.theme.accent))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 24)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: inner.width, height: inner.height, alignment: .topLeading)
            .scaleEffect(z, anchor: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .environment(\.vjMetrics, m)
            .environment(\.vjZoom, z)
            .animation(.easeOut(duration: 0.18), value: store.library)
        }
        // the layout runs to the bottom edge of the screen (under the home indicator): the inspector's cards keep
        // their height and reach the bottom, and the clip grid above gets the room that was left empty
        .ignoresSafeArea(.container, edges: .bottom)
        .background(store.theme.bg.ignoresSafeArea())
        .overlay { if store.showWelcome || store.tourStep != nil { WelcomeTourOverlay() } }
        .sheet(isPresented: $store.showDice) {
            DicePanel().environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(isPresented: $store.showGenerate) {
            GeneratePanel().environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(isPresented: $store.showAbout) {
            NavigationStack { AboutView() }.environmentObject(store).environment(\.vjTheme, store.theme)
        }
        .overlay { if store.showSynth { FloatingSynth().environmentObject(store).environment(\.vjTheme, store.theme) } }
        .overlay { if store.showDrums { FloatingDrums().environmentObject(store).environment(\.vjTheme, store.theme) } }
        .overlay { if store.floatingOutput { FloatingOutput().environmentObject(store).environment(\.vjTheme, store.theme) } }
        .environment(\.vjTheme, store.theme)
        .environmentObject(store)
        .environment(\.vjStoreRef, WeakStore(store: store))
        .preferredColorScheme(store.theme.isLight ? .light : .dark)
        .tint(store.theme.accent)
        .fileImporter(isPresented: $store.pickAudioFile, allowedContentTypes: [.audio], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.onAudioFile?(u) }
        }
        .background(
            Color.clear.fileImporter(isPresented: $store.pickTrackFile, allowedContentTypes: [.audio, .mpeg4Movie, .quickTimeMovie, .movie], allowsMultipleSelection: false) { r in
                if case .success(let urls) = r, let u = urls.first { store.onTrackFile?(u) }
            }
        )
        .background(
            Color.clear.fileImporter(isPresented: $store.pickShaderFile, allowedContentTypes: ISFFileTypes.all, allowsMultipleSelection: true) { r in
                if case .success(let urls) = r { for u in urls { store.importShader(u) } }
            }
        )
        // Code Lab, modifier editor and patch editor open docked (half height) so the output and clip grid stay
        // usable while you edit; drag them up for full screen.


        .sheet(item: $store.shaderEditor) { t in
            CodeLabView(target: t).environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.fraction(0.55), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.55)))
        }
        .sheet(isPresented: Binding(get: { store.modifierEditor != nil }, set: { if !$0 { store.modifierEditor = nil } })) {
            ModifierEditorView().environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.fraction(0.6), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.6)))
        }
        .sheet(isPresented: Binding(get: { store.patchEditor != nil }, set: { if !$0 { store.patchEditor = nil } })) {
            PatchEditorView().environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.fraction(0.6), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.6)))
        }
        .background(
            Color.clear.fileImporter(isPresented: $store.pickBankFiles, allowedContentTypes: MediaKinds.importTypes, allowsMultipleSelection: true) { r in
                if case .success(let urls) = r { store.importIntoBank(urls) }
            }
        )
        .background(
            // Fonts for text clips (a separate view: one file importer per view)
            Color.clear.fileImporter(isPresented: $store.pickFontFile,
                                     allowedContentTypes: [.font] + ["ttf", "otf", "woff", "woff2"].compactMap { UTType(filenameExtension: $0) },
                                     allowsMultipleSelection: false) { r in
                if case .success(let urls) = r, let u = urls.first { store.importFont(u) }
            }
        )
        .onOpenURL { store.openIncoming($0) }
        .modifier(SafeStartAlert(store: store))
        .alert(store.renameRequest?.title ?? "", isPresented: Binding(get: { store.renameRequest != nil }, set: { if !$0 { store.renameRequest = nil } })) {
            TextField("Name", text: $renameText)
            Button("OK") { if let r = store.renameRequest { r.apply(renameText) }; store.renameRequest = nil }
            Button("Cancel", role: .cancel) { store.renameRequest = nil }
        }
        .onChange(of: store.renameRequest?.id) { _, _ in renameText = store.renameRequest?.text ?? "" }
        .confirmationDialog(store.bankPicker?.title ?? "", isPresented: Binding(get: { store.bankPicker != nil }, set: { if !$0 { store.bankPicker = nil } }), titleVisibility: .visible) {
            if let req = store.bankPicker {
                ForEach(store.userBanks) { b in Button(b.name) { req.pick(b.id); store.bankPicker = nil } }
                Button("+ New bank") { let b = store.newBank("My bank"); req.pick(b.id); store.bankPicker = nil }
                Button("Cancel", role: .cancel) { store.bankPicker = nil }
            }
        }
        .sheet(isPresented: $store.showTriggers) {
            ClipTriggersSheet().environmentObject(store).environment(\.vjTheme, store.theme)
        }
        .sheet(isPresented: $store.showExport) {
            ExportSheet().environmentObject(store).environment(\.vjTheme, store.theme)
        }
        .sheet(item: Binding(get: { store.recordedURL.map(RecordingItem.init) }, set: { store.recordedURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(isPresented: $store.trackSheet) {
            TrackSheet().environmentObject(store).environment(\.vjTheme, store.theme)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $store.showSettings) {
            SettingsView().environmentObject(store).environment(\.vjTheme, store.theme)
        }
        .modifier(PhotosImport(store: store))
        .focusable()
        .focused($keyboardFocus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { handleKey($0, down: true) }
        .onKeyPress(phases: .up) { handleKey($0, down: false) }
        .overlay(alignment: .topLeading) {
            // UI tests read the in-app launch time (process start → first appearance) from this invisible marker
            if VJStore.uiTesting, let t = launchSeconds {
                Color.clear.frame(width: 1, height: 1)
                    .accessibilityElement().accessibilityIdentifier("vj-launch-seconds").accessibilityLabel(String(format: "%.3f", t))
                    .accessibilityValue(LaunchClock.summary)
            }
        }
        .onAppear {
            if launchSeconds == nil { launchSeconds = LaunchClock.secondsSinceProcessStart() }
            store.engine.start(); keyboardFocus = true
            // welcome screen at launch (standalone app; Settings → Welcome & tour switches it off)
            // only once per launch: the view can appear again (resizing, zoom), which must not bring back a skipped welcome
            if VJStore.uiTesting { store.welcomeOffered = true }
            if !store.welcomeOffered {
                store.welcomeOffered = true
                if store.mode == .standalone && store.prefs.tourAtLaunch && store.tourStep == nil { store.showWelcome = true }
            }
        }
        // when typing ends, hand the keyboard back to the shortcuts
        .onChange(of: store.textFieldsFocused) { _, n in if n == 0 { keyboardFocus = true } }
    }

    private func metrics(for size: CGSize) -> VJMetrics {
        var m = VJMetrics()
        m.size = size
        m.scale = store.prefs.scale > 0 ? CGFloat(store.prefs.scale) : VJMetrics.autoScale(for: size)
        return m
    }

    private func landscape(_ m: VJMetrics) -> some View {
        VStack(spacing: 2) {
            TopBar().frame(height: m.topH)
            HStack(spacing: 2) {
                Rail().frame(width: m.railW)
                if m.dockLibrary && store.library != nil { LibraryPanel().frame(width: m.libraryW) }
                VStack(spacing: 2) {
                    ClipGrid()
                    Inspector().frame(height: m.inspectorH)
                }
                MonitorColumn(portrait: false).frame(width: m.monitorW)
            }
        }
    }

    private func portrait(_ m: VJMetrics) -> some View {
        let avail = m.size.width - m.railW - 2
        let monitorH = avail * 0.58 * 9 / 16 + m.s(16)
        return VStack(spacing: 2) {
            TopBar().frame(height: m.topH)
            HStack(spacing: 2) {
                Rail().frame(width: m.railW)
                VStack(spacing: 2) {
                    MonitorColumn(portrait: true).frame(height: monitorH)
                    ClipGrid()
                    Inspector().frame(height: m.inspectorH)
                }
            }
        }
    }

    // Hardware keyboard (Magic Keyboard / Smart Keyboard): same shortcuts as the web build.
    private func handleKey(_ press: KeyPress, down: Bool) -> KeyPress.Result {
        // typing in a text field: every key belongs to the field, none to the shortcuts
        if store.textFieldsFocused > 0 { return .ignored }
        let ch = press.characters.lowercased()
        if !down {
            if ch == "b" { store.pads.blackout = false; return .handled }
            if ch == "s" { store.pads.strobe = false; return .handled }
            return .ignored
        }
        if let n = Int(ch), (1...9).contains(n), n <= store.sceneCount { store.sceneTapped(n - 1); return .handled }
        switch press.key {
        case .space: store.tapTempo(); return .handled
        case .leftArrow: store.select(store.sel.l, max(0, store.sel.c - 1)); return .handled
        case .rightArrow: store.select(store.sel.l, min(store.sceneCount - 1, store.sel.c + 1)); return .handled
        case .upArrow: store.select(min(store.comp.layers.count - 1, store.sel.l + 1), store.sel.c); return .handled
        case .downArrow: store.select(max(0, store.sel.l - 1), store.sel.c); return .handled
        case .return: store.trigger(store.sel.l, store.sel.c); return .handled
        case .delete: store.clearSelectedSlot(); return .handled
        default: break
        }
        switch ch {
        case "f": store.pads.freeze.toggle(); return .handled
        case "p": store.seqToggle(); return .handled
        case "l": store.toggleSeqLoop(); return .handled
        case "t": store.trackToggle(); return .handled
        case "b": store.pads.blackout = true; return .handled
        case "s": store.pads.strobe = true; return .handled
        default: return .ignored
        }
    }
}

// MARK: - top bar

struct TopBar: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var renaming = false
    @State private var newName = ""

    var body: some View {
        HStack(spacing: m.s(8)) {
            DMTLogoButton(size: m.s(40)) { store.showAbout = true }
            Text("VEKTUR VJ").font(.system(size: m.s(17), weight: .bold)).kerning(3).foregroundStyle(theme.accent).fixedSize()
            if !m.narrow && m.size.width >= 1100 {
                Button { newName = store.comp.name; renaming = true } label: {
                    Text(store.comp.name).font(.system(size: m.s(13))).foregroundStyle(theme.muted).lineLimit(1)
                }.buttonStyle(.plain).frame(maxWidth: m.s(170), alignment: .leading)
            }
            Spacer(minLength: 4)
            SeqPlayButton()
            TempoControls()
            Spacer(minLength: 4)
            PanicButton()
            AudioChip()
            if store.mode == .plugin {
                Text("AUv3").font(.system(size: m.s(11), weight: .bold)).padding(.horizontal, 6).padding(.vertical, 3)
                    .foregroundStyle(theme.accentText).background(RoundedRectangle(cornerRadius: 3).fill(theme.accent2))
            }
            if store.onRecordToggle != nil {
                // Record the output with sound (standalone app)
                Button { store.onRecordToggle?() } label: {
                    Text(store.recording ? String(format: "■ %d:%02d", store.recordingSeconds / 60, store.recordingSeconds % 60) : "● REC")
                        .font(.system(size: m.s(13), weight: .bold, design: .monospaced))
                        .padding(.horizontal, m.s(10)).frame(minHeight: m.s(36))
                        .foregroundStyle(store.recording ? Color.white : theme.text)
                        .background(RoundedRectangle(cornerRadius: 5).fill(store.recording ? Color(red: 0.88, green: 0.15, blue: 0.23) : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(store.recording ? Color.clear : theme.line))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.recording ? "Stop recording" : "Record the output with sound")
            }
            if store.onExportVideo != nil && !store.recording {
                IconButton(system: "film.stack", label: "Export video (renders every frame at full quality)") { store.showExport = true }
            }
            IconButton(system: "gearshape", label: "Settings") { store.showSettings = true }
        }
        .padding(.horizontal, m.s(10))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.panel)
        .alert("Composition name", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { if !newName.isEmpty { store.comp.name = newName } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct TempoControls: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        HStack(spacing: m.s(5)) {
            if !(m.portrait && m.narrow) {
                SmallButton(title: "−", a11y: "Tempo down") { store.nudgeBPM(-1) }
            }
            Text(String(format: "%.1f", store.comp.bpm)).font(.system(size: m.s(20), weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.text).frame(minWidth: m.s(64))
            if !(m.portrait && m.narrow) {
                SmallButton(title: "+", a11y: "Tempo up") { store.nudgeBPM(1) }
            }
            SmallButton(title: "TAP") { store.tapTempo() }
            SmallButton(title: "SYNC · \(store.comp.sync.label)", on: store.comp.sync != .int) { store.cycleSync() }
            BeatDots(meters: store.meters)
        }
    }
}

struct BeatDots: View {
    @ObservedObject var meters: LiveMeters
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        let b = Int(meters.features.phase.rounded(.down)) % 4
        HStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { i in
                Circle().fill(i == ((b + 4) % 4) ? theme.accent : theme.line).frame(width: m.s(9), height: m.s(9))
            }
        }
        .accessibilityHidden(true)
    }
}

/// PANIC!: stops every note and sound at once and restarts the audio engine (left of the audio chip).
struct PanicButton: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var flashOn = false
    private let red = Color(red: 0.88, green: 0.15, blue: 0.23)
    var body: some View {
        Button {
            store.panic()
            flashOn = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { flashOn = false }
        } label: {
            Text("PANIC!")
                .font(.system(size: m.s(m.narrow ? 11 : 13), weight: .heavy, design: .monospaced)).kerning(0.5)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, m.s(m.narrow ? 7 : 10)).frame(minHeight: m.s(40))
                .foregroundStyle(flashOn ? Color.white : Color(red: 1, green: 0.35, blue: 0.37))
                .background(RoundedRectangle(cornerRadius: 4).fill(flashOn ? red : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(flashOn ? red : Color(red: 1, green: 0.35, blue: 0.37)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Panic")
        .accessibilityHint("Stops every note and sound, then restarts the audio")
    }
}

struct AudioChip: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        Button { store.tab = .audio } label: {
            HStack(spacing: 6) {
                LevelBar(meters: store.meters).frame(width: m.s(54), height: m.s(7))
                if !m.narrow && m.size.width >= 1000 {
                    Text(store.mode == .plugin ? "Host input" : store.prefs.audioInput.label.components(separatedBy: " (").first ?? "")
                        .font(.system(size: m.s(12))).foregroundStyle(theme.text).lineLimit(1)
                }
            }
            .padding(.horizontal, m.s(10)).frame(height: m.s(40))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Audio input")
    }
}

struct LevelBar: View {
    @ObservedObject var meters: LiveMeters
    @Environment(\.vjTheme) var theme
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.line)
                Capsule().fill(theme.accent2).frame(width: g.size.width * CGFloat(min(1, meters.features.level)))
            }
        }
    }
}

struct IconButton: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let system: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: m.s(17)))
                .frame(width: m.s(42), height: m.s(42))
                .foregroundStyle(theme.text)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - rail

struct Rail: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    private let items: [(LibrarySection, String, String)] = [
        (.sources, "play.rectangle", "Sources"), (.effects, "sparkles", "Effects"), (.banks, "tray.full", "Banks"),
        (.presets, "circle.hexagongrid", "Presets"), (.shaders, "chevron.left.forwardslash.chevron.right", "Code"), (.files, "doc", "Files"),
    ]
    var body: some View {
        // scrolls only when the window is too short for every button (the dice and zoom stay reachable)
        GeometryReader { g in
            ScrollView(.vertical, showsIndicators: false) { column.frame(minHeight: g.size.height) }
        }
        .background(theme.panel)
    }

    private var column: some View {
        VStack(spacing: m.s(6)) {
            ForEach(items, id: \.0) { sec, icon, title in
                Button { store.library = store.library == sec ? nil : sec } label: {
                    VStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: m.s(19)))
                        Text(title).font(.system(size: m.s(10)))
                    }
                    .frame(maxWidth: .infinity, minHeight: m.s(58))
                    .foregroundStyle(store.library == sec ? theme.accent : theme.muted)
                    .background(RoundedRectangle(cornerRadius: 6).fill(store.library == sec ? theme.panel2 : Color.clear))
                }
                .buttonStyle(.plain)
            }
            Button { store.showDrums.toggle() } label: {
                VStack(spacing: 3) {
                    Image(systemName: "square.grid.2x2").font(.system(size: m.s(19)))
                    Text("Drums").font(.system(size: m.s(10)))
                }
                .frame(maxWidth: .infinity, minHeight: m.s(58))
                .foregroundStyle(store.showDrums ? theme.accent : (store.comp.drums.on ? theme.accent2 : theme.muted))
                .background(RoundedRectangle(cornerRadius: 6).fill(store.showDrums ? theme.panel2 : Color.clear))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Drums")
            Button { store.showSynth.toggle() } label: {
                VStack(spacing: 3) {
                    Image(systemName: "pianokeys").font(.system(size: m.s(19)))
                    Text("Synth").font(.system(size: m.s(10)))
                }
                .frame(maxWidth: .infinity, minHeight: m.s(58))
                .foregroundStyle(store.showSynth ? theme.accent : (store.anySynthOn ? theme.accent2 : theme.muted))
                .background(RoundedRectangle(cornerRadius: 6).fill(store.showSynth ? theme.panel2 : Color.clear))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Synth")
            Spacer(minLength: m.s(6))
            Button { store.showDice = true } label: {
                VStack(spacing: 3) {
                    DiceCubeIcon(color: store.showDice ? theme.accent : theme.text, pips: theme.accent2).frame(width: m.s(26), height: m.s(26))
                    Text("Dice").font(.system(size: m.s(10)))
                }
                .frame(maxWidth: .infinity, minHeight: m.s(54))
                .foregroundStyle(store.showDice ? theme.accent : theme.muted)
                .background(RoundedRectangle(cornerRadius: 6).fill(store.showDice ? theme.panel2 : Color.clear))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Randomise")
            .accessibilityHint("Opens the dice window: randomise sources, effects, synth and drum presets, or patch nodes")
            ZoomDropUp()
        }
        .padding(.vertical, m.s(8)).padding(.horizontal, 4)
    }
}


/// A finished recording, offered to share or save (Photos, AirDrop, Files…).
private struct RecordingItem: Identifiable { let url: URL; var id: String { url.path } }

/// Seconds from the kernel starting this process to now: the honest in-app launch time (pre-main, app setup and the
/// first SwiftUI pass), independent of test-harness overhead.
public enum LaunchClock {
    /// Launch phases (name, seconds since process start), shown to the UI tests with the launch time.
    nonisolated(unsafe) static var marks: [(String, Double)] = []
    public static func mark(_ name: String) { if VJStore.uiTesting, let t = secondsSinceProcessStart() { marks.append((name, t)) } }
    static var summary: String { marks.map { "\($0.0) \(String(format: "%.2f", $0.1))" }.joined(separator: ", ") }
    static func secondsSinceProcessStart() -> Double? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return nil }
        let st = info.kp_proc.p_un.__p_starttime
        let start = Double(st.tv_sec) + Double(st.tv_usec) / 1e6
        return Date().timeIntervalSince1970 - start
    }
}


/// After a safe start (the last launch didn't finish): offers the earlier set back.
private struct SafeStartAlert: ViewModifier {
    @ObservedObject var store: VJStore
    func body(content: Content) -> some View {
        let shown = Binding<Bool>(get: { store.safeStartBackup != nil }, set: { if !$0 { store.safeStartBackup = nil } })
        return content.alert("Vektur VJ didn't finish starting last time", isPresented: shown) {
            Button("Restore my set") { store.restoreSafeStartSet() }
            Button("Keep the empty set", role: .cancel) { store.safeStartBackup = nil }
        } message: {
            Text("To be safe it opened with an empty set and no live input. Your last set was kept: restore it, or start fresh.")
        }
    }
}
