#!/usr/bin/env python3
"""DMT Cymatics preset pack 2 — one definition, written into both builds:
  web/vecta-vj.html                       (PRESETS2 block: PRESET_SHADERS + PRESETS.push)
  native/Shared/Model/Presets.generated.swift  (Library.extraPresets + PresetShaders)
Four presets carry their own Shadertoy-style GLSL (sources and effects). Loading one adds the shader to the set
(Code Lab), where it can be edited live like any other; the same code runs in the browser and, translated to
Metal, on iPad.
Gen keys / effect types may be "glsl:<key>" → a shader from SHADERS below.
"""
import json, os, re, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SHADERS = {
 "lattice": {"name": "Hyperspace Lattice", "kind": "generator", "src": r"""// Hyperspace Lattice — an endless neon lattice, flying forward and lurching on the beat
uniform float uSpeed;  // 0, 4, 1.2
uniform float uGap;    // 1.5, 5, 2.6
uniform float uThick;  // 0.02, 0.3, 0.07
uniform float uHue;    // 0, 1, 0.55

mat2 rot2(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 pal(float t) { return 0.5 + 0.5 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }
float map(vec3 p) {
  vec3 q = p - uGap * floor(p / uGap) - 0.5 * uGap;
  float bx = length(q.yz), by = length(q.xz), bz = length(q.xy);
  return min(min(bx, by), bz) - uThick * (1.0 + iKick * 0.6);
}
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  vec3 ro = vec3(0.3, 0.2, iTime * uSpeed * 1.5 + iBeat * 0.4);
  vec3 rd = normalize(vec3(uv, 1.2));
  rd.xy *= rot2(iTime * 0.1);
  rd.xz *= rot2(sin(iTime * 0.2) * 0.4);
  float t = 0.0, glow = 0.0;
  for (int i = 0; i < 80; i++) {
    float d = map(ro + rd * t);
    glow += 0.015 / (0.02 + abs(d));
    if (d < 0.001 || t > 30.0) break;
    t += d * 0.8;
  }
  vec3 col = pal(uHue + t * 0.03 + iTime * 0.02) * glow * 0.06 * (1.0 + iLow);
  col *= exp(-t * 0.05);
  fragColor = vec4(col, 1.0);
}
"""},
 "mandala": {"name": "Liquid Mandala", "kind": "generator", "src": r"""// Liquid Mandala — folded symmetry with a flowing warp; rings breathe on the beat
uniform float uFolds; // 3, 16, 8
uniform float uFlow;  // 0, 2, 0.6
uniform float uHue;   // 0, 1, 0.85

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  float r = length(uv), a = atan(uv.y, uv.x);
  float seg = 6.2831 / floor(uFolds);
  a = abs(a - seg * floor(a / seg) - seg * 0.5);
  vec2 p = vec2(cos(a), sin(a)) * r * 4.0;
  for (int i = 0; i < 5; i++) {
    p += vec2(sin(p.y * 1.3 + iTime * uFlow), cos(p.x * 1.1 - iTime * uFlow * 0.8)) * 0.35;
  }
  float v = 0.5 + 0.5 * sin(length(p) * 2.0 - iBeat * 1.5);
  vec3 col = 0.5 + 0.5 * cos(6.2831 * (uHue + v * 0.4 + r * 0.3 + vec3(0.0, 0.33, 0.67)));
  col *= smoothstep(1.2, 0.2, r) * (0.4 + v) * (0.8 + iLow * 0.8);
  fragColor = vec4(col, 1.0);
}
"""},
 "nebula360": {"name": "Nebula 360", "kind": "generator", "src": r"""// Nebula 360 — a seamless 360° (equirectangular) star nebula, made for 360 View and Fulldome Master
uniform float uDensity; // 0.5, 3, 1.4
uniform float uStars;   // 0, 1, 0.6
uniform float uHue;     // 0, 1, 0.68

float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise3(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
  float b = mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
  return mix(a, b, f.z);
}
float fbm3(vec3 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise3(p); p = p * 2.03 + vec3(1.7, 9.2, 3.1); a *= 0.5; } return v; }

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  float lon = (uv.x - 0.5) * 6.2831, lat = (uv.y - 0.5) * 3.14159;
  vec3 d = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
  vec3 q = d * uDensity * 2.0 + vec3(0.0, 0.0, iTime * 0.05);
  float n = fbm3(q + fbm3(q * 1.7 + iTime * 0.03));
  vec3 col = (0.5 + 0.5 * cos(6.2831 * (uHue + n * 0.5 + vec3(0.0, 0.15, 0.3)))) * n * n * 1.8 * (0.8 + iLow * 0.6);
  float s = hash3(floor(d * 180.0));
  col += vec3(1.0) * step(1.0 - uStars * 0.012, s) * (0.6 + 0.4 * sin(iTime * 3.0 + s * 50.0));
  fragColor = vec4(col, 1.0);
}
"""},
 "ripple": {"name": "Chromatic Ripple", "kind": "filter", "src": r"""// Chromatic Ripple — rings of RGB-split refraction that pulse out on every kick (iChannel0 = input)
uniform float uAmount; // 0, 0.05, 0.012
uniform float uRings;  // 2, 40, 14
uniform float uSplit;  // 0, 1, 0.5

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 c = uv - 0.5;
  c.x *= iResolution.x / iResolution.y;
  float r = length(c);
  float w = sin(r * uRings - iTime * 4.0 - iBeat * 3.14159) * uAmount * (1.0 + iKick * 2.0);
  vec2 dir = c / max(r, 0.0001);
  dir.x *= iResolution.y / iResolution.x;
  vec2 o = dir * w;
  float sp = uSplit * 0.6;
  vec3 col = vec3(texture(iChannel0, uv + o * (1.0 + sp)).r, texture(iChannel0, uv + o).g, texture(iChannel0, uv + o * (1.0 - sp)).b);
  fragColor = vec4(col, 1.0);
}
"""},
 "prism": {"name": "Prism Shift", "kind": "filter", "src": r"""// Prism Shift — the picture seen through a spinning glass prism, facets split on the kick (iChannel0 = input)
uniform float uFacets; // 2, 12, 6
uniform float uShift;  // 0, 0.1, 0.03
uniform float uSpin;   // -2, 2, 0.4

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 c = uv - 0.5;
  float n = floor(uFacets);
  float a = atan(c.y, c.x) + iTime * uSpin;
  float k = (a / 6.2831 + 0.5) * n;
  float ang = floor(k) / n * 6.2831;
  vec2 o = vec2(cos(ang), sin(ang)) * uShift * (0.5 + iKick);
  vec3 col = vec3(texture(iChannel0, uv + o).r, texture(iChannel0, uv).g, texture(iChannel0, uv - o).b);
  float edge = abs(fract(k) - 0.5);
  col *= 0.75 + 0.5 * smoothstep(0.5, 0.42, edge);
  fragColor = vec4(col, 1.0);
}
"""},
}

