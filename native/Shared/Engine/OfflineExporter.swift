import AVFoundation
import Metal
import QuartzCore

/// Video export (standalone app): renders the set on a fixed clock — not in real time — so every frame is drawn and
/// encoded at full quality, however heavy the set, and the sound is rendered sample-exact alongside it: the imported
/// track (from its start) plus the synths and drums, with the transport started at the top. The analyser hears
/// exactly the samples of each frame, so the audio-reactive picture matches the soundtrack frame for frame.
///
/// The live audio engine is stopped meanwhile (the synth engine is driven from here instead), then restored.
public struct ExportOptions: Sendable {
    public var seconds: Double
    public var fps: Int = 60
    public var width = 1920, height = 1080
    public var hevc = false
    /// Start the drums and every synth sequence from the top (on beat 1) when the export starts.
    public var startTransport = true
    /// The imported track to play (nil: synths / drums only).
    public var trackURL: URL?
    /// Sample rate to render the sound at (the app's own, so the synths need no re-preparing).
    public var sampleRate: Double = 48_000
    public init(seconds: Double) { self.seconds = seconds }
}

public enum ExportError: LocalizedError {
    case cancelled, gpu, writer(String)
    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Export cancelled"
        case .gpu: return "The GPU did not finish a frame"
        case .writer(let s): return "The video file couldn't be written: \(s)"
        }
    }
}

@MainActor
public final class OfflineExporter {
    private let store: VJStore
    public private(set) var cancelled = false
    public init(store: VJStore) { self.store = store }
    public func cancel() { cancelled = true }

    /// Diagnostics (tests and the console): each stage of an export.
    public static var trace = false
    private func step(_ s: String) { if Self.trace { print("VJ-EXPORT-STEP " + s) } }

