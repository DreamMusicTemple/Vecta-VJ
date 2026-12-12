import SwiftUI

struct SettingsView: View {
    @State private var showBluetooth = false
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    private let m = VJMetrics()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    NavigationLink { UserGuideView() } label: {
                        Label("User guide — how everything works", systemImage: "book")
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12)
                            .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                    .buttonStyle(.plain)

                    SectionLabel(text: "Colour scheme")
                    FlowChips {
                        ForEach(VJTheme.all) { t in
                            Chip(title: t.name, on: store.prefs.theme == t.id) { store.prefs.theme = t.id }
                                .accessibilityLabel("\(t.name) colour scheme")
                        }
                    }

                    SectionLabel(text: "Interface size")
                    FlowChips {
                        Chip(title: "Automatic", on: store.prefs.scale == 0) { store.prefs.scale = 0 }
                        Chip(title: "Compact (iPad mini)", on: store.prefs.scale == 0.88) { store.prefs.scale = 0.88 }
                        Chip(title: "Standard", on: store.prefs.scale == 1) { store.prefs.scale = 1 }
                        Chip(title: "Large (13″ / stage)", on: store.prefs.scale == 1.12) { store.prefs.scale = 1.12 }
                    }

                    SectionLabel(text: "Audio input")
                    if store.mode == .plugin {
                        Text("Running as an AUv3 plug-in: audio comes from the host track. Put Vektur VJ on a channel or send in AUM, Loopy Pro, Cubasis, Logic Pro for iPad or any AUv3 host — other AUv3 instruments and effects on that channel drive the visuals. Running instances also feed the standalone app (choose ‘Vektur VJ plug-in’ there).")
                            .font(.system(size: 13)).foregroundStyle(theme.muted)
                    } else {
                        FlowChips {
                            ForEach([AudioInputChoice.off, .demo, .mic, .file, .track, .bridge], id: \.self) { c in
                                Chip(title: c.label, on: store.prefs.audioInput == c) { store.chooseInput(c) }
                            }
                            Chip(title: "Hear demo beat", on: store.prefs.hearDemo) { store.prefs.hearDemo.toggle() }
                        }
                    }

