#!/usr/bin/env python3
"""Vektur Spectra — synth-linked presets (Visual link tab).

Each preset pairs a sound (synth parameter overrides on top of the defaults) with Visual Link routes and a paired
visual (a factory visual preset, by name). One table, written for both builds and checked against the synth's
parameter spec, the visual presets and the Visual Link signal / target keys:

  web/vlink-presets.js                                  (inlined into web/vecta-vj.html by tools/build_web.py)
  native/Shared/Model/LinkedPresets.generated.swift
"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synthspec as ss

ROOT = ss.ROOT
BY = {p["key"]: p for p in ss.P}

PRESETS = [
    dict(name="Acid Mandala", visual="Golden Ratio",
         blurb="Squelching mono acid line; the filter paints the mandala and resonance grows its petals.",
         sound={"o1.wave": "Saw", "o2.level": 0, "voice.mode": "Mono", "glide.time": .06, "flt.type": "Acid", "flt.cutoff": 420,
                "flt.res": .78, "flt.env": .72, "flt.drive": .35, "fenv.d": .22, "fenv.s": 0, "aenv.s": .9, "aenv.r": .08, "mix.drive": .2, "mix.level": .9},
         links=[("syn:cutoff", "colour", .35), ("syn:res", "complex", .45), ("syn:aenv", "glow", .5), ("syn:note", "rotate", .25), ("aud:onset", "scale", .2)]),
    dict(name="Stargate Pad", visual="Stargate",
         blurb="Wide, slow unison pad; its swell opens the portal and the LFO drifts the camera.",
         sound={"o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 9, "uni.voices": 5, "uni.detune": .35, "uni.spread": .9,
                "flt.type": "LP 24", "flt.cutoff": 1600, "flt.res": .25, "flt.env": .15, "aenv.a": 1.4, "aenv.r": 2.8, "aenv.s": .85,
                "lfo1.rate": .12, "lfo1.dst": "Cutoff", "lfo1.amt": .35, "lfo2.rate": .07, "lfo2.dst": "Morph (both)", "lfo2.amt": .4,
                "cho.mix": .45, "rev.mix": .45, "rev.size": .85, "rev.damp": .3},
         links=[("syn:aenv", "glow", .55), ("syn:lfo1", "camera", .35), ("syn:lfo2", "colour", .2), ("syn:m2", "scale", .3), ("aud:centroid", "distort", .2)]),
    dict(name="Chladni Bells", visual="Chladni 432",
         blurb="Glassy ring-mod bells; every strike redraws the plate's nodal pattern.",
         sound={"o1.wave": "Sine", "o2.wave": "Triangle", "o2.semi": 7, "o2.oct": 1, "ring.level": .55, "o1.level": .9, "o2.level": .6, "mix.level": .9,
                "flt.type": "LP 12", "flt.cutoff": 6000, "flt.env": .1, "aenv.a": .002, "aenv.d": 1.6, "aenv.s": 0, "aenv.r": 1.8, "aenv.curve": .8,
                "rev.mix": .35, "rev.size": .7},
         links=[("syn:on", "complex", .5), ("syn:note", "colour", .3), ("syn:aenv", "thick", .5), ("syn:vel", "glow", .4)]),
    dict(name="Hyperspace Lead", visual="Hyperspace Run",
         blurb="Hard-sync lead with a sweeping mod envelope; pitch steers the tunnel and every held note pushes the speed.",
         sound={"o1.wave": "Saw", "o2.wave": "Saw", "o2.sync": 1, "o2.semi": 12, "o2.level": .7, "voice.mode": "Legato", "glide.time": .08,
                "menv.dest": "Sync sweep", "menv.amt": .7, "menv.a": .01, "menv.d": .5, "flt.type": "LP 24", "flt.cutoff": 3800, "flt.res": .3,
                "wheel.vib": .6, "dly.mix": .3, "dly.div": "1/8.", "dly.fb": .35, "dly.pp": 1},
         links=[("syn:note", "ypos", .4), ("syn:menv", "speed", .4), ("syn:gate", "glow", .3), ("syn:vel", "distort", .3), ("syn:lfo1", "rotate", .2)]),
    dict(name="Alien Choir Drone", visual="Alien Choir",
         blurb="A breathing SEM drone driven by chaos; the choir morphs with the oscillators.",
         sound={"voice.mode": "Drone", "o1.wave": "Morph", "o2.wave": "Morph", "o2.oct": -1, "flt.type": "SEM", "flt.cutoff": 900, "flt.res": .55,
                "lfo3.wave": "Chaos", "lfo3.rate": .3, "lfo3.dst": "Morph (both)", "lfo3.amt": .6, "lfo1.rate": .05, "lfo1.dst": "Cutoff", "lfo1.amt": .4,
                "noise.level": .08, "noise.type": "Pink", "aenv.a": 2.5, "aenv.r": 4,
                "pha.mix": .6, "pha.rate": .08, "pha.fb": .5, "rev.mix": .5, "rev.size": .9},
         links=[("syn:lfo3", "distort", .4), ("syn:morph", "morph", .5), ("syn:level", "glow", .5), ("aud:centroid", "colour", .3), ("syn:lfo1", "m.hue", .15)]),
    dict(name="Pyramid Pluck", visual="Neon Temple",
         blurb="Arpeggiated filter pluck with ping-pong echoes; every step fires the temple beams.",
         sound={"o1.wave": "Pulse", "o1.pw": .3, "o2.wave": "Saw", "o2.fine": -6, "flt.type": "LP 24", "flt.cutoff": 750, "flt.res": .35, "mix.level": .9,
                "flt.env": .85, "fenv.a": .001, "fenv.d": .28, "fenv.s": 0, "aenv.a": .002, "aenv.d": .45, "aenv.s": 0, "aenv.r": .35,
                "arp.on": 1, "arp.mode": "Up / Down", "arp.oct": 2, "arp.div": "1/16", "arp.gate": .45, "dly.mix": .3, "dly.div": "1/8.", "dly.fb": .4, "dly.pp": 1},
         links=[("syn:on", "glow", .6), ("syn:note", "ypos", .3), ("syn:cutoff", "colour", .25), ("aud:flux", "particles", .35), ("syn:off", "m.bright", -.15)]),
    dict(name="Tesseract Bass", visual="Tesseract CRT",
         blurb="Heavy ladder sub-bass; the low end scales the hypercube and the cutoff turns the camera.",
         sound={"voice.mode": "Mono", "o1.wave": "Square", "o1.oct": -1, "sub.level": .7, "sub.oct": "-1", "o2.level": .25,
                "flt.type": "Ladder", "flt.cutoff": 260, "flt.res": .4, "flt.env": .45, "fenv.d": .35, "fenv.s": .1, "flt.drive": .3, "mix.drive": .25},
         links=[("aud:low", "scale", .3), ("syn:aenv", "thick", .4), ("syn:cutoff", "camera", .3), ("syn:level", "m.sat", .2)]),
    dict(name="Nebula Keys", visual="Phosphor Dream",
         blurb="Soft PWM chords; more voices thicken the trace and the high end scatters sparks.",
         sound={"o1.wave": "Square", "o1.pwm": .45, "o2.wave": "Triangle", "o2.oct": 1, "o2.level": .3, "pwm.rate": .4,
                "flt.type": "LP 24", "flt.cutoff": 2800, "flt.res": .15, "aenv.a": .03, "aenv.d": .8, "aenv.s": .6, "aenv.r": 1.2,
                "lfo2.rate": .2, "lfo2.dst": "Filter stereo", "lfo2.amt": .5, "cho.mix": .6, "cho.depth": .6, "rev.mix": .25},
         links=[("syn:voices", "complex", .4), ("syn:lfo2", "m.hue", .15), ("syn:vel", "glow", .4), ("aud:high", "particles", .3), ("syn:x", "scale", .3)]),
]


def _sources_and_targets():
    s = open(os.path.join(ROOT, "web/vlink.js")).read()
    syn = re.findall(r"\['(\w+)', '[^']+', '[^']+'\]", s[s.index("const VL_SYN"):s.index("const VL_AUD")])
    aud = re.findall(r"\['(\w+)', '[^']+'\]", s[s.index("const VL_AUD"):s.index("const VL_TARGETS")])
    tg = re.findall(r"\['([\w.]+)', '[^']+', (?:\[|null)", s[s.index("const VL_TARGETS"):s.index("const VL_BY_NAME")])
    return {"syn:" + k for k in syn} | {"aud:" + k for k in aud}, set(tg)


def _visual_names():
    names = set()
    for f in ("native/Shared/Model/Presets.generated.swift", "native/Shared/Model/Library.swift"):
        names |= set(re.findall(r'Preset\(name: "([^"]+)"', open(os.path.join(ROOT, f)).read()))
    return names


def resolved():
    srcs, tgts = _sources_and_targets(); vis = _visual_names(); out = []
    for pr in PRESETS:
        assert pr["visual"] in vis, ("unknown visual preset", pr["visual"])
        p = {}
        for k, v in pr["sound"].items():
            assert k in BY, (pr["name"], "unknown parameter", k)
            q = BY[k]
            if q["kind"] == "enum":
                v = q["choices"].index(v) if isinstance(v, str) else v
            assert q["min"] <= v <= q["max"], (pr["name"], k, v)
            p[k] = float(v)
        for s_, d, a in pr["links"]:
            assert s_ in srcs and d in tgts and -1 <= a <= 1, (pr["name"], s_, d, a)
        assert len(pr["links"]) <= 8
        out.append(dict(name=pr["name"], blurb=pr["blurb"], visual=pr["visual"], p=p,
                        links=[dict(src=s_, dst=d, amt=a) for s_, d, a in pr["links"]]))
    return out


def main():
    R = resolved()
    js = ("/* Generated by tools/linkpresets.py — do not edit. Vektur Spectra synth-linked presets: sound + Visual Link routes + paired visual. */\n"
          "const VL_PRESETS = " + json.dumps(R, ensure_ascii=False) + ";\n")
    open(os.path.join(ROOT, "web/vlink-presets.js"), "w").write(js)
    sw = ["// Generated by tools/linkpresets.py — do not edit.", "import Foundation", "",
          "/// Synth-linked presets: a sound, its Visual Link routes and a paired factory visual (by name).",
          "public struct LinkedPreset: Sendable, Hashable {",
          "    public let name: String, blurb: String, visual: String",
          "    public let p: [String: Float]", "    public let links: [VisualLink]",
          "    public static let factory: [LinkedPreset] = ["]
    for r in R:
        p = ", ".join(f"{json.dumps(k)}: {v}" for k, v in r["p"].items())
        l = ", ".join(f".init(src: {json.dumps(x['src'])}, dst: {json.dumps(x['dst'])}, amt: {x['amt']})" for x in r["links"])
        sw.append(f"        .init(name: {json.dumps(r['name'])}, blurb: {json.dumps(r['blurb'], ensure_ascii=False)}, visual: {json.dumps(r['visual'])},")
        sw.append(f"              p: [{p}],")
        sw.append(f"              links: [{l}]),")
    sw += ["    ]", "}", ""]
    open(os.path.join(ROOT, "native/Shared/Model/LinkedPresets.generated.swift"), "w").write("\n".join(sw))
    print(f"linked presets: {len(R)}")


if __name__ == "__main__":
    main()
