import AVFoundation
import CoreText
import Metal
import MetalKit
import UIKit
import ImageIO

/// Turns non-generator clips (video files, images, cameras / USB capture cards, text) into Metal textures.
final class MediaManager: NSObject {
    private let device: MTLDevice
    private var cache: CVMetalTextureCache?
    private let loader: MTKTextureLoader
    private var videos: [String: VideoSource] = [:]
    private var images: [String: (texture: MTLTexture, aspect: Float)] = [:]
    private var gifs: [String: GifSource] = [:]
    private var texts: [String: (text: String, tex: MTLTexture)] = [:]
    private var cameras: [String: CameraSource] = [:]
    let camerasAllowed: Bool
    /// Offline export: the frame number (nil = live). Video clips then decode their frames in order from the file
    /// (AVAssetReader) on the export's clock, instead of playing in real time.
    var offlineFrame: Int? { didSet { if offlineFrame == nil { for v in videos.values { v.endOffline() } } } }
    var offlineDt: Double = 1.0 / 30

    init(device: MTLDevice, camerasAllowed: Bool) {
        self.device = device
        self.camerasAllowed = camerasAllowed
        loader = MTKTextureLoader(device: device)
        super.init()
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
    }

    static func url(for file: String) -> URL? { AppGroup.media?.appendingPathComponent(file) }

    /// Copies an imported file into the shared Media folder and returns its stored name.
    static func importFile(_ url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        AppGroup.ensureFolders()
        guard let dir = AppGroup.media else { throw CocoaError(.fileNoSuchFile) }
        let name = UID.make() + "-" + url.lastPathComponent
        try FileManager.default.copyItem(at: url, to: dir.appendingPathComponent(name))
        return name
    }

    static func isGIF(_ file: String) -> Bool { (file as NSString).pathExtension.lowercased() == "gif" }

    static func isVideo(_ file: String) -> Bool {
        let ext = (file as NSString).pathExtension.lowercased()
        return ["mov", "mp4", "m4v", "hevc", "avi"].contains(ext)
    }

    /// Texture for a clip this frame, or nil (renders black).
    func texture(for clip: Clip, speed: Float, time: Double = 0, beat: Double = 0, features: AudioFeatures? = nil) -> (texture: MTLTexture, aspect: Float)? {
        switch clip.kind {
        case .text:
            return textTexture(clip, time: time, beat: beat)
        case .svg:
            return svgTexture(clip, beat: beat, features: features)
        case .camera:
            guard camerasAllowed else { return nil }
            let cam = cameras[clip.id] ?? {
                let c = CameraSource(deviceID: clip.device, cache: cache)
                cameras[clip.id] = c
                return c
            }()
            return cam.texture()
        case .media:
            guard let file = clip.file, let url = MediaManager.url(for: file), FileManager.default.fileExists(atPath: url.path) else { return nil }
            if MediaManager.isVideo(file) {
                let v = videos[clip.id] ?? {
                    let s = VideoSource(url: url, cache: cache)
                    videos[clip.id] = s
                    return s
                }()
                if let fr = offlineFrame { return v.offlineTexture(frame: fr, dt: offlineDt, speed: speed) }
                v.setSpeed(speed)
                return v.texture()
            }
            if MediaManager.isGIF(file) {
                let g = gifs[clip.id] ?? {
                    let s = GifSource(url: url, loader: loader)
                    gifs[clip.id] = s
                    return s
                }()
                if let t = g.texture(at: time) { return t }
            }
            if let i = images[clip.id] { return i }
            guard let tex = try? loader.newTexture(URL: url, options: [.SRGB: false, .origin: MTKTextureLoader.Origin.topLeft]) else { return nil }
            let r = (texture: tex, aspect: Float(tex.width) / Float(max(tex.height, 1)))
            images[clip.id] = r
            return r
        case .gen, .patch:
            return nil
        }
    }

    /// Scratch: move a video clip's playhead by `seconds`.
    func scrub(clipID: String, by seconds: Double) { videos[clipID]?.scrub(by: seconds) }
    func restart(clipID: String) { videos[clipID]?.restart() }

