import Foundation

public struct ParamDef: Hashable, Sendable {
    public let name: String
    public let min: Float
    public let max: Float
    public let def: Float
    public init(_ name: String, _ min: Float, _ max: Float, _ def: Float) { self.name = name; self.min = min; self.max = max; self.def = def }
    public var range: ClosedRange<Float> { min...max }
}

public struct GenDef: Identifiable, Sendable {
    public let key: String
    public let name: String
    public let color: UInt32
    public let params: [ParamDef]
    /// Generator family shown as its own heading in Sources ("" = the main Generators list).
    public var category: String = ""
    public var id: String { key }
    public var shader: String { "gen_" + key }
    public var defaults: [String: Float] { Dictionary(uniqueKeysWithValues: params.map { ($0.name, $0.def) }) }
}

public enum FXStateKind: Sendable { case none, previousFrame, history, stutter, isf }

public struct FXDef: Identifiable, Sendable {
    public let key: String
    public let name: String
    public let category: String
    public let state: FXStateKind
    public let params: [ParamDef]
    public var id: String { key }
    public var shader: String { "fx_" + key }
    public var defaults: [String: Float] { Dictionary(uniqueKeysWithValues: params.map { ($0.name, $0.def) }) }
}

public struct Preset: Identifiable, Sendable {
    public let name: String
    public let gen: String
    public let params: [String: Float]
    public let mods: [String: Modulation]
    public let fx: [(String, [String: Float], [String: Modulation])]
    public var id: String { name }

    /// Uses a Code Lab shader ("glsl:<key>" source or effect, see PresetShaders).
    public var usesGLSL: Bool { gen.hasPrefix("glsl:") || fx.contains { $0.0.hasPrefix("glsl:") } }

    public func makeClip() -> Clip { makeClip { $0.hasPrefix("glsl:") ? nil : $0 } }
    /// `resolve` maps "glsl:<key>" to the set's "isf:<id>" (nil = unavailable: the source falls back to Plasma,
    /// the effect is left out).
    public func makeClip(resolve: (String) -> String?) -> Clip {
        var c = Clip.generator(resolve(gen) ?? "plasma", name: name)
        for (k, v) in params { c.params[k] = v }
        c.mods = mods
        c.fx = fx.compactMap { t, p, m in
            guard let key = resolve(t), Library.fx(key) != nil else { return nil }
            var f = EffectInstance(type: key, params: p); f.mods = m; return f
        }
        return c
    }
}

/// Generators, effects and DMT Cymatics presets. Keys and parameter names match
/// the web build and the Metal function names (`gen_<key>`, `fx_<key>`).
public enum Library {
    public static var gens: [GenDef] { baseGens + generatedGens + ISFRegistry.shared.generators }
    static let baseGens: [GenDef] = [
        GenDef(key: "mandala", name: "Mandala", color: 0xF2B33D, params: [.init("Petals", 3, 24, 8), .init("Rings", 1, 20, 6), .init("Hue", 0, 1, 0.08), .init("Glow", 0, 1, 0.5)]),
        GenDef(key: "chladni", name: "Chladni Plate", color: 0x3DF5D2, params: [.init("N", 1, 10, 3), .init("M", 1, 10, 5), .init("Hue", 0, 1, 0.5), .init("Thickness", 0, 1, 0.3)]),
        GenDef(key: "tunnel", name: "Tunnel", color: 0xFF6B5E, params: [.init("Twist", -2, 2, 0.5), .init("Segments", 1, 8, 3), .init("Hue", 0, 1, 0.62), .init("Depth", 0.1, 2, 1)]),
        GenDef(key: "plasma", name: "Plasma", color: 0x8B6CFF, params: [.init("Scale", 1, 20, 6), .init("Hue", 0, 1, 0.7), .init("Contrast", 0, 1, 0.5)]),
        GenDef(key: "rings", name: "Beat Rings", color: 0xFF7A1A, params: [.init("Count", 2, 30, 10), .init("Hue", 0, 1, 0.06), .init("Width", 0.02, 0.5, 0.1)]),
        GenDef(key: "lattice", name: "Flower Lattice", color: 0xB8C26A, params: [.init("Grid", 2, 12, 5), .init("Hue", 0, 1, 0.15), .init("Spin", 0, 1, 0.2)]),
        GenDef(key: "spiral", name: "Spiral", color: 0xE0608C, params: [.init("Arms", 1, 12, 4), .init("Tightness", 0, 3, 1), .init("Hue", 0, 1, 0.9)]),
        GenDef(key: "stars", name: "Starfield", color: 0x9FD8FF, params: [.init("Density", 0.2, 3, 1), .init("Hue", 0, 1, 0.58), .init("Twinkle", 0, 1, 0.4)]),
        GenDef(key: "spectrum", name: "Spectrum Bars", color: 0x5AD1C0, params: [.init("Bars", 8, 64, 32), .init("Hue", 0, 1, 0.45), .init("Mirror", 0, 1, 1)]),
        GenDef(key: "scope", name: "Oscilloscope", color: 0x7CFF6B, params: [.init("Gain", 0, 4, 1.5), .init("Thickness", 0.5, 5, 1.5), .init("Hue", 0, 1, 0.33)]),
        // Simulated each frame by Renderer.renderReactDiff (state textures); gen_reactdiff only colours it.
        GenDef(key: "reactdiff", name: "Reaction-Diffusion", color: 0xFF5AC8, params: [.init("Pattern", 0, 4, 0), .init("Speed", 0, 2, 0.8), .init("Scale", 1, 4, 2),
            .init("Feed Shift", -0.01, 0.01, 0), .init("Audio", 0, 1, 0.6), .init("Drops", 0, 1, 0.5), .init("Hue", 0, 1, 0.55), .init("Palette", 0, 2, 0), .init("Relief", 0, 1, 0.5)]),
    ]

