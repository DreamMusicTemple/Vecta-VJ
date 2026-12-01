#!/usr/bin/env python3
"""Vektur Spectra — the single parameter specification for the built-in subtractive synthesiser.

Writes the same table for all three code bases, so the C++ engine (app + AUv3), the JavaScript AudioWorklet
engine (web build) and the Swift / web UIs always agree on ids, ranges, defaults and choices:

  native/Shared/DSP/spectra_params.h            C++ enum + table (used by Spectra.cpp)
  native/Shared/Model/SpectraParams.generated.swift   Swift table for the SwiftUI panel and persistence
  web/vecta-vj.html  (SPECTRA_PARAMS:BEGIN/END)  JS table for the worklet and the web panel

Parameters are stored by key in saved sets (never by index), so adding parameters later keeps old sets loading.

Kinds: cont (smoothed continuous), int (stepped number), enum (choice list), bool.
Scale: lin, log (exponential taper for the slider — times and frequencies).
"""
import json, os, re
swift_unicode = lambda s: re.sub(r"(?<!\\)\\u([0-9a-fA-F]{4})", r"\\u{\1}", s)  # JSON \u00e9 -> Swift \u{00e9}

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "Vektur Spectra"   # change here to rename the synth everywhere it is generated

WAVES = ["Saw", "Square", "Pulse", "Triangle", "Sine", "Morph"]
FILTERS = ["LP 12", "LP 24", "LP 36", "HP 12", "HP 24", "BP 12", "BP 24", "Notch", "Comb", "Ladder", "SEM", "Acid"]
MENV_DEST = ["Off", "Pitch", "Osc 2 pitch", "Cutoff", "Resonance", "Morph 1", "Morph 2", "Pulse width", "Noise level", "Sync sweep", "Pan"]

# (key, name, section, kind, min, max, default, scale, unit, choices)
P = []
def add(key, name, sec, kind, mn, mx, d, scale="lin", unit="", choices=None):
    P.append(dict(key=key, name=name, section=sec, kind=kind, min=mn, max=mx, default=d, scale=scale, unit=unit, choices=choices or []))

def enum(key, name, sec, choices, d=0):
    add(key, name, sec, "enum", 0, len(choices) - 1, d, choices=choices)

for o, lv, fine, pan in ((1, .8, 0, 0), (2, .6, 7, 0)):
    s = f"Osc {o}"
    enum(f"o{o}.wave", "Wave", s, WAVES, 0)
    add(f"o{o}.morph", "Morph", s, "cont", 0, 1, .5)
    add(f"o{o}.oct", "Octave", s, "int", -3, 3, 0)
    add(f"o{o}.semi", "Semitone", s, "int", -12, 12, 0)
    add(f"o{o}.fine", "Fine", s, "cont", -100, 100, fine, unit="ct")
    add(f"o{o}.phase", "Phase", s, "cont", 0, 1, 0)
    add(f"o{o}.level", "Level", s, "cont", 0, 1, lv)
    add(f"o{o}.pan", "Pan", s, "cont", -1, 1, pan)
    add(f"o{o}.pw", "Pulse width", s, "cont", .05, .95, .5)
    add(f"o{o}.pwm", "PWM", s, "cont", 0, 1, 0)