    /// Drops sources for clips that are no longer in any slot (and pauses those that are not playing).
    /// Low memory: let Core Video drop the camera / video frame textures it is holding for reuse.
    func flushCaches() { if let c = cache { CVMetalTextureCacheFlush(c, 0) } }

    func retain(liveClipIDs: Set<String>, playing: Set<String>) {
        for k in videos.keys where !liveClipIDs.contains(k) { videos[k]?.stop(); videos[k] = nil }
        for k in images.keys where !liveClipIDs.contains(k) { images[k] = nil }
        for k in gifs.keys where !liveClipIDs.contains(k) { gifs[k] = nil }
        for k in texts.keys where !liveClipIDs.contains(k) { texts[k] = nil }
        for k in svgs.keys where !liveClipIDs.contains(k) { svgs[k] = nil }
        for k in cameras.keys where !liveClipIDs.contains(k) { cameras[k]?.stop(); cameras[k] = nil }
        for (k, v) in videos { v.setActive(playing.contains(k)) }
        for (k, c) in cameras { c.setActive(playing.contains(k)) }
    }

    // MARK: SVG

    /// Output width ÷ height (set by the engine), so SVG clips are drawn at the output's shape.
    var outputAspect: Double = 16.0 / 9
    private final class SVGState { var src = ""; var drawing: SVGDrawing?; var tex: MTLTexture?; var key: String?; var px: [UInt8] = [] }
    private var svgs: [String: SVGState] = [:]
    static func svgDrawing(_ text: String) -> SVGDrawing? { SVGParser.parse(text) }

