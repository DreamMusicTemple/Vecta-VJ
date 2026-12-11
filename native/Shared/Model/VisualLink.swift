import Foundation

/// One Visual Link route (Vektur Spectra stage 3): a synth or audio signal moves a kind of visual control.
/// `src` is "syn:<key>" or "aud:<key>", `dst` a target key from `VisualLink.targets`, `amt` −1…1.
/// Same JSON as the web build (`synth.links`).
public struct VisualLink: Codable, Hashable, Sendable {
    public var src: String
    public var dst: String
    public var amt: Float
    public init(src: String = "", dst: String = "", amt: Float = 0.5) { self.src = src; self.dst = dst; self.amt = amt }
    enum CodingKeys: String, CodingKey { case src, dst, amt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        src = (try? c.decodeIfPresent(String.self, forKey: .src)) ?? ""
        dst = (try? c.decodeIfPresent(String.self, forKey: .dst)) ?? ""
        amt = min(1, max(-1, (try? c.decodeIfPresent(Float.self, forKey: .amt)) ?? 0.5))
    }

    public struct Signal: Hashable, Sendable { public let key: String, name: String, short: String }
    public struct Target: Hashable, Sendable { public let key: String, name: String, params: [String] }

    /// Synth signals, in ~ button order (keys match the web build).
    public static let synthSignals: [Signal] = [
        .init(key: "aenv", name: "Amp envelope", short: "AENV"), .init(key: "fenv", name: "Filter envelope", short: "FENV"),
        .init(key: "menv", name: "Mod envelope", short: "MENV"), .init(key: "lfo1", name: "LFO 1", short: "SLFO1"),
        .init(key: "lfo2", name: "LFO 2", short: "SLFO2"), .init(key: "lfo3", name: "LFO 3", short: "SLFO3"),
        .init(key: "note", name: "Note pitch", short: "NOTE"), .init(key: "vel", name: "Velocity", short: "VEL"),
        .init(key: "gate", name: "Keys held", short: "GATE"), .init(key: "on", name: "Note-on pulse", short: "N.ON"),
        .init(key: "off", name: "Note-off pulse", short: "N.OFF"), .init(key: "cutoff", name: "Filter cutoff", short: "CUT"),
        .init(key: "res", name: "Resonance", short: "RES"), .init(key: "morph", name: "Osc morph", short: "MRPH"),
        .init(key: "level", name: "Synth level", short: "SLVL"), .init(key: "voices", name: "Voices", short: "VOX"),
        .init(key: "x", name: "XY pad X", short: "XY.X"), .init(key: "y", name: "XY pad Y", short: "XY.Y"),
        .init(key: "ax", name: "Morph pad X", short: "MP.X"), .init(key: "ay", name: "Morph pad Y", short: "MP.Y"),
        .init(key: "m1", name: "Macro Morph", short: "MORPH"), .init(key: "m2", name: "Macro Space", short: "SPACE"),
        .init(key: "m3", name: "Macro Energy", short: "ENRGY"), .init(key: "m4", name: "Macro Movement", short: "MOVE")]
    /// Vektur Pulse: each drum track's envelope (a pulse on every hit) and the kit's level.
    public static let drumSignals: [Signal] = (1...DrumParams.tracks).map { .init(key: "k\($0)", name: "Drum track \($0)", short: "DR\($0)") } + [.init(key: "kl", name: "Drum kit level", short: "DRLV")]
    /// Audio signals (any input: mic, track, host audio, the synth itself).
    public static let audioSignals: [Signal] = [
        .init(key: "low", name: "Bass", short: "LOW"), .init(key: "mid", name: "Mid", short: "MID"), .init(key: "high", name: "High", short: "HI"),
        .init(key: "level", name: "Audio level", short: "LVL"), .init(key: "beat", name: "Beat", short: "BEAT"),
        .init(key: "onset", name: "Transient", short: "HIT"), .init(key: "centroid", name: "Brightness (centroid)", short: "BRITE"),
        .init(key: "flux", name: "Change (flux)", short: "FLUX"), .init(key: "pitch", name: "Pitch (tracked)", short: "PITCH")]
    /// Visual targets: a kind of control, matched by parameter name (lower case, exact), or a master control (empty list).
    public static let targets: [Target] = [
        .init(key: "scale", name: "Scale / size", params: ["scale", "size", "zoom", "radius"]),
        .init(key: "rotate", name: "Rotation", params: ["spin", "turn", "angle", "twist", "auto spin", "roll", "yaw", "swirl"]),
        .init(key: "complex", name: "Complexity", params: ["density", "count", "rings", "layers", "detail", "lines", "sides", "segments", "arms", "symmetry", "bands", "cells", "rows", "grid", "bars", "rays", "waves"]),
        .init(key: "colour", name: "Colour (hue)", params: ["hue", "colour", "pattern hue", "tip hue", "tint"]),
        .init(key: "glow", name: "Glow / impact", params: ["glow", "intensity", "light", "lights", "flash", "strength", "eye glow"]),
        .init(key: "distort", name: "Distortion", params: ["warp", "wobble", "amount", "distortion", "glitch", "drift", "bumps"]),
        .init(key: "particles", name: "Particle density", params: ["stars", "count", "density", "orbs", "sources", "spread", "trail"]),
        .init(key: "camera", name: "Camera movement", params: ["tilt", "cam height", "camera", "orbit", "pitch", "yaw", "fov", "depth", "sway"]),
        .init(key: "ypos", name: "Vertical position", params: ["y", "height", "cam height"]),
        .init(key: "morph", name: "Visual morph", params: ["morph", "shape", "auto morph", "effect"]),
        .init(key: "speed", name: "Animation speed", params: ["speed"]),
        .init(key: "thick", name: "Line thickness", params: ["thickness", "line", "width", "edges"]),
        .init(key: "m.hue", name: "Master hue shift", params: []), .init(key: "m.sat", name: "Master saturation", params: []),
        .init(key: "m.bright", name: "Master brightness", params: []), .init(key: "m.xf", name: "Crossfader", params: []),
        .init(key: "m.speed", name: "Master speed", params: [])]
    public static let targetsByName: [String: [String]] = {
        var d: [String: [String]] = [:]
        for t in targets { for n in t.params { d[n, default: []].append(t.key) } }
        return d
    }()
    /// The brief's example routes ("Starter routes" button).
    public static let starter: [VisualLink] = [
        .init(src: "aud:low", dst: "scale", amt: 0.25), .init(src: "aud:onset", dst: "glow", amt: 0.5),
        .init(src: "syn:cutoff", dst: "colour", amt: 0.25), .init(src: "syn:res", dst: "complex", amt: 0.4),
        .init(src: "aud:high", dst: "particles", amt: 0.4), .init(src: "syn:note", dst: "ypos", amt: 0.4),
        .init(src: "syn:lfo1", dst: "camera", amt: 0.3), .init(src: "syn:aenv", dst: "morph", amt: 0.5)]
    public static func signalName(_ k: String) -> String {
        if k.hasPrefix("syn:") { return (synthSignals + drumSignals).first { "syn:" + $0.key == k }?.name ?? "—" }
        if k.hasPrefix("aud:") { return audioSignals.first { "aud:" + $0.key == k }?.name ?? "—" }
        return "— off —"
    }
    public static func targetName(_ k: String) -> String { targets.first { $0.key == k }?.name ?? "— none —" }
}