    public func run(_ o: ExportOptions, progress: @escaping (Double) -> Void) async throws -> URL {
        step("start")
        guard let engine = store.engine, let renderer = engine.offlineRenderer else { throw ExportError.gpu }
        let sr = o.sampleRate, fps = Double(o.fps)
        let total = max(1, Int((o.seconds * fps).rounded()))

        // ---- file
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        guard let dir = OutputRecorder.folder else { throw ExportError.writer("no Recordings folder") }
        let url = dir.appendingPathComponent("Vektur VJ export \(f.string(from: Date())).\(o.hevc ? "mov" : "mp4")")
        // Picture and sound are written to two files and joined at the end (no re-encoding): one writer with two
        // non-real-time inputs can stall, each waiting for the other to get ahead (AVAssetWriter interleaving).
        let tmp = FileManager.default.temporaryDirectory
        let vURL = tmp.appendingPathComponent("vj-export-video.\(o.hevc ? "mov" : "mp4")"), aURL = tmp.appendingPathComponent("vj-export-audio.m4a")
        try? FileManager.default.removeItem(at: vURL); try? FileManager.default.removeItem(at: aURL)
        let w: AVAssetWriter
        do { w = try AVAssetWriter(outputURL: vURL, fileType: o.hevc ? .mov : .mp4) } catch { throw ExportError.writer(error.localizedDescription) }
        let px = o.width * o.height
        let bitrate = Int(Double(px) * fps * (o.hevc ? 0.12 : 0.2))   // generous: offline, quality over size
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: o.hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264, AVVideoWidthKey: o.width, AVVideoHeightKey: o.height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: o.fps, AVVideoMaxKeyFrameIntervalKey: o.fps * 2],
        ])
        vi.expectsMediaDataInRealTime = false
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: o.width, kCVPixelBufferHeightKey as String: o.height,
        ])
        guard w.canAdd(vi) else { throw ExportError.writer("video settings not supported") }
        w.add(vi)
        let afmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
        var af: AVAudioFile?   // set to nil to close the file before the join
        do {
            af = try AVAudioFile(forWriting: aURL, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: sr, AVEncoderBitRateKey: 256_000],
                                 commonFormat: .pcmFormatFloat32, interleaved: false)
        } catch { throw ExportError.writer("audio: " + error.localizedDescription) }
        let abuf = AVAudioPCMBuffer(pcmFormat: afmt, frameCapacity: 4096)!
        func writeAudio(_ L: [Float], _ R: [Float], _ n: Int) throws {
            guard let ch = abuf.floatChannelData else { return }
            for j in 0..<n { ch[0][j] = L[j]; ch[1][j] = R[j] }
            abuf.frameLength = AVAudioFrameCount(n)
            try af?.write(from: abuf)
        }
        step("writers ready")
        guard w.startWriting() else { throw ExportError.writer(w.error?.localizedDescription ?? "start") }
        w.startSession(atSourceTime: .zero)

        // ---- engine into offline mode
        let oldSize = engine.requestedOutputSize
        let oldFeed = engine.audio.feed, oldAux = engine.audio.auxRing, oldRate = engine.audio.sampleRateInUse
        engine.beginOffline()
        engine.setOutputSize(o.width, o.height)
        engine.audio.feed = .none; engine.audio.auxRing = nil; engine.audio.setAnalyzerRate(sr)
        let track = o.trackURL.flatMap { TrackReader(url: $0, rate: sr) }
        store.spectra.prepare(sampleRate: sr, maxFrames: 4096)   // nothing else renders it now (the live engine is stopped)
        if o.startTransport { store.spectra.transport(false); renderSilence(Int(sr * 0.05)); store.setTransport(true) }
        final class Slot: @unchecked Sendable { var tex: MTLTexture? }   // written on the GPU completion thread, read after the semaphore
        let captured = Slot(), sem = DispatchSemaphore(value: 0)
        renderer.recordHook = { tex, _ in captured.tex = tex; sem.signal() }
        defer {
            renderer.recordHook = nil
            engine.setOutputSize(oldSize.width, oldSize.height)
            engine.audio.feed = oldFeed; engine.audio.auxRing = oldAux; engine.audio.setAnalyzerRate(oldRate)
            if o.startTransport { store.spectra.transport(false) }
            engine.endOffline()
        }

        step("engine offline")
        // ---- frames
        var L = [Float](repeating: 0, count: 4096), R = L, mono = L
        var tL = [Float](repeating: 0, count: 4096), tR = tL
        var sampleDone = 0
        for i in 0..<total {
            if cancelled { w.cancelWriting(); try? FileManager.default.removeItem(at: vURL); try? FileManager.default.removeItem(at: aURL); throw ExportError.cancelled }
            let t = Double(i) / fps
            // sound up to this frame's moment, then the frame (it sees the analysis of exactly that sound)
            let sampleEnd = Int((t * sr).rounded())
            var n = sampleEnd - sampleDone
            while n > 0 {
                let k = min(n, 4096)
                store.spectra.render(&L, &R, frames: k)
                if let tr = track { tr.read(&tL, &tR, k); for j in 0..<k { L[j] += tL[j]; R[j] += tR[j] } }
                for j in 0..<k { mono[j] = 0.5 * (L[j] + R[j]) }
                mono.withUnsafeBufferPointer { engine.audio.pushOffline($0.baseAddress!, k) }
                try writeAudio(L, R, k)
                sampleDone += k; n -= k
            }
            if let tr = track { engine.offlineTrackBeat = store.track.secToBeat(min(t, tr.duration)) + store.trackShift }
            captured.tex = nil
            if i % 15 == 0 { step("frame \(i)") }
            engine.offlineFrame(t: t, dt: 1 / fps)
            // the GPU finishes the frame (its completion copies it to a CPU-readable texture)
            var waited = 0
            while sem.wait(timeout: .now() + .milliseconds(5)) == .timedOut {
                waited += 5; if waited > 5000 { w.cancelWriting(); throw ExportError.gpu }
                await Task.yield()
            }
            guard let tex = captured.tex else { throw ExportError.gpu }
            if i == 0 { step("first frame back from the GPU") }
            while !vi.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000); if w.status == .failed { throw ExportError.writer(w.error?.localizedDescription ?? "") } }
            guard let pool = ad.pixelBufferPool else { throw ExportError.writer("no pixel buffers") }
            var pbo: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbo) == kCVReturnSuccess, let pb = pbo else { throw ExportError.writer("pixel buffer") }
            CVPixelBufferLockBaseAddress(pb, [])
            if let base = CVPixelBufferGetBaseAddress(pb) {
                tex.getBytes(base, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                             from: MTLRegionMake2D(0, 0, min(tex.width, CVPixelBufferGetWidth(pb)), min(tex.height, CVPixelBufferGetHeight(pb))), mipmapLevel: 0)
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            guard ad.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(o.fps))) else { throw ExportError.writer(w.error?.localizedDescription ?? "append") }
            if i % 4 == 0 { progress(Double(i + 1) / Double(total)); try await Task.sleep(nanoseconds: 200_000) }   // lets the progress bar draw
        }
        // the sound to the end of the last frame
        let endSample = Int((Double(total) / fps * sr).rounded())
        while sampleDone < endSample {
            let k = min(endSample - sampleDone, 4096)
            store.spectra.render(&L, &R, frames: k)
            if let tr = track { tr.read(&tL, &tR, k); for j in 0..<k { L[j] += tL[j]; R[j] += tR[j] } }
            try writeAudio(L, R, k)
            sampleDone += k
        }
        step("frames done")
        vi.markAsFinished()
        af = nil
        await w.finishWriting()
        guard w.status == .completed else { throw ExportError.writer(w.error?.localizedDescription ?? "finish") }
        step("video written")
        // join picture and sound (passthrough: nothing is encoded again)
        let comp = AVMutableComposition()
        let va = AVURLAsset(url: vURL), aa = AVURLAsset(url: aURL)
        let dur = CMTime(value: CMTimeValue(total), timescale: CMTimeScale(o.fps))
        if let src = try await va.loadTracks(withMediaType: .video).first, let dst = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try dst.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: src, at: .zero)
        }
        if let src = try await aa.loadTracks(withMediaType: .audio).first, let dst = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let ad = try await aa.load(.duration)
            try dst.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(ad, dur)), of: src, at: .zero)
        }
        guard let es = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { throw ExportError.writer("join") }
        es.outputURL = url; es.outputFileType = o.hevc ? .mov : .mp4
        final class Box: @unchecked Sendable { let s: AVAssetExportSession; init(_ s: AVAssetExportSession) { self.s = s } }
        let box = Box(es)
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in box.s.exportAsynchronously { c.resume() } }
        step("joined")
        try? FileManager.default.removeItem(at: vURL); try? FileManager.default.removeItem(at: aURL)
        guard es.status == .completed else { throw ExportError.writer(es.error?.localizedDescription ?? "join") }
        progress(1)
        return url
    }

    private func renderSilence(_ n: Int) {
        var l = [Float](repeating: 0, count: 4096), r = l, left = n
        while left > 0 { let k = min(left, 4096); store.spectra.render(&l, &r, frames: k); left -= k }
    }

}