    /// Draws an SVG clip's paths for this beat with CoreGraphics (same rules as drawSVGCanvas in web/svg.js);
    /// the `vj_svg` shader adds glow, tint, feather and the mask. Static drawings are only redrawn when they change.
    private func svgTexture(_ clip: Clip, beat: Double, features: AudioFeatures?) -> (texture: MTLTexture, aspect: Float)? {
        let low = Double(features?.low ?? 0)
        let st = svgs[clip.id] ?? SVGState()
        svgs[clip.id] = st
        let src = clip.svg ?? ""
        if st.src != src || (st.drawing == nil && st.key == nil) { st.src = src; st.drawing = SVGParser.parse(src); st.key = nil }
        let (W, H) = SVGParser.canvasSize(aspect: outputAspect)
        if st.tex == nil || st.tex!.width != W || st.tex!.height != H {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
            d.usage = .shaderRead
            st.tex = device.makeTexture(descriptor: d); st.key = nil
            st.px = [UInt8](repeating: 0, count: W * H * 4)
        }
        guard let tex = st.tex else { return nil }
        var v: [String: Double] = [:]
        for d in Library.svgParams {
            v[d.name] = Double(features.map { Modulator.value(clip.params, clip.mods, d, $0) } ?? min(max(clip.params[d.name] ?? d.def, d.min), d.max))
        }
        let anim = clip.anim ?? "draw"
        let key: String? = anim == "static" && !((v["Audio"] ?? 0) > 0)
            ? ([String(src.count), String(W), String(H)] + Library.svgParams.map { String(format: "%.3f", v[$0.name] ?? 0) }).joined(separator: "|") : nil
        if key != nil && key == st.key { return (texture: tex, aspect: Float(W) / Float(H)) }
        let ok: Bool = st.px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            guard let data = st.drawing else { return true }
            // y down, like the canvas: row 0 of the bitmap is the top of the picture after upload
            ctx.translateBy(x: 0, y: CGFloat(H)); ctx.scaleBy(x: 1, y: -1)
            let vb = data.vb, size = v["Size"] ?? 1
            let sc = min(Double(W) * 0.9 / vb[2], Double(H) * 0.9 / vb[3]) * size
            ctx.translateBy(x: CGFloat(W) / 2, y: CGFloat(H) / 2)
            ctx.rotate(by: CGFloat((v["Rotate"] ?? 0) * .pi / 180))
            ctx.scaleBy(x: CGFloat(sc), y: CGFloat(sc))
            ctx.translateBy(x: CGFloat(-(vb[0] + vb[2] / 2)), y: CGFloat(-(vb[1] + vb[3] / 2)))
            let white = (v["Hue"] ?? -1) >= 0 || (v["Mask"] ?? 0) >= 0.5
            let lw = (v["Width"] ?? 3) * (1 + (v["Audio"] ?? 0) * low * 2) / sc
            ctx.setLineJoin(.round); ctx.setLineCap(.round)
            func addPoly(_ p: SVGSubpath, close: Bool) {
                ctx.move(to: CGPoint(x: p.pts[0], y: p.pts[1]))
                var k = 2
                while k < p.pts.count { ctx.addLine(to: CGPoint(x: p.pts[k], y: p.pts[k + 1])); k += 2 }
                if close { ctx.closePath() }
            }
            var idx = 0
            for sh in data.shapes {
                let anims = sh.subs.map { p -> SVGParser.PathAnim in defer { idx += 1 }; return SVGParser.pathAnim(anim, idx, data.count, p.len, beat: beat, v: v) }
                let fc = sh.fill ?? sh.stroke
                let fsubs = sh.fill != nil ? sh.subs : sh.subs.filter { $0.closed }
                if (v["Fill"] ?? 0) > 0.001, let fc, !fsubs.isEmpty {
                    let col = SVGParser.stageColor(fc, white: white)
                    let fa = anims.reduce(0) { $0 + $1.f * $1.a } / Double(anims.count)
                    ctx.setAlpha(CGFloat(min(1, (v["Fill"] ?? 0) * fc[3] * fa)))
                    ctx.setFillColor(red: CGFloat((col[0] * 255).rounded() / 255), green: CGFloat((col[1] * 255).rounded() / 255), blue: CGFloat((col[2] * 255).rounded() / 255), alpha: 1)
                    ctx.beginPath(); for p in fsubs { addPoly(p, close: true) }
                    ctx.fillPath(using: sh.evenodd ? .evenOdd : .winding)
                }
                let sc0 = sh.stroke ?? sh.fill
                let col = SVGParser.stageColor(sc0, white: white)
                ctx.setStrokeColor(red: CGFloat((col[0] * 255).rounded() / 255), green: CGFloat((col[1] * 255).rounded() / 255), blue: CGFloat((col[2] * 255).rounded() / 255), alpha: 1)
                for (k, p) in sh.subs.enumerated() {
                    let an = anims[k]
                    if an.f <= 0.001 || an.a <= 0.001 { continue }
                    ctx.setAlpha(CGFloat(min(1, an.a * (sc0?[3] ?? 1))))
                    ctx.setLineWidth(CGFloat(lw * an.w))
                    if let d = an.dash {
                        let period = d[0] + d[1]
                        let ph = (an.off.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
                        ctx.setLineDash(phase: CGFloat(ph), lengths: [CGFloat(d[0]), CGFloat(d[1])])
                    } else { ctx.setLineDash(phase: 0, lengths: []) }
                    ctx.beginPath(); addPoly(p, close: p.closed)
                    ctx.strokePath()
                }
            }
            ctx.setLineDash(phase: 0, lengths: []); ctx.setAlpha(1)
            return true
        }
        guard ok else { return nil }
        st.px.withUnsafeBytes { tex.replace(region: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: W * 4) }
        st.key = key
        return (texture: tex, aspect: Float(W) / Float(H))
    }

    // MARK: text

