import SwiftUI

/// Export video: the set rendered offline (every frame, full quality, not in real time) with its soundtrack — the
/// imported track from the start, plus the synths and drums from beat 1.
struct ExportSheet: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var bars = 16
    @State private var fps = 60
    @State private var size = "1920x1080"
    @State private var hevc = false
    @State private var transport = true
    private let sizes = ["1280x720", "1920x1080", "2560x1440", "3840x2160", "1080x1920", "1080x1080"]

    private var seconds: Double {
        if store.track.loaded { return min(store.track.duration, 20 * 60) }
        return Double(bars * 4) * 60 / Double(max(40, store.comp.bpm))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let p = store.exportProgress {
                    Section {
                        ProgressView(value: p) { Text("Rendering… \(Int(p * 100))%") }
                        Text("Every frame is drawn and encoded in turn, so this takes as long as it takes: a heavy set may render slower than real time, a light one faster. The live audio is paused meanwhile.")
                            .font(.footnote).foregroundStyle(theme.muted)
                        Button("Cancel export", role: .destructive) { store.onExportCancel?() }
                    }
                } else {
                    Section("Length") {
                        if store.track.loaded {
                            Text("The whole track: \(Self.clock(seconds)) (\(store.track.name))")
                        } else {
                            Picker("Bars at \(String(format: "%.0f", store.comp.bpm)) BPM", selection: $bars) {
                                ForEach([4, 8, 16, 32, 64, 128], id: \.self) { Text("\($0) bars").tag($0) }
                            }
                            Text("\(Self.clock(seconds)) of the synths, drums and visuals.").font(.footnote).foregroundStyle(theme.muted)
                        }
                        Toggle("Start the drums and sequences from beat 1", isOn: $transport)
                    }
                    Section("Picture") {
                        Picker("Size", selection: $size) { ForEach(sizes, id: \.self) { Text($0.replacingOccurrences(of: "x", with: " × ")).tag($0) } }
                        Picker("Frame rate", selection: $fps) { Text("30 fps").tag(30); Text("60 fps").tag(60) }
                        Picker("Format", selection: $hevc) { Text("MP4 (H.264) — plays everywhere").tag(false); Text("MOV (HEVC) — smaller, sharper").tag(true) }
                    }
                    Section {
                        Button("Export \(Self.clock(seconds))") {
                            let parts = size.split(separator: "x").compactMap { Int($0) }
                            var o = ExportOptions(seconds: seconds)
                            o.fps = fps; o.width = parts.first ?? 1920; o.height = parts.last ?? 1080; o.hevc = hevc; o.startTransport = transport
                            store.onExportVideo?(o)
                        }
                        .disabled(store.recording)
                        Text("Rendered offline: nothing is dropped, whatever the set's load. Live inputs (microphone, cameras) can't be rendered this way — record those with ● REC.")
                            .font(.footnote).foregroundStyle(theme.muted)
                    }
                }
            }
            .navigationTitle("Export video")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.disabled(store.exportProgress != nil) } }
        }
        .interactiveDismissDisabled(store.exportProgress != nil)
    }

    static func clock(_ s: Double) -> String { let t = Int(s.rounded()); return String(format: "%d:%02d", t / 60, t % 60) }
}