/// The imported track as stereo float at the export's rate, read in order.
final class TrackReader {
    private let file: AVAudioFile
    private let conv: AVAudioConverter
    private let out: AVAudioFormat
    private var pending: AVAudioPCMBuffer
    private var pendingPos = 0
    private var ended = false
    let duration: Double

    init?(url: URL, rate: Double) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let f = try? AVAudioFile(forReading: url), let o = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2),
              let c = AVAudioConverter(from: f.processingFormat, to: o), let p = AVAudioPCMBuffer(pcmFormat: o, frameCapacity: 8192) else { return nil }
        file = f; conv = c; out = o; pending = p; p.frameLength = 0
        duration = Double(f.length) / f.processingFormat.sampleRate
    }
    private func refill() {
        guard !ended else { return }
        pending.frameLength = 0; pendingPos = 0
        let file = self.file
        var err: NSError?
        let st = conv.convert(to: pending, error: &err) { want, status in
            guard let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: want) else { status.pointee = .noDataNow; return nil }
            do { try file.read(into: b, frameCount: want) } catch { status.pointee = .endOfStream; return nil }
            if b.frameLength == 0 { status.pointee = .endOfStream; return nil }
            status.pointee = .haveData; return b
        }
        if st == .endOfStream || st == .error || pending.frameLength == 0 { ended = pending.frameLength == 0 }
    }
    /// n frames into l / r (silence after the end).
    func read(_ l: inout [Float], _ r: inout [Float], _ n: Int) {
        var k = 0
        while k < n {
            if pendingPos >= Int(pending.frameLength) { refill(); if ended || pending.frameLength == 0 { break } }
            guard let ch = pending.floatChannelData else { break }
            let take = min(n - k, Int(pending.frameLength) - pendingPos)
            for j in 0..<take { l[k + j] = ch[0][pendingPos + j]; r[k + j] = ch[1][pendingPos + j] }
            k += take; pendingPos += take
        }
        for j in k..<n { l[j] = 0; r[j] = 0 }
    }
}