    /// Bundled fonts, loaded once from the framework's Fonts folder (no global registration needed).
    private static var fontCache: [String: CGFont] = [:]
    static func ctFont(_ key: String?, size: CGFloat) -> CTFont {
        if let k = key, let cg = ImportedFontRegistry.font(k) { return CTFontCreateWithGraphicsFont(cg, size, nil, nil) }   // a font imported into the set
        let e = TextFonts.entry(key)
        if let file = e.file {
            if fontCache[file] == nil,
               let url = Bundle(for: MediaManager.self).url(forResource: file, withExtension: "ttf") ?? Bundle(for: MediaManager.self).url(forResource: file, withExtension: "ttf", subdirectory: "Fonts"),
               let provider = CGDataProvider(url: url as CFURL), let cg = CGFont(provider) {
                fontCache[file] = cg
            }
            if let cg = fontCache[file] { return CTFontCreateWithGraphicsFont(cg, size, nil, nil) }
        }
        return UIFont.systemFont(ofSize: size, weight: .bold) as CTFont
    }

    /// Renders a text clip: fill → red channel, outline → green channel (the `vj_text` shader colours them).
    /// Re-renders only when the visible string, font, outline or tracking changes.
    private func textTexture(_ clip: Clip, time: Double, beat: Double) -> (texture: MTLTexture, aspect: Float)? {
        func pv(_ n: String) -> Float { let d = Library.textParams.first { $0.name == n }!; return min(max(clip.params[n] ?? d.def, d.min), d.max) }
        let shown = TextAnimator.shown(text: clip.text ?? "", anim: clip.anim, speed: pv("Speed"), amount: pv("Amount"), clipTime: time, beat: beat)
        let outline = CGFloat(pv("Outline")), tracking = CGFloat(pv("Tracking"))
        let key = "\(shown)|\(clip.font ?? "chakra")|\(String(format: "%.2f|%.3f", outline, tracking))"
        if let t = texts[clip.id], t.text == key { return (texture: t.tex, aspect: Float(16) / 9) }
        let w = 1280, h = 720
        let tex: MTLTexture
        if let t = texts[clip.id] { tex = t.tex } else {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            d.usage = .shaderRead
            guard let t = device.makeTexture(descriptor: d) else { return nil }
            tex = t
        }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            ctx.setFillColor(UIColor.black.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let lines = shown.components(separatedBy: "\n")
            func line(_ l: String, _ size: CGFloat, _ color: CGColor, stroke: CGFloat) -> CTLine {
                let font = MediaManager.ctFont(clip.font, size: size)
                var attrs: [NSAttributedString.Key: Any] = [.font: font, .kern: tracking * size, .foregroundColor: color]
                if stroke > 0 { attrs[.strokeWidth] = stroke; attrs[.strokeColor] = color }
                return CTLineCreateWithAttributedString(NSAttributedString(string: l, attributes: attrs))
            }
            func width(_ l: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) }
            var size: CGFloat = 150
            let widest = max(1, lines.map { width(line($0, size, UIColor.white.cgColor, stroke: 0)) }.max() ?? 1)
            size = floor(size * min(1, 1180 / widest, 660 / (CGFloat(lines.count) * size * 1.18)))
            let fillA = 1 - (outline > 0.5 ? min(1, (outline - 0.5) / 0.5) : 0)
            let red = CGColor(red: fillA, green: 0, blue: 0, alpha: 1), green = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
            // stroke width in % of font size (positive = stroke only), matching the web build's lineWidth ≈ outline × 7 % of size
            let strokePct = max(1.5 / size * 100, outline * 7) * 1.0
            for pass in 0..<2 {
                if pass == 1 { if outline <= 0.001 { break }; ctx.setBlendMode(.plusLighter) }
                for (i, l) in lines.enumerated() {
                    let ln = line(l, size, pass == 0 ? red : green, stroke: pass == 0 ? 0 : strokePct)
                    var asc: CGFloat = 0, desc: CGFloat = 0
                    let lw = CGFloat(CTLineGetTypographicBounds(ln, &asc, &desc, nil)) - (l.isEmpty ? 0 : tracking * size)
                    // CoreGraphics is y-up; row 0 of the bitmap is the top of the picture after upload, so lay out from the top.
                    let cyTop = CGFloat(h) / 2 + (CGFloat(i) - CGFloat(lines.count - 1) / 2) * size * 1.18
                    let baseline = CGFloat(h) - cyTop - (asc - desc) / 2
                    ctx.textPosition = CGPoint(x: (CGFloat(w) - lw) / 2, y: baseline)
                    CTLineDraw(ln, ctx)
                }
            }
            ctx.setBlendMode(.normal)
            return true
        }
        guard ok else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w * 4)
        texts[clip.id] = (key, tex)
        return (texture: tex, aspect: Float(16) / 9)
    }

    /// Thumbnail for media clips (generators are thumbnailed by the renderer).
    static func thumbnail(for clip: Clip) async -> CGImage? {
        guard clip.kind == .media, let f = clip.file, let url = url(for: f) else { return nil }
        if isVideo(f) {
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 320, height: 180)
            return try? await gen.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
        }
        return UIImage(contentsOfFile: url.path)?.cgImage
    }
}

