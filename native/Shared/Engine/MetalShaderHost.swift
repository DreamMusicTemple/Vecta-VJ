import Foundation
import Metal
@_implementationOnly import VectaCBridge

/// Runs code shaders (Shadertoy-style GLSL and ISF) on Metal.
///
/// GLSL text → VectaCore's GLSL→Metal translator (our own code, see VectaCore/src/glsl2msl.rs) → Metal source →
/// `MTLDevice.makeLibrary(source:)`, Apple's public API for building GPU shaders on the device. No CPU code is
/// generated or run, and nothing is downloaded: shaders are user content typed in Code Lab or imported from Files.
///
/// Live coding: `compile(… async: true)` builds in the background; if the new version fails, the previous
/// pipeline keeps rendering and the error is reported.
final class MetalShaderHost {
    struct Slot { let name: String; let ty: String; let count: Int; let offset: Int }

    final class Program {
        let pipeline: MTLRenderPipelineState
        let shader: ISFShader
        let slots: [Slot]
        let textures: [String]
        let floats: Int
        let source: String
        init(pipeline: MTLRenderPipelineState, shader: ISFShader, slots: [Slot], textures: [String], floats: Int, source: String) {
            self.pipeline = pipeline; self.shader = shader; self.slots = slots; self.textures = textures; self.floats = floats; self.source = source
        }
    }

    final class Target { var cur: MTLTexture; var back: MTLTexture?; init(cur: MTLTexture, back: MTLTexture?) { self.cur = cur; self.back = back } }

    /// Per-instance state (an effect instance, or a clip / patch node using a code source).
    final class Instance {
        var w = 0, h = 0
        var targets: [String: Target] = [:]
        var feedback: MTLTexture?
        var frame = 0
        var lastTime: Float = 0
    }

    struct Values {
        var time: Float
        var params: [String: Float]
        var features: AudioFeatures
        var bpm: Float
    }

    let device: MTLDevice
    private let vertexFunction: MTLFunction
    private var programs: [String: Program] = [:]
    private var generation: [String: Int] = [:]
    private var instances: [String: Instance] = [:]
    private(set) var errors: [String: String] = [:]
    private let audioTex: MTLTexture, waveTex: MTLTexture, specTex: MTLTexture, noiseTex: MTLTexture, blackTex: MTLTexture
    private var audioFrame: Float = -1
    private let format: MTLPixelFormat