add("o2.sync", "Hard sync", "Osc 2", "bool", 0, 1, 0)
S = "Oscillators"
enum("osc.reset", "Phase", S, ["Free running", "Reset on note"], 0)
add("pwm.rate", "PWM rate", S, "cont", .05, 12, .6, "log", "Hz")
add("uni.voices", "Unison", S, "int", 1, 7, 1)
add("uni.detune", "Detune", S, "cont", 0, 1, .25)
add("uni.spread", "Spread", S, "cont", 0, 1, .6)
S = "Sub"
enum("sub.wave", "Wave", S, ["Sine", "Triangle", "Square"], 0)
enum("sub.oct", "Octave", S, ["-1", "-2"], 0)
add("sub.level", "Level", S, "cont", 0, 1, 0)
add("sub.phase", "Phase", S, "cont", 0, 1, 0)
add("sub.pan", "Pan", S, "cont", -1, 1, 0)
S = "Noise"
enum("noise.type", "Type", S, ["White", "Pink", "Digital", "Metallic"], 0)
add("noise.level", "Level", S, "cont", 0, 1, 0)
add("noise.color", "Colour", S, "cont", -1, 1, 0)
add("noise.width", "Width", S, "cont", 0, 1, .5)
enum("noise.route", "Route", S, ["Through filter", "Bypass filter"], 0)
S = "Mixer"
add("ring.level", "Ring mod", S, "cont", 0, 1, 0)
add("ring.pan", "Ring pan", S, "cont", -1, 1, 0)
add("mix.drive", "Saturation", S, "cont", 0, 1, 0)
add("mix.level", "Synth level", S, "cont", 0, 1, .7)
S = "Filter"
enum("flt.type", "Type", S, FILTERS, 1)
add("flt.cutoff", "Cutoff", S, "cont", 20, 20000, 2400, "log", "Hz")
add("flt.res", "Resonance", S, "cont", 0, 1, .2)
add("flt.drive", "Drive", S, "cont", 0, 1, 0)
add("flt.sat", "Saturation", S, "cont", 0, 1, .15)
add("flt.env", "Env amount", S, "cont", -1, 1, .3)
add("flt.key", "Key track", S, "cont", 0, 1, .5)
add("flt.vel", "Velocity", S, "cont", 0, 1, .3)
add("flt.morph", "SEM mode", S, "cont", 0, 1, 0)
add("flt.spread", "Stereo", S, "cont", 0, 1, 0)
enum("flt.os", "Quality", S, ["Normal", "2× oversampled"], 0)
for k, nm, (a, d, s_, r) in (("aenv", "Amp envelope", (.005, .3, .8, .3)), ("fenv", "Filter envelope", (.005, .4, .3, .4)),
                              ("menv", "Mod envelope", (.2, .6, 0, .6))):
    add(f"{k}.a", "Attack", nm, "cont", .001, 10, a, "log", "s")
    add(f"{k}.d", "Decay", nm, "cont", .001, 10, d, "log", "s")
    add(f"{k}.s", "Sustain", nm, "cont", 0, 1, s_)
    add(f"{k}.r", "Release", nm, "cont", .001, 15, r, "log", "s")
    add(f"{k}.curve", "Curve", nm, "cont", 0, 1, .6)
    if k != "menv":
        add(f"{k}.vel", "Velocity", nm, "cont", 0, 1, .5 if k == "aenv" else 0)
add("menv.loop", "Loop", "Mod envelope", "bool", 0, 1, 0)
enum("menv.dest", "Destination", "Mod envelope", MENV_DEST, 0)
add("menv.amt", "Amount", "Mod envelope", "cont", -1, 1, .5)
S = "Voices"
enum("voice.mode", "Mode", S, ["Poly", "Mono", "Legato", "Drone"], 0)
add("voice.count", "Polyphony", S, "int", 1, 16, 8)
enum("voice.prio", "Note priority", S, ["Last", "Low", "High"], 0)
enum("env.retrig", "Retrigger", S, ["From current level", "From zero"], 0)
add("glide.time", "Glide", S, "cont", 0, 2, 0, "log", "s")
enum("glide.mode", "Glide mode", S, ["Always", "Legato only"], 0)
add("bend.range", "Bend range", S, "int", 0, 24, 2, unit="st")
add("wheel.vib", "Wheel vibrato", S, "cont", 0, 1, .5)
add("vel.curve", "Velocity curve", S, "cont", -1, 1, 0)
add("midi.ch", "MIDI channel", S, "int", 0, 16, 0)   # 0 = all channels

# ---------------------------------------------------------------- stage 2: modulation
# Every modulation source and destination, in a fixed order shared by all builds (stored as indices — append only).
MOD_SOURCES = ["Off", "LFO 1", "LFO 2", "LFO 3", "Amp env", "Filter env", "Mod env", "Velocity", "Note", "Aftertouch",
               "Mod wheel", "Pitch bend", "Macro 1", "Macro 2", "Macro 3", "Macro 4", "XY X", "XY Y", "Random per note",
               "CC 2 Breath", "CC 11 Expression", "CC 74", "Audio level", "Bass", "Mid", "High", "Transient"]