// MARK: - video files

final class VideoSource: NSObject {
    private let url: URL
    private let player: AVPlayer
    private let output: AVPlayerItemVideoOutput
    private weak var cacheRef: AnyObject?
    private let cache: CVMetalTextureCache?
    private var last: (MTLTexture, Float)?
    private var cvTex: CVMetalTexture?
    private var speed: Float = 1
    private var active = false
    private var canReverse = false
    private var endObserver: NSObjectProtocol?

    init(url: URL, cache: CVMetalTextureCache?) {
        self.cache = cache
        self.url = url
        let item = AVPlayerItem(url: url)
        output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        item.add(output)
        player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .none
        super.init()
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.player.seek(to: .zero)
        }
        Task { [weak self] in
            let reverse = (try? await item.asset.load(.isPlayable)) == true && item.canPlayReverse
            // Videos shot on a phone (from Photos) are stored sideways with a rotation flag: play them upright.
            // Only rotated videos get a video composition, so others cost nothing extra.
            var upright: AVVideoComposition?
            if let track = try? await item.asset.loadTracks(withMediaType: .video).first,
               let t = try? await track.load(.preferredTransform), !t.isIdentity {
                upright = try? await AVVideoComposition.videoComposition(withPropertiesOf: item.asset)
            }
            let finalUpright = upright
            await MainActor.run { [weak self] in
                self?.canReverse = reverse
                if let finalUpright { item.videoComposition = finalUpright }
            }
        }
    }

    deinit { if let o = endObserver { NotificationCenter.default.removeObserver(o) } }

    func setActive(_ a: Bool) {
        guard a != active else { return }
        active = a
        if a { applyRate() } else { player.pause() }
    }

    func setSpeed(_ s: Float) {
        guard abs(s - speed) > 0.001 else { return }
        speed = s
        if active { applyRate() }
    }

    private func applyRate() {
        if speed < 0 && !canReverse { player.pause(); return } // reverse handled by stepping in texture()
        player.rate = max(-8, min(8, speed))
    }

    func restart() { player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) }

    func scrub(by seconds: Double) {
        guard let item = player.currentItem else { return }
        let dur = item.duration.seconds
        guard dur.isFinite, dur > 0 else { return }
        var t = player.currentTime().seconds + seconds
        t = t.truncatingRemainder(dividingBy: dur); if t < 0 { t += dur }
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() { player.pause(); player.replaceCurrentItem(with: nil); endOffline() }

    // MARK: offline (export): every frame decoded in order, on the export's clock
    private var off: OfflineVideoReader?
    private var offFrame = -1
    private var offTime: Double?
    func offlineTexture(frame: Int, dt: Double, speed: Float) -> (texture: MTLTexture, aspect: Float)? {
        if off == nil {
            player.pause()
            off = OfflineVideoReader(url: url)
            offTime = player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0
        }
        if frame != offFrame {   // once per export frame, however many layers show this clip
            offFrame = frame
            offTime = (offTime ?? 0) + dt * Double(speed)
        }
        guard let r = off, let pb = r.frame(at: offTime ?? 0), let cache else { return last.map { (texture: $0.0, aspect: $0.1) } }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var cv: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, w, h, 0, &cv)
        if let cv, let tex = CVMetalTextureGetTexture(cv) { cvTex = cv; last = (tex, Float(w) / Float(max(h, 1))) }
        return last.map { (texture: $0.0, aspect: $0.1) }
    }
    func endOffline() {
        guard off != nil else { return }
        off = nil; offFrame = -1
        if let t = offTime { player.seek(to: CMTime(seconds: t, preferredTimescale: 600)) }
        offTime = nil
        if active { applyRate() }
    }

    func texture() -> (texture: MTLTexture, aspect: Float)? {
        if active && speed < 0 && !canReverse { scrub(by: Double(speed) / 60) }
        let t = output.itemTime(forHostTime: CACurrentMediaTime())
        if output.hasNewPixelBuffer(forItemTime: t), let pb = output.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil), let cache {
            let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
            var cv: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, w, h, 0, &cv)
            if let cv, let tex = CVMetalTextureGetTexture(cv) {
                cvTex = cv
                last = (tex, Float(w) / Float(max(h, 1)))
            }
        }
        guard let l = last else { return nil }
        return (texture: l.0, aspect: l.1)
    }
}

