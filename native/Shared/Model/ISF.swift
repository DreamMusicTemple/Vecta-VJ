import Foundation

/// Code shaders: ISF (GLSL + JSON header — the format Drambo, VDMX, isf.video and Synesthesia use) and
/// Shadertoy-style GLSL (mainImage, iTime, iResolution, iChannel0–3). This file parses them and builds the
/// GLSL ES 3.00 source — exactly as the web build does (web/codelab.js). `MetalShaderHost` translates that GLSL
/// to Metal with VectaCore's own translator and Metal builds it on the device.
public struct ISFInput: Hashable, Sendable {
    public let name: String
    /// ISF: float, long, bool, event, color, point2D, image, audio, audioFFT.
    /// GLSL controls add: color3 (vec3 colour), vec3, vec4.
    public let type: String
    public let def: [Double]
    public let min: [Double]?
    public let max: [Double]?
    public let values: [Double]?
}

public struct ISFPass: Hashable, Sendable {
    public let target: String?
    public let persistent: Bool
}

public struct ISFShader: Sendable {
    public enum Lang: String, Sendable { case isf, shadertoy }
    public let lang: Lang
    public let meta: [String: String]
    public let description: String
    public let code: String
    public let inputs: [ISFInput]
    public let passes: [ISFPass]
    /// Shadertoy: what iChannel0–3 carry ("input", "audio", "feedback", "noise", "none").
    public let channels: [String]
    private let forcedKind: String?

    public var isFilter: Bool {
        if lang == .shadertoy { return forcedKind == "filter" }
        return inputs.contains { $0.type == "image" && $0.name == "inputImage" }
    }
    public var kind: String { isFilter ? "filter" : "generator" }

    public static let builtins = ["iResolution", "iTime", "iTimeDelta", "iFrame", "iFrameRate", "iMouse", "iDate", "iSampleRate",
                                  "iChannel0", "iChannel1", "iChannel2", "iChannel3", "iChannelResolution", "iChannelTime"]
    /// Transport + audio uniforms available to every code shader.
    public static let vjUniforms = ["iBPM", "iBeat", "iBar", "iBeatPhase", "iBarPhase", "iLow", "iMid", "iHigh", "iLevel", "iKick", "iPitch"]
    public static let channelKinds: [(key: String, name: String)] = [("input", "Input"), ("audio", "Audio"), ("feedback", "Feedback"), ("noise", "Noise"), ("none", "None")]
    public static let defaultChannels = ["input", "audio", "feedback", "noise"]

    public enum ParseError: LocalizedError {
        case missingHeader, badJSON(String), noMainImage
        public var errorDescription: String? {
            switch self {
            case .missingHeader: return "Missing the ISF JSON header comment /*{ … }*/ at the top of the file."
            case .badJSON(let m): return "ISF JSON header: \(m)"
            case .noMainImage: return "Add a mainImage(out vec4 fragColor, in vec2 fragCoord) function (Shadertoy style)."
            }
        }
    }

    /// Parses a set entry (either language).
    public static func parse(_ e: ShaderEntry) throws -> ISFShader {
        e.isShadertoy ? parseShadertoy(e.src, kind: e.kind, channels: e.channels) : try parse(e.src)
    }

    public static func parse(_ src: String) throws -> ISFShader {
        guard let open = src.range(of: "/*"), src[src.startIndex..<open.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let close = src.range(of: "*/", range: open.upperBound..<src.endIndex) else { throw ParseError.missingHeader }
        let json = String(src[open.upperBound..<close.lowerBound])
        let obj: Any
        do { obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) } catch { throw ParseError.badJSON(error.localizedDescription) }
        guard let d = obj as? [String: Any] else { throw ParseError.badJSON("header is not a JSON object") }
        func nums(_ v: Any?) -> [Double]? {
            if let n = v as? NSNumber { return [n.doubleValue] }
            if let a = v as? [Any] { return a.compactMap { ($0 as? NSNumber)?.doubleValue } }
            return nil
        }
        let inputs: [ISFInput] = (d["INPUTS"] as? [[String: Any]] ?? []).compactMap { i in
            guard let name = i["NAME"] as? String else { return nil }
            return ISFInput(name: name, type: (i["TYPE"] as? String) ?? "float", def: nums(i["DEFAULT"]) ?? [],
                            min: nums(i["MIN"]), max: nums(i["MAX"]), values: nums(i["VALUES"]))
        }
        var passes: [ISFPass] = (d["PASSES"] as? [[String: Any]] ?? []).map {
            ISFPass(target: $0["TARGET"] as? String, persistent: ($0["PERSISTENT"] as? Bool) ?? (($0["PERSISTENT"] as? NSNumber)?.boolValue ?? false))
        }
        if passes.isEmpty { passes = [ISFPass(target: nil, persistent: false)] }
        var meta: [String: String] = [:]
        for (k, v) in d where v is String { meta[k] = v as? String }
        return ISFShader(lang: .isf, meta: meta, description: (d["DESCRIPTION"] as? String) ?? "ISF shader",
                         code: String(src[close.upperBound...]), inputs: inputs, passes: passes, channels: [], forcedKind: nil)
    }

