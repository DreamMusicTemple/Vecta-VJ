import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import PhotosUI
import CoreTransferable

struct LibraryPanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var importingMedia = false
    @State private var importingComp = false
    @State private var importingSVG = false
    @State private var confirmNew = false
    @State private var pickingPhotos = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: m.s(15), weight: .bold)).foregroundStyle(theme.text)
                Spacer()
                IconButton(system: "xmark", label: "Close library") { store.library = nil }
            }
            .padding(m.s(10))
            .fileImporter(isPresented: $importingSVG, allowedContentTypes: [.svg], allowsMultipleSelection: false) { r in
                if case .success(let urls) = r, let u = urls.first { store.importSVG(u) }
            }
            if store.library == .sources || store.library == .effects {
                findField.padding(.horizontal, m.s(10)).padding(.bottom, m.s(6))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: m.s(4)) { content }
                    .padding(.horizontal, m.s(10)).padding(.bottom, m.s(16))
            }
            // A second importer must sit on a different view than the first.
            .fileImporter(isPresented: $importingComp, allowedContentTypes: [.json], allowsMultipleSelection: false) { r in
                if case .success(let urls) = r, let u = urls.first { store.importComposition(u) }
            }
        }
        .frame(maxHeight: .infinity)
        .background(theme.panel2)
        .overlay(Rectangle().fill(theme.line).frame(width: 1), alignment: .trailing)
        .fileImporter(isPresented: $importingMedia, allowedContentTypes: [.movie, .video, .image, .gif, .quickTimeMovie, .mpeg4Movie], allowsMultipleSelection: false) { r in
            if case .success(let urls) = r, let u = urls.first { store.importMedia(u) }
        }
        // Apple's photo picker: no permission prompt, Vektur VJ only ever sees the item you choose.
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItem, matching: .any(of: [.images, .videos]), preferredItemEncoding: .compatible)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            store.flash("Importing from Photos…")
            Task {
                let picked = try? await item.loadTransferable(type: PickedMedia.self)
                await MainActor.run {
                    if let picked { store.importMedia(picked.url); try? FileManager.default.removeItem(at: picked.url) }
                    else { store.flash("Couldn't import that item from Photos") }
                }
            }
        }
        .confirmationDialog("Start a new empty composition?", isPresented: $confirmNew) {
            Button("New composition", role: .destructive) { store.newComposition() }
        }
    }

    private var title: String {
        switch store.library {
        case .sources: return "Sources"
        case .effects: return "Effects"
        case .presets: return "Presets"
        case .shaders: return "Code"
        case .banks: return "Banks"
        case .files: return "Files"
        case nil: return ""
        }
    }

    private var slotLabel: String {
        "Into: \(store.selectedLayer?.name ?? "-") · Scene \(store.sel.c + 1)"
    }

    // MARK: find

    private var query: [String] {
        (store.library.flatMap { store.libraryFind[$0] } ?? "").lowercased().split(whereSeparator: { $0 == " " }).map(String.init)
    }
    /// Every word of the find box appears in the item's name or its section.
    private func hit(_ name: String, _ section: String) -> Bool {
        let q = query
        if q.isEmpty { return true }
        let hay = (name + " " + section).lowercased()
        return q.allSatisfy { hay.contains($0) }
    }
    private var findField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(theme.muted)
            TextField(store.library == .effects ? "Find an effect…" : "Find a source…",
                      text: Binding(get: { store.library.flatMap { store.libraryFind[$0] } ?? "" },
                                    set: { v in if let s = store.library { store.libraryFind[s] = v } }))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).typingField()
                .onSubmit { pickFirst() }
            if !query.isEmpty {
                Button { if let s = store.library { store.libraryFind[s] = "" } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, m.s(10)).frame(minHeight: m.s(40))
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
    }
    private var genItems: [GenDef] { Library.gens.filter { !$0.key.hasPrefix("isf:") && $0.category.isEmpty && hit($0.name, "Generators") } }
    /// Generator families (Cybernetic Faces, Alien Intelligence, …), each under its own heading.
    private var familyItems: [(String, [GenDef])] {
        Library.generatedGenFamilies.map { fam in (fam, Library.gens.filter { $0.category == fam && hit($0.name, fam) }) }.filter { !$0.1.isEmpty }
    }
    /// Return in the find box takes the first match.
    private func pickFirst() {
        if store.library == .sources, let g = genItems.first ?? familyItems.first?.1.first { store.load(.generator(g.key)) }
        if store.library == .effects, let f = Library.effects.first(where: { hit($0.name, $0.category) }) { store.addEffect(f.key) }
    }
    private var nothingFound: some View {
        Text("Nothing matches.").font(.system(size: m.s(12))).foregroundStyle(theme.muted).padding(.vertical, 6)
    }

    @ViewBuilder private var content: some View {
        switch store.library {
        case .sources:
            target(slotLabel)
            if query.isEmpty {
                // Generate: another quick way to make a source (shapes, landscapes, faces)
                Button { store.showGenerate = true } label: {
                    HStack(spacing: m.s(10)) {
                        Image(systemName: "wand.and.stars").font(.system(size: m.s(18), weight: .semibold))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Generate").font(.system(size: m.s(15), weight: .bold))
                            Text("Shapes, landscapes, faces").font(.system(size: m.s(11))).opacity(0.8)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: m.s(12), weight: .bold))
                    }
                    .foregroundStyle(theme.accentText)
                    .padding(.horizontal, m.s(12)).frame(maxWidth: .infinity, minHeight: m.s(52), alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(theme.accent))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens Generate: build a shape, landscape or face source from a few choices")
            }
            let gens = genItems
            let live = ["Text / lyrics", "Patch (node routing)", "SVG file (stroke animation, masks)…", "SVG sample (sacred geometry)", "Video, image or GIF file…", "Photo or video from Photos…"].filter { hit($0, "Live & files") }
            let styles = Library.textPresets.filter { hit($0.name, "Text styles") }
            let cams = store.mode == .standalone ? CameraSource.devices().filter { hit($0.localizedName, "Live & files camera") } : []
            let fams = familyItems
            if gens.isEmpty && fams.isEmpty && live.isEmpty && styles.isEmpty && cams.isEmpty { nothingFound }
            if !gens.isEmpty { SectionLabel(text: "Generators") }
            ForEach(gens) { g in
                item(g.name, swatch: Color(hex: g.color)) { store.load(.generator(g.key)) }
            }
            ForEach(fams, id: \.0) { fam in
                SectionLabel(text: fam.0)
                ForEach(fam.1) { g in item(g.name, swatch: Color(hex: g.color)) { store.load(.generator(g.key)) } }
            }
            if !live.isEmpty || !cams.isEmpty { SectionLabel(text: "Live & files") }
            ForEach(cams, id: \.uniqueID) { d in
                item(d.localizedName, icon: d.deviceType == .external ? "cable.connector" : "camera") {
                    store.load(.camera(device: d.uniqueID, name: d.localizedName))
                }
            }
            if live.contains("Text / lyrics") { item("Text / lyrics", icon: "textformat") { store.load(.text()) } }
            if live.contains("Patch (node routing)") { item("Patch (node routing)", icon: "point.3.connected.trianglepath.dotted") { store.newPatchClip() } }
            if live.contains("SVG file (stroke animation, masks)…") { item("SVG file (stroke animation, masks)…", icon: "scribble.variable") { importingSVG = true } }
            if live.contains("SVG sample (sacred geometry)") { item("SVG sample (sacred geometry)", icon: "hexagon") { store.loadSVGSample() } }
            if live.contains("Photo or video from Photos…") { item("Photo or video from Photos…", icon: "photo.on.rectangle") { pickingPhotos = true } }
            if live.contains("Video, image or GIF file…") { item("Video, image or GIF file…", icon: "folder") { importingMedia = true } }
            if !styles.isEmpty { SectionLabel(text: "Text styles") }
            ForEach(styles) { p in
                Button { store.load(.text(preset: p)) } label: {
                    HStack(spacing: m.s(10)) {
                        Text(p.name).font(Font(MediaManager.ctFont(p.font, size: m.s(15)))).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(TextFonts.entry(p.font).name).font(.system(size: m.s(11))).foregroundStyle(theme.muted)
                    }
                    .foregroundStyle(theme.text)
                    .padding(.horizontal, m.s(10))
                    .frame(maxWidth: .infinity, minHeight: m.s(44), alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if query.isEmpty {
                SectionLabel(text: "Slot")
                item("Duplicate to next slot", icon: "plus.square.on.square") { store.duplicateSelected() }
                item("Clear slot", icon: "trash") { store.clearSelectedSlot() }
            }
        case .effects:
            target(store.effectTarget.map { "Add to: \($0.label)" } ?? "Select a clip or layer first")
            let all = Library.effects.filter { hit($0.name, $0.category) }
            if all.isEmpty { nothingFound }
            ForEach(Library.categories, id: \.self) { cat in
                let list = all.filter { $0.category == cat }
                if !list.isEmpty { SectionLabel(text: cat) }
                ForEach(list) { f in
                    item(f.name) { store.addEffect(f.key) }
                }
            }
        case .presets:
            target(slotLabel)
            SectionLabel(text: "DMT Cymatics")
            ForEach(Library.basePresets) { p in presetRow(p) }
            SectionLabel(text: "DMT Cymatics · Pack 2")
            ForEach(Library.extraPresets) { p in presetRow(p) }
            SectionLabel(text: "DMT Cymatics · Pack 3 · Cybernetic & Alien")
            ForEach(Library.pack3Presets) { p in presetRow(p) }
            SectionLabel(text: "DMT Cymatics · Pack 4 · Maya & Aztec")
            ForEach(Library.pack4Presets) { p in presetRow(p) }
            Text("Presets marked GLSL bring their own Code Lab shader into the set — open Code in the library to edit it live.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).padding(.top, 6)
        case .shaders:
            target("Sources → \(slotLabel.replacingOccurrences(of: "Into: ", with: "")) · effects → \(store.effectTarget?.label ?? "selected clip")")
            SectionLabel(text: "Create")
            item("New source (GLSL)…", icon: "sparkle") { store.shaderEditor = .new("raymarch") }
            item("New effect (GLSL)…", icon: "camera.filters") { store.shaderEditor = .new(CodeTemplates.all.first { $0.lang == "shadertoy" && $0.kind == "filter" }?.key ?? "feedback") }
            item("New ISF shader…", icon: "doc.text") { store.shaderEditor = .new("isfgen") }
            item("New audio modifier…", icon: "waveform.path.ecg") { store.addModifier() }
            item("New node patch", icon: "point.3.connected.trianglepath.dotted") { store.newPatchClip() }
            item("Import shader (.fs / .isf / .glsl / .frag)…", icon: "square.and.arrow.down") { store.pickShaderFile = true }
            SectionLabel(text: "Shaders in this set")
            if store.comp.shaders.isEmpty {
                Text("No shaders yet. Start from a template, import ISF files from Drambo, VDMX, isf.video or Synesthesia, or paste Shadertoy code.")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            ForEach(store.comp.shaders.keys.sorted(), id: \.self) { id in
                let e = store.comp.shaders[id]!
                HStack(spacing: 4) {
                    item((store.shaderErrors[id] != nil ? "⚠ " : "") + e.name, icon: store.shaderKind(id) == "filter" ? "camera.filters" : "sparkle",
                         detail: (e.isShadertoy ? "GLSL " : "ISF ") + (store.shaderKind(id) == "filter" ? "effect" : "source")) { store.useShader(id) }
                    IconButton(system: "pencil", label: "Edit \(e.name) in Code Lab") { store.shaderEditor = .existing(id) }
                }
            }
            SectionLabel(text: "Audio modifiers")
            if store.comp.modifiers.isEmpty {
                Text("Envelope followers, beat envelopes, synced LFOs, step sequencers, pitch trackers and expressions. Use one from any parameter's ~ button.")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            ForEach(store.comp.modifiers) { md in
                item(md.name, icon: "waveform.path.ecg", detail: md.kind.label) { store.modifierEditor = md.id }
            }
            SectionLabel(text: "Templates")
            ForEach(CodeTemplates.all) { t in
                item(t.name, icon: "wand.and.stars", detail: (t.lang == "isf" ? "ISF " : "GLSL ") + (t.kind == "filter" ? "effect" : "source")) { store.shaderEditor = .new(t.key) }
            }
            SectionLabel(text: "ISF examples")
            ForEach(ISFExamples.all.indices, id: \.self) { i in
                item(ISFExamples.all[i].name, icon: "wand.and.stars", detail: (try? ISFShader.parse(ISFExamples.all[i].src))?.kind == "filter" ? "effect" : "source") { store.installExample(i) }
            }
            let mine = store.shaderLibrary.filter { store.comp.shaders[$0.id] == nil }
            if !mine.isEmpty {
                SectionLabel(text: "My library")
                ForEach(mine) { s in item(s.name, icon: "tray.full") { store.useLibraryShader(s) } }
            }
            Text("Shaders are translated to Metal and built with Apple's Metal compiler on the GPU — no app code is downloaded or generated. FFGL export writes plug-in source to build on a Mac or PC.")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).padding(.top, 8)
        case .banks:
            BanksPanel()
        case .files:
            SectionLabel(text: "Media & banks")
            item("Import media into a bank (audio, video, images, GIFs, shaders)…", icon: "square.and.arrow.down") { store.pickBankFiles = true }
            item("Banks…", icon: "tray.full") { store.library = .banks }
            SectionLabel(text: "Composition")
            if let url = store.exportURL() {
                ShareLink(item: url) { rowLabel("Export composition…", icon: "square.and.arrow.up") }
                    .buttonStyle(.plain)
            }
            item("Import composition…", icon: "square.and.arrow.down") { importingComp = true }
            item("New empty composition", icon: "doc.badge.plus") { confirmNew = true }
            item("Reload demo set", icon: "sparkles") { store.loadDemo() }
            Text(store.mode == .plugin ? "Your set is saved inside the host project." : "Your set is saved automatically. Export it to back it up or share it with another iPad.")
                .font(.system(size: m.s(12))).foregroundStyle(theme.muted).padding(.top, 8)
        case nil:
            EmptyView()
        }
    }

    private func presetRow(_ p: Preset) -> some View {
        let g = Library.gen(p.gen)
        let label = (g?.name ?? (p.gen.hasPrefix("glsl:") ? PresetShaders.all[String(p.gen.dropFirst(5))]?.name : nil) ?? p.gen) + (p.usesGLSL ? " · GLSL" : "")
        return item(p.name, swatch: Color(hex: g?.color ?? 0x7DD8FF), detail: label) { store.loadPreset(p) }
    }

    private func target(_ s: String) -> some View {
        Text(s).font(.system(size: m.s(12))).foregroundStyle(theme.accent).padding(.bottom, 4)
    }

    private func rowLabel(_ title: String, icon: String? = nil, swatch: Color? = nil, detail: String? = nil) -> some View {
        HStack(spacing: m.s(10)) {
            if let sw = swatch { RoundedRectangle(cornerRadius: 3).fill(sw).frame(width: m.s(26), height: m.s(16)) }
            if let ic = icon { Image(systemName: ic).frame(width: m.s(26)) }
            Text(title).font(.system(size: m.s(14))).lineLimit(1)
            Spacer(minLength: 4)
            if let d = detail { Text(d).font(.system(size: m.s(11))).foregroundStyle(theme.muted) }
        }
        .foregroundStyle(theme.text)
        .padding(.horizontal, m.s(10))
        .frame(maxWidth: .infinity, minHeight: m.s(44), alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel))
        .contentShape(Rectangle())
    }

    private func item(_ title: String, icon: String? = nil, swatch: Color? = nil, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, icon: icon, swatch: swatch, detail: detail) }.buttonStyle(.plain)
    }
}

/// A photo or video handed over by the system photo picker, copied to a temporary file first.
struct PickedMedia: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { PickedMedia(url: try copy($0.file, ext: "mov")) }
        FileRepresentation(importedContentType: .image) { PickedMedia(url: try copy($0.file, ext: "jpg")) }
    }
    private static func copy(_ src: URL, ext: String) throws -> URL {
        let e = src.pathExtension.isEmpty ? ext : src.pathExtension
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("Photos-\(UUID().uuidString.prefix(8)).\(e)")
        try FileManager.default.copyItem(at: src, to: dst)
        return dst
    }
}