// MARK: - cameras and USB (UVC) capture cards

final class CameraSource: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "vectavj.camera")
    private let cache: CVMetalTextureCache?
    private let lock = NSLock()
    private var latest: CVPixelBuffer?
    private var cvTex: CVMetalTexture?
    private var last: (MTLTexture, Float)?
    private var active = false

    /// Built-in cameras plus external USB video devices (capture cards, webcams; iPadOS 17+).
    static func devices() -> [AVCaptureDevice] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInUltraWideCamera]
        types.append(.external)
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
    }

    init(deviceID: String?, cache: CVMetalTextureCache?) {
        self.cache = cache
        super.init()
        queue.async { [weak self] in self?.configure(deviceID: deviceID) }
    }

    private func configure(deviceID: String?) {
        let all = CameraSource.devices()
        guard let dev = all.first(where: { $0.uniqueID == deviceID }) ?? all.first(where: { $0.position == .back }) ?? all.first,
              let input = try? AVCaptureDeviceInput(device: dev) else { return }
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        if session.canAddInput(input) { session.addInput(input) }
        let out = AVCaptureVideoDataOutput()
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        out.alwaysDiscardsLateVideoFrames = true
        out.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(out) { session.addOutput(out) }
        session.commitConfiguration()
    }

    func setActive(_ a: Bool) {
        guard a != active else { return }
        active = a
        queue.async { [session] in a ? session.startRunning() : session.stopRunning() }
    }

    func stop() { queue.async { [session] in session.stopRunning() } }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.lock(); latest = pb; lock.unlock()
    }

    func texture() -> (texture: MTLTexture, aspect: Float)? {
        lock.lock(); let pb = latest; latest = nil; lock.unlock()
        if let pb, let cache {
            let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
            var cv: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, w, h, 0, &cv)
            if let cv, let tex = CVMetalTextureGetTexture(cv) { cvTex = cv; last = (tex, Float(w) / Float(max(h, 1))) }
        }
        guard let l = last else { return nil }
        return (texture: l.0, aspect: l.1)
    }
}


// MARK: - animated GIFs

/// Decodes an animated GIF with ImageIO into one texture per frame (up to 300) and plays it on the clip clock,
/// so clip speed, reverse and scratching work like video.
final class GifSource {
    private var frames: [(tex: MTLTexture, start: Double, dur: Double)] = []
    private var total: Double = 0
    private var aspect: Float = 1