    public static func parseShadertoy(_ src: String, kind: String?, channels: [String]?) -> ISFShader {
        let ch = defaultChannels.enumerated().map { i, d in
            if let c = channels, i < c.count, channelKinds.contains(where: { $0.key == c[i] }) { return c[i] }
            return d
        }
        return ISFShader(lang: .shadertoy, meta: [:], description: "GLSL shader", code: src, inputs: parseControls(src),
                         passes: [ISFPass(target: nil, persistent: false)], channels: ch, forcedKind: kind == "filter" ? "filter" : "generator")
    }

    /// `uniform float uWarp; // 0, 2, 0.5` → slider (min, max, default). Same rules as web/codelab.js `parseControls`.
    public static func parseControls(_ code: String) -> [ISFInput] {
        guard let re = try? NSRegularExpression(pattern: #"^[ \t]*uniform\s+(float|int|bool|vec2|vec3|vec4)\s+([A-Za-z_]\w*)\s*;[ \t]*(?://(.*))?$"#, options: [.anchorsMatchLines]) else { return [] }
        let ns = code as NSString
        var out: [ISFInput] = []
        let numRe = try? NSRegularExpression(pattern: #"-?\d*\.?\d+(?:e-?\d+)?"#, options: [.caseInsensitive])
        for m in re.matches(in: code, range: NSRange(location: 0, length: ns.length)) {
            let type = ns.substring(with: m.range(at: 1)), name = ns.substring(with: m.range(at: 2))
            let comment = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : ""
            if builtins.contains(name) || vjUniforms.contains(name) { continue }
            let cns = comment as NSString
            let nums: [Double] = (numRe?.matches(in: comment, range: NSRange(location: 0, length: cns.length)) ?? []).compactMap { Double(cns.substring(with: $0.range)) }
            let color = comment.range(of: "colou?r", options: [.regularExpression, .caseInsensitive]) != nil
            let mn = nums.count > 0 ? nums[0] : 0, mx0 = nums.count > 1 ? nums[1] : 1
            let mx = mx0 > mn ? mx0 : mn + 1
            switch type {
            case "float": out.append(ISFInput(name: name, type: "float", def: [nums.count > 2 ? nums[2] : mn], min: [mn], max: [mx], values: nil))
            case "int": out.append(ISFInput(name: name, type: "long", def: [nums.count > 2 ? nums[2] : mn], min: [mn], max: [mx], values: nil))
            case "bool": out.append(ISFInput(name: name, type: "bool", def: [(nums.first ?? 0) != 0 ? 1 : 0], min: nil, max: nil, values: nil))
            case "vec2":
                let d0 = nums.count > 2 ? nums[2] : (mn + mx) / 2
                out.append(ISFInput(name: name, type: "point2D", def: [d0, nums.count > 3 ? nums[3] : d0], min: [mn, mn], max: [mx, mx], values: nil))
            default:
                let n = type == "vec3" ? 3 : 4
                if color {
                    out.append(ISFInput(name: name, type: n == 3 ? "color3" : "color", def: nums.count >= n ? Array(nums.prefix(n)) : Array(repeating: 1, count: n), min: nil, max: nil, values: nil))
                } else {
                    var d: [Double]
                    if nums.count >= 3 { d = Array(nums[2...]); while d.count < n { d.append(nums[2]) }; d = Array(d.prefix(n)) } else { d = Array(repeating: (mn + mx) / 2, count: n) }
                    out.append(ISFInput(name: name, type: type, def: d, min: [mn], max: [mx], values: nil))
                }
            }
        }
        return out
    }

    /// Controls exposed as sliders. Same rules as the web build's `isfParamDefs`.
    public var paramDefs: [ParamDef] {
        var out: [ParamDef] = []
        for i in inputs {
            let d0 = i.def.first
            switch i.type {
            case "float":
                let mn = i.min?.first ?? 0, mx = i.max?.first ?? 1
                out.append(.init(i.name, Float(mn), Float(mx), Float(d0 ?? mn)))
            case "long":
                let v = (i.values?.isEmpty == false ? i.values! : [i.min?.first ?? 0, i.max?.first ?? 1])
                out.append(.init(i.name, Float(v.min() ?? 0), Float(v.max() ?? 1), Float(d0 ?? v[0])))
            case "bool", "event":
                out.append(.init(i.name, 0, 1, (d0 ?? 0) != 0 ? 1 : 0))
            case "point2D":
                let d = i.def.count >= 2 ? i.def : [0.5, 0.5]
                let mn = (i.min?.count ?? 0) >= 2 ? i.min! : [0, 0]
                let mx = (i.max?.count ?? 0) >= 2 ? i.max! : [d[0] > 1 ? d[0] * 2 : 1, d[1] > 1 ? d[1] * 2 : 1]
                out.append(.init(i.name + ".x", Float(mn[0]), Float(mx[0]), Float(d[0])))
                out.append(.init(i.name + ".y", Float(mn[1]), Float(mx[1]), Float(d[1])))
            case "color", "color3":
                let n = i.type == "color" ? 4 : 3
                for (k, c) in ["r", "g", "b", "a"].prefix(n).enumerated() { out.append(.init(i.name + "." + c, 0, 1, Float(k < i.def.count ? i.def[k] : 1))) }
            case "vec3", "vec4":
                let n = i.type == "vec3" ? 3 : 4
                let mn = Float(i.min?.first ?? 0), mx = Float(i.max?.first ?? 1)
                for (k, c) in ["x", "y", "z", "w"].prefix(n).enumerated() { out.append(.init(i.name + "." + c, mn, mx, Float(k < i.def.count ? i.def[k] : Double(mn)))) }
            default: break
            }
        }
        return out
    }

    /// Uniform declarations for the transport/audio values the code doesn't declare itself.
    static func vjDecl(_ code: String) -> String {
        vjUniforms.filter { code.range(of: "uniform\\s+\\w+\\s+\($0)\\b", options: .regularExpression) == nil }.map { "uniform float \($0);\n" }.joined()
    }

    /// GLSL ES 3.00 fragment shader source — identical to the web build's isfFragmentSource / stFragmentSource.
    public func fragmentSource() throws -> String {
        lang == .shadertoy ? try shadertoySource() : isfSource()
    }

    static func translateISFCode(_ src: String) -> String {
        var c = src
        let subs: [(String, String)] = [
            ("(?m)^\\s*#version.*$", ""), ("\\bgl_FragColor\\b", "isf_out"), ("\\bgl_FragData\\s*\\[\\s*0\\s*\\]", "isf_out"),
            ("\\btexture2DRect\\b", "texture"), ("\\btexture2D\\b", "texture"), ("\\btexture2DProj\\b", "textureProj"),
            ("\\bvarying\\b", "in"), ("\\bvv_FragNormCoord\\b", "isf_FragNormCoord"),
        ]
        for (pattern, rep) in subs { c = c.replacingOccurrences(of: pattern, with: rep, options: .regularExpression) }
        return replaceImageMacros(c)
    }

    private func isfSource() -> String {
        var decl = ""
        var declared = Set<String>()
        for i in inputs {
            declared.insert(i.name)
            switch i.type {
            case "float": decl += "uniform float \(i.name);\n"
            case "long": decl += "uniform int \(i.name);\n"
            case "bool", "event": decl += "uniform bool \(i.name);\n"
            case "point2D": decl += "uniform vec2 \(i.name);\n"
            case "color": decl += "uniform vec4 \(i.name);\n"
            case "image", "audio", "audioFFT": decl += "uniform sampler2D \(i.name);\nuniform vec2 _\(i.name)_imgSize;\n"
            default: break
            }
        }
        for p in passes { if let t = p.target, !declared.contains(t) { declared.insert(t); decl += "uniform sampler2D \(t);\nuniform vec2 _\(t)_imgSize;\n" } }
        let c = ISFShader.translateISFCode(code)
        return "#version 300 es\nprecision highp float;\nprecision highp int;\nin vec2 vUv;\nout vec4 isf_out;\n#define isf_FragNormCoord vUv\n"
            + "uniform float TIME;\nuniform float TIMEDELTA;\nuniform vec2 RENDERSIZE;\nuniform int PASSINDEX;\nuniform int FRAMEINDEX;\nuniform vec4 DATE;\n"
            + decl + ISFShader.vjDecl(c) + "#line 1\n" + c
    }

    /// Removes things the wrapper already declares (version, precision, Shadertoy uniforms) without moving lines.
    static func shadertoyClean(_ src: String) -> String {
        var c = src.replacingOccurrences(of: "(?m)^\\s*#version.*$", with: "", options: .regularExpression)
        c = c.replacingOccurrences(of: "(?m)^[ \\t]*precision\\s+\\w+\\s+(float|int|sampler2D)\\s*;", with: "", options: .regularExpression)
        c = c.replacingOccurrences(of: "(?m)^[ \\t]*uniform\\s+\\w+\\s+(" + builtins.joined(separator: "|") + ")\\s*(\\[\\s*4\\s*\\])?\\s*;.*$", with: "", options: .regularExpression)
        return c
    }

    private func shadertoySource() throws -> String {
        let c = ISFShader.shadertoyClean(code)
        let hasMainImage = c.range(of: "\\bvoid\\s+mainImage\\s*\\(", options: .regularExpression) != nil
        let hasMain = c.range(of: "\\bvoid\\s+main\\s*\\(\\s*(void)?\\s*\\)", options: .regularExpression) != nil
        if !hasMainImage && !hasMain { throw ParseError.noMainImage }
        return "#version 300 es\nprecision highp float;\nprecision highp int;\nin vec2 vUv;\nout vec4 isf_out;\n"
            + "uniform vec3 iResolution;\nuniform float iTime;\nuniform float iTimeDelta;\nuniform int iFrame;\nuniform float iFrameRate;\nuniform vec4 iMouse;\nuniform vec4 iDate;\nuniform float iSampleRate;\n"
            + "uniform sampler2D iChannel0;\nuniform sampler2D iChannel1;\nuniform sampler2D iChannel2;\nuniform sampler2D iChannel3;\nuniform vec3 iChannelResolution[4];\nuniform float iChannelTime[4];\n"
            + ISFShader.vjDecl(c) + (hasMainImage ? "" : "#define gl_FragColor isf_out\n#define fragColor isf_out\n")
            + "#line 1\n" + c + (hasMainImage ? "\nvoid main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }\n" : "\n")
    }

    /// Lines before the code starts (the ISF JSON header) — maps compiler line numbers back to the editor.
    public static func headerLines(_ e: ShaderEntry) -> Int {
        guard !e.isShadertoy, let r = e.src.range(of: "^\\s*/\\*[\\s\\S]*?\\*/", options: .regularExpression) else { return 0 }
        return e.src[r].components(separatedBy: "\n").count - 1
    }

    /// IMG_PIXEL / IMG_NORM_PIXEL / IMG_THIS_PIXEL / IMG_THIS_NORM_PIXEL / IMG_SIZE → plain GLSL.
    static func replaceImageMacros(_ code: String) -> String {
        let names = ["IMG_THIS_NORM_PIXEL", "IMG_THIS_PIXEL", "IMG_NORM_PIXEL", "IMG_PIXEL", "IMG_SIZE"]
        let chars = Array(code)
        var out = ""
        var i = 0
        func isWord(_ ch: Character?) -> Bool { guard let ch else { return false }; return ch.isLetter || ch.isNumber || ch == "_" }
        while i < chars.count {
            var hit: String?
            if chars[i] == "I" && !isWord(i > 0 ? chars[i - 1] : nil) {
                for n in names {
                    let nc = Array(n)
                    if i + nc.count <= chars.count && Array(chars[i..<(i + nc.count)]) == nc && !isWord(i + nc.count < chars.count ? chars[i + nc.count] : nil) { hit = n; break }
                }
            }
            guard let h = hit else { out.append(chars[i]); i += 1; continue }
            var j = i + h.count
            while j < chars.count && chars[j].isWhitespace { j += 1 }
            guard j < chars.count && chars[j] == "(" else { out.append(chars[i]); i += 1; continue }
            var depth = 0, k = j, cur = ""
            var args: [String] = []
            while k < chars.count {
                let ch = chars[k]
                if ch == "(" { depth += 1; if depth == 1 { k += 1; continue } }
                else if ch == ")" { depth -= 1; if depth == 0 { break } }
                else if ch == "," && depth == 1 { args.append(cur); cur = ""; k += 1; continue }
                cur.append(ch); k += 1
            }
            args.append(cur)
            let a = args.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            let img = a[0]
            switch h {
            case "IMG_SIZE": out += "_\(img)_imgSize"
            case "IMG_THIS_PIXEL", "IMG_THIS_NORM_PIXEL": out += "texture(\(img), isf_FragNormCoord)"
            case "IMG_NORM_PIXEL": out += "texture(\(img), \(replaceImageMacros(a.count > 1 ? a[1] : "isf_FragNormCoord")))"
            default: out += "texture(\(img), (\(replaceImageMacros(a.count > 1 ? a[1] : "gl_FragCoord.xy"))) / _\(img)_imgSize)"
            }
            i = k + 1
        }
        return out
    }
}

/// Shaders of the current set, exposed to the Library as `isf:<id>` generators / effects.
public final class ISFRegistry: @unchecked Sendable {
    public static let shared = ISFRegistry()
    private(set) var parsed: [String: ISFShader] = [:]
    private(set) var errors: [String: String] = [:]
    private(set) var names: [String: String] = [:]

    public var generators: [GenDef] {
        parsed.filter { !$0.value.isFilter }.sorted { $0.key < $1.key }
            .map { GenDef(key: "isf:" + $0.key, name: names[$0.key] ?? $0.value.description, color: 0xFFFFFF, params: $0.value.paramDefs) }
    }
    public var filters: [FXDef] {
        parsed.filter { $0.value.isFilter }.sorted { $0.key < $1.key }
            .map { FXDef(key: "isf:" + $0.key, name: names[$0.key] ?? $0.value.description, category: "Code & ISF", state: .isf, params: $0.value.paramDefs) }
    }
    func generator(_ key: String) -> GenDef? {
        let id = String(key.dropFirst(4))
        guard let p = parsed[id], !p.isFilter else { return nil }
        return GenDef(key: key, name: names[id] ?? p.description, color: 0xFFFFFF, params: p.paramDefs)
    }
    func filter(_ key: String) -> FXDef? {
        let id = String(key.dropFirst(4))
        guard let p = parsed[id], p.isFilter else { return nil }
        return FXDef(key: key, name: names[id] ?? p.description, category: "Code & ISF", state: .isf, params: p.paramDefs)
    }
    public func shader(_ id: String) -> ISFShader? { parsed[id] }
    public var allIDs: [String] { Array(names.keys) }
    public func name(_ id: String) -> String? { names[id] }
    public func error(_ id: String) -> String? { errors[id] }

    /// Registers parsed shaders; Metal compile errors are added by `MetalShaderHost`.
    func set(id: String, name: String, shader: ISFShader?, error: String?) {
        names[id] = name
        if let s = shader { parsed[id] = s } else { parsed[id] = nil }
        errors[id] = error
    }
    func remove(_ id: String) { parsed[id] = nil; errors[id] = nil; names[id] = nil }
    func removeAll() { parsed.removeAll(); errors.removeAll(); names.removeAll() }
}

/// Built-in examples (same as the web build).
public enum ISFExamples {
    public static let all: [(id: String, name: String, src: String)] = [
        ("ex-audio-tunnel", "ISF Audio Tunnel", #"""
        /*{
          "DESCRIPTION": "Audio tunnel - ISF generator example",
          "CREDIT": "Dream Music Temple",
          "ISFVSN": "2",
          "CATEGORIES": ["Generator"],
          "INPUTS": [
            { "NAME": "speed", "TYPE": "float", "DEFAULT": 1.0, "MIN": 0.0, "MAX": 4.0 },
            { "NAME": "rings", "TYPE": "float", "DEFAULT": 12.0, "MIN": 2.0, "MAX": 40.0 },
            { "NAME": "tint", "TYPE": "color", "DEFAULT": [1.0, 0.48, 0.1, 1.0] },
            { "NAME": "fft", "TYPE": "audioFFT" }
          ]
        }*/
        void main() {
          vec2 p = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
          float r = length(p), a = atan(p.y, p.x);
          float z = 0.4 / max(r, 0.001) + TIME * speed;
          float level = IMG_NORM_PIXEL(fft, vec2(fract(a / 6.2831 + 0.5), 0.5)).r;
          float ring = smoothstep(0.35, 0.5, abs(fract(z * rings * 0.1) - 0.5) * 2.0);
          vec3 col = tint.rgb * ring * (0.3 + level * 2.0) * min(1.0, r * 4.0);
          gl_FragColor = vec4(col, 1.0);
        }
        """#),
        ("ex-gyroid-3d", "ISF Gyroid 3D", #"""
        /*{
          "DESCRIPTION": "Raymarched gyroid (3D) - ISF generator example",
          "ISFVSN": "2",
          "CATEGORIES": ["Generator", "3D"],
          "INPUTS": [
            { "NAME": "speed", "TYPE": "float", "DEFAULT": 0.6, "MIN": 0.0, "MAX": 3.0 },
            { "NAME": "thickness", "TYPE": "float", "DEFAULT": 0.03, "MIN": 0.005, "MAX": 0.2 },
            { "NAME": "hue", "TYPE": "float", "DEFAULT": 0.55, "MIN": 0.0, "MAX": 1.0 }
          ]
        }*/
        vec3 hsv(vec3 c) { vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0); return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y); }
        float map(vec3 p) { return abs(dot(sin(p), cos(p.yzx))) / 1.5 - thickness; }
        void main() {
          vec2 uv = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
          vec3 ro = vec3(0.0, 0.0, TIME * speed);
          vec3 rd = normalize(vec3(uv, 1.0));
          float t = 0.0, g = 0.0;
          for (int i = 0; i < 80; i++) {
            vec3 p = ro + rd * t;
            float d = map(p * 2.0) * 0.5;
            g += 0.01 / (0.02 + abs(d));
            if (d < 0.001) break;
            t += d;
            if (t > 20.0) break;
          }
          vec3 col = hsv(vec3(hue + t * 0.03, 0.6, 1.0)) * (g * 0.05) * exp(-t * 0.12);
          gl_FragColor = vec4(col, 1.0);
        }
        """#),
        ("ex-rgb-kaleido", "ISF RGB Kaleido", #"""
        /*{
          "DESCRIPTION": "RGB kaleidoscope - ISF filter example",
          "ISFVSN": "2",
          "CATEGORIES": ["Filter"],
          "INPUTS": [
            { "NAME": "inputImage", "TYPE": "image" },
            { "NAME": "segments", "TYPE": "float", "DEFAULT": 6.0, "MIN": 2.0, "MAX": 16.0 },
            { "NAME": "split", "TYPE": "float", "DEFAULT": 0.01, "MIN": 0.0, "MAX": 0.05 },
            { "NAME": "center", "TYPE": "point2D", "DEFAULT": [0.5, 0.5], "MIN": [0.0, 0.0], "MAX": [1.0, 1.0] }
          ]
        }*/
        vec2 kal(vec2 uv, float n) {
          vec2 p = uv - center; float r = length(p); float a = atan(p.y, p.x);
          float s = 6.28318 / n; a = mod(a, s); a = abs(a - s * 0.5);
          return center + r * vec2(cos(a), sin(a));
        }
        void main() {
          vec2 uv = kal(isf_FragNormCoord, floor(segments));
          float r = IMG_NORM_PIXEL(inputImage, uv + vec2(split, 0.0)).r;
          float g = IMG_NORM_PIXEL(inputImage, uv).g;
          float b = IMG_NORM_PIXEL(inputImage, uv - vec2(split, 0.0)).b;
          gl_FragColor = vec4(r, g, b, 1.0);
        }
        """#),
        ("ex-feedback", "ISF Feedback (multi-pass)", #"""
        /*{
          "DESCRIPTION": "Feedback trails using a persistent buffer - ISF multi-pass filter example",
          "ISFVSN": "2",
          "CATEGORIES": ["Filter"],
          "INPUTS": [
            { "NAME": "inputImage", "TYPE": "image" },
            { "NAME": "decay", "TYPE": "float", "DEFAULT": 0.9, "MIN": 0.0, "MAX": 0.99 },
            { "NAME": "zoom", "TYPE": "float", "DEFAULT": 1.01, "MIN": 0.95, "MAX": 1.05 }
          ],
          "PASSES": [ { "TARGET": "trail", "PERSISTENT": true }, {} ]
        }*/
        void main() {
          vec2 uv = isf_FragNormCoord;
          if (PASSINDEX == 0) {
            vec4 prev = IMG_NORM_PIXEL(trail, (uv - 0.5) / zoom + 0.5) * decay;
            gl_FragColor = max(IMG_NORM_PIXEL(inputImage, uv), prev);
          } else {
            gl_FragColor = IMG_NORM_PIXEL(trail, uv);
          }
        }
        """#),
    ]
}