L, B, H, M = "low", "beat", "high", "mid"
PRESETS = [
 # --- with Code Lab GLSL
 dict(name="Hyperspace Lattice", gen="glsl:lattice", p={"uSpeed": 1.4, "uHue": .58}, fx=[("bloom", {"Threshold": .5, "Intensity": 1.2}), ("rgbpulse", {"Amount": .006})], mods={"uThick": (L, .25)}),
 dict(name="Liquid Mandala", gen="glsl:mandala", p={"uFolds": 10, "uFlow": .7, "uHue": .82}, fx=[("glsl:ripple", {"uAmount": .01, "uRings": 18}), ("vignette", {"Amount": .5})], mods={"uFlow": (L, .3)}),
 dict(name="Prism Tunnel", gen="polytunnel", p={"Sides": 6, "Speed": 1.4, "Hue": .55, "Glow": .7}, fx=[("glsl:prism", {"uFacets": 7, "uShift": .025}), ("vignette", {"Amount": .55})], mods={"Twist": (L, .2)}),
 dict(name="Dome Nebula", gen="glsl:nebula360", p={"uDensity": 1.6, "uHue": .45}, fx=[("domemaster", {"Input": 0, "Auto Spin": 6, "Tilt": 10})], mods={}),
 # --- Transform & Fulldome
 dict(name="360 Dreamwalk", gen="hypno", p={"Arms": 5, "Tight": 14, "Hue": .78}, fx=[("flat2equi", {"Mode": 0, "Tiles": 3, "Height": .8}), ("equiview", {"FOV": 100, "Auto Pan": 14, "Wobble": .5})], mods={"Speed": (L, .15)}),
 dict(name="Planetarium Cymatics", gen="chladni", p={"N": 3, "M": 5, "Hue": .5, "Thickness": .7}, fx=[("domemaster", {"Input": 1, "Tiles": 4, "Auto Spin": 8}), ("bloom", {"Threshold": .3, "Intensity": 1.2})], mods={"Thickness": (L, .5)}),
 dict(name="Tiny Planet City", gen="cityflight", p={"Speed": 1.2, "Style": 1}, fx=[("flat2equi", {"Mode": 0, "Tiles": 2, "Height": 1}), ("littleplanet", {"Zoom": .9, "Auto Spin": 8})], mods={}),
 dict(name="Coral Reef 360", gen="neoncoral", p={"Corals": 5, "Hue": .5}, fx=[("flat2equi", {"Mode": 0, "Tiles": 4, "Height": 1}), ("equirotate", {"Auto Yaw": 15}), ("equiview", {"FOV": 110, "Pitch": 10})], mods={"Sway": (L, .3)}),
 # --- psychedelic toolkit
 dict(name="Reaction Temple", gen="reactdiff", p={"Pattern": 1, "Speed": 1, "Hue": .6}, fx=[("kaleido", {"Segments": 8, "Rotate": .1}), ("palettesnap", {"Scheme": 2, "Mix": .8})], mods={}),
 dict(name="Kaleido Fractal Drift", gen="kaleidofractal", p={"Speed": .8, "Hue": .72}, fx=[("huecycle", {"Bars": 8, "Amount": .6}), ("bloom", {"Intensity": .8})], mods={"Twist": (L, .2)}),
 dict(name="Hyperbolic Prayer", gen="hyperbolic", p={"P": 7, "Q": 3, "Hue": .12}, fx=[("rgbpulse", {"Kick": .8}), ("vignette", {"Amount": .5})], mods={"Spin": (L, .2)}),
 dict(name="Serpent Ritual", gen="serpentswirl", p={"Serpents": 4, "Speed": 1.2}, fx=[("mutate", {"Amount": .05}), ("stutter", {"Chance": .3, "Rate": 2})], mods={}),
 dict(name="Cell Bloom", gen="celldivide", p={"Cells": 7, "Hue": .4}, fx=[("liquidchrome", {"Mix": .5}), ("bloom", {"Intensity": 1})], mods={"Wobble": (L, .4)}),
 dict(name="Swarm Sort", gen="particleswarm", p={"Particles": 180, "Shape": 2}, fx=[("pixelsort", {"Mix": .7, "Length": 70}), ("trails", {"Decay": .8})], mods={}),
 dict(name="Glyph Cathedral", gen="glyphtotem", p={"Rows": 24, "Hue": .6}, fx=[("mirror", {"Mode": 0}), ("feedback", {"Amount": .7, "Zoom": 1.01, "Rotate": 0})], mods={"Glow": (L, .4)}),
 dict(name="Morph Monolith", gen="morph3d", p={"Auto Morph": .5, "Spin": .6}, fx=[("thinfilm", {"Mix": .8}), ("stutter", {"Chance": .25})], mods={"Size": (B, .1)}),
]
# --- pack 3: Cybernetic & Alien (one or more per new generator family)
PRESETS3 = [
 dict(name="Neon Mind Mesh", gen="wirehead", p={"Style": 0, "Backdrop": 1, "Hue": .48, "Density": 16}, fx=[("bloom", {"Threshold": .4, "Intensity": .8})], mods={"Effect": (L, .3)}),
 dict(name="Phosphor Dreamer", gen="wirehead", p={"Variant": 2, "Style": 2, "Backdrop": 2, "Density": 18}, fx=[("vectorcrt", {"Persistence": .6, "Phosphor": 0})], mods={}),
 dict(name="Contour Ghost", gen="wirehead", p={"Variant": 4, "Style": 10, "Backdrop": 0, "Hue": .75, "Effect": .4}, fx=[("scandistort", {"Wobble": .006, "Bar": .6})], mods={}),
 dict(name="Chrome Oracle", gen="wirehead", p={"Style": 11, "Backdrop": 4, "Spin": .6}, fx=[("bloom", {"Threshold": .55, "Intensity": .7})], mods={"Spin": (L, .4)}),
 dict(name="Duotone Android", gen="robohead", p={"Style": 12, "Backdrop": 3, "Eye Glow": 1.4}, fx=[], mods={"Eye Glow": (B, .8)}),
 dict(name="Skull Transmission", gen="cyberskull", p={"Variant": 7, "Style": 7, "Backdrop": 1}, fx=[("hologram", {"Hue": .5, "Glitch": .4})], mods={}),
 dict(name="Morph Machine", gen="facemorph", p={"Auto Morph": .7, "Backdrop": 1, "Style": 4}, fx=[("rgbsplit", {"Amount": .006, "Beat": .8})], mods={}),
 dict(name="Grey Visitor", gen="greyalien", p={"Style": 8, "Backdrop": 3, "Eye Glow": 1.2}, fx=[], mods={"Eye Glow": (L, .6)}),
 dict(name="Alien Choir", gen="alienchoir", p={"Count": 6, "Style": 3}, fx=[("energywaves", {"Strength": .01, "Glow": .8})], mods={}),
 dict(name="Alien Signal", gen="alienholo", p={"Backdrop": 2}, fx=[("vectorcrt", {"Persistence": .7, "Phosphor": 3, "Curve": .1})], mods={}),
 dict(name="The Watchers", gen="alieneyes", p={"Variant": 3, "Count": 12}, fx=[("cosmictrails", {"Decay": .85, "Zoom": .004})], mods={"Pupil Glow": (L, .6)}),
 dict(name="Hive Mind", gen="alienmind", p={"Variant": 1, "Fire": 1.5}, fx=[("xenointerf", {"Amount": .3, "Glyphs": .5})], mods={}),
 dict(name="Third Eye Mandala", gen="alieneyes", p={"Variant": 2, "Count": 10}, fx=[("bloom", {"Intensity": .8})], mods={"Size": (B, .1)}),
 dict(name="Abduction", gen="saucer", p={"Variant": 2, "Beam": 1, "Warp": 16}, fx=[("bloom", {"Threshold": .5, "Intensity": 1})], mods={"Beam": (L, .3)}),
 dict(name="Synth Fleet", gen="ufofleet", p={"Variant": 0, "Backdrop": 1}, fx=[], mods={}),
 dict(name="Crystal Mothership", gen="aliencraft", p={"Variant": 4, "Style": 7}, fx=[("gravlens", {"Mass": .02, "Size": .04, "Orbit": .7})], mods={}),
 dict(name="Planet Rise", gen="alienhorizon", p={"Variant": 0, "Style": 2}, fx=[], mods={"Rings": (L, .3)}),
 dict(name="Stargate", gen="portal", p={"Variant": 0}, fx=[("bloom", {"Threshold": .45, "Intensity": .9})], mods={"Energy": (L, .4)}),
 dict(name="Vector Merkaba", gen="vectorsolids", p={"Variant": 4, "Style": 4, "Size": .8}, fx=[("spectralghost", {"Decay": .8, "Hue Shift": .05})], mods={"Size": (B, .1)}),
 dict(name="Tesseract CRT", gen="vectorsolids", p={"Variant": 6, "Style": 2, "Size": .9}, fx=[("vectorcrt", {"Persistence": .85, "Phosphor": 0})], mods={}),
 dict(name="Hyperspace Run", gen="vectortunnel", p={"Variant": 1, "Speed": 2}, fx=[("rgbsplit", {"Amount": .004, "Radial": 1})], mods={"Speed": (L, .5)}),
 dict(name="Impossible Object", gen="mathsculpt", p={"Variant": 6}, fx=[("scandistort", {"Wobble": .003, "Noise": .15})], mods={}),
]
PRESETS3 += [
 dict(name="Male Mesh", gen="malehead", p={"Style": 0, "Backdrop": 1, "Density": 16}, fx=[("bloom", {"Threshold": .4, "Intensity": .8})], mods={"Effect": (L, .3)}),
 dict(name="Female Hologram", gen="femalehead", p={"Variant": 7, "Style": 7, "Backdrop": 2}, fx=[], mods={}),
 dict(name="Face to Face", gen="facetoface", p={"Style": 10, "Backdrop": 1}, fx=[], mods={"Glow": (B, .4)}),
 dict(name="Roswell Archive", gen="greyalien", p={"Style": 14, "Backdrop": 0, "Eye Glow": .2, "Spin": .2}, fx=[], mods={}),
 dict(name="Visitor Portrait", gen="greyalien", p={"Style": 13, "Backdrop": 0, "Eye Glow": .4, "Turn": -20}, fx=[], mods={"Eye Glow": (L, .5)}),
]
# --- pack 4: Maya & Aztec
PRESETS4 = [
 dict(name="Sun Stone", gen="sunstone", p={"Style": 0}, fx=[], mods={"Glow": (B, .4)}),
 dict(name="Golden Calendar", gen="sunstone", p={"Style": 1, "Rings": .5}, fx=[("bloom", {"Threshold": .55, "Intensity": .7})], mods={}),
 dict(name="Neon Calendar", gen="sunstone", p={"Style": 3, "Rings": .6, "Zoom": 1.2}, fx=[("bloom", {"Threshold": .3, "Intensity": .9})], mods={"Zoom": (B, .05)}),
 dict(name="Calendar Explosion", gen="sunstone3d", p={"Style": 0, "Explode": .8, "Tilt": 35}, fx=[], mods={"Explode": (L, .4)}),
 dict(name="Jade Calendar", gen="sunstone3d", p={"Style": 2, "Orbit": .6}, fx=[], mods={}),
 dict(name="Rain God", gen="raingod3d", p={"Style": 0, "Backdrop": 1}, fx=[("bloom", {"Threshold": .6, "Intensity": .6})], mods={"Jaw": (L, .4)}),
 dict(name="Gold Idol", gen="raingod3d", p={"Style": 2, "Backdrop": 2}, fx=[], mods={}),
 dict(name="Neon Idol", gen="raingod3d", p={"Style": 5, "Backdrop": 3}, fx=[("rgbsplit", {"Amount": .004, "Beat": .8})], mods={}),
 dict(name="Codex Rain God", gen="codexmask", p={"Variant": 0}, fx=[], mods={"Eye Glow": (L, .6)}),
 dict(name="Sun Emblem", gen="codexmask", p={"Variant": 1}, fx=[("kaleido", {})], mods={}),
 dict(name="Triple Skull Sketch", gen="codexmask", p={"Variant": 3}, fx=[], mods={}),
 dict(name="Feather Mask", gen="codexmask", p={"Variant": 4}, fx=[], mods={"Jaw": (B, .5)}),
 dict(name="El Castillo", gen="steppyramid", p={"Style": 0}, fx=[], mods={}),
 dict(name="Serpent Equinox", gen="steppyramid", p={"Style": 3, "Turn": -60, "Height": .1}, fx=[("bloom", {"Threshold": .6, "Intensity": .5})], mods={}),
 dict(name="Neon Temple", gen="steppyramid", p={"Style": 2, "Orbit": .4}, fx=[("bloom", {"Threshold": .3, "Intensity": 1})], mods={"Beams": (B, .6)}),
 dict(name="Pyramid Sunrise", gen="pyramid2d", p={"Style": 1}, fx=[], mods={"Rays": (L, .4)}),
 dict(name="Codex Pyramid", gen="pyramid2d", p={"Style": 2}, fx=[], mods={}),
 dict(name="Temple Frieze", gen="templefrieze", p={"Style": 0}, fx=[], mods={}),
 dict(name="Painted Codex Bands", gen="templefrieze", p={"Style": 3, "Tilt": .3}, fx=[], mods={"Scroll": (L, .5)}),
]
assert len(PRESETS) == 16 and sum(1 for p in PRESETS if p["gen"].startswith("glsl:") or any(t.startswith("glsl:") for t, _ in p["fx"])) == 4