    init(url: URL, loader: MTKTextureLoader) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let n = min(CGImageSourceGetCount(src), 300)
        var t = 0.0
        for i in 0..<n {
            guard let img = CGImageSourceCreateImageAtIndex(src, i, nil),
                  let tex = try? loader.newTexture(cgImage: img, options: [.SRGB: false, .origin: MTKTextureLoader.Origin.topLeft]) else { continue }
            var d = 0.1
            if let p = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any], let g = p[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                d = (g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
                if d < 0.02 { d = 0.1 }   // browsers treat tiny delays as 0.1 s
            }
            frames.append((tex, t, d)); t += d
            if i == 0 { aspect = Float(img.width) / Float(max(1, img.height)) }
        }
        total = t
    }

    func texture(at time: Double) -> (texture: MTLTexture, aspect: Float)? {
        guard !frames.isEmpty else { return nil }
        if frames.count == 1 || total <= 0 { return (frames[0].tex, aspect) }
        let tt = (time.truncatingRemainder(dividingBy: total) + total).truncatingRemainder(dividingBy: total)
        let f = frames.last { $0.start <= tt } ?? frames[0]
        return (f.tex, aspect)
    }
}

/// Offline export: a video file's frames in order (AVAssetReader), upright like the player shows them. `frame(at:)`
/// returns the frame showing at time t, looping over the clip's length; going backwards (reverse speed) or jumping
/// back restarts the reader at that point.
final class OfflineVideoReader {
    private let asset: AVURLAsset
    private var reader: AVAssetReader?
    private var output: AVAssetReaderOutput?
    private var current: (pb: CVPixelBuffer, t: Double)?
    private var next: (pb: CVPixelBuffer, t: Double)?
    private let duration: Double
    private let composition: AVVideoComposition?
    private let track: AVAssetTrack?

    init?(url: URL) {
        asset = AVURLAsset(url: url)
        final class Box: @unchecked Sendable { var tr: AVAssetTrack?; var dur = 0.0; var comp: AVVideoComposition? }
        let sem = DispatchSemaphore(value: 0), box = Box(), a = asset
        Task.detached {   // (the export runs between frames on the main thread; loading a file's tracks takes milliseconds)
            box.tr = try? await a.loadTracks(withMediaType: .video).first
            box.dur = (try? await a.load(.duration).seconds) ?? 0
            if let t = box.tr, let x = try? await t.load(.preferredTransform), !x.isIdentity {
                box.comp = try? await AVVideoComposition.videoComposition(withPropertiesOf: a)
            }
            sem.signal()
        }
        sem.wait()
        guard box.tr != nil, box.dur > 0 else { return nil }
        track = box.tr; duration = box.dur; composition = box.comp
    }

    private func start(at t: Double) {
        reader?.cancelReading()
        guard let track, let r = try? AVAssetReader(asset: asset) else { reader = nil; return }
        let attrs: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
        let o: AVAssetReaderOutput
        if let composition {
            let co = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: attrs)
            co.videoComposition = composition; o = co
        } else { o = AVAssetReaderTrackOutput(track: track, outputSettings: attrs) }
        o.alwaysCopiesSampleData = false
        guard r.canAdd(o) else { reader = nil; return }
        r.add(o)
        r.timeRange = CMTimeRange(start: CMTime(seconds: max(0, t - 0.5), preferredTimescale: 600), duration: .positiveInfinity)
        guard r.startReading() else { reader = nil; return }
        reader = r; output = o; current = nil; next = nil
    }
    private func pull() -> (CVPixelBuffer, Double)? {
        guard let o = output, let sb = o.copyNextSampleBuffer(), let pb = CMSampleBufferGetImageBuffer(sb) else { return nil }
        return (pb, CMSampleBufferGetPresentationTimeStamp(sb).seconds)
    }
    func frame(at time: Double) -> CVPixelBuffer? {
        var t = time.truncatingRemainder(dividingBy: duration); if t < 0 { t += duration }
        if reader == nil || (current.map { t < $0.t - 0.001 } ?? false) { start(at: t) }
        if current == nil { current = pull().map { (pb: $0.0, t: $0.1) } }
        if next == nil { next = pull().map { (pb: $0.0, t: $0.1) } }
        var guardCount = 0
        while let n = next, n.t <= t + 0.0005, guardCount < 600 {   // step to the last frame starting at or before t
            current = n; next = pull().map { (pb: $0.0, t: $0.1) }; guardCount += 1
        }
        if current == nil { start(at: 0); current = pull().map { (pb: $0.0, t: $0.1) } }   // past the end: from the top
        return current?.pb
    }
}