MOD_DESTS = ["Off", "Pitch", "Osc 1 pitch", "Osc 2 pitch", "Fine tune", "Osc 1 level", "Osc 2 level", "Osc mix",
             "Morph 1", "Morph 2", "Morph (both)", "Pulse width", "Sub level", "Noise level", "Ring mod", "Cutoff",
             "Resonance", "Filter drive", "Filter stereo", "Pan", "Stereo width", "Unison detune", "Sync sweep",
             "Amp level", "LFO 1 rate", "LFO 2 rate", "LFO 3 rate"]
LFO_WAVES = ["Sine", "Triangle", "Saw up", "Saw down", "Square", "Pulse", "Sample & hold", "Smooth random", "Random", "Chaos"]
# Tempo divisions: name, length in beats
LFO_DIVS = [("4 bars", 16), ("2 bars", 8), ("1 bar", 4), ("1/2", 2), ("1/2 T", 4 / 3), ("1/4.", 1.5), ("1/4", 1), ("1/4 T", 2 / 3),
            ("1/8.", .75), ("1/8", .5), ("1/8 T", 1 / 3), ("1/16", .25), ("1/16 T", 1 / 6), ("1/32", .125)]
CURVES = ["Linear", "Exponential", "Logarithmic", "S-curve"]
for i, (wave, rate, dst, amt) in enumerate(((0, 2.0, 0, .3), (1, .35, 0, .3), (6, 4.0, 0, .3)), 1):
    S = f"LFO {i}"
    enum(f"lfo{i}.wave", "Wave", S, LFO_WAVES, wave)
    add(f"lfo{i}.rate", "Rate", S, "cont", .01, 40, rate, "log", "Hz")
    add(f"lfo{i}.sync", "Tempo sync", S, "bool", 0, 1, 0)
    enum(f"lfo{i}.div", "Division", S, [d[0] for d in LFO_DIVS], 6)
    add(f"lfo{i}.phase", "Phase", S, "cont", 0, 1, 0)
    add(f"lfo{i}.fade", "Fade in", S, "cont", 0, 10, 0, "log", "s")
    enum(f"lfo{i}.retrig", "Retrigger", S, ["Free running", "On each note"], 0)
    enum(f"lfo{i}.pol", "Polarity", S, ["Bipolar ±", "Unipolar +"], 0)
    enum(f"lfo{i}.dst", "Destination", S, MOD_DESTS, dst)
    add(f"lfo{i}.amt", "Amount", S, "cont", -1, 1, amt)
S = "Mod matrix"
for i in range(1, 9):
    enum(f"mm{i}.src", f"Slot {i} source", S, MOD_SOURCES, 0)
    enum(f"mm{i}.dst", f"Slot {i} destination", S, MOD_DESTS, 0)
    add(f"mm{i}.amt", f"Slot {i} amount", S, "cont", -1, 1, 0)
    enum(f"mm{i}.curve", f"Slot {i} curve", S, CURVES, 0)
S = "XY pad"
add("xy.x", "X", S, "cont", 0, 1, .5)
add("xy.y", "Y", S, "cont", 0, 1, .5)
enum("xy.xdst", "X destination", S, MOD_DESTS, MOD_DESTS.index("Cutoff"))
add("xy.xamt", "X amount", S, "cont", -1, 1, .5)
enum("xy.ydst", "Y destination", S, MOD_DESTS, MOD_DESTS.index("Morph (both)"))
add("xy.yamt", "Y amount", S, "cont", -1, 1, .6)
MACROS = [("Morph", [("Morph (both)", .6), ("Osc mix", .4), ("Pulse width", .3)]),
          ("Space", [("Stereo width", .8), ("Unison detune", .4), ("Filter stereo", .6)]),
          ("Energy", [("Filter drive", .7), ("Cutoff", .35), ("Resonance", .3)]),
          ("Movement", [("LFO 1 rate", .6), ("LFO 2 rate", .6), ("LFO 3 rate", .6)])]
for i, (nm, targets) in enumerate(MACROS, 1):
    S = f"Macro {i}"
    add(f"mac{i}.val", nm, S, "cont", 0, 1, 0)
    for j, (d, a_) in enumerate(targets, 1):
        enum(f"mac{i}.d{j}", f"Target {j}", S, MOD_DESTS, MOD_DESTS.index(d))
        add(f"mac{i}.a{j}", f"Amount {j}", S, "cont", -1, 1, a_)
MACRO_NAMES = [m[0] for m in MACROS]

