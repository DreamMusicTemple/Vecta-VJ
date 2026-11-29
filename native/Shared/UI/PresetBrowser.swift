import SwiftUI
import UniformTypeIdentifiers

/// Preset browser for Vektur Spectra (sounds) and Vektur Pulse (kits with their patterns and chain), opened from the
/// Presets button on each panel. Factory presets load with one tap; 16 slots of your own are saved with the set —
/// tap an empty slot to save there, select one of yours to overwrite, rename, delete or export it; Import fills the
/// empty slots from a file. Same layout and behaviour as the web build.
struct PresetBrowser: View {
    let kind: PresetKind
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) private var dismiss

    private struct Sel: Equatable { var factory: Bool; var i: Int }
    @State private var sel: Sel?
    @State private var naming: (slot: Int, rename: Bool)?
    @State private var nameText = ""
    @State private var confirmDelete = false
    @State private var confirmReplace: Int?
    @State private var share: URL?
    @State private var importing = false

    private var title: String { (kind == .synth ? SpectraParams.synthName : DrumParams.name).uppercased() + " PRESETS" }
    private var current: String { kind == .synth ? store.comp.synth.preset : store.comp.drums.preset }
    private var factoryNames: [(String, String)] {
        kind == .synth ? SoundPresetsFactory.synth.map { ($0.name, $0.cat) } : SoundPresetsFactory.drums.map { ($0.name, $0.cat) }
    }
    private var userNames: [String?] { kind == .synth ? store.comp.synth.user.map { $0?.name } : store.comp.drums.user.map { $0?.name } }
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: m.s(10)) {
            HStack {
                Text(title).font(.system(size: m.s(17), weight: .bold)).kerning(1).foregroundStyle(theme.text)
                Spacer()
                SmallButton(title: "Close") { dismiss() }
            }
            Text("Current: " + (current.isEmpty ? "—" : current) + (kind == .drums ? " · a drum preset is the kit with its 8 patterns and chain" : ""))
                .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            ScrollView {
                VStack(alignment: .leading, spacing: m.s(8)) {
                    SectionLabel(text: "Factory")
                    LazyVGrid(columns: cols, spacing: 6) {
                        ForEach(Array(factoryNames.enumerated()), id: \.offset) { i, f in
                            tile(top: f.1, name: f.0, empty: false, selected: sel == Sel(factory: true, i: i), current: f.0 == current) {
                                sel = Sel(factory: true, i: i); loadFactory(i)
                            }
                        }
                    }
                    SectionLabel(text: "Yours — saved with the set")
                    LazyVGrid(columns: cols, spacing: 6) {
                        ForEach(0..<SoundPresetSlots.count, id: \.self) { i in
                            let n = userNames[i]
                            tile(top: "Slot \(i + 1)", name: n ?? "Empty — tap to save", empty: n == nil, selected: sel == Sel(factory: false, i: i), current: n != nil && n == current) {
                                sel = Sel(factory: false, i: i)
                                if n != nil { loadUser(i) } else { startSave(i) }
                            }
                        }
                    }
                }
            }
            actions
            Text("Tap a preset to load it. Tap an empty slot to save the current \(kind == .synth ? "sound" : "kit and patterns") there; select one of yours to overwrite, rename, delete or export it. Import adds the presets in a file to your empty slots. Your MIDI channel never changes.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(m.s(16))
        .background(theme.panel)
        .alert(naming?.rename == true ? "Rename preset" : "Save preset", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $nameText)
            Button("Cancel", role: .cancel) { naming = nil }
            Button(naming?.rename == true ? "Rename" : "Save") {
                if let nm = naming {
                    if nm.rename { store.renameUserPreset(kind, slot: nm.slot, name: nameText) }
                    else { store.saveUserPreset(kind, slot: nm.slot, name: nameText); sel = Sel(factory: false, i: nm.slot) }
                }
                naming = nil
            }
        }
        .alert("Replace this preset?", isPresented: Binding(get: { confirmReplace != nil }, set: { if !$0 { confirmReplace = nil } })) {
            Button("Cancel", role: .cancel) { confirmReplace = nil }
            Button("Replace", role: .destructive) { if let i = confirmReplace { askName(i, rename: false) }; confirmReplace = nil }
        } message: { Text("The current \(kind == .synth ? "sound" : "kit") replaces “\(selectedUserName ?? "")”.") }
        .alert("Delete “\(selectedUserName ?? "")”?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { if let s = sel, !s.factory { store.deleteUserPreset(kind, slot: s.i) } }
        }
        .sheet(item: Binding(get: { share.map(SharedFile.init) }, set: { if $0 == nil { share = nil } })) { f in ShareSheet(items: [f.url]) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importPresets(kind, from: u) }
        }
    }

    private struct SharedFile: Identifiable { let url: URL; var id: String { url.path } }
    private var selectedUserName: String? { if let s = sel, !s.factory { return userNames[s.i] }; return nil }

    private var actions: some View {
        let userSel = sel.map { !$0.factory } ?? false
        let filled = selectedUserName != nil
        return HStack(spacing: m.s(6)) {
            SmallButton(title: userSel ? "Save current to slot \(sel!.i + 1)" : "Save current…") {
                if userSel, let s = sel { if filled { confirmReplace = s.i } else { askName(s.i, rename: false) } }
                else if let i = store.firstEmptyPresetSlot(kind) { askName(i, rename: false) }
                else { store.flash("All 16 slots are full: delete one first") }
            }
            SmallButton(title: "Rename…") { if let s = sel { askName(s.i, rename: true) } }.disabled(!(userSel && filled)).opacity(userSel && filled ? 1 : 0.4)
            SmallButton(title: "Delete") { confirmDelete = true }.disabled(!(userSel && filled)).opacity(userSel && filled ? 1 : 0.4)
            SmallButton(title: "Export") { exportSelected() }.disabled(!(sel != nil && (sel!.factory || filled))).opacity(sel != nil && (sel!.factory || filled) ? 1 : 0.4)
            SmallButton(title: "Export all yours") { exportAll() }.disabled(!userNames.contains { $0 != nil }).opacity(userNames.contains { $0 != nil } ? 1 : 0.4)
            SmallButton(title: "Import…") { importing = true }
        }
    }

    private func tile(top: String, name: String, empty: Bool, selected: Bool, current: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(top.uppercased()).font(.system(size: m.s(9), weight: .semibold)).kerning(1).foregroundStyle(theme.muted)
                Text(name).font(.system(size: m.s(13), weight: empty ? .regular : .semibold)).foregroundStyle(empty ? theme.muted : theme.text).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: m.s(46), alignment: .leading).padding(.horizontal, m.s(10))
            .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected || current ? theme.accent : theme.line, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(empty ? "\(top), empty — save the current \(kind == .synth ? "sound" : "kit") here" : "\(name), \(top)")
    }

    private func askName(_ slot: Int, rename: Bool) {
        let existing = userNames[slot]
        nameText = rename ? (existing ?? "") : (existing ?? (current.isEmpty ? (kind == .synth ? "My sound" : "My kit") : current + " (edit)"))
        naming = (slot, rename)
    }
    private func startSave(_ i: Int) { askName(i, rename: false) }
    private func loadFactory(_ i: Int) {
        if kind == .synth { store.loadSynthPreset(SoundPresetsFactory.synth[i]) } else { store.loadDrumPreset(SoundPresetsFactory.drums[i]) }
    }
    private func loadUser(_ i: Int) {
        if kind == .synth, let pr = store.comp.synth.user[i] { store.loadSynthPreset(pr) }
        if kind == .drums, let pr = store.comp.drums.user[i] { store.loadDrumPreset(pr) }
    }
    private func exportSelected() {
        guard let s = sel else { return }
        if kind == .synth {
            guard let pr = s.factory ? SoundPresetsFactory.synth[s.i] : store.comp.synth.user[s.i] else { return }
            share = store.exportPresetsFile(.synth, synth: [pr], name: pr.name)
        } else {
            guard let pr = s.factory ? SoundPresetsFactory.drums[s.i] : store.comp.drums.user[s.i] else { return }
            share = store.exportPresetsFile(.drums, drums: [pr], name: pr.name)
        }
    }
    private func exportAll() {
        let base = store.comp.name + (kind == .synth ? "-spectra" : "-pulse")
        share = kind == .synth ? store.exportPresetsFile(.synth, synth: store.comp.synth.user.compactMap { $0 }, name: base)
                               : store.exportPresetsFile(.drums, drums: store.comp.drums.user.compactMap { $0 }, name: base)
    }
}
