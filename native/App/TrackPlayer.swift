import AVFoundation
import VectaVJKit

/// Plays an imported song for the scene timeline: seek, sample-accurate section looping,
/// and a tap that feeds the analyzer ring (so the song also drives audio-reactive effects).
///
/// Looping: the part before the loop end is scheduled as a file segment, then the loop region
/// is scheduled as an in-memory buffer with `.loops`, which AVAudioPlayerNode repeats gaplessly.
@MainActor
final class TrackPlayer: TrackTransport {
    private(set) var file: AVAudioFile?
    private(set) var url: URL?
    private var player: AVAudioPlayerNode?
    private weak var engine: AVAudioEngine?
    private var sampleRate: Double = 48_000
    private var length: AVAudioFramePosition = 0
    private var startPos: Double = 0        // seconds at the last (re)start
    private var playing = false
    private var loop = (on: false, a: 0.0, b: 0.0)
    private var generation = 0               // invalidates completion handlers of old schedules
    private var repeatAll = true             // whole-track mode: start again at the end
    /// Asks the app to route the audio input to the track (attaches the player to the engine).
    var activate: (() -> Void)?

    var duration: Double { Double(length) / sampleRate }

    // MARK: loading & analysis

    /// Opens the file and returns name, duration, peaks and mono samples (for tempo detection).
    /// Heavy work runs off the main thread.
    static func analyse(_ url: URL) async throws -> (peaks: [Float], mono: [Float], sampleRate: Double) {
        try await Task.detached(priority: .userInitiated) {
            let f = try AVAudioFile(forReading: url)
            let fmt = f.processingFormat
            let total = Int(f.length)
            var mono = [Float](repeating: 0, count: total)
            let chunk: AVAudioFrameCount = 1 << 16
            guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: chunk) else { throw CocoaError(.fileReadCorruptFile) }
            var pos = 0
            f.framePosition = 0
            while pos < total {
                try f.read(into: buf, frameCount: min(chunk, AVAudioFrameCount(total - pos)))
                let n = Int(buf.frameLength)
                if n == 0 { break }
                let chans = Int(fmt.channelCount)
                if let ch = buf.floatChannelData {
                    for i in 0..<n {
                        var s: Float = 0
                        for c in 0..<chans { s += ch[c][i] }
                        mono[pos + i] = s / Float(max(1, chans))
                    }
                }
                pos += n
            }
            f.framePosition = 0
            let NP = 1600
            var peaks = [Float](repeating: 0, count: NP)
            let step = max(1, total / NP)
            mono.withUnsafeBufferPointer { m in
                for p in 0..<NP {
                    var mx: Float = 0
                    let e = min(total, (p + 1) * step)
                    var i = p * step
                    while i < e { mx = max(mx, abs(m[i])); i += 1 }
                    peaks[p] = mx
                }
            }
            return (peaks, mono, fmt.sampleRate)
        }.value
    }

    static let videoExtensions = ["mp4", "mov", "m4v"]
    static func isVideo(_ url: URL) -> Bool { videoExtensions.contains(url.pathExtension.lowercased()) }

    enum ExtractError: LocalizedError {
        case noAudio, failed(String)
        var errorDescription: String? {
            switch self {
            case .noAudio: return "That video has no audio track"
            case .failed(let m): return "Couldn't extract the audio: \(m)"
            }
        }
    }

    /// MP4 / MOV / M4V on the track lane: exports the video's audio track to an .m4a next to it (AVFoundation, on the
    /// device) and returns that file. The picture is ignored — load the video into a slot to see it.
    static func extractAudio(from url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty else { throw ExtractError.noAudio }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { throw ExtractError.failed("export unavailable") }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-audio.m4a")
        try? FileManager.default.removeItem(at: out)
        export.outputURL = out
        export.outputFileType = .m4a
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in export.exportAsynchronously { c.resume() } }
        guard export.status == .completed else { throw ExtractError.failed(export.error?.localizedDescription ?? "unknown error") }
        return out
    }

    func setFile(_ url: URL) throws {
        let f = try AVAudioFile(forReading: url)
        detach()
        file = f; self.url = url
        sampleRate = f.processingFormat.sampleRate
        length = f.length
        startPos = 0; playing = false
        loop = (false, 0, 0)
    }

    /// Called by StandaloneAudio when the track becomes the audio input.
    func attach(to engine: AVAudioEngine) -> AVAudioPlayerNode? {
        guard let f = file else { return nil }
        let p = AVAudioPlayerNode()
        engine.attach(p)
        engine.connect(p, to: engine.mainMixerNode, format: f.processingFormat)
        self.engine = engine
        player = p
        return p
    }
    /// Called by StandaloneAudio when switching to another input.
    func detach() {
        if playing { startPos = position }
        playing = false
        generation += 1
        player?.stop()
        if let p = player, let e = engine { e.detach(p) }
        player = nil
    }

    // MARK: TrackTransport

    var isPlaying: Bool { playing }

    var position: Double {
        guard playing, let p = player, let nt = p.lastRenderTime, let pt = p.playerTime(forNodeTime: nt) else { return startPos }
        var s = startPos + Double(pt.sampleTime) / pt.sampleRate
        if loop.on, loop.b > loop.a, s >= loop.b { s = loop.a + (s - loop.a).truncatingRemainder(dividingBy: loop.b - loop.a) }
        return min(max(0, s), duration)
    }

    func play(from seconds: Double) {
        if player == nil { activate?() }
        guard let p = player, let f = file else { return }
        generation += 1
        let gen = generation
        p.stop()
        var pos = min(max(0, seconds), max(0, duration - 0.01))
        let looping = loop.on && loop.b - loop.a > 0.05
        if looping && (pos < loop.a || pos >= loop.b) { pos = loop.a }
        if pos >= duration { pos = 0 }
        let startFrame = AVAudioFramePosition(pos * sampleRate)
        if looping {
            let a = AVAudioFramePosition(loop.a * sampleRate), b = min(length, AVAudioFramePosition(loop.b * sampleRate))
            if b - startFrame > 0 {
                p.scheduleSegment(f, startingFrame: startFrame, frameCount: AVAudioFrameCount(b - startFrame), at: nil)
            }
            if let buf = readBuffer(f, from: a, count: b - a) { p.scheduleBuffer(buf, at: nil, options: .loops) }
        } else {
            p.scheduleSegment(f, startingFrame: startFrame, frameCount: AVAudioFrameCount(max(1, length - startFrame)), at: nil,
                              completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.generation == gen else { return }
                    self.playing = false; self.startPos = 0
                    if self.repeatAll { self.play(from: 0) }   // whole track, then repeat
                }
            }
        }
        startPos = pos
        if let e = engine, !e.isRunning { try? e.start() }
        p.play()
        playing = true
    }

    func setRepeat(_ on: Bool) { repeatAll = on }

    func unload() {
        detach()
        file = nil; url = nil; length = 0; startPos = 0
        loop = (false, 0, 0)
    }

    func pause() {
        guard playing else { return }
        startPos = position
        generation += 1
        player?.stop()
        playing = false
    }

    func seek(_ seconds: Double) {
        if playing { play(from: seconds) } else { startPos = min(max(0, seconds), duration) }
    }

    func setLoop(_ a: Double, _ b: Double, on: Bool) {
        loop = (on, min(a, b), max(a, b))
        if playing {
            let p = position
            play(from: on && (p < loop.a || p >= loop.b) ? loop.a : p)
        }
    }

    /// Reads the loop region through its own file handle (the scheduled segment reads the other one).
    private func readBuffer(_ f0: AVAudioFile, from: AVAudioFramePosition, count: AVAudioFramePosition) -> AVAudioPCMBuffer? {
        guard count > 0, let u = url, let f = try? AVAudioFile(forReading: u),
              let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(count)) else { return nil }
        f.framePosition = from
        do { try f.read(into: buf, frameCount: AVAudioFrameCount(count)) } catch { return nil }
        return buf
    }
}