    public static let mediaParams: [ParamDef] = [.init("Size", 0.1, 3, 1), .init("Hue", -1, 1, -1), .init("Pulse", 0, 1, 0)]
    /// SVG clips (same order and ranges as svgParamDefs in web/svg.js). Mask: 0 off, 1 mask, 2 inverted.
    public static let svgParams: [ParamDef] = [.init("Cycle", 0.25, 32, 4), .init("Stagger", 0, 1, 0.5), .init("Width", 0.5, 24, 3), .init("Glow", 0, 1, 0.4),
        .init("Hue", -1, 1, -1), .init("Fill", 0, 1, 0), .init("Dash", 0.02, 1, 0.25), .init("Size", 0.1, 3, 1), .init("Rotate", -180, 180, 0),
        .init("Audio", 0, 1, 0.3), .init("Mask", 0, 2, 0), .init("Feather", 0, 1, 0), .init("Reveal", 0, 1, 1)]
    public static let svgAnims: [(key: String, name: String)] = [("draw", "Draw on"), ("dash", "Travelling dash"), ("pulse", "Pulse"), ("static", "Static")]

    static let baseCategories = ["Transform & Distort", "Stylize & Glitch", "Generative & Composite"]
    public static var categories: [String] { baseCategories + generatedCategories + (ISFRegistry.shared.filters.isEmpty ? [] : ["Code & ISF"]) }
    public static var effects: [FXDef] { baseEffects + generatedEffects + ISFRegistry.shared.filters }