# ---------------------------------------------------------------- stage 4: arpeggiator, A/B/C/D sound morph, effects
S = "Arpeggiator"
ARP_MODES = ["Up", "Down", "Up / Down", "Down / Up", "As played", "Random", "Chord"]
add("arp.on", "Arpeggiator", S, "bool", 0, 1, 0)
enum("arp.mode", "Pattern", S, ARP_MODES, 0)
add("arp.oct", "Octaves", S, "int", 1, 4, 1)
enum("arp.div", "Rate", S, [d[0] for d in LFO_DIVS], [d[0] for d in LFO_DIVS].index("1/16"))
add("arp.gate", "Gate", S, "cont", .05, 1, .5)
add("arp.swing", "Swing", S, "cont", 0, .75, 0)
add("arp.rep", "Repeats", S, "int", 1, 4, 1)
enum("arp.vel", "Velocity", S, ["As played", "Fixed", "Accent"], 0)
add("arp.latch", "Latch", S, "bool", 0, 1, 0)
S = "Sound morph"
add("abcd.on", "Morph pad", S, "bool", 0, 1, 0)
add("abcd.x", "X", S, "cont", 0, 1, .5)
add("abcd.y", "Y", S, "cont", 0, 1, .5)
S = "Chorus"
add("cho.mix", "Mix", S, "cont", 0, 1, 0)
add("cho.rate", "Rate", S, "cont", .05, 5, .5, "log", "Hz")
add("cho.depth", "Depth", S, "cont", 0, 1, .5)
S = "Phaser"
add("pha.mix", "Mix", S, "cont", 0, 1, 0)
add("pha.rate", "Rate", S, "cont", .02, 5, .3, "log", "Hz")
add("pha.depth", "Depth", S, "cont", 0, 1, .7)
add("pha.fb", "Feedback", S, "cont", 0, .9, .4)
S = "Delay"
add("dly.mix", "Mix", S, "cont", 0, 1, 0)
add("dly.sync", "Tempo sync", S, "bool", 0, 1, 1)
enum("dly.div", "Division", S, [d[0] for d in LFO_DIVS], [d[0] for d in LFO_DIVS].index("1/8."))
add("dly.time", "Time", S, "cont", .02, 2, .35, "log", "s")
add("dly.fb", "Feedback", S, "cont", 0, .92, .35)
add("dly.pp", "Ping-pong", S, "bool", 0, 1, 1)
add("dly.tone", "Tone", S, "cont", 0, 1, .6)
S = "Reverb"
add("rev.mix", "Mix", S, "cont", 0, 1, 0)
add("rev.size", "Size", S, "cont", 0, 1, .6)
add("rev.damp", "Damping", S, "cont", 0, 1, .4)
add("rev.width", "Width", S, "cont", 0, 1, 1)

# Which parameters the A/B/C/D morph pad blends. Performance controls (voices, MIDI channel, arpeggiator, the pad
# itself, XY position, macro faders) stay where they are.
NO_MORPH_SECTIONS = {"Voices", "Arpeggiator", "Sound morph"}
for q in P:
    q["morph"] = not (q["section"] in NO_MORPH_SECTIONS or q["key"] in ("xy.x", "xy.y") or re.match(r"mac\d\.val$", q["key"]))

IDS = {p["key"]: i for i, p in enumerate(P)}


def cname(k):
    return "VS_" + re.sub(r"[^A-Za-z0-9]", "_", k).upper()


