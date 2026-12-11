import SwiftUI
import UniformTypeIdentifiers

/// The sample library: banks (folders) of sound files kept in the shared App Group, so the app and the plug-in see
/// the same library. "Generated" holds sounds saved from GENERATE. Files stay where they are until you put one on a
/// pad, which copies it into the set (so a set always opens with its sounds).
public enum SampleLibrary {
    public static var root: URL? {
        guard let u = AppGroup.container?.appendingPathComponent("Samples", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    public static let generatedBank = "Generated"

    public struct Bank: Identifiable, Hashable { public let name: String; public let files: [URL]; public var id: String { name } }

    /// Every bank (folder) and its sound files, by name. Files directly in the root are listed as "Unsorted".
    public static func banks() -> [Bank] {
        guard let r = root else { return [] }
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: r, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        var out: [Bank] = []
        let loose = items.filter { isSound($0) }
        if !loose.isEmpty { out.append(Bank(name: "Unsorted", files: loose.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })) }
        for d in items where (try? d.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let files = soundsIn(d)
            out.append(Bank(name: d.lastPathComponent, files: files))
        }
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    static func soundsIn(_ dir: URL) -> [URL] {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var files: [URL] = []
        for case let u as URL in e where isSound(u) { files.append(u) }
        return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
    static func isSound(_ u: URL) -> Bool { SampleTools.importTypes.contains(u.pathExtension.lowercased()) }

    @discardableResult public static func makeBank(_ name: String) -> URL? {
        let clean = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, let d = root?.appendingPathComponent(clean, isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    /// Copies picked files (and the sound files inside picked folders, each folder becoming its own bank) in.
    /// Returns how many sounds were added.
    public static func importItems(_ urls: [URL], into bank: String) -> Int {
        var n = 0
        let fm = FileManager.default
        for u in urls {
            let access = u.startAccessingSecurityScopedResource()
            defer { if access { u.stopAccessingSecurityScopedResource() } }
            if (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                guard let dest = makeBank(u.lastPathComponent) else { continue }
                for f in soundsIn(u) { if copy(f, to: dest) { n += 1 } }
            } else if isSound(u), let dest = makeBank(bank) {
                if copy(u, to: dest) { n += 1 }
            }
        }
        _ = fm
        return n
    }
    private static func copy(_ f: URL, to dir: URL) -> Bool {
        var dst = dir.appendingPathComponent(f.lastPathComponent)
        var k = 2
        while FileManager.default.fileExists(atPath: dst.path) {
            dst = dir.appendingPathComponent("\(f.deletingPathExtension().lastPathComponent) \(k).\(f.pathExtension)"); k += 1
        }
        return (try? FileManager.default.copyItem(at: f, to: dst)) != nil
    }
    /// Saves a generated or edited sound as a WAV in a bank.
    @discardableResult public static func save(_ data: Data, name: String, bank: String = generatedBank) -> URL? {
        guard let d = makeBank(bank) else { return nil }
        let base = name.replacingOccurrences(of: "[/:]", with: "-", options: .regularExpression).prefix(60)
        var dst = d.appendingPathComponent("\(base).wav"), k = 2
        while FileManager.default.fileExists(atPath: dst.path) { dst = d.appendingPathComponent("\(base) \(k).wav"); k += 1 }
        return (try? data.write(to: dst)) != nil ? dst : nil
    }
}

/// The library browser: banks as a tree, tap a sound to put it on the pad (it plays at once).
struct SampleLibrarySheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    let pad: Int
    @State private var banks: [SampleLibrary.Bank] = []
    @State private var open: Set<String> = []
    @State private var importing = false
    @State private var importBank = "Imported"
    @State private var newBank = false
    @State private var newName = ""
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if !store.comp.drumSamples.isEmpty && search.isEmpty {
                    DisclosureGroup(isExpanded: binding("__set")) {
                        ForEach(store.comp.drumSamples) { f in
                            Button { store.assignDrumSample(pad, f, resetRegion: true); store.drumHit(pad, velocity: 110) } label: {
                                Label(f.name, systemImage: "waveform").foregroundStyle(theme.text)
                            }
                        }
                    } label: { Label("In this set", systemImage: "square.stack.3d.up").font(.headline) }
                }
                ForEach(banks) { b in
                    let files = b.files.filter { search.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(search) }
                    if !files.isEmpty || search.isEmpty {
                        DisclosureGroup(isExpanded: search.isEmpty ? binding(b.name) : .constant(true)) {
                            ForEach(files, id: \.self) { u in
                                Button { pick(u) } label: {
                                    Label(u.deletingPathExtension().lastPathComponent, systemImage: "waveform").foregroundStyle(theme.text)
                                }
                                .swipeActions {
                                    Button(role: .destructive) { try? FileManager.default.removeItem(at: u); reload() } label: { Label("Delete", systemImage: "trash") }
                                }
                            }
                            if files.isEmpty { Text("Empty bank").foregroundStyle(theme.muted) }
                        } label: {
                            Label("\(b.name) · \(b.files.count)", systemImage: b.name == SampleLibrary.generatedBank ? "wand.and.stars" : "folder").font(.headline)
                        }
                        .contextMenu {
                            Button { importBank = b.name; importing = true } label: { Label("Import into \(b.name)…", systemImage: "square.and.arrow.down") }
                        }
                    }
                }
                if banks.isEmpty && store.comp.drumSamples.isEmpty {
                    Text("No samples yet. Import sound files or whole folders (each folder becomes a bank), or make sounds with GENERATE.")
                        .foregroundStyle(theme.muted)
                }
            }
            .searchable(text: $search, prompt: "Search samples")
            .navigationTitle("Samples → pad \(pad + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { newName = ""; newBank = true } label: { Label("New bank", systemImage: "folder.badge.plus") }
                    Button { importBank = "Imported"; importing = true } label: { Label("Import", systemImage: "square.and.arrow.down") }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder] + SampleTools.importTypes.compactMap { UTType(filenameExtension: $0) },
                          allowsMultipleSelection: true) { r in
                if case .success(let urls) = r {
                    // a folder can hold hundreds of files: copy them off the main thread
                    let bank = importBank
                    store.flash("Importing…")
                    Task.detached(priority: .userInitiated) {
                        let n = SampleLibrary.importItems(urls, into: bank)
                        await MainActor.run {
                            store.flash(n == 0 ? "No sound files found there" : "\(n) sound\(n == 1 ? "" : "s") added to the library")
                            reload()
                        }
                    }
                }
            }
            .alert("New bank", isPresented: $newBank) {
                TextField("Name", text: $newName)
                Button("Create") { if SampleLibrary.makeBank(newName) != nil { open.insert(newName); reload() } }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear(perform: reload)
        }
    }

    private func binding(_ k: String) -> Binding<Bool> {
        Binding(get: { open.contains(k) }, set: { if $0 { open.insert(k) } else { open.remove(k) } })
    }
    private func reload() { banks = SampleLibrary.banks() }
    private func pick(_ u: URL) {
        store.importDrumSample(pad, from: u)
        store.drumHit(pad, velocity: 110)
    }
}
