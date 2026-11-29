import SwiftUI

/// Settings → Parameter & MIDI CC list: the fixed MIDI implementation, your MIDI Learn mappings (removable), and every
/// Vektur Spectra and Vektur Pulse parameter with its range and the MIDI control mapped to it. Searchable; exportable
/// as a CSV file. Same content as the web build's list.
struct ParameterListView: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @State private var find = ""
    @State private var share: URL?

    /// Fixed MIDI implementation (no learning needed).
    static let fixed: [(String, String)] = [
        ("Synth notes", "Notes on the synth's MIDI channel (SOUND → MIDI channel, default 1) play Vektur Spectra"),
        ("Pitch bend", "Synth pitch bend (range set in the synth)"),
        ("CC 1", "Mod wheel (synth vibrato / mod matrix source)"),
        ("CC 2 · CC 11 · CC 74", "Breath, expression and CC 74: synth mod-matrix sources"),
        ("CC 64", "Sustain pedal (synth)"),
        ("CC 120 · CC 123", "All sound off · all notes off (synth)"),
        ("Drum notes", "Channel 10 (or the drum MIDI channel): 36 track 1 · 38 track 2 · 42 track 3 · 46 track 4 · 39 track 5 · 45 track 6"),
        ("Ch 1 notes 36–67", "Scenes 1–32"),
        ("Ch 2–16 notes 36–67", "Layer 1–15 clips 1–32 · note 35 stops that layer"),
        ("Ch 1 Program Change", "Scene"),
        ("Ch 1 CC 20–27", "Layer 1–8 opacity (trigger template)"),
        ("Ch 1 CC 28 · 29 · 30 · 31", "Crossfader · master · master speed · hue (trigger template)"),
        ("Ch 1 CC 70–85", "Macros 1–16 (trigger template)"),
        ("Ch 1 CC 102–109 · 110", "Layer 1–8 speed · saturation (trigger template)"),
        ("Ch 1 CC 111 · 112", "Scenes play/stop · track play/pause (trigger template)"),
        ("MIDI clock", "Tempo sync (Settings → Tempo sync) with start / stop"),
    ]

    /// path → MIDI keys mapped to it ("cc:0:74" → "Ch 1 CC 74").
    private var mapped: [String: [String]] {
        var r: [String: [String]] = [:]
        for (k, p) in store.prefs.midiMap { r[p, default: []].append(Self.describe(k)) }
        return r
    }
    static func describe(_ key: String) -> String {
        let f = key.split(separator: ":").map(String.init)
        guard f.count >= 2, let ch = Int(f[1]) else { return key }
        switch f[0] {
        case "cc": return "Ch \(ch + 1) CC \(f.count > 2 ? f[2] : "?")"
        case "note": return "Ch \(ch + 1) note \(f.count > 2 ? f[2] : "?")"
        case "pc": return "Ch \(ch + 1) program change"
        default: return key
        }
    }
    private func range(_ min: Float, _ max: Float, _ unit: String, _ choices: [String]) -> String {
        if !choices.isEmpty { return choices.joined(separator: " / ") }
        func f(_ v: Float) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v) }
        return "\(f(min)) … \(f(max))" + (unit.isEmpty ? "" : " \(unit)")
    }
    private struct Row: Identifiable { let id: String; let section: String; let name: String; let range: String; let midi: String }
    private var rows: [Row] {
        let m = mapped
        let s = SpectraParams.all.map { p in Row(id: "synth:" + p.key, section: SpectraParams.synthName + " · " + p.section, name: p.name, range: range(p.min, p.max, p.unit, p.choices), midi: (m["synth:" + p.key] ?? []).joined(separator: ", ")) }
        let d = DrumParams.all.map { p in Row(id: "drums:" + p.key, section: DrumParams.name + " · " + p.section, name: p.name, range: range(p.min, p.max, p.unit, p.choices), midi: (m["drums:" + p.key] ?? []).joined(separator: ", ")) }
        let all = s + d
        let q = find.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? all : all.filter { ($0.section + " " + $0.name + " " + $0.id + " " + $0.midi).lowercased().contains(q) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                TextField("Find a parameter or CC", text: $find)
                    .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                HStack {
                    SmallButton(title: "Export list (CSV)") { share = exportCSV() }
                    if !store.prefs.midiMap.isEmpty { SmallButton(title: "Clear all mappings") { store.prefs.midiMap = [:] } }
                }
                SectionLabel(text: "MIDI implementation")
                ForEach(Self.fixed, id: \.0) { r in line(r.0, r.1, "", mono: true) }

                SectionLabel(text: "Your MIDI mappings (MIDI Learn)")
                if store.prefs.midiMap.isEmpty {
                    Text("None yet. Turn on MIDI Learn in Settings, tap a control, then move a knob, fader or pad.").font(.system(size: 12)).foregroundStyle(theme.muted)
                }
                ForEach(store.prefs.midiMap.sorted { $0.key < $1.key }, id: \.key) { k, p in
                    HStack {
                        line(Self.describe(k), p, "", mono: true)
                        Button { store.prefs.midiMap[k] = nil } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.plain).foregroundStyle(theme.muted).accessibilityLabel("Remove mapping \(Self.describe(k))")
                    }
                }

                SectionLabel(text: "Parameters (\(rows.count))")
                ForEach(rows) { r in line(r.name, r.section + " · " + r.range, r.midi, mono: false) }
            }
            .padding(20)
        }
        .background(theme.panel)
        .navigationTitle("Parameter & MIDI CC list")
        .sheet(item: Binding(get: { share.map { SharedURL(url: $0) } }, set: { if $0 == nil { share = nil } })) { s in ShareSheet(items: [s.url]) }
    }
    private struct SharedURL: Identifiable { let url: URL; var id: String { url.path } }

    private func line(_ a: String, _ b: String, _ midi: String, mono: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(a).font(.system(size: 13, weight: .semibold, design: mono ? .monospaced : .default)).foregroundStyle(theme.text).frame(width: 190, alignment: .leading)
            Text(b).font(.system(size: 12)).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .leading)
            if !midi.isEmpty { Text(midi).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(theme.accent) }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func exportCSV() -> URL? {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Section,Parameter,Key,Range,MIDI"]
        for r in Self.fixed { lines.append([q("MIDI implementation"), q(r.0), q(""), q(r.1), q(r.0)].joined(separator: ",")) }
        let m = mapped
        for p in SpectraParams.all { lines.append([q(SpectraParams.synthName + " · " + p.section), q(p.name), q(p.key), q(range(p.min, p.max, p.unit, p.choices)), q((m["synth:" + p.key] ?? []).joined(separator: "; "))].joined(separator: ",")) }
        for p in DrumParams.all { lines.append([q(DrumParams.name + " · " + p.section), q(p.name), q(p.key), q(range(p.min, p.max, p.unit, p.choices)), q((m["drums:" + p.key] ?? []).joined(separator: "; "))].joined(separator: ",")) }
        for (k, p) in store.prefs.midiMap.sorted(by: { $0.key < $1.key }) where !p.hasPrefix("synth:") && !p.hasPrefix("drums:") {
            lines.append([q("Your mappings"), q(p), q(p), q(""), q(Self.describe(k))].joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Vektur VJ parameters and MIDI.csv")
        do { try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
}