def web_block():
    shaders = {k: {"name": v["name"], "kind": v["kind"], "src": v["src"]} for k, v in SHADERS.items()}
    def pr(p):
        o = {"name": p["name"], "gen": p["gen"], "p": p["p"], "fx": [[t, q] for t, q in p["fx"]]}
        if p["mods"]: o["mods"] = {k: [s, a] for k, (s, a) in p["mods"].items()}
        return o
    return ("/* PRESETS2:BEGIN — tools/presets.py (pack 2: fulldome, psychedelic toolkit and four with Code Lab GLSL) */\n"
            "const PRESET_SHADERS = " + json.dumps(shaders, ensure_ascii=False) + ";\n"
            "PRESETS.push(..." + json.dumps([pr(p) for p in PRESETS], ensure_ascii=False) + ");\n"
            "const PRESET_PACK3_START = PRESETS.length;\n"
            "PRESETS.push(..." + json.dumps([pr(p) for p in PRESETS3], ensure_ascii=False) + ");\n"
            "const PRESET_PACK4_START = PRESETS.length;\n"
            "PRESETS.push(..." + json.dumps([pr(p) for p in PRESETS4], ensure_ascii=False) + ");\n"
            "/* PRESETS2:END */")


def swift_str(s):
    return '#"""\n' + s + '"""#'