    init?(device: MTLDevice, vertexFunction: MTLFunction, format: MTLPixelFormat) {
        self.device = device; self.vertexFunction = vertexFunction; self.format = format
        func tex(_ w: Int, _ h: Int, _ f: MTLPixelFormat) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            d.usage = .shaderRead; d.storageMode = .shared
            return device.makeTexture(descriptor: d)
        }
        guard let a = tex(256, 2, .r32Float), let wv = tex(256, 1, .r32Float), let sp = tex(64, 1, .r32Float),
              let n = tex(256, 256, .rgba8Unorm), let b = tex(1, 1, .rgba8Unorm) else { return nil }
        audioTex = a; waveTex = wv; specTex = sp; noiseTex = n; blackTex = b
        var seed: UInt32 = 1234567
        var px = [UInt8](repeating: 0, count: 256 * 256 * 4)
        for i in px.indices { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; px[i] = UInt8(seed & 255) }
        noiseTex.replace(region: MTLRegionMake2D(0, 0, 256, 256), mipmapLevel: 0, withBytes: px, bytesPerRow: 256 * 4)
        var black: [UInt8] = [0, 0, 0, 255]
        blackTex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &black, bytesPerRow: 4)
    }

    func shader(_ id: String) -> ISFShader? { programs[id]?.shader }
    func hasProgram(_ id: String) -> Bool { programs[id] != nil }

    // MARK: compile

    struct Translated { let msl: String; let slots: [Slot]; let textures: [String]; let floats: Int }

    /// GLSL → Metal source with VectaCore's translator.
    static func translate(_ shader: ISFShader) throws -> Translated {
        let glsl = try shader.fragmentSource()
        var repeatChannels: [String] = []
        if shader.lang == .shadertoy { for (i, c) in shader.channels.enumerated() where c == "noise" { repeatChannels.append("iChannel\(i)") } }
        guard let raw = vc_glsl_to_msl(glsl, repeatChannels.joined(separator: ",")) else { throw ShaderError.message("translator unavailable") }
        let text = String(cString: raw)
        vc_string_free(raw)
        if text.hasPrefix("ERROR:") { throw ShaderError.message(String(text.dropFirst(6))) }
        let parts = text.components(separatedBy: "//@@VJ-LAYOUT\n")
        guard parts.count == 2 else { throw ShaderError.message("translator output") }
        let rest = parts[1].components(separatedBy: "//@@VJ-TEXTURES\n")
        var slots: [Slot] = []
        for line in rest[0].split(separator: "\n") {
            let f = line.split(separator: " ")
            if f.count == 4, let c = Int(f[2]), let o = Int(f[3]) { slots.append(Slot(name: String(f[0]), ty: String(f[1]), count: c, offset: o)) }
        }
        var textures: [String] = [], floats = 2
        for line in (rest.count > 1 ? rest[1] : "").split(separator: "\n") {
            if line.hasPrefix("//@@VJ-FLOATS ") { floats = Int(line.dropFirst(14)) ?? 2 } else if !line.isEmpty { textures.append(String(line)) }
        }
        return Translated(msl: parts[0], slots: slots, textures: textures, floats: floats)
    }

    enum ShaderError: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }

    /// Metal compiler messages → "line N: message" (line numbers are the user's, thanks to #line).
    static func tidy(_ error: Error) -> String {
        let raw = (error as NSError).localizedDescription
        var lines: [String] = []
        for l in raw.components(separatedBy: "\n") {
            if let r = l.range(of: #":(\d+):\d+: (error|warning): (.*)$"#, options: .regularExpression) {
                let m = String(l[r])
                let parts = m.split(separator: ":", maxSplits: 4, omittingEmptySubsequences: false)
                if parts.count >= 5, parts[3].trimmingCharacters(in: .whitespaces) == "error" {
                    let ln = Int(parts[1]) ?? 0
                    lines.append(ln >= 100000 ? "internal: \(parts[4].trimmingCharacters(in: .whitespaces))" : "line \(ln): \(parts[4].trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        return lines.isEmpty ? raw : lines.prefix(8).joined(separator: "\n")
    }

    private func makeProgram(_ shader: ISFShader, _ t: Translated, _ lib: MTLLibrary) throws -> Program {
        guard let f = lib.makeFunction(name: "vj_code") else { throw ShaderError.message("no fragment function") }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = vertexFunction; d.fragmentFunction = f
        d.colorAttachments[0].pixelFormat = format
        let p = try device.makeRenderPipelineState(descriptor: d)
        return Program(pipeline: p, shader: shader, slots: t.slots, textures: t.textures, floats: t.floats, source: t.msl)
    }

    /// Builds shader `id`. Synchronous builds return the error; asynchronous ones report through `completion` on the main
    /// thread. Either way a failure keeps the previous working program.
    @discardableResult
    func compile(id: String, entry: ShaderEntry, async: Bool = false, completion: ((String?) -> Void)? = nil) -> String? {
        let shader: ISFShader, t: Translated
        do { shader = try ISFShader.parse(entry); t = try MetalShaderHost.translate(shader) }
        catch { let e = error.localizedDescription; errors[id] = e; completion?(e); return e }
        if !async {
            do {
                let lib = try device.makeLibrary(source: t.msl, options: MetalShaderHost.options)
                let p = try makeProgram(shader, t, lib)
                install(id, p)
                completion?(nil); return nil
            } catch { let e = MetalShaderHost.tidy(error); errors[id] = e; completion?(e); return e }
        }
        let gen = (generation[id] ?? 0) + 1
        generation[id] = gen
        device.makeLibrary(source: t.msl, options: MetalShaderHost.options) { [weak self] lib, err in
            DispatchQueue.main.async {
                guard let self, self.generation[id] == gen else { return }
                if let lib {   // a library with only warnings still arrives with `err` set
                    do { self.install(id, try self.makeProgram(shader, t, lib)); completion?(nil) }
                    catch { let e = MetalShaderHost.tidy(error); self.errors[id] = e; completion?(e) }
                } else {
                    let e = err.map(MetalShaderHost.tidy) ?? "compile failed"
                    self.errors[id] = e; completion?(e)
                }
            }
        }
        return nil
    }

    /// Builds a shader that isn't in the set yet (Code Lab drafts) without installing it. Reports on the main thread.
    func check(_ entry: ShaderEntry, completion: @escaping (String?, ISFShader?) -> Void) {
        let shader: ISFShader, t: Translated
        do { shader = try ISFShader.parse(entry); t = try MetalShaderHost.translate(shader) }
        catch { completion(error.localizedDescription, nil); return }
        device.makeLibrary(source: t.msl, options: MetalShaderHost.options) { [weak self] lib, err in
            DispatchQueue.main.async {
                guard let self else { return }
                if let lib {
                    do { _ = try self.makeProgram(shader, t, lib); completion(nil, shader) }
                    catch { completion(MetalShaderHost.tidy(error), nil) }
                } else { completion(err.map(MetalShaderHost.tidy) ?? "compile failed", nil) }
            }
        }
    }

    static var options: MTLCompileOptions {
        let o = MTLCompileOptions()
        o.fastMathEnabled = true
        return o
    }

    private func install(_ id: String, _ p: Program) {
        let old = programs[id]
        programs[id] = p
        errors[id] = nil
        // keep instance buffers unless the pass targets changed (no flash while live coding)
        let want = Set(p.shader.passes.compactMap(\.target))
        if let o = old, Set(o.shader.passes.compactMap(\.target)) != want {
            instances = instances.filter { !$0.key.hasPrefix(id + "/") }
        }
    }

    func remove(id: String) { programs[id] = nil; errors[id] = nil; generation[id] = nil; instances = instances.filter { !$0.key.hasPrefix(id + "/") } }
    func resetInstances() { instances.removeAll() }

    // MARK: render

    private func instance(_ key: String, _ p: Program, w: Int, h: Int, make: (Int, Int) -> MTLTexture) -> Instance {
        if let i = instances[key], i.w == w, i.h == h { return i }
        let i = Instance(); i.w = w; i.h = h
        for pass in p.shader.passes {
            guard let t = pass.target, i.targets[t] == nil else { continue }
            i.targets[t] = Target(cur: make(w, h), back: pass.persistent ? make(w, h) : nil)
        }
        instances[key] = i
        return i
    }

    private func updateAudio(_ f: AudioFeatures, time: Float) {
        guard time != audioFrame else { return }
        audioFrame = time
        // Shadertoy layout seen through GLSL's bottom-left origin: y 0.25 = spectrum, y 0.75 = waveform.
        // Metal rows are top-down, so the waveform is row 0 and the spectrum row 1.
        var rows = [Float](repeating: 0, count: 512)
        for i in 0..<256 {
            let x = Float(i) / 255 * 63, k = Int(x), t = x - Float(k)
            rows[256 + i] = f.spectrum[k] * (1 - t) + f.spectrum[min(63, k + 1)] * t
            rows[i] = i < f.waveform.count ? f.waveform[i] : 0.5
        }
        audioTex.replace(region: MTLRegionMake2D(0, 0, 256, 2), mipmapLevel: 0, withBytes: rows, bytesPerRow: 256 * 4)
        waveTex.replace(region: MTLRegionMake2D(0, 0, 256, 1), mipmapLevel: 0, withBytes: f.waveform, bytesPerRow: 256 * 4)
        specTex.replace(region: MTLRegionMake2D(0, 0, 64, 1), mipmapLevel: 0, withBytes: f.spectrum, bytesPerRow: 64 * 4)
    }

    /// Encodes every pass of shader `id` into `cb`. Returns false when the shader isn't ready (caller passes through).
    func render(id: String, key: String, src: MTLTexture?, dst: MTLTexture, values v: Values, cb: MTLCommandBuffer,
                make: (Int, Int) -> MTLTexture, blit: (MTLTexture, MTLTexture) -> Void) -> Bool {
        guard let p = programs[id] else { return false }
        let w = dst.width, h = dst.height
        let inst = instance(id + "/" + key, p, w: w, h: h, make: make)
        let sh = p.shader, f = v.features
        let isST = sh.lang == .shadertoy
        if isST && sh.channels.contains("feedback") && inst.feedback == nil { inst.feedback = make(w, h) }
        updateAudio(f, time: v.time)
        let dt = inst.frame == 0 ? Float(1.0 / 60) : max(0, v.time - inst.lastTime)
        inst.lastTime = v.time
        let dc = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let secs = Float((dc.hour ?? 0) * 3600 + (dc.minute ?? 0) * 60 + (dc.second ?? 0))
        let beat = max(0, f.phase)
        let vj: [String: Float] = ["iBPM": v.bpm, "iBeat": beat, "iBar": beat / 4, "iBeatPhase": beat - floor(beat), "iBarPhase": beat / 4 - floor(beat / 4),
                                   "iLow": f.low, "iMid": f.mid, "iHigh": f.high, "iLevel": f.level, "iKick": f.beat, "iPitch": f.pitchN]

        func channelTex(_ k: String) -> MTLTexture {
            switch k {
            case "input": return src ?? blackTex
            case "audio": return audioTex
            case "feedback": return inst.feedback ?? blackTex
            case "noise": return noiseTex
            default: return blackTex
            }
        }
        func imageTex(_ name: String) -> MTLTexture {
            if let t = inst.targets[name] { return t.cur }
            if let i = sh.inputs.first(where: { $0.name == name }) {
                switch i.type {
                case "image": return name == "inputImage" ? (src ?? blackTex) : blackTex
                case "audio": return waveTex
                case "audioFFT": return specTex
                default: return blackTex
                }
            }
            if name.hasPrefix("iChannel"), let k = Int(name.dropFirst(8)), k < sh.channels.count { return channelTex(sh.channels[k]) }
            return blackTex
        }

        for (pi, ps) in sh.passes.enumerated() {
            let tgt = ps.target.flatMap { inst.targets[$0] }
            let out = tgt.map { $0.back ?? $0.cur } ?? dst
            var U = [Float](repeating: 0, count: max(4, p.floats))
            func put(_ s: Slot, _ vals: [Float]) { for (k, x) in vals.prefix(s.count * MetalShaderHost.width(s.ty)).enumerated() where s.offset + k < U.count { U[s.offset + k] = x } }
            func pv(_ n: String) -> Float { v.params[n] ?? 0 }
            for s in p.slots {
                let n = s.name
                switch n {
                case "_vj_size": put(s, [Float(out.width), Float(out.height)])
                case "iResolution": put(s, [Float(out.width), Float(out.height), 1])
                case "iTime", "TIME": put(s, [v.time])
                case "iTimeDelta", "TIMEDELTA": put(s, [dt])
                case "iFrame", "FRAMEINDEX": put(s, [Float(inst.frame)])
                case "iFrameRate": put(s, [60])
                case "iMouse": put(s, [0, 0, 0, 0])
                case "iDate": put(s, [Float(dc.year ?? 2026), Float((dc.month ?? 1) - 1), Float(dc.day ?? 1), secs])
                case "DATE": put(s, [Float(dc.year ?? 2026), Float(dc.month ?? 1), Float(dc.day ?? 1), secs])
                case "iSampleRate": put(s, [44100])
                case "RENDERSIZE": put(s, [Float(out.width), Float(out.height)])
                case "PASSINDEX": put(s, [Float(pi)])
                case "iChannelTime": put(s, [v.time, v.time, v.time, v.time])
                case "iChannelResolution":
                    put(s, sh.channels.flatMap { k -> [Float] in let t = channelTex(k); return [Float(t.width), Float(t.height), 1] })
                default:
                    if let x = vj[n] { put(s, [x]); continue }
                    if n.hasPrefix("_"), n.hasSuffix("_imgSize") {
                        let img = String(n.dropFirst().dropLast(8)); let t = imageTex(img)
                        put(s, [Float(t.width), Float(t.height)]); continue
                    }
                    guard let input = sh.inputs.first(where: { $0.name == n }) else { continue }
                    switch input.type {
                    case "float", "long", "bool": put(s, [pv(n)])
                    case "event": put(s, [(pv(n) > 0.5 || f.beat > 0.92) ? 1 : 0])
                    case "point2D": put(s, [pv(n + ".x"), pv(n + ".y")])
                    case "color": put(s, [pv(n + ".r"), pv(n + ".g"), pv(n + ".b"), pv(n + ".a")])
                    case "color3": put(s, [pv(n + ".r"), pv(n + ".g"), pv(n + ".b")])
                    case "vec3": put(s, [pv(n + ".x"), pv(n + ".y"), pv(n + ".z")])
                    case "vec4": put(s, [pv(n + ".x"), pv(n + ".y"), pv(n + ".z"), pv(n + ".w")])
                    default: break
                    }
                }
            }
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = out
            rp.colorAttachments[0].loadAction = .dontCare
            rp.colorAttachments[0].storeAction = .store
            guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return false }
            enc.label = "code shader \(id)"
            enc.setRenderPipelineState(p.pipeline)
            U.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
            for (k, name) in p.textures.enumerated() { enc.setFragmentTexture(imageTex(name), index: k) }
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
            if let t = tgt, let b = t.back { t.back = t.cur; t.cur = b }
        }
        if let last = sh.passes.last?.target, let t = inst.targets[last] { blit(t.cur, dst) }
        if let fb = inst.feedback { blit(dst, fb) }
        inst.frame += 1
        return true
    }

    static func width(_ ty: String) -> Int {
        switch ty {
        case "vec2", "ivec2", "bvec2", "uvec2": return 2
        case "vec3", "ivec3", "bvec3", "uvec3": return 3
        case "vec4", "ivec4", "bvec4", "uvec4", "mat2", "mat2x2": return 4
        case "mat3", "mat3x3": return 9
        case "mat4", "mat4x4": return 16
        default: return 1
        }
    }
}
