import Foundation

/// A ready-made text style (same list as the web build's `textPresets()`).
public struct TextPreset: Identifiable, Sendable {
    public let name: String
    public let text: String
    public let font: String
    public let anim: String
    public let params: [String: Float]
    public var id: String { name }
}

public extension Library {
    /// Text clip parameters. The first seven drive the text shader; Outline and Tracking change the rendered glyphs.
    static let textParams: [ParamDef] = [
        .init("Size", 0.1, 3, 0.55), .init("Hue", -1, 1, 0.08), .init("Hue 2", -1, 1, -1), .init("Glow", 0, 1, 0.35),
        .init("Speed", 0, 4, 1), .init("Amount", 0, 1, 0.5), .init("Pulse", 0, 1, 0.5), .init("Outline", 0, 1, 0), .init("Tracking", -0.1, 0.5, 0.02),
    ]

    /// Animation keys in shader-mode order (index = `uMode` in `vj_text`).
    static let textAnims: [(key: String, name: String)] = [
        ("static", "Static"), ("wave", "Wave"), ("glitch", "Glitch"), ("marquee", "Marquee"), ("flicker", "Flicker"), ("zoom", "Beat zoom"),
        ("tilt", "Tilt 3D"), ("wipe", "Wipe"), ("type", "Typewriter"), ("decode", "Decode"), ("lyrics", "Lyrics"),
    ]
    static func textAnimIndex(_ key: String?) -> Int { textAnims.firstIndex { $0.key == (key ?? "static") } ?? 0 }
    static func textAnimHint(_ key: String?) -> String? {
        switch key {
        case "lyrics": return "One line per row; Amount sets beats per line (1, 2, 4, 8, 16)."
        case "type": return "Speed sets typing rate; restarts when triggered."
        case "decode": return "Characters scramble then lock in; Speed sets the rate."
        case "glitch": return "Amount sets how much it breaks up."
        case "tilt": return "Amount sets the tilt; Speed the swing."
        case "marquee": return "Speed sets the scroll."
        default: return nil
        }
    }

    static let textPresets: [TextPreset] = [
        .init(name: "Neon Title", text: "DREAM MUSIC TEMPLE", font: "orbitron", anim: "static", params: ["Hue": 0.9, "Hue 2": 0.55, "Glow": 0.8, "Outline": 0.9, "Tracking": 0.12, "Size": 0.6]),
        .init(name: "Glitch Logo", text: "VEKTUR VJ", font: "tektur", anim: "glitch", params: ["Hue": 0.5, "Amount": 0.7, "Glow": 0.4, "Size": 0.7, "Tracking": 0.05]),
        .init(name: "Decode", text: "SYSTEM ONLINE", font: "sharetech", anim: "decode", params: ["Hue": 0.36, "Glow": 0.5, "Speed": 1.2, "Tracking": 0.1]),
        .init(name: "Lyrics", text: "First line of the song\nSecond line\nThird line\nChorus!", font: "exo2", anim: "lyrics", params: ["Hue": -1, "Glow": 0.3, "Amount": 0.5, "Size": 0.5]),
        .init(name: "Retro Wave", text: "NIGHT DRIVE", font: "monoton", anim: "tilt", params: ["Hue": 0.85, "Hue 2": 0.08, "Glow": 0.7, "Amount": 0.6, "Size": 0.65]),
        .init(name: "Marquee", text: "ALL NIGHT LONG  •  ", font: "audiowide", anim: "marquee", params: ["Hue": 0.12, "Speed": 1, "Glow": 0.3, "Size": 1]),
    ]
}

/// The string a text clip shows at a given moment (Typewriter, Decode and Lyrics change the characters).
/// Same rules as the web build's `textShown`.
public enum TextAnimator {
    static let glyphs = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&*+=<>/\\")

    static func hash(_ n: Double) -> Double { let v = sin(n * 12.9898) * 43758.5453; return v - floor(v) }

    public static func shown(text: String, anim: String?, speed: Float, amount: Float, clipTime: Double, beat: Double) -> String {
        switch anim ?? "static" {
        case "lyrics":
            let lines = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard !lines.isEmpty else { return "" }
            let bpl = [1.0, 2, 4, 8, 16][Int((min(max(amount, 0), 1) * 4).rounded())]
            return lines[Int(floor(max(0, beat) / bpl)) % lines.count]
        case "type", "decode":
            let chars = Array(text)
            let n = Double(chars.count), rate = 2 + Double(speed) * 10, period = max(0.001, n / rate + 2.5)
            let t = abs(clipTime).truncatingRemainder(dividingBy: period)
            if anim == "type" {
                let k = min(chars.count, Int(floor(t * rate)))
                return String(chars.prefix(k)) + (k < chars.count && Int(floor(t * 4)) % 2 == 1 ? "_" : "")
            }
            let tick = floor(t * 20)
            var out = ""
            for (i, ch) in chars.enumerated() {
                if ch == " " || ch == "\n" || t * rate > Double(i) + 4 { out.append(ch); continue }
                out.append(glyphs[Int(floor(hash(Double(i) * 31.7 + tick * 7.3) * Double(glyphs.count))) % glyphs.count])
            }
            return out
        default:
            return text
        }
    }
}
