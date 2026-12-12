import Foundation
import AVFoundation
@_implementationOnly import VectaCBridge

/// ● REC inside the plug-in: the Output picture plus what leaves the plug-in on its DAW channel (the track it sits on,
/// with the built-in synth and drums mixed in) → an MP4 in the shared Recordings folder, then the share sheet.
@MainActor
final class PluginRecorder {
    private let recorder = OutputRecorder()
    private let kernel: PluginKernel
    private var timer: DispatchSourceTimer?
    private var scratch = [Float](repeating: 0, count: 1 << 15)
    private(set) var running = false
    init(kernel: PluginKernel) { self.kernel = kernel }

    func start(store: VJStore) throws {
        store.engine.prepareFullSize()
        let size = store.engine.outputPixelSize
        let sr = kernel.sampleRate > 0 ? kernel.sampleRate : 48000
        try recorder.begin(width: size.width, height: size.height,
                           audioFormat: AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2), in: OutputRecorder.sharedFolder)
        let rec = recorder
        // Look-ahead: the host renders each block before it is heard (its buffer and output latency). The picture
        // reacts to the sound as it is rendered, so each frame is placed `lead` later — when its sound is heard —
        // and the sound is placed by the host time it is heard at. Picture and sound then line up in the file.
        let k0 = OpaquePointer(kernel.raw)
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        let tickSec = Double(tb.numer) / Double(tb.denom) / 1e9
        store.engine.setFrameTap { tex, t in
            let lead = max(0, min(0.5, Double(vd_kernel_lead_ticks(k0)) * tickSec))
            rec.appendVideo(tex, at: t + lead)
        }
        vd_kernel_rec_enable(k0, 1)
        // drain the kernel's queue every 20 ms off the main thread (it holds ~5 s, so a busy moment loses nothing)
        let k = kernel
        var buf = scratch
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "vektur.plugin-record", qos: .userInitiated))
        t.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
        t.setEventHandler {
            let anchor = vd_kernel_rec_anchor(OpaquePointer(k.raw))
            if anchor != 0 { rec.setAudioAnchor(Double(anchor) * tickSec) }
            while true {
                let n = buf.withUnsafeMutableBufferPointer { vd_kernel_rec_read(OpaquePointer(k.raw), $0.baseAddress, UInt32($0.count)) }
                if n == 0 { break }
                rec.appendInterleaved(Array(buf.prefix(Int(n))), sampleRate: sr)
                if n < UInt32(buf.count) { break }
            }
        }
        t.resume()
        timer = t
        running = true
    }

    func stop(_ done: @escaping @Sendable (URL?) -> Void) {
        vd_kernel_rec_enable(OpaquePointer(kernel.raw), 0)
        timer?.cancel(); timer = nil
        running = false
        // the last queued sound
        let sr = kernel.sampleRate > 0 ? kernel.sampleRate : 48000
        var tail = [Float](repeating: 0, count: 1 << 15)
        let n = tail.withUnsafeMutableBufferPointer { vd_kernel_rec_read(OpaquePointer(kernel.raw), $0.baseAddress, UInt32($0.count)) }
        if n > 0 { recorder.appendInterleaved(Array(tail.prefix(Int(n))), sampleRate: sr) }
        recorder.finish(done)
    }
}

extension VJStore {
    /// Plug-in mode: installs ● REC (the app installs its own recorder for the standalone build).
    func installPluginRecorder(kernel: PluginKernel) {
        let pr = PluginRecorder(kernel: kernel)
        pluginRecorder = pr
        onRecordToggle = { [weak self] in
            guard let self else { return }
            if pr.running { self.stopPluginRecording(pr) } else { self.startPluginRecording(pr) }
        }
    }

    private func startPluginRecording(_ pr: PluginRecorder) {
        do { try pr.start(store: self) } catch { flash("Recording couldn't start: \(error.localizedDescription)"); return }
        recording = true; recordingSeconds = 0
        let started = Date()
        recordClock = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recordingSeconds = Int(Date().timeIntervalSince(started)) }
        }
        flash("Recording the picture with this channel's sound")
    }

    private func stopPluginRecording(_ pr: PluginRecorder) {
        recordClock?.invalidate(); recordClock = nil
        engine.setFrameTap(nil)
        pr.stop { url in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.recording = false
                if let url { self.recordedURL = url; self.flash("Recording finished: save or share it") }
                else { self.flash("Nothing was recorded") }
            }
        }
    }
}