                    SectionLabel(text: "Audio engine")
                    if store.mode == .plugin {
                        Text("In a plug-in host, the sample rate and buffer size (latency) are set by the host — change them in AUM, Loopy Pro, Cubasis or your DAW's audio settings.")
                            .font(.system(size: 13)).foregroundStyle(theme.muted)
                    } else {
                        Text("Sample rate").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.text)
                        FlowChips {
                            ForEach([44100.0, 48000.0, 96000.0], id: \.self) { r in
                                Chip(title: r == 44100 ? "44.1 kHz" : "\(Int(r / 1000)) kHz", on: store.prefs.sampleRate == r) { store.prefs.sampleRate = r }
                            }
                        }
                        Text("Latency").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.text)
                        FlowChips {
                            ForEach(AudioLatency.allCases, id: \.self) { l in
                                Chip(title: l.label, on: store.prefs.latency == l) { store.prefs.latency = l }
                                    .accessibilityHint(l.detail)
                            }
                        }
                        Text(store.prefs.latency.detail + ". " + (store.audioEngineInfo?() ?? ""))
                            .font(.system(size: 12)).foregroundStyle(theme.muted)
                        Text("The iPad may run at another rate or buffer (Bluetooth audio, some interfaces); everything follows what it actually grants. Changing the sample rate restarts the audio.")
                            .font(.system(size: 12)).foregroundStyle(theme.muted)
                    }

                    SectionLabel(text: "Power & background")
                    FlowChips {
                        Chip(title: "Battery Saving Mode", on: store.prefs.batterySaver) { store.prefs.batterySaver.toggle() }
                            .accessibilityHint("Visuals at 30 frames per second and longer audio buffers while only analysing")
                        if store.mode == .standalone {
                            Chip(title: "Don't Sleep Mode", on: store.prefs.noSleep) { store.prefs.noSleep.toggle() }
                                .accessibilityHint("Keeps the screen on while Vektur VJ is open")
                            Chip(title: "Background Audio", on: store.prefs.backgroundAudio) { store.prefs.backgroundAudio.toggle() }
                                .accessibilityHint("Keeps the synth, drums and audio input running in other apps")
                        }
                    }
                    Text(store.mode == .plugin
                         ? "Battery saving lowers the visuals to 30 fps. Sleep and background audio follow the host app."
                         : "Battery saving: visuals at 30 fps (monitors 15) and longer audio buffers while only analysing. Don't Sleep keeps the screen on. Background Audio keeps the synth, drums and input playing when you switch apps (off: audio pauses and resumes when you come back).")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)

                    SectionLabel(text: "Tempo sync")
                    FlowChips {
                        Chip(title: "Internal / tap", on: store.comp.sync == .int) { store.comp.sync = .int }
                        Chip(title: "Follow audio beat", on: store.comp.sync == .audio) { store.comp.sync = .audio }
                        if store.mode == .plugin { Chip(title: "Host tempo", on: store.comp.sync == .host) { store.comp.sync = .host } }
                    }

                    SectionLabel(text: "MIDI")
                    FlowChips {
                        if store.mode == .standalone {
                            Chip(title: "Enable MIDI Input", on: store.prefs.midiInput) { store.prefs.midiInput.toggle() }
                                .accessibilityHint("Listen to MIDI devices, network sessions and virtual ports")
                            Chip(title: "Bluetooth MIDI…") { showBluetooth = true }
                                .accessibilityHint("Find and connect Bluetooth MIDI keyboards and pad controllers, or make this iPad a Bluetooth MIDI device")
                        }
                        Chip(title: "Enable MIDI Learn", on: store.prefs.midiLearnEnabled) { store.prefs.midiLearnEnabled.toggle() }
                            .accessibilityHint("Allows mapping MIDI controls to parameters; off locks your mappings")
                        if store.prefs.midiLearnEnabled {
                            Chip(title: store.midiLearn ? "Learning… tap a control" : "Start MIDI Learn", on: store.midiLearn) {
                                store.midiLearn.toggle(); store.learnPath = nil
                                if store.midiLearn { store.flash("Tap a slider, clip or scene, then move a MIDI control"); dismiss() }
                            }
                        }
                        Chip(title: "Load trigger template") { store.applyMidiTemplate() }
                        Chip(title: "Clear mappings") { store.prefs.midiMap = [:] }
                    }
                    HStack(spacing: 8) {
                        Text("Perform channel").font(.system(size: 13)).foregroundStyle(theme.text)
                        PopMenu {
                            Button("Off") { store.prefs.performCh = 0 }
                            ForEach(1...16, id: \.self) { c in Button("Channel \(c)") { store.prefs.performCh = c } }
                        } label: { Text(store.prefs.performCh == 0 ? "Off" : "Channel \(store.prefs.performCh)").font(.system(size: 13, weight: .semibold)) }
                        .accessibilityLabel("Perform channel")
                    }
                    Text("Notes on the perform channel hold the punch-ins (36 Pulsate, 37 Warp, 38 Fish-eye, 39 Explode, 40 Strobe, 41 Freeze, 42 Reverse, 43 Blackout) and play the touch strips (44–46, velocity = position) — from a keyboard, a DAW track (the Vektur VJ plug-in, or a Vektur VJ Send that receives MIDI) or another app. The synths and drums ignore this channel.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                    Text("Trigger template (for MIDI clips in a host or DAW): " + VJStore.midiTemplateText)
                        .font(.system(size: 12)).foregroundStyle(theme.muted)
                    Text(midiSummary).font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.muted)
                    NavigationLink { ParameterListView() } label: {
                        Label("Parameter & MIDI CC list", systemImage: "list.bullet.rectangle")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.text)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12)
                            .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                    .buttonStyle(.plain)
                    Text(store.mode == .plugin ? "In the plug-in, MIDI comes from the host (route a controller to Vektur VJ in AUM or Loopy Pro). The MPC pads' MIDI out goes to the host as \"Vektur VJ Pads\"." : "All connected MIDI devices (USB, Bluetooth), network sessions and virtual ports are listened to. The MPC pads' MIDI out appears as \"Vektur VJ Pads\" and goes to every connected device.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)
                        .sheet(isPresented: $showBluetooth) { BluetoothMIDISheet() }

                    if store.mode == .standalone {
                        SectionLabel(text: "OSC")
                        FlowChips {
                            Chip(title: store.prefs.oscEnabled ? "OSC on · port \(store.prefs.oscPort)" : "Enable OSC", on: store.prefs.oscEnabled) { store.prefs.oscEnabled.toggle() }
                            ForEach([7000, 8000, 9000] as [UInt16], id: \.self) { p in Chip(title: "\(p)", on: store.prefs.oscPort == p) { store.prefs.oscPort = p } }
                        }
                        Text("/vj/xf f · /vj/master f · /vj/bpm f · /vj/tap · /vj/scene/<n> · /vj/clip/<layer>/<n> · /vj/layer/<n>/opacity f · /vj/path/<control> f")
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.muted)
                    }

                    SectionLabel(text: "Output")
                    FlowChips {
                        ForEach(["960x540", "1280x720", "1920x1080", "3840x2160", "1024x1024", "2048x2048", "4096x4096"], id: \.self) { r in
                            Chip(title: r.replacingOccurrences(of: "x", with: "×"), on: store.prefs.outputRes == r) { store.prefs.outputRes = r }
                        }
                    }
                    Text(store.mode == .plugin
                         ? "External displays are driven by the standalone app. In the plug-in, use the host's screen or AirPlay mirroring."
                         : "Connect a projector or screen over USB-C/HDMI or AirPlay: the output appears there full-screen automatically.")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)

                    SectionLabel(text: "Keyboard")
                    Text("1–8 trigger scenes · Space tap tempo · arrows move selection · Return play selected · F freeze · hold B blackout · hold S strobe · Delete clear slot")
                        .font(.system(size: 12)).foregroundStyle(theme.muted)

                    SectionLabel(text: "Welcome & guided tour")
                    Toggle(isOn: $store.prefs.tourAtLaunch) {
                        Text("Show the welcome screen and tour at start-up").font(.system(size: 14)).foregroundStyle(theme.text)
                    }
                    .tint(theme.accent)
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { store.showWelcome = true } } label: {
                        Label("Open the welcome screen now", systemImage: "sparkles")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.text)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12)
                            .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                    .buttonStyle(.plain)

                    SectionLabel(text: "About")
                    NavigationLink { AboutView() } label: {
                        HStack(spacing: 12) {
                            if let img = DMTBrand.logo { Image(uiImage: img).resizable().scaledToFit().frame(width: 40, height: 40) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("About Vektur VJ").font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.text)
                                Text("Contact, website and privacy policy").font(.system(size: 12)).foregroundStyle(theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(theme.muted)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 4) {
                        Text("Bug reports or questions:").font(.system(size: 13)).foregroundStyle(theme.muted)
                        Link(DMTContact.email, destination: DMTContact.enquiriesURL)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.accent)
                            .accessibilityHint("Writes an email to Vektur VJ support")
                    }
                    HStack(spacing: 4) {
                        Text("Privacy policy:").font(.system(size: 13)).foregroundStyle(theme.muted)
                        Link("dreammusictemple.github.io/privacy", destination: DMTContact.privacyPolicyURL)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.accent)
                    }
                }
                .padding(20)
            }
            .background(theme.panel)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .environment(\.vjMetrics, m)
        .presentationDetents([.large])
    }

    private var midiSummary: String {
        let m = store.prefs.midiMap
        if m.isEmpty { return "No MIDI mappings yet." }
        let rows = m.sorted { $0.key < $1.key }.prefix(12).map { "\($0.key) → \($0.value)" }
        return "\(m.count) mapping\(m.count == 1 ? "" : "s"):\n" + rows.joined(separator: "\n") + (m.count > 12 ? "\n…" : "")
    }
}