def write_cpp():
    out = ["// Generated by tools/synthspec.py — do not edit. " + NAME + " parameter table.",
           "#ifndef SPECTRA_PARAMS_H", "#define SPECTRA_PARAMS_H", "", "enum {"]
    for i, p in enumerate(P):
        out.append(f"    {cname(p['key'])} = {i},")
    out += [f"    VS_PARAM_COUNT = {len(P)}", "};", ""]
    out += ["enum {"] + [f"    VSM_S_{re.sub(r'[^A-Za-z0-9]', '_', n).upper()} = {i}," for i, n in enumerate(MOD_SOURCES)] + [f"    VSM_SOURCE_COUNT = {len(MOD_SOURCES)}", "};", ""]
    out += ["enum {"] + [f"    VSM_D_{re.sub(r'[^A-Za-z0-9]', '_', n).upper()} = {i}," for i, n in enumerate(MOD_DESTS)] + [f"    VSM_DEST_COUNT = {len(MOD_DESTS)}", "};", ""]
    out += ["#ifdef __cplusplus", "static const double kVSDivBeats[" + str(len(LFO_DIVS)) + "] = {" + ", ".join(repr(float(d[1])) for d in LFO_DIVS) + "};", "#endif", ""]
    out += [
            "#ifdef __cplusplus", "struct VSParamInfo { const char *key; float min, max, def; int smooth; int morph; };",
            "static const VSParamInfo kVSParams[VS_PARAM_COUNT] = {"]
    for p in P:
        out.append(f"    {{\"{p['key']}\", {float(p['min'])}f, {float(p['max'])}f, {float(p['default'])}f, {1 if p['kind'] == 'cont' else 0}, {1 if p['morph'] else 0}}},")
    out += ["};", "#endif", "#endif", ""]
    open(os.path.join(ROOT, "native/Shared/DSP/spectra_params.h"), "w").write("\n".join(out))


def write_swift():
    out = ["// Generated by tools/synthspec.py — do not edit.", "import Foundation", "",
           "public struct SpectraParam: Sendable {",
           "    public enum Kind: Sendable { case cont, int, choice, toggle }",
           "    public let id: Int32, key: String, name: String, section: String, kind: Kind",
           "    public let min: Float, max: Float, def: Float, log: Bool, unit: String, choices: [String]",
           "    /// Blended by the A/B/C/D morph pad (and stored in its snapshots).",
           "    public let morph: Bool",
           "}", "", "public enum SpectraParams {",
           f"    public static let synthName = {json.dumps(NAME)}",
           "    public static let all: [SpectraParam] = ["]
    kmap = {"cont": ".cont", "int": ".int", "enum": ".choice", "bool": ".toggle"}
    for i, p in enumerate(P):
        out.append(f"        .init(id: {i}, key: {json.dumps(p['key'])}, name: {json.dumps(p['name'])}, section: {json.dumps(p['section'])}, "
                   f"kind: {kmap[p['kind']]}, min: {p['min']}, max: {p['max']}, def: {p['default']}, log: {'true' if p['scale'] == 'log' else 'false'}, "
                   f"unit: {json.dumps(p['unit'])}, choices: {json.dumps(p['choices'])}, morph: {'true' if p['morph'] else 'false'}),")
    out += ["    ]",
            "    public static let byKey: [String: SpectraParam] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })",
            "    public static func id(_ key: String) -> Int32 { byKey[key]?.id ?? -1 }",
            f"    public static let macroNames = {json.dumps(MACRO_NAMES)}",
            f"    public static let modSources = {json.dumps(MOD_SOURCES)}",
            f"    public static let modDests = {json.dumps(MOD_DESTS)}",
            "}", ""]
    open(os.path.join(ROOT, "native/Shared/Model/SpectraParams.generated.swift"), "w").write(swift_unicode("\n".join(out)))


def write_web():
    rows = [[p["key"], p["name"], p["section"], p["kind"], p["min"], p["max"], p["default"], p["scale"], p["unit"], p["choices"], 1 if p["morph"] else 0] for p in P]
    block = ("/* SPECTRA_PARAMS:BEGIN — generated by tools/synthspec.py (key, name, section, kind, min, max, default, scale, unit, choices, morph) */\n"
             f"const SPECTRA_NAME = {json.dumps(NAME)};\n"
             "const SPECTRA_PARAMS = " + json.dumps(rows, ensure_ascii=False) + ";\n"
             "const SPECTRA_DIV_BEATS = " + json.dumps([d[1] for d in LFO_DIVS]) + ";\n"
             "const SPECTRA_MACRO_NAMES = " + json.dumps(MACRO_NAMES) + ";\n"
             "/* SPECTRA_PARAMS:END */")
    path = os.path.join(ROOT, "web/spectra-dsp.js")
    s = open(path).read()
    s = re.sub(r"/\* SPECTRA_PARAMS:BEGIN.*?/\* SPECTRA_PARAMS:END \*/", lambda m: block, s, flags=re.S)
    open(path, "w").write(s)


if __name__ == "__main__":
    write_cpp(); write_swift()
    if os.path.exists(os.path.join(ROOT, "web/spectra-dsp.js")):
        write_web()
    print(f"{NAME}: {len(P)} parameters")