    static let baseEffects: [FXDef] = [
        FXDef(key: "transform", name: "Smooth Transform", category: baseCategories[0], state: .none, params: [.init("Scale", 0.1, 4, 1), .init("Rotate", -180, 180, 0), .init("Pos X", -1, 1, 0), .init("Pos Y", -1, 1, 0)]),
        FXDef(key: "shifty", name: "Shifty", category: baseCategories[0], state: .none, params: [.init("Amount", 0, 0.1, 0.012), .init("Angle", 0, 360, 0)]),
        FXDef(key: "warper", name: "Space Warper", category: baseCategories[0], state: .none, params: [.init("Amount", 0, 0.2, 0.04), .init("Frequency", 1, 30, 8), .init("Speed", 0, 5, 1)]),
        FXDef(key: "shake", name: "Screen Shake", category: baseCategories[0], state: .none, params: [.init("Amount", 0, 0.1, 0.02), .init("Speed", 1, 60, 20)]),
        FXDef(key: "crop", name: "Crop", category: baseCategories[0], state: .none, params: [.init("Left", 0, 0.5, 0), .init("Right", 0, 0.5, 0), .init("Top", 0, 0.5, 0), .init("Bottom", 0, 0.5, 0)]),
        FXDef(key: "spin3d", name: "Spin 3D", category: baseCategories[0], state: .none, params: [.init("Rot X", -80, 80, 25), .init("Rot Y", -80, 80, 0), .init("Zoom", 0.3, 3, 1), .init("Spin", 0, 3, 0.3)]),
        FXDef(key: "kaleido", name: "Kaleidoscope", category: baseCategories[0], state: .none, params: [.init("Segments", 2, 24, 6), .init("Rotate", -2, 2, 0.2), .init("Zoom", 0.3, 3, 1), .init("Drift", 0, 1, 0), .init("Beat Spin", 0, 1, 0)]),
        FXDef(key: "mirror", name: "Mirror", category: baseCategories[0], state: .none, params: [.init("Mode", 0, 2, 0)]),
        FXDef(key: "reducto", name: "Reducto", category: baseCategories[1], state: .none, params: [.init("Pixel", 1, 64, 8), .init("Levels", 2, 32, 6)]),
        FXDef(key: "vhs", name: "VHSifyer", category: baseCategories[1], state: .none, params: [.init("Scanlines", 0, 1, 0.5), .init("Chroma", 0, 0.02, 0.004), .init("Noise", 0, 1, 0.2), .init("Warp", 0, 0.05, 0.008)]),
        FXDef(key: "tva", name: "Total Visual Annihilation", category: baseCategories[1], state: .none, params: [.init("Amount", 0, 1, 0.3), .init("Blocks", 4, 64, 16)]),
        FXDef(key: "vignette", name: "Vignette", category: baseCategories[1], state: .none, params: [.init("Amount", 0, 1, 0.6), .init("Softness", 0.05, 1, 0.45)]),
        FXDef(key: "goo", name: "Goo", category: baseCategories[1], state: .none, params: [.init("Amount", 0, 0.1, 0.03), .init("Scale", 1, 20, 5), .init("Speed", 0, 4, 1)]),
        FXDef(key: "colorize", name: "Colorize", category: baseCategories[1], state: .none, params: [.init("Hue", 0, 1, 0), .init("Saturation", 0, 2, 1), .init("Brightness", 0, 2, 1), .init("Contrast", 0, 2, 1)]),
        FXDef(key: "strobe", name: "Strobe", category: baseCategories[1], state: .none, params: [.init("Rate", 1, 16, 4), .init("Mix", 0, 1, 0.8)]),
        FXDef(key: "feedback", name: "FeedbackPro", category: baseCategories[2], state: .previousFrame, params: [.init("Amount", 0, 0.98, 0.82), .init("Zoom", 0.9, 1.1, 1.02), .init("Rotate", -5, 5, 0.5), .init("Hue Drift", 0, 0.1, 0.01)]),
        FXDef(key: "slitscan", name: "SlitScanner", category: baseCategories[2], state: .history, params: [.init("Span", 1, 31, 24), .init("Direction", 0, 1, 0)]),
        FXDef(key: "stutter", name: "Beat Stutter", category: baseCategories[2], state: .stutter, params: [.init("Rate", 0, 5, 1), .init("Chance", 0, 1, 0.5), .init("Length", 0.25, 4, 1), .init("Reverse", 0, 1, 0), .init("Mix", 0, 1, 1)]),
        FXDef(key: "particles", name: "Particle System", category: baseCategories[2], state: .none, params: [.init("Count", 0, 1, 0.5), .init("Size", 0.5, 5, 1.5), .init("Speed", 0, 2, 0.5), .init("Hue", 0, 1, 0.1)]),
        FXDef(key: "lumamask", name: "Luma Mask", category: baseCategories[2], state: .none, params: [.init("Threshold", 0, 1, 0.3), .init("Softness", 0, 0.5, 0.1), .init("Invert", 0, 1, 0)]),
        FXDef(key: "rgbmask", name: "RGB Mask", category: baseCategories[2], state: .none, params: [.init("Red", 0, 1, 1), .init("Green", 0, 1, 1), .init("Blue", 0, 1, 1)]),
        FXDef(key: "alphamask", name: "Alpha Mask (Circle)", category: baseCategories[2], state: .none, params: [.init("Radius", 0, 1, 0.4), .init("Feather", 0, 0.5, 0.1)]),
    ]

    private static let genIndex = Dictionary(uniqueKeysWithValues: (baseGens + generatedGens).map { ($0.key, $0) })
    private static let fxIndex = Dictionary(uniqueKeysWithValues: (baseEffects + generatedEffects).map { ($0.key, $0) })
    public static func gen(_ key: String) -> GenDef? { key.hasPrefix("isf:") ? ISFRegistry.shared.generator(key) : genIndex[key] }
    public static func fx(_ key: String) -> FXDef? { key.hasPrefix("isf:") ? ISFRegistry.shared.filter(key) : fxIndex[key] }

