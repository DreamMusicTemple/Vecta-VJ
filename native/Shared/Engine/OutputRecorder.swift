import AVFoundation
import Metal
import QuartzCore

/// Records the live output (H.264) and what you hear (AAC) to an MP4 in Documents/Recordings; when it finishes the
/// app offers the share sheet (Save Video, Save to Files, AirDrop…). Video frames arrive from the renderer's frame tap, audio from StandaloneAudio's record tap; both are stamped
/// with host time, so picture and sound stay in sync. Everything is written on one serial queue.
public final class OutputRecorder: @unchecked Sendable {
    private let q = DispatchQueue(label: "vektur.recorder")
    private var writer: AVAssetWriter?
    private var video: AVAssetWriterInput?
    private var audio: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var start: CFTimeInterval?
    private var lastVideo: CMTime = .invalid
    /// Sound format the file was opened with; buffers in another format (input switched mid-take) are skipped.
    private var audioRate: Double = 0
    private var audioChannels: AVAudioChannelCount = 0
    public private(set) var url: URL?
    /// Plug-in recording: frames of sound queued so far (their time stamps count from the first video frame).
    private var audioFrames: Int64 = 0
    /// Plug-in recording: host time (seconds) at which the first queued sample is heard. With it, each sample is
    /// placed at the moment it is heard and each picture at the moment its sound is heard (see PluginRecorder).
    private var audioAnchor: CFTimeInterval?
    public func setAudioAnchor(_ t: CFTimeInterval) { q.async { [self] in if audioAnchor == nil { audioAnchor = t } } }

    public init() {}

