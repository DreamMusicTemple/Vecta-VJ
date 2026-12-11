import Metal
import MetalKit
import CoreGraphics
import QuartzCore

/// Owns all GPU state. One `renderFrame` call per display refresh renders every
/// active layer (source → clip effects → layer effects → blend), the master chain,
/// the final output (with master opacity / strobe) and the cue preview.
final class Renderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let library: MTLLibrary
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    /// Pipelines are filled from a background thread at startup (see `warmUp`) and read on the main thread.
    private let psoLock = NSLock()
    /// GPU time of the last finished frame, in seconds (written when the GPU finishes, read by the performance panel).
    let gpuTime = GPUTime()
    static let workFormat: MTLPixelFormat = .rgba16Float
    static let displayFormat: MTLPixelFormat = .bgra8Unorm

    private(set) var outW = 1280, outH = 720
    private var comp: [MTLTexture] = []
    private var layerTargets: [String: [MTLTexture]] = [:]
    private var cueTargets: [MTLTexture] = []
    private var fxState: [String: FXState] = [:]
    private var frozen: MTLTexture!
    /// Final picture shown on the Output monitor and the external display (after Advanced Output mapping).
    private(set) var display: MTLTexture!
    /// The picture before mapping (what slices cut from); the Output monitor shows it while slice inputs are edited.
    private(set) var premap: MTLTexture!
    /// Advanced Output map for this frame (set by the engine).
    var outputMap = OutputMap()
    private var slicePSO: MTLRenderPipelineState?
    /// While slice inputs are being edited the Output monitor shows `premap` (the external display keeps `display`).
    var monitorShowsInput = false
    /// Selected clip, for the Cue monitor.
    private(set) var cueDisplay: MTLTexture!
    private var thumbTarget: MTLTexture!
    private var thumbBGRA: MTLTexture!
    private var uniforms = [Float](repeating: 0, count: 36)
    /// Command buffer being encoded for the current frame.
    private var cb: MTLCommandBuffer!
    /// Code Lab shaders (Shadertoy-style GLSL and ISF), translated to Metal and built with Apple's Metal compiler.
    let codeHost: MetalShaderHost?
    /// Compiled signature per shader id, so unchanged shaders aren't rebuilt.
    private var codeSignature: [String: String] = [:]
    /// This frame's layer outputs (by layer index), for patch "Layer input" nodes.
    private var layerOuts: [Int: MTLTexture] = [:]
    /// Patch clips: per clip+size, a texture per node and the previous frame of each Feedback node.
    private final class PatchState { var tex: [String: MTLTexture] = [:]; var prev: [String: MTLTexture] = [:] }
    private var patchStates: [String: PatchState] = [:]

    final class FXState {
        var w = 0, h = 0
        var prev: MTLTexture?
        var history: MTLTexture?
        var head = 0
        // Beat Stutter: current window, whether it stutters, frames captured, frame counter
        var win = Int.min, engaged = false, n = 0, fc = 0
    }
    /// Reaction-Diffusion sources: two rg16Float state textures per clip (ping-pong).
    private final class RDState { var a: MTLTexture; var b: MTLTexture; var reset = true; var beat = Int.min
        init(a: MTLTexture, b: MTLTexture) { self.a = a; self.b = b } }
    private var rdStates: [String: RDState] = [:]
    /// Outgoing clip of a layer during a transition (rendered next to the incoming one).
    private var transTargets: [String: [MTLTexture]] = [:]
    /// Recording: each finished frame is copied to one of three shared BGRA textures and handed to `recordHook`
    /// when the GPU is done (with the frame's host time). Three buffers so the CPU copy never races the next frame.
    var recordHook: (@Sendable (MTLTexture, CFTimeInterval) -> Void)? { didSet { if recordHook == nil { recordPool = [] } } }
    private var recordPool: [MTLTexture] = []
    private var recordIndex = 0

    init?() {
        guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else { return nil }
        let lib: MTLLibrary?
        if let l = try? dev.makeDefaultLibrary(bundle: Bundle(for: Renderer.self)) { lib = l } else { lib = dev.makeDefaultLibrary() }
        guard let library = lib else { return nil }
        device = dev; queue = q; self.library = library
        codeHost = library.makeFunction(name: "vj_vertex").flatMap { MetalShaderHost(device: dev, vertexFunction: $0, format: Renderer.workFormat) }
        resize(width: 1280, height: 720)
        thumbTarget = makeTexture(160, 90, Renderer.workFormat)
        thumbBGRA = makeTexture(160, 90, .bgra8Unorm, shared: true)
    }

    // MARK: textures & pipelines

    func makeTexture(_ w: Int, _ h: Int, _ fmt: MTLPixelFormat, shared: Bool = false) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = shared ? .shared : .private
        return device.makeTexture(descriptor: d)!
    }

    func resize(width: Int, height: Int) {
        outW = width; outH = height
        comp = [makeTexture(width, height, Renderer.workFormat), makeTexture(width, height, Renderer.workFormat)]
        layerTargets.removeAll(); fxState.removeAll(); transTargets.removeAll(); rdStates.removeAll()
        cueTargets = (0..<3).map { _ in makeTexture(width / 2, height / 2, Renderer.workFormat) }
        frozen = makeTexture(width, height, Renderer.workFormat)
        display = makeTexture(width, height, Renderer.workFormat)
        premap = makeTexture(width, height, Renderer.workFormat)
        cueDisplay = makeTexture(width / 2, height / 2, Renderer.workFormat)
        // start black
        if let b = queue.makeCommandBuffer() {
            cb = b
            for t in comp + [frozen!, display!, premap!, cueDisplay!] { clear(t) }
            b.commit()
        }
        codeHost?.resetInstances()
        patchStates.removeAll()
    }

    // MARK: memory: full-size targets of layers that stopped drawing are released

    private var frameNo = 0
    private var layerUse: [String: Int] = [:]
    private var transUse: [String: Int] = [:]
    /// Releases the targets of layers (and finished transitions) that have not drawn for `idleFrames` frames.
    /// Called every two seconds, and with 0 when iOS warns that memory is low.
    func trim(idleFrames: Int) {
        for (id, n) in layerUse where frameNo - n >= idleFrames { layerTargets[id] = nil; layerUse[id] = nil }
        for (id, n) in transUse where frameNo - n >= idleFrames { transTargets[id] = nil; transUse[id] = nil }
    }

    func forget(layerID: String) { layerTargets[layerID] = nil; transTargets[layerID] = nil }
    func forget(clipIDs live: Set<String>) { for k in rdStates.keys where !live.contains(k) { rdStates[k] = nil } }

    private func transTex(_ id: String) -> [MTLTexture] {
        transUse[id] = frameNo
        if let t = transTargets[id] { return t }
        let t = (0..<3).map { _ in makeTexture(outW, outH, Renderer.workFormat) }
        transTargets[id] = t
        return t
    }
    func forget(effectIDs: Set<String>) { for k in fxState.keys where !effectIDs.contains(k) { fxState[k] = nil } }

    private func layerTex(_ id: String) -> [MTLTexture] {
        layerUse[id] = frameNo
        if let t = layerTargets[id] { return t }
        let t = (0..<3).map { _ in makeTexture(outW, outH, Renderer.workFormat) }
        layerTargets[id] = t
        return t
    }

    func pipeline(_ fn: String, _ fmt: MTLPixelFormat = Renderer.workFormat) -> MTLRenderPipelineState? {
        let key = fn + "#\(fmt.rawValue)"
        psoLock.lock(); let cached = pipelines[key]; psoLock.unlock()
        if let cached { return cached }
        guard let v = library.makeFunction(name: "vj_vertex"), let f = library.makeFunction(name: fn) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = v; d.fragmentFunction = f
        d.colorAttachments[0].pixelFormat = fmt
        guard let p = try? device.makeRenderPipelineState(descriptor: d) else { return nil }
        psoLock.lock(); pipelines[key] = p; psoLock.unlock()
        return p
    }

    /// Compiles every pipeline up front so the first trigger of an effect never stalls a show.
    /// Startup: only the core passes are built before the first frame (a few milliseconds); every generator and
    /// effect is then compiled on a background thread, so the app opens at once. A shader triggered before its
    /// turn is simply built on first use. `first` (the open set's shaders) are compiled before the rest.
    func warmUp(first: [String] = []) {
        let core = ["vj_blit", "vj_out", "vj_media", "vj_composite", "vj_text", "vj_transition", "vj_svg", "vj_motion"]
        for n in core { _ = pipeline(n) }
        _ = pipeline("vj_blit", Renderer.displayFormat)
        _ = slicePipeline()
        var rest = first
        rest += Library.gens.filter { !$0.key.hasPrefix("isf:") }.map(\.shader)
        rest += Library.effects.filter { $0.state != .isf }.map(\.shader)
        rest.append("gen_reactdiff")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            for n in rest { guard let self else { return }; _ = self.pipeline(n) }
            _ = self?.pipeline("vj_rd_step", .rg16Float)
        }
    }

    // MARK: passes

    private func clearTransparent(_ t: MTLTexture) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = t
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[0].storeAction = .store
        cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
    }

    private func clear(_ t: MTLTexture) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = t
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
    }

    struct Frame {
        var time: Float
        var features: AudioFeatures
        var bpm: Float = 120
    }

    private func pass(_ fn: String, dst: MTLTexture, frame: Frame, clipTime: Float = 0,
                      params: [Float] = [], opacity: Float = 1, mode: Float = 0, head: Float = 0,
                      textures: [Int: MTLTexture] = [:], audioBuffers: Bool = false, slice: Int? = nil, format: MTLPixelFormat? = nil) {
        guard let pso = pipeline(fn, format ?? dst.pixelFormat) else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = dst
        if let s = slice { rp.colorAttachments[0].slice = s }
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        let f = frame.features
        uniforms[0] = Float(dst.width); uniforms[1] = Float(dst.height); uniforms[2] = frame.time; uniforms[3] = clipTime
        uniforms[4] = f.phase; uniforms[5] = f.beat; uniforms[6] = f.low; uniforms[7] = f.mid; uniforms[8] = f.high; uniforms[9] = f.level
        uniforms[10] = head; uniforms[11] = opacity; uniforms[12] = mode
        for i in 0..<20 { uniforms[13 + i] = i < params.count ? params[i] : 0 }   // up to 20 parameters (13…32)
        enc.setRenderPipelineState(pso)
        uniforms.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        if audioBuffers {
            f.spectrum.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 1) }
            f.waveform.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
        }
        for (i, t) in textures { enc.setFragmentTexture(t, index: i) }
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    // MARK: sources & chains

    struct SourceInput {
        var clip: Clip
        var time: Float
        var media: (texture: MTLTexture, aspect: Float)?
        /// Motion path this frame: offset x, y (−1…1), size, rotation in radians.
        var motion: (x: Float, y: Float, size: Float, angle: Float)? = nil
    }

    private func renderSource(_ s: SourceInput, dst: MTLTexture, frame: Frame) {
        let c = s.clip
        if c.kind == .gen, let key = c.gen, key.hasPrefix("isf:") {
            renderCode(id: String(key.dropFirst(4)), key: c.id, params: c.params, mods: c.mods, src: nil, dst: dst, frame: frame, time: s.time)
            return
        }
        if c.kind == .gen, c.gen == "reactdiff", let def = Library.gen("reactdiff") {
            renderReactDiff(c, def: def, dst: dst, frame: frame, time: s.time)
            return
        }
        if c.kind == .gen, let key = c.gen, let def = Library.gen(key) {
            let p = def.params.map { Modulator.value(c.params, c.mods, $0, frame.features) }
            pass(def.shader, dst: dst, frame: frame, clipTime: s.time, params: p, audioBuffers: true)
            return
        }
        if c.kind == .patch { renderPatch(s, dst: dst, frame: frame); return }
        guard let m = s.media else { clear(dst); return }
        if c.kind == .text {
            var p = Library.textParams.prefix(7).map { Modulator.value(c.params, c.mods, $0, frame.features) }
            p.append(m.aspect / (Float(dst.width) / Float(dst.height)))
            pass("vj_text", dst: dst, frame: frame, clipTime: s.time, params: p, mode: Float(Library.textAnimIndex(c.anim)), textures: [0: m.texture])
            return
        }
        if c.kind == .svg {
            func v(_ n: String) -> Float { Modulator.value(c.params, c.mods, Library.svgParams.first { $0.name == n }!, frame.features) }
            pass("vj_svg", dst: dst, frame: frame, params: [v("Glow"), v("Hue"), v("Mask").rounded(), v("Feather")], textures: [0: m.texture])
            return
        }
        var p = Library.mediaParams.map { Modulator.value(c.params, c.mods, $0, frame.features) }
        p.append(m.aspect / (Float(dst.width) / Float(dst.height)))
        pass("vj_media", dst: dst, frame: frame, params: p, textures: [0: m.texture])
    }

    /// Gray-Scott presets (feed, kill): coral, mitosis, worms, spots, maze. Same as the web build.
    static let rdPresets: [(Float, Float)] = [(0.0545, 0.062), (0.0367, 0.0649), (0.078, 0.061), (0.035, 0.065), (0.029, 0.057)]

    /// Reaction-Diffusion: simulate at output ÷ (Scale + 1), a few steps per frame, then colour into `dst`.
    private func renderReactDiff(_ c: Clip, def: GenDef, dst: MTLTexture, frame: Frame, time: Float) {
        let p = def.params.map { Modulator.value(c.params, c.mods, $0, frame.features) }
        let div = Int(p[2].rounded()) + 1
        let w = max(32, dst.width / div), h = max(18, dst.height / div)
        var st = rdStates[c.id]
        if let s = st, s.a.width != w || s.a.height != h { st = nil }
        if st == nil {
            let s = RDState(a: makeTexture(w, h, .rg16Float), b: makeTexture(w, h, .rg16Float))
            rdStates[c.id] = s; st = s
        }
        guard let rd = st else { return }
        let pr = Renderer.rdPresets[min(max(Int(p[0].rounded()), 0), 4)]
        let feed = pr.0 + p[3] + p[4] * frame.features.low * 0.006, kill = pr.1
        let steps = Int((2 + p[1] * 10).rounded())
        var drop: (Float, Float, Float) = (0, 0, 0)
        let bi = Int(floor(frame.features.phase))
        if bi != rd.beat {
            rd.beat = bi
            if Float.random(in: 0..<1) < p[5] {
                drop = (Float.random(in: 0..<1), Float.random(in: 0..<1), 0.015 + 0.035 * Float.random(in: 0..<1) * (1 + frame.features.low * p[4]))
            }
        }
        for i in 0..<steps {
            var u: [Float] = [feed, kill, 0, 0, 0, 0]
            if i == 0 { u[2] = drop.0; u[3] = drop.1; u[4] = drop.2; u[5] = rd.reset ? 1 : 0 }
            pass("vj_rd_step", dst: rd.b, frame: frame, params: u, textures: [0: rd.a])
            let tmp = rd.a; rd.a = rd.b; rd.b = tmp
        }
        rd.reset = false
        pass("gen_reactdiff", dst: dst, frame: frame, clipTime: time, params: p, textures: [0: rd.a])
    }

    /// Beat Stutter (same rules as `stutterTick` in the web build). Time is cut into windows of `Length` beats; each
    /// window stutters with probability `Chance`. In a stuttering window the first repeat (Rate 1/32 … 1 bar) plays
    /// live while up to 32 frames are captured; every later repeat replays them (backwards with Reverse).
    static let stutterRates: [Double] = [0.125, 0.25, 0.5, 1, 2, 4]
    static func hash1(_ x: Double) -> Double { let v = sin(x * 12.9898 + 78.233) * 43758.5453; return v - floor(v) }
    static func stutterTick(_ st: FXState, rate rIdx: Float, chance: Float, length: Float, reverse: Bool, phase: Double, bpm: Float,
                            seed: Int) -> (on: Bool, idx: Int, rec: Int) {
        let rate = stutterRates[min(max(Int(rIdx.rounded()), 0), 5)]
        let len = max(rate * 2, Double(length))
        let w = Int(floor(phase / len))
        if w != st.win { st.win = w; st.engaged = hash1(Double(w) + Double(seed) * 13.1) < Double(chance); st.n = 0; st.fc = 0 }
        guard st.engaged else { return (false, 0, -1) }
        let into = phase - Double(w) * len
        let k = Int(floor(into / rate))
        let loc = (into - Double(k) * rate) / rate
        if k == 0 {
            let frames = rate * 60 / Double(max(bpm, 1)) * 60
            let stride = max(1, Int(ceil(frames / 32)))
            defer { st.fc += 1 }
            if st.n < 32 && st.fc % stride == 0 { st.n += 1; return (false, 0, st.n - 1) }
            return (false, 0, -1)
        }
        guard st.n > 0 else { return (false, 0, -1) }
        var i = min(st.n - 1, Int(floor(loc * Double(st.n))))
        if reverse { i = st.n - 1 - i }
        return (true, i, -1)
    }

    private func state(for f: EffectInstance, def: FXDef, w: Int, h: Int) -> FXState {
        if let s = fxState[f.id], s.w == w, s.h == h { return s }
        let s = FXState(); s.w = w; s.h = h
        if def.state == .previousFrame { s.prev = makeTexture(w, h, Renderer.workFormat) }
        if def.state == .history || def.state == .stutter {
            let d = MTLTextureDescriptor()
            d.textureType = .type2DArray; d.pixelFormat = Renderer.workFormat; d.width = w; d.height = h; d.arrayLength = 32
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            s.history = device.makeTexture(descriptor: d)
        }
        fxState[f.id] = s
        return s
    }

    private func applyEffect(_ f: EffectInstance, src: MTLTexture, dst: MTLTexture, frame: Frame) {
        guard let def = Library.fx(f.type) else { return }
        let p = def.params.map { Modulator.value(f.params, f.mods, $0, frame.features) }
        switch def.state {
        case .previousFrame:
            let st = state(for: f, def: def, w: dst.width, h: dst.height)
            pass(def.shader, dst: dst, frame: frame, params: p, textures: [0: src, 1: st.prev!])
            pass("vj_blit", dst: st.prev!, frame: frame, textures: [0: dst])
        case .history:
            let st = state(for: f, def: def, w: dst.width, h: dst.height)
            st.head = (st.head + 1) % 32
            pass("vj_blit", dst: st.history!, frame: frame, textures: [0: src], slice: st.head, format: Renderer.workFormat)
            pass(def.shader, dst: dst, frame: frame, params: p, head: Float(st.head), textures: [3: st.history!])
        case .stutter:
            let st = state(for: f, def: def, w: dst.width, h: dst.height)
            let seed = f.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 97
            let k = Renderer.stutterTick(st, rate: p[0], chance: p[1], length: p[2], reverse: p[3] > 0.5,
                                         phase: Double(frame.features.phase), bpm: frame.bpm, seed: seed)
            if k.rec >= 0 { pass("vj_blit", dst: st.history!, frame: frame, textures: [0: src], slice: k.rec, format: Renderer.workFormat) }
            pass(def.shader, dst: dst, frame: frame, params: p, mode: k.on ? 1 : 0, head: Float(k.idx), textures: [0: src, 3: st.history!])
        case .none:
            pass(def.shader, dst: dst, frame: frame, params: p, textures: [0: src])
        case .isf:
            renderCode(id: String(f.type.dropFirst(4)), key: f.id, params: f.params, mods: f.mods, src: src, dst: dst, frame: frame, time: frame.time)
        }
    }

    // MARK: Code Lab shaders (GLSL / ISF on Metal)

    private func renderCode(id: String, key: String, params: [String: Float], mods: [String: Modulation],
                            src: MTLTexture?, dst: MTLTexture, frame: Frame, time: Float) {
        var ok = false
        if let host = codeHost, let sh = host.shader(id) {
            var vals: [String: Float] = [:]
            for d in sh.paramDefs { vals[d.name] = Modulator.value(params, mods, d, frame.features) }
            ok = host.render(id: id, key: key, src: src, dst: dst,
                             values: .init(time: time, params: vals, features: frame.features, bpm: frame.bpm), cb: cb,
                             make: { w, h in self.makeTexture(w, h, Renderer.workFormat) },
                             blit: { a, b in self.pass("vj_blit", dst: b, frame: frame, textures: [0: a]) })
        }
        // missing / failed shader: pass the input through (effects) or show black (sources)
        if !ok { if let s = src { pass("vj_blit", dst: dst, frame: frame, textures: [0: s]) } else { clear(dst) } }
    }

    /// Builds the set's code shaders (unchanged ones are skipped) and publishes them to the Library (`isf:<id>`).
    /// Returns errors by id. A shader that fails keeps its last working build, if it had one.
    @discardableResult
    func updateShaders(_ entries: [String: ShaderEntry]) -> [String: String] {
        var errs: [String: String] = [:]
        let reg = ISFRegistry.shared
        for (id, e) in entries {
            let sig = [e.src, e.lang ?? "isf", e.kind ?? "", (e.channels ?? []).joined(separator: ",")].joined(separator: "\u{1}")
            var err: String?
            let parsed = try? ISFShader.parse(e)
            if parsed == nil { err = "Could not read the shader header (ISF JSON comment)." }
            else if codeSignature[id] == sig, codeHost?.hasProgram(id) == true { err = nil }
            else if let host = codeHost {
                err = host.compile(id: id, entry: e)
                if err == nil { codeSignature[id] = sig }
            } else { err = "Metal is unavailable on this device." }
            reg.set(id: id, name: e.name, shader: parsed, error: err)
            if let x = err { errs[id] = x }
        }
        for id in Set(reg.allIDs).subtracting(entries.keys) { reg.remove(id); codeHost?.remove(id: id); codeSignature[id] = nil }
        return errs
    }

    /// Live coding: builds in the background and swaps in only if it compiles; the old build keeps running otherwise.
    func liveCompile(id: String, entry: ShaderEntry, completion: @escaping (String?) -> Void) {
        guard let host = codeHost else { completion("Metal is unavailable on this device."); return }
        let sig = [entry.src, entry.lang ?? "isf", entry.kind ?? "", (entry.channels ?? []).joined(separator: ",")].joined(separator: "\u{1}")
        host.compile(id: id, entry: entry, async: true) { [weak self] err in
            if err == nil {
                self?.codeSignature[id] = sig
                ISFRegistry.shared.set(id: id, name: entry.name, shader: try? ISFShader.parse(entry), error: nil)
            }
            completion(err)
        }
    }

    // MARK: node patches

    private func patchTex(_ map: inout [String: MTLTexture], _ id: String, _ w: Int, _ h: Int) -> MTLTexture {
        if let t = map[id] { return t }
        let t = makeTexture(w, h, Renderer.workFormat); map[id] = t; return t
    }

    /// Same evaluation as the web build (web/patch.js): pull from Out, memoised; Feedback nodes return last frame's
    /// capture, so they are the only place a loop may close.
    private func renderPatch(_ s: SourceInput, dst: MTLTexture, frame: Frame) {
        guard let g = s.clip.patch, !g.nodes.isEmpty else { clear(dst); return }
        let w = dst.width, h = dst.height
        let skey = "\(s.clip.id)@\(w)x\(h)"
        if patchStates.count > 24, patchStates[skey] == nil { patchStates.removeAll() }
        let st = patchStates[skey] ?? PatchState()
        patchStates[skey] = st
        let black = patchTex(&st.tex, "_black", w, h)
        clear(black)
        var memo: [String: MTLTexture] = [:]
        var visiting = Set<String>()

        func ev(_ id: String?) -> MTLTexture {
            guard let id else { return black }
            if let m = memo[id] { return m }
            guard let n = g.node(id), !visiting.contains(id) else { return black }
            if n.type == .feedback {
                let fresh = st.prev[id] == nil
                let p = patchTex(&st.prev, id, w, h)
                if fresh { clear(p) }
                memo[id] = p; return p
            }
            visiting.insert(id)
            let t = patchTex(&st.tex, id, w, h)
            var out = t
            switch n.type {
            case .gen:
                if let key = n.key, key.hasPrefix("isf:") {
                    renderCode(id: String(key.dropFirst(4)), key: s.clip.id + "/" + n.id, params: n.params, mods: n.mods, src: nil, dst: t, frame: frame, time: s.time)
                } else if let key = n.key, let def = Library.gen(key) {
                    let p = def.params.map { Modulator.value(n.params, n.mods, $0, frame.features) }
                    pass(def.shader, dst: t, frame: frame, clipTime: s.time, params: p, audioBuffers: true)
                } else { clear(t) }
            case .fx:
                let src = ev(g.input(id, 0))
                if let key = n.key, Library.fx(key) != nil {
                    var e = EffectInstance(type: key)
                    e.id = n.id; e.params = n.params; e.mods = n.mods
                    applyEffect(e, src: src, dst: t, frame: frame)
                } else { out = src }
            case .mix:
                let a = ev(g.input(id, 0)), b = ev(g.input(id, 1))
                let mix = Modulator.value(n.params, n.mods, ParamDef("Mix", 0, 1, 0.5), frame.features)
                pass("vj_composite", dst: t, frame: frame, opacity: mix, mode: Float(n.mode ?? 0), textures: [0: b, 1: a])
            case .layer:
                out = layerOuts[n.layer ?? 0] ?? black
            case .out:
                out = ev(g.input(id, 0))
            case .feedback:
                break
            }
            visiting.remove(id)
            memo[id] = out
            return out
        }

        let res = g.nodes.first { $0.type == .out }.map { ev($0.id) } ?? black
        pass("vj_blit", dst: dst, frame: frame, textures: [0: res])
        // Feedback nodes capture their input (faded) for the next frame.
        for n in g.nodes where n.type == .feedback {
            let src = ev(g.input(n.id, 0))
            let p = patchTex(&st.prev, n.id, w, h)
            if src === p { continue }
            let fade = Modulator.value(n.params, n.mods, ParamDef("Fade", 0, 1, 0.92), frame.features)
            pass("vj_out", dst: p, frame: frame, opacity: fade, mode: 0, textures: [0: src])
        }
    }

    /// Runs `list` starting from `cur`, ping-ponging between `a` and `b`. Returns the texture holding the result.
    private func runChain(_ list: [EffectInstance], cur start: MTLTexture, _ a: MTLTexture, _ b: MTLTexture, frame: Frame) -> MTLTexture {
        var cur = start
        for f in list where f.on {
            let out = (cur === a) ? b : a
            applyEffect(f, src: cur, dst: out, frame: frame)
            cur = out
        }
        return cur
    }

    private func renderClip(_ s: SourceInput, targets t: [MTLTexture], frame: Frame) -> MTLTexture {
        renderSource(s, dst: t[0], frame: frame)
        if let mo = s.motion {
            // the picture moves first, so trails and feedback effects follow it
            pass("vj_motion", dst: t[1], frame: frame, params: [mo.x, mo.y, mo.size, mo.angle], textures: [0: t[0]])
            return runChain(s.clip.fx, cur: t[1], t[0], t[2], frame: frame)
        }
        return runChain(s.clip.fx, cur: t[0], t[1], t[2], frame: frame)
    }

    // MARK: frame

    struct LayerInput {
        var layer: Layer
        var source: SourceInput?
        var weight: Float
        /// During a clip transition: the outgoing clip (nil = fade in from nothing), progress 0…1 and style.
        var from: SourceInput? = nil
        var transition: (progress: Float, style: Int)? = nil
        /// The layer's own audio (a Vektur VJ Send): its source, transition and effects react to this instead.
        var features: AudioFeatures? = nil
    }

    struct FrameInput {
        var frame: Frame
        var layers: [LayerInput]
        var masterFX: [EffectInstance]
        var masterOpacity: Float
        var masterHue: Float = 0
        var masterSat: Float = 1
        var strobe: Bool
        var freeze: Bool
        var blackout: Bool
        /// Output punch-ins: Pulsate zoom amount, Warp amount (0…1), Warp seed and seconds since the press
        var pulse: Float = 0, warp: Float = 0, warpSeed: Float = 0, warpTime: Float = 0
        /// Fish-eye and Explode amounts (0…1) and the explode pattern's seed
        var fisheye: Float = 0, explode: Float = 0, explodeSeed: Float = 0
        var cue: SourceInput?
        var cueIsActiveLayer: Int?
    }

    func renderFrame(_ input: FrameInput) {
        frameNo += 1
        if frameNo % 120 == 0 { trim(idleFrames: 120) }
        guard let b = queue.makeCommandBuffer() else { return }
        cb = b
        cb.label = "Vektur VJ frame"
        let frame = input.frame
        var final: MTLTexture = frozen
        var activeClipOut: [Int: MTLTexture] = [:]
        layerOuts.removeAll()

        if !input.freeze {
            var cur = comp[0]
            clear(cur)
            for (i, li) in input.layers.enumerated() {
                guard let src = li.source else { continue }
                var frame = frame
                if let lf = li.features { frame.features = lf }
                let t = layerTex(li.layer.id)
                var clipOut = renderClip(src, targets: t, frame: frame)
                activeClipOut[i] = clipOut
                if let tr = li.transition {
                    let ft = transTex(li.layer.id)
                    let fromOut: MTLTexture
                    if let f = li.from { fromOut = renderClip(f, targets: ft, frame: frame) } else { clearTransparent(ft[0]); fromOut = ft[0] }
                    let out = t.first { $0 !== clipOut }!
                    pass("vj_transition", dst: out, frame: frame, opacity: tr.progress, mode: Float(tr.style), textures: [0: clipOut, 1: fromOut])
                    clipOut = out
                }
                let a = (clipOut === t[1]) ? t[2] : t[1]
                let b = (clipOut === t[0]) ? t[2] : t[0]
                let out = runChain(li.layer.fx, cur: clipOut, a, b, frame: frame)
                layerOuts[i] = out
                let op = li.layer.opacity * li.weight
                if op <= 0.001 { continue }
                let nxt = (cur === comp[0]) ? comp[1] : comp[0]
                pass("vj_composite", dst: nxt, frame: frame, opacity: op, mode: Float(li.layer.blend), textures: [0: out, 1: cur])
                cur = nxt
            }
            cur = runChain(input.masterFX, cur: cur, comp[0], comp[1], frame: frame)
            pass("vj_blit", dst: frozen, frame: frame, textures: [0: cur])
            final = cur
        }

        let strobeOn: Float = input.strobe ? (Int(frame.features.phase * 8) % 2 == 1 ? 1 : 0) : 0
        if outputMap.active {
            // Advanced Output: the finished picture, then cut into slices on the way out
            pass("vj_out", dst: premap, frame: frame, params: [input.masterHue, input.masterSat, input.pulse, input.warp, input.warpSeed, input.warpTime, input.fisheye, input.explode, input.explodeSeed], opacity: input.blackout ? 0 : input.masterOpacity, mode: strobeOn, textures: [0: final])
            drawSlices(src: premap, dst: display)
        } else {
            pass("vj_out", dst: display, frame: frame, params: [input.masterHue, input.masterSat, input.pulse, input.warp, input.warpSeed, input.warpTime, input.fisheye, input.explode, input.explodeSeed], opacity: input.blackout ? 0 : input.masterOpacity, mode: strobeOn, textures: [0: final])
        }
        if let hook = recordHook {
            if recordPool.first.map({ $0.width != outW || $0.height != outH }) ?? true {
                recordPool = (0..<3).map { _ in makeTexture(outW, outH, .bgra8Unorm, shared: true) }
            }
            let t = recordPool[recordIndex % 3]; recordIndex += 1
            pass("vj_blit", dst: t, frame: frame, textures: [0: display], format: .bgra8Unorm)
            let when = CACurrentMediaTime()
            cb.addCompletedHandler { _ in hook(t, when) }
        }

        if let cue = input.cue {
            let tex: MTLTexture
            if let li = input.cueIsActiveLayer, let t = activeClipOut[li] { tex = t } else { tex = renderClip(cue, targets: cueTargets, frame: frame) }
            pass("vj_blit", dst: cueDisplay, frame: frame, textures: [0: tex])
        } else {
            clear(cueDisplay)
        }
        let gpu = gpuTime
        cb.addCompletedHandler { b in gpu.store(b.gpuEndTime - b.gpuStartTime) }
        cb.commit()
    }

    // MARK: Advanced Output

    private func slicePipeline() -> MTLRenderPipelineState? {
        if let p = slicePSO { return p }
        guard let v = library.makeFunction(name: "vj_slice_vertex"), let f = library.makeFunction(name: "vj_slice_fragment") else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = v; d.fragmentFunction = f
        d.colorAttachments[0].pixelFormat = Renderer.workFormat
        // overlapping slices add up (soft edge blends between projectors)
        d.colorAttachments[0].isBlendingEnabled = true
        d.colorAttachments[0].rgbBlendOperation = .add; d.colorAttachments[0].alphaBlendOperation = .add
        d.colorAttachments[0].sourceRGBBlendFactor = .one; d.colorAttachments[0].destinationRGBBlendFactor = .one
        d.colorAttachments[0].sourceAlphaBlendFactor = .one; d.colorAttachments[0].destinationAlphaBlendFactor = .zero
        slicePSO = try? device.makeRenderPipelineState(descriptor: d)
        return slicePSO
    }

    private func drawSlices(src: MTLTexture, dst: MTLTexture) {
        let v = MapGeometry.vertices(outputMap, ar: Double(dst.width) / Double(max(1, dst.height)))
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = dst
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        if !v.isEmpty, let pso = slicePipeline() {
            enc.setRenderPipelineState(pso)
            let bytes = v.count * MemoryLayout<Float>.stride
            if bytes <= 4096 {
                v.withUnsafeBytes { enc.setVertexBytes($0.baseAddress!, length: bytes, index: 0) }
            } else if let buf = v.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: bytes, options: .storageModeShared) }) {
                enc.setVertexBuffer(buf, offset: 0, index: 0)
            }
            enc.setFragmentTexture(src, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: v.count / 5)
        }
        enc.endEncoding()
    }

    // MARK: presenting into views

    /// Draws `texture` aspect-fit into an MTKView drawable.
    func present(_ texture: MTLTexture?, in view: MTKView) {
        guard let tex = texture, let drawable = view.currentDrawable, let rp = view.currentRenderPassDescriptor,
              let pso = pipeline("vj_blit", view.colorPixelFormat), let cb = queue.makeCommandBuffer() else { return }
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        let dw = Double(drawable.texture.width), dh = Double(drawable.texture.height)
        let ta = Double(tex.width) / Double(tex.height)
        var w = dw, h = dw / ta
        if h > dh { h = dh; w = dh * ta }
        enc.setViewport(MTLViewport(originX: (dw - w) / 2, originY: (dh - h) / 2, width: w, height: h, znear: 0, zfar: 1))
        enc.setRenderPipelineState(pso)
        var u = [Float](repeating: 0, count: 36); u[0] = Float(w); u[1] = Float(h)
        u.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        enc.setFragmentTexture(tex, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cb.present(drawable)
        cb.commit()
    }

    // MARK: thumbnails

    /// Renders a clip's source (without effects) to a 160×90 CGImage for the clip grid.
    func thumbnail(for s: SourceInput, features: AudioFeatures) -> CGImage? {
        guard let b = queue.makeCommandBuffer() else { return nil }
        let saved = cb
        cb = b
        defer { cb = saved }
        let frame = Frame(time: 2, features: features)
        renderSource(s, dst: thumbTarget, frame: frame)
        pass("vj_blit", dst: thumbBGRA, frame: frame, textures: [0: thumbTarget])
        cb.commit()
        cb.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: 160 * 90 * 4)
        thumbBGRA.getBytes(&bytes, bytesPerRow: 160 * 4, from: MTLRegionMake2D(0, 0, 160, 90), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: 160, height: 90, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 160 * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Effective parameter value = base + amount × source × range (same rule as Rust `mod_apply` and the web build).
enum Modulator {
    static func value(_ params: [String: Float], _ mods: [String: Modulation], _ d: ParamDef, _ f: AudioFeatures) -> Float {
        var v = params[d.name] ?? d.def
        if let m = mods[d.name], m.src != .none { v += m.amt * f.value(m) * (d.max - d.min) }
        v += f.linkOffset(d.name) * (d.max - d.min)   // Visual Link (Vektur Spectra): added live, never saved
        return min(max(v, d.min), d.max)
    }
}

/// One value written on Metal's completion thread and read on the main thread.
final class GPUTime: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds = 0.0
    func store(_ v: Double) { lock.lock(); seconds = v; lock.unlock() }
    var value: Double { lock.lock(); defer { lock.unlock() }; return seconds }
}