    public static var presets: [Preset] { basePresets + extraPresets + pack3Presets + pack4Presets }
    static let basePresets: [Preset] = [
        Preset(name: "Golden Ratio", gen: "mandala", params: ["Petals": 13, "Rings": 8, "Hue": 0.1, "Glow": 0.7], mods: ["Glow": .init(src: .low, amt: 0.4)],
               fx: [("feedback", ["Amount": 0.85, "Zoom": 1.015, "Rotate": 1], [:]), ("vignette", [:], [:])]),
        Preset(name: "Chladni 432", gen: "chladni", params: ["N": 4, "M": 7, "Hue": 0.48, "Thickness": 0.25], mods: ["Thickness": .init(src: .low, amt: 0.5)],
               fx: [("kaleido", ["Segments": 6, "Rotate": 0.1], [:])]),
        Preset(name: "Water Temple", gen: "rings", params: ["Count": 14, "Hue": 0.55, "Width": 0.12], mods: [:],
               fx: [("warper", ["Amount": 0.03], [:]), ("colorize", ["Hue": 0.02], [:])]),
        Preset(name: "Tunnel Vision", gen: "tunnel", params: ["Twist": 0.8, "Segments": 4, "Hue": 0.05], mods: [:],
               fx: [("shifty", ["Amount": 0.01], [:]), ("vignette", ["Amount": 0.8], [:])]),
        Preset(name: "Glitch Prayer", gen: "lattice", params: ["Grid": 6, "Hue": 0.8], mods: [:],
               fx: [("tva", ["Amount": 0.25], ["Amount": .init(src: .beat, amt: 0.5)]), ("vhs", [:], [:])]),
        Preset(name: "Phosphor Dream", gen: "scope", params: ["Gain": 2, "Hue": 0.1], mods: [:],
               fx: [("feedback", ["Amount": 0.9, "Zoom": 1.01, "Rotate": 0], [:]), ("slitscan", ["Span": 20], [:])]),
        Preset(name: "Star Seed", gen: "stars", params: ["Density": 1.4, "Hue": 0.6], mods: [:],
               fx: [("particles", ["Count": 0.35], [:]), ("spin3d", ["Rot X": 30], [:])]),
        Preset(name: "Spectral Bloom", gen: "spectrum", params: ["Bars": 40, "Hue": 0.3, "Mirror": 1], mods: [:],
               fx: [("kaleido", ["Segments": 8], [:]), ("feedback", ["Amount": 0.7], [:])]),
    ]

    /// The set that opens on first launch (same as the web build).
    public static func demoComposition() -> Composition {
        let rows: [[String]] = [
            ["plasma", "tunnel", "stars", "lattice", "spiral", "plasma"],
            ["chladni", "rings", "chladni", "rings", "mandala"],
            ["mandala", "mandala", "spiral", "kaleidoMandala", "lattice"],
            ["spectrum", "scope", "text"],
        ]
        let names = ["Background", "Cymatics", "Geometry", "Audio"]
        var layers: [Layer] = []
        for (li, row) in rows.enumerated() {
            var L = Layer(index: li)
            L.name = names[li]
            for (ci, g) in row.enumerated() {
                var c: Clip
                switch g {
                case "text": c = .text(); c.name = "Title"
                case "kaleidoMandala": c = .generator("mandala", name: "Kaleido Bloom"); c.fx.append(EffectInstance(type: "kaleido"))
                default: c = .generator(g)
                }
                if li == 1 && ci == 2 { c.name = "Chladni 528"; c.params["N"] = 6; c.params["M"] = 2 }
                L.clips[ci] = c
            }
            layers.append(L)
        }
        layers[0].active = 0; layers[0].opacity = 0.7
        layers[1].active = 0; layers[1].clips[0]?.mods["Thickness"] = .init(src: .low, amt: 0.4)
        layers[2].active = 1; layers[2].clips[1]?.fx.append(EffectInstance(type: "feedback")); layers[2].clips[1]?.mods["Glow"] = .init(src: .beat, amt: 0.5)
        layers[2].opacity = 0.85; layers[2].xf = .a; layers[3].xf = .b; layers[3].opacity = 0.6
        var warp = EffectInstance(type: "warper"); warp.mods["Amount"] = .init(src: .low, amt: 0.3)
        layers[1].fx.append(warp)
        var comp = Composition(name: "Temple Set", layers: layers)
        comp.seq = SeqSettings()
        comp.master.fx = [EffectInstance(type: "vignette", params: ["Amount": 0.45])]
        return comp
    }
}