    /// The plug-in keeps its recordings in the shared App Group, so the Vektur VJ app can see them too.
    public static var sharedFolder: URL? {
        guard let dir = AppGroup.container?.appendingPathComponent("Recordings", isDirectory: true) else { return folder }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var folder: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Prepares a new file. `audioFormat` nil = picture only.
    public func begin(width: Int, height: Int, audioFormat: AVAudioFormat?, in folderURL: URL? = nil) throws {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        guard let dir = folderURL ?? OutputRecorder.folder else { throw CocoaError(.fileNoSuchFile) }
        let u = dir.appendingPathComponent("Vektur VJ \(f.string(from: Date())).mp4")
        let w = try AVAssetWriter(outputURL: u, fileType: .mp4)
        let bitrate = max(4_000_000, Int(Double(width * height) * 30 * 0.15))
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: 60],
        ])
        vi.expectsMediaDataInRealTime = true
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        guard w.canAdd(vi) else { throw CocoaError(.featureUnsupported) }
        w.add(vi)
        var ai: AVAssetWriterInput?
        if let af = audioFormat {
            let ch = min(2, max(1, Int(af.channelCount)))
            let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: ch, AVSampleRateKey: af.sampleRate, AVEncoderBitRateKey: 192_000,
            ])
            a.expectsMediaDataInRealTime = true
            if w.canAdd(a) { w.add(a); ai = a }
        }
        guard w.startWriting() else { throw w.error ?? CocoaError(.fileWriteUnknown) }
        q.sync {
            writer = w; video = vi; audio = ai; adaptor = ad; start = nil; lastVideo = .invalid; url = u; audioFrames = 0; audioAnchor = nil
            audioRate = audioFormat?.sampleRate ?? 0; audioChannels = audioFormat?.channelCount ?? 0
        }
    }

    /// One output frame (BGRA, CPU-readable). Called on the renderer's completion thread.
    public func appendVideo(_ tex: MTLTexture, at host: CFTimeInterval) {
        q.async { [self] in
            guard let w = writer, w.status == .writing, let vi = video, let ad = adaptor else { return }
            if start == nil { start = host; w.startSession(atSourceTime: .zero) }
            let t = CMTime(seconds: host - (start ?? host), preferredTimescale: 600)
            guard vi.isReadyForMoreMediaData, t > lastVideo || !lastVideo.isValid, let pool = ad.pixelBufferPool else { return }
            var pb: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb) == kCVReturnSuccess, let px = pb else { return }
            CVPixelBufferLockBaseAddress(px, [])
            if let base = CVPixelBufferGetBaseAddress(px) {
                tex.getBytes(base, bytesPerRow: CVPixelBufferGetBytesPerRow(px),
                             from: MTLRegionMake2D(0, 0, min(tex.width, CVPixelBufferGetWidth(px)), min(tex.height, CVPixelBufferGetHeight(px))), mipmapLevel: 0)
            }
            CVPixelBufferUnlockBaseAddress(px, [])
            if ad.append(px, withPresentationTime: t) { lastVideo = t }
        }
    }

    /// A block of sound. Called on an audio thread; the buffer is copied before it is queued.
    public func appendAudio(_ buf: AVAudioPCMBuffer, at when: AVAudioTime) {
        guard let copy = OutputRecorder.copy(buf) else { return }
        let host = when.isHostTimeValid ? AVAudioTime.seconds(forHostTime: when.hostTime) : CACurrentMediaTime()
        q.async { [self] in
            guard let w = writer, w.status == .writing, let ai = audio, let s0 = start, ai.isReadyForMoreMediaData,
                  copy.format.sampleRate == audioRate, copy.format.channelCount == audioChannels else { return }
            let t = host - s0
            guard t >= 0, let sb = OutputRecorder.sampleBuffer(copy, pts: CMTime(seconds: t, preferredTimescale: CMTimeScale(copy.format.sampleRate))) else { return }
            ai.append(sb)
        }
    }

    /// Closes the file. `done` gets the file (nil if nothing was recorded) on the main thread.
    public func finish(_ done: @escaping @Sendable (URL?) -> Void) {
        q.async { [self] in
            guard let w = writer else { DispatchQueue.main.async { done(nil) }; return }
            let u = url, hadFrames = start != nil
            video?.markAsFinished(); audio?.markAsFinished()
            writer = nil; video = nil; audio = nil; adaptor = nil
            if !hadFrames { w.cancelWriting(); if let u { try? FileManager.default.removeItem(at: u) }; DispatchQueue.main.async { done(nil) }; return }
            w.finishWriting { DispatchQueue.main.async { done(w.status == .completed ? u : nil) } }
        }
    }

    /// Interleaved stereo sound from the plug-in's own output (drained from the render kernel, not on the audio thread).
    /// Stamped by sample count from the first video frame, so the soundtrack stays locked to the host's clock.
    public func appendInterleaved(_ samples: [Float], sampleRate: Double) {
        let frames = samples.count / 2
        guard frames > 0, let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(frames)), let ch = buf.floatChannelData else { return }
        buf.frameLength = AVAudioFrameCount(frames)
        for f in 0..<frames { ch[0][f] = samples[2 * f]; ch[1][f] = samples[2 * f + 1] }
        q.async { [self] in
            guard let w = writer, w.status == .writing, let ai = audio, let s0 = start, sampleRate == audioRate else { return }
            var pts = CMTime(value: audioFrames, timescale: CMTimeScale(sampleRate))
            if let a = audioAnchor {   // placed where it is heard, relative to the first picture
                let t = a - s0 + Double(audioFrames) / sampleRate
                pts = CMTime(seconds: t, preferredTimescale: CMTimeScale(sampleRate))
            }
            audioFrames += Int64(frames)
            guard pts.seconds >= 0, ai.isReadyForMoreMediaData, let sb = OutputRecorder.sampleBuffer(buf, pts: pts) else { return }
            ai.append(sb)
        }
    }

    // MARK: audio buffers

    private static func copy(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let c = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength) else { return nil }
        c.frameLength = b.frameLength
        let src = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: b.audioBufferList))
        let dst = UnsafeMutableAudioBufferListPointer(c.mutableAudioBufferList)
        for i in 0..<min(src.count, dst.count) {
            if let s = src[i].mData, let d = dst[i].mData { memcpy(d, s, Int(min(src[i].mDataByteSize, dst[i].mDataByteSize))) }
        }
        return c
    }

    private static func sampleBuffer(_ b: AVAudioPCMBuffer, pts: CMTime) -> CMSampleBuffer? {
        var fmt: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: b.format.streamDescription, layoutSize: 0, layout: nil,
                                             magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &fmt) == noErr else { return nil }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: pts.timescale), presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        guard CMSampleBufferCreate(allocator: kCFAllocatorDefault, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
                                   formatDescription: fmt, sampleCount: CMItemCount(b.frameLength), sampleTimingEntryCount: 1,
                                   sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sb) == noErr,
              let s = sb else { return nil }
        guard CMSampleBufferSetDataBufferFromAudioBufferList(s, blockBufferAllocator: kCFAllocatorDefault, blockBufferMemoryAllocator: kCFAllocatorDefault,
                                                              flags: 0, bufferList: b.audioBufferList) == noErr else { return nil }
        return s
    }
}