/// Per-frame Visual Link state: synth signals with note pulses, spectral centroid / flux, route offsets.
/// Same maths as web/vlink.js.
public final class VisualLinkRuntime {
    private var prevSpec = [Float](repeating: 0, count: 64)
    private var centroid: Float = 0, flux: Float = 0
    private var ons: Float = -1, offs: Float = -1, onPulse: Float = 0, offPulse: Float = 0
    public init() {}

    /// Fills `f.centroid`, `f.flux`, `f.synth` and `f.link`. `tel` is SpectraEngine.telemetry() (nil when the synth is off).
    public func update(_ f: inout AudioFeatures, synth: SynthState, tel: [Float]?, drums: [Float]? = nil, dt: Float) {
        // spectral centroid + flux (fast attack, slower release)
        var sum: Float = 0, wsum: Float = 0, fl: Float = 0
        let n = min(64, f.spectrum.count)
        for i in 0..<n { let s = f.spectrum[i]; sum += s; wsum += Float(i) * s; fl += max(0, s - prevSpec[i]); prevSpec[i] = s }
        let c: Float = sum > 0.02 ? wsum / sum / 63 : 0, fx = min(1, fl / 64 * 10)
        func env(_ cur: Float, _ t: Float) -> Float { cur + (t - cur) * min(1, dt * (t > cur ? 30 : 6)) }
        centroid = env(centroid, c); flux = env(flux, fx)
        f.centroid = centroid; f.flux = flux

        var sg: [String: Float] = [:]
        let keys = ["aenv", "fenv", "menv", "lfo1", "lfo2", "lfo3", "note", "vel", "gate"]
        // capped step per frame (as if ≥ 20 fps) so a pulse lasts several frames even at a low frame rate
        let k = Float(pow(0.001, Double(min(dt, 0.05) / 0.35)))
        onPulse *= k; offPulse *= k
        if synth.on, let t = tel, t.count >= 16 {
            for (i, key) in keys.enumerated() { sg[key] = t[i] }
            if ons >= 0 && t[9] > ons { onPulse = 1 }
            if offs >= 0 && t[10] > offs { offPulse = 1 }
            ons = t[9]; offs = t[10]
            sg["cutoff"] = t[11]; sg["res"] = t[12]; sg["morph"] = t[13]; sg["level"] = t[14]; sg["voices"] = t[15]
        }
        sg["on"] = onPulse; sg["off"] = offPulse
        sg["x"] = synth.value("xy.x"); sg["y"] = synth.value("xy.y")
        sg["ax"] = synth.value("abcd.x"); sg["ay"] = synth.value("abcd.y")
        let envAt = 4 + 2 * DrumParams.tracks
        for i in 0..<DrumParams.tracks { sg["k\(i + 1)"] = drums.map { $0.count > envAt + i ? $0[envAt + i] : 0 } ?? 0 }   // Vektur Pulse: each track's envelope
        sg["kl"] = drums.map { $0.count > 3 ? $0[3] : 0 } ?? 0
        for i in 1...4 { sg["m\(i)"] = synth.value("mac\(i).val") }
        f.synth = sg

        var off: [String: Float] = [:]
        for l in synth.links where !l.src.isEmpty && !l.dst.isEmpty { off[l.dst, default: 0] += l.amt * Self.signal(l.src, f) }
        f.link = off
    }
    /// Value 0…1 of "syn:<key>" / "aud:<key>".
    public static func signal(_ k: String, _ f: AudioFeatures) -> Float {
        if k.hasPrefix("syn:") { return f.synth[String(k.dropFirst(4))] ?? 0 }
        guard k.hasPrefix("aud:") else { return 0 }
        switch k.dropFirst(4) {
        case "low": return f.low
        case "mid": return f.mid
        case "high": return f.high
        case "level": return f.level
        case "beat": return f.beat
        case "onset": return f.onset
        case "centroid": return f.centroid
        case "flux": return f.flux
        case "pitch": return f.pitchN
        default: return 0
        }
    }
}