def fnum(v):
    return repr(float(v)).rstrip("0").rstrip(".") if float(v) != int(v) else str(int(v))


def swift():
    out = ["// Generated by tools/presets.py — do not edit by hand.", "", "public enum PresetShaders {",
           "    public struct Entry: Sendable { public let name: String; public let kind: String; public let src: String }",
           "    /// Code Lab GLSL used by presets (gen / effect keys \"glsl:<key>\").", "    public static let all: [String: Entry] = ["]
    for k, v in SHADERS.items():
        src = v["src"]
        # Swift raw multi-line strings: the closing delimiter's indentation is stripped from every line
        body = "\n".join(("        " + l) if l else "" for l in src.rstrip("\n").split("\n"))
        out.append(f'        "{k}": Entry(name: "{v["name"]}", kind: "{v["kind"]}", src: #"""\n{body}\n        """# + "\\n"),')
    out += ["    ]", "}", "", "extension Library {", "    /// DMT Cymatics pack 2 (same as the web build's PRESETS2 block).", "    static let extraPresets: [Preset] = ["]
    srcmap = {L: ".low", B: ".beat", H: ".high", M: ".mid"}
    def emit(lst):
      for p in lst:
        params = ", ".join(f'"{k}": {fnum(v)}' for k, v in p["p"].items()) or ":"
        mods = ", ".join(f'"{k}": .init(src: {srcmap[s]}, amt: {fnum(a)})' for k, (s, a) in p["mods"].items()) or ":"
        fx = ", ".join(f'("{t}", [{", ".join(f"""\"{k}\": {fnum(v)}""" for k, v in q.items()) or ":"}], [:])' for t, q in p["fx"])
        out.append(f'        Preset(name: "{p["name"]}", gen: "{p["gen"]}", params: [{params}], mods: [{mods}],')
        out.append(f'               fx: [{fx}]),')
    emit(PRESETS)
    out += ["    ]", "    /// Pack 3: Cybernetic & Alien (same as the web build's PRESETS2 block, after PRESET_PACK3_START).", "    static let pack3Presets: [Preset] = ["]
    emit(PRESETS3)
    out += ["    ]", "    /// Pack 4: Maya & Aztec (after PRESET_PACK4_START in the web build).", "    static let pack4Presets: [Preset] = ["]
    emit(PRESETS4)
    out += ["    ]", "}", ""]
    return "\n".join(out)


def main():
    hp = os.path.join(ROOT, "web/vecta-vj.html")
    s = open(hp).read()
    blk = web_block()
    if "/* PRESETS2:BEGIN" in s:
        s = re.sub(r"/\* PRESETS2:BEGIN.*?/\* PRESETS2:END \*/", lambda m: blk, s, flags=re.S)
    else:
        anchor = "\n/* ================================================================== STATE */"
        assert anchor in s
        s = s.replace(anchor, "\n" + blk + "\n" + anchor, 1)
    open(hp, "w").write(s)
    open(os.path.join(ROOT, "native/Shared/Model/Presets.generated.swift"), "w").write(swift())
    print(f"presets: {len(PRESETS)} ({len(SHADERS)} GLSL shaders) → web + native")


if __name__ == "__main__":
    main()
