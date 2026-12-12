import SwiftUI

/// Library → Banks: VJ Artist banks (built-in DMT Cymatics + imported artist packs) and user banks.
/// Inside a bank: filter by Clips, Video, Images & GIFs, Audio, Shaders, Code scripts. Same as web/banks.js.
struct BanksPanel: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @State private var shareURL: URL?

    var body: some View {
        Group {
            if let b = store.bank(store.bankView) { bankView(b) } else { list }
        }
        .sheet(item: Binding(get: { shareURL.map(BankShareItem.init) }, set: { shareURL = $0?.url })) { ShareSheet(items: [$0.url]) }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: m.s(4)) {
            Text("Into: \(store.selectedLayer?.name ?? "-") · Scene \(store.sel.c + 1)").font(.system(size: m.s(12))).foregroundStyle(theme.accent)
            row("+ New bank…", icon: "plus.rectangle.on.folder") {
                store.renameRequest = RenameRequest(title: "New bank", text: "My bank") { n in store.bankView = store.newBank(n).id }
            }
            row("Import files or a .vjbank…", icon: "square.and.arrow.down") { store.pickBankFiles = true }
            SectionLabel(text: "VJ Artist banks")
            ForEach(store.allBanks.filter { $0.category == .artist }) { b in bankRow(b) }
            SectionLabel(text: "User banks")
            if store.userBanks.isEmpty {
                Text("No banks yet. Import video, images, GIFs, audio or shaders, or save clips from the grid (hold a clip → Save to a bank).")
                    .font(.system(size: m.s(12))).foregroundStyle(theme.muted)
            }
            ForEach(store.userBanks) { b in bankRow(b) }
            Text("Supported — audio: WAV, MP3, FLAC, AIFF, M4A · video: MOV, MP4, M4V · images: JPEG, PNG, HEIC, GIF (animated) · shaders: .fs .isf .glsl .frag · banks: .vjbank")
                .font(.system(size: m.s(11))).foregroundStyle(theme.muted).padding(.top, 6)
        }
    }

    private func bankRow(_ b: Bank) -> some View {
        Button { store.bankView = b.id; store.bankFilter = .all } label: {
            HStack {
                Image(systemName: b.category == .artist ? "person.crop.square" : "tray.full").frame(width: m.s(26))
                Text(b.name).font(.system(size: m.s(14))).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(b.items.count) items").font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
            .foregroundStyle(theme.text).padding(.horizontal, m.s(10))
            .frame(maxWidth: .infinity, minHeight: m.s(44), alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { bankMenu(b) }
    }

    @ViewBuilder private func bankMenu(_ b: Bank) -> some View {
        if !b.isReadOnly {
            Button { store.renameRequest = RenameRequest(title: "Bank name", text: b.name) { n in store.updateBank(b.id) { $0.name = String(n.prefix(40)) } } } label: { Label("Rename…", systemImage: "pencil") }
            if b.category == .artist {
                Button { store.updateBank(b.id) { $0.category = .user } } label: { Label("Make it a user bank", systemImage: "tray.full") }
            } else {
                Button {
                    store.renameRequest = RenameRequest(title: "Artist name", text: b.artist) { a in store.updateBank(b.id) { $0.category = .artist; $0.artist = a } }
                } label: { Label("Make it a VJ Artist bank…", systemImage: "person.crop.square") }
            }
        }
        Button { shareURL = store.exportBank(b.id) } label: { Label("Export bank (.vjbank)…", systemImage: "square.and.arrow.up") }
        if b.isReadOnly {
            Button {
                var nb = store.newBank(b.name + " (copy)")
                for it in b.items { var c = it; c.id = "i" + UID.make(); nb.items.append(c) }
                store.updateBank(nb.id) { $0.items = nb.items }
                store.bankView = nb.id
            } label: { Label("Copy into a new user bank", systemImage: "doc.on.doc") }
        } else {
            Button(role: .destructive) { store.deleteBank(b.id) } label: { Label("Delete bank", systemImage: "trash") }
        }
    }

    private func bankView(_ b: Bank) -> some View {
        VStack(alignment: .leading, spacing: m.s(4)) {
            row("‹ All banks", icon: "chevron.left") { store.bankView = nil }
            Text("\(b.name) · \(b.category == .artist ? "VJ Artist" + (b.artist.isEmpty ? "" : " · " + b.artist) : "User bank")\(b.isReadOnly ? " · read-only" : "")")
                .font(.system(size: m.s(12))).foregroundStyle(theme.accent)
            FlowChips {
                ForEach(BankSection.allCases, id: \.self) { s in
                    let n = b.items.filter { s == .all || $0.section == s }.count
                    if s == .all || n > 0 { Chip(title: "\(s.label) \(n)", on: store.bankFilter == s) { store.bankFilter = s } }
                }
            }
            if !b.isReadOnly {
                row("+ Import files into this bank…", icon: "square.and.arrow.down") { store.pickBankFiles = true }
                row("+ Add selected clip", icon: "rectangle.stack.badge.plus") {
                    guard let c = store.selectedClip else { store.flash("Select a clip first"); return }
                    var it = BankItem(type: .clip, name: c.name); var cc = c; cc.missing = nil; it.clip = cc
                    store.addItem(it, to: b.id)
                }
                PopMenu {
                    ForEach(store.comp.shaders.keys.sorted(), id: \.self) { id in
                        Button("Shader: " + (store.comp.shaders[id]?.name ?? id)) { store.addSetShaderToBank(id, bankID: b.id) }
                    }
                    ForEach(store.comp.modifiers) { md in Button("Modifier: " + md.name) { store.addModifierToBank(md.id, bankID: b.id) } }
                } label: { rowLabel("+ Add shaders / modifiers from this set…", icon: "chevron.left.forwardslash.chevron.right") }
            }
            PopMenu { bankMenu(b) } label: { rowLabel("Bank options…", icon: "ellipsis.circle") }
            let items = b.items.filter { store.bankFilter == .all || $0.section == store.bankFilter }
            ForEach(BankSection.allCases.dropFirst(), id: \.self) { s in
                let list = items.filter { $0.section == s }
                if !list.isEmpty {
                    SectionLabel(text: s.label)
                    ForEach(list) { it in itemRow(it, b) }
                }
            }
            if items.isEmpty { Text("Nothing here yet.").font(.system(size: m.s(12))).foregroundStyle(theme.muted) }
        }
    }

    private func itemRow(_ it: BankItem, _ b: Bank) -> some View {
        Button { use(it) } label: {
            HStack {
                Image(systemName: icon(it)).frame(width: m.s(26))
                Text(it.name).font(.system(size: m.s(14))).lineLimit(1)
                Spacer(minLength: 4)
                Text(it.detail).font(.system(size: m.s(11))).foregroundStyle(theme.muted)
            }
            .foregroundStyle(theme.text).padding(.horizontal, m.s(10))
            .frame(maxWidth: .infinity, minHeight: m.s(44), alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { use(it) } label: { Label("Use", systemImage: "play") }
            if it.type == .video && store.mode == .standalone {
                Button { store.useVideoAudioAsTrack(it) } label: { Label("Use its audio as the track", systemImage: "waveform") }
            }
            if it.type == .audio && store.mode == .standalone {
                Button { store.useBankItem(it) } label: { Label("Load as the track", systemImage: "waveform") }
                Button { store.useBankItem(it, audioAsInput: true) } label: { Label("Use as the live audio input", systemImage: "speaker.wave.2") }
            }
            if !b.isReadOnly {
                Button { store.renameRequest = RenameRequest(title: "Name", text: it.name) { n in store.renameItem(it.id, in: b.id, to: n) } } label: { Label("Rename…", systemImage: "pencil") }
            }
            Button { store.bankPicker = BankPickRequest(title: "Copy “\(it.name)” to…") { id in if id != b.id { store.addItem(it, to: id) } } } label: { Label("Copy to bank…", systemImage: "doc.on.doc") }
            if !b.isReadOnly {
                Button {
                    store.bankPicker = BankPickRequest(title: "Move “\(it.name)” to…") { id in
                        guard id != b.id else { return }
                        store.addItem(it, to: id)
                        store.updateBank(b.id) { $0.items.removeAll { $0.id == it.id } }
                    }
                } label: { Label("Move to bank…", systemImage: "arrow.right.doc.on.clipboard") }
                Button(role: .destructive) { store.removeItem(it.id, from: b.id) } label: { Label("Delete from bank", systemImage: "trash") }
            }
        }
    }

    private func use(_ it: BankItem) { store.useBankItem(it) }

    private func icon(_ it: BankItem) -> String {
        switch it.type {
        case .clip: return "rectangle.on.rectangle"
        case .video: return "film"
        case .image: return "photo"
        case .gif: return "photo.stack"
        case .svg: return "scribble.variable"
        case .audio: return "waveform"
        case .shader: return "sparkle"
        case .script: return "function"
        }
    }

    private func row(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, icon: icon) }.buttonStyle(.plain)
    }
    private func rowLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: m.s(10)) {
            Image(systemName: icon).frame(width: m.s(26))
            Text(title).font(.system(size: m.s(14))).lineLimit(1)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.text).padding(.horizontal, m.s(10))
        .frame(maxWidth: .infinity, minHeight: m.s(44), alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5).fill(theme.panel))
        .contentShape(Rectangle())
    }
}

private struct BankShareItem: Identifiable { let url: URL; var id: String { url.path } }
