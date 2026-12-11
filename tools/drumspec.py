#!/usr/bin/env python3
"""Vektur Pulse — the single parameter specification for the built-in drum synth.

Six synthesised drum tracks (any of eight models each), per-track crush / rate / delay send / reverb send / bend,
and a master section (swing, warmth, delay, reverb). Written for all three code bases, like tools/synthspec.py:

  native/Shared/DSP/drums_params.h                  C++ enum + table (used by Drums.h, inside Spectra.cpp)
  native/Shared/Model/DrumParams.generated.swift     Swift table for the SwiftUI panel and persistence
  web/drums-dsp.js  (DRUM_PARAMS:BEGIN/END)          JS table for the worklet and the web panel

Sequencer data (8 patterns × 6 tracks × 16 steps, chain) is not a parameter: it is sent with its own calls.
Parameters are saved by key, so adding parameters later keeps old sets loading.
"""
import json, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "Vektur Pulse"   # change here to rename the drum machine everywhere it is generated

MODELS = ["Kick", "Snare", "Closed hat", "Open hat", "Clap", "Tom", "Rim", "Bell"]
# step divisions: name, length in beats (straight, triplet, dotted)
DIVS = [("1/4", 1.0), ("1/4T", 2 / 3), ("1/8", .5), ("1/8T", 1 / 3), ("1/8.", .75), ("1/16", .25), ("1/16T", 1 / 6),
        ("1/16.", .375), ("1/32", .125), ("1/32T", 1 / 12)]
DEF_DIV = 5
# 16 tracks = the 16 MPC pads. Tracks 1–6 keep their General MIDI notes (kick, snare, closed hat, open hat, clap, low
# tom); 7–16 take the rest of the GM drum range. "dr.map" can switch the pads to chromatic C1 upwards (36–51, MPC style).
NOTES = [36, 38, 42, 46, 39, 45, 37, 40, 41, 43, 44, 47, 48, 49, 50, 51]
TRACKS = [  # model, decay, tone, snap, level, pan
    (0, .55, .5, .35, .9, 0), (1, .22, .55, .6, .75, 0), (2, .05, .6, .3, .55, .1),
    (3, .45, .6, .3, .5, .1), (4, .3, .5, .6, .65, -.1), (5, .45, .4, .3, .7, -.15),
    (6, .12, .5, .5, .6, .05), (1, .3, .4, .8, .7, -.05), (5, .5, .3, .3, .7, -.3), (2, .04, .8, .4, .45, .25),
    (5, .4, .55, .3, .65, .2), (7, .6, .5, .3, .5, .15), (5, .35, .7, .3, .6, .35), (3, .8, .4, .2, .45, -.2),
    (0, .9, .2, .1, .8, 0), (7, .9, .7, .4, .4, -.25)]
SAMPLE_MODES = ["One shot", "Loop", "Ping-pong", "Hold"]

P = []
def add(key, name, sec, kind, mn, mx, d, scale="lin", unit="", choices=None):
    P.append(dict(key=key, name=name, section=sec, kind=kind, min=mn, max=mx, default=d, scale=scale, unit=unit, choices=choices or []))
def enum(key, name, sec, choices, d=0):
    add(key, name, sec, "enum", 0, len(choices) - 1, d, choices=choices)

for k, (mdl, dec, tone, snap, lev, pan) in enumerate(TRACKS, 1):
    s = f"Track {k}"
    enum(f"t{k}.model", "Model", s, MODELS, mdl)
    add(f"t{k}.tune", "Tune", s, "cont", -24, 24, 0, unit="st")
    add(f"t{k}.decay", "Decay", s, "cont", .01, 3, dec, "log", "s")
    add(f"t{k}.tone", "Tone", s, "cont", 0, 1, tone)
    add(f"t{k}.snap", "Snap", s, "cont", 0, 1, snap)
    add(f"t{k}.level", "Level", s, "cont", 0, 1, lev)
    add(f"t{k}.pan", "Pan", s, "cont", -1, 1, pan)
    add(f"t{k}.bend", "Bend", s, "cont", -12, 12, 0, unit="st")
    add(f"t{k}.bits", "Bits", s, "int", 2, 16, 16)
    add(f"t{k}.rate", "Rate", s, "cont", 500, 48000, 48000, "log", "Hz")
    add(f"t{k}.dly", "Delay", s, "cont", 0, 1, 0)
    add(f"t{k}.rev", "Reverb", s, "cont", 0, 1, 0)
    add(f"t{k}.mute", "Mute", s, "bool", 0, 1, 0)
    add(f"t{k}.solo", "Solo", s, "bool", 0, 1, 0)
    add(f"t{k}.brate", "Bend rate", s, "cont", 0, 20, 0, "log", "Hz")   # 0 = fixed bend; above, the bend swings ± at this rate
    # sample playback (native app; the defaults play a sample exactly as before, so older sets and the web build agree)
    add(f"t{k}.sstart", "Start", s, "cont", 0, 1, 0)
    add(f"t{k}.send", "End", s, "cont", 0, 1, 1)
    enum(f"t{k}.smode", "Play", s, SAMPLE_MODES, 0)
    add(f"t{k}.satt", "Attack", s, "cont", 0, 2, 0, unit="s")
    add(f"t{k}.sdec", "Decay", s, "cont", 0, 4, 0.5, unit="s")
    add(f"t{k}.ssus", "Sustain", s, "cont", 0, 1, 1)
    add(f"t{k}.srel", "Release", s, "cont", 0, 4, 0.08, unit="s")
    add(f"t{k}.sfine", "Fine", s, "cont", -100, 100, 0, unit="ct")
    add(f"t{k}.srev", "Reverse", s, "bool", 0, 1, 0)
    add(f"t{k}.choke", "Mute group", s, "int", 0, 8, 0)

S = "Master"
add("dr.ch", "MIDI channel", S, "int", 0, 16, 10)
add("dr.swing", "Swing", S, "cont", 0, .75, 0)
add("dr.warmth", "Warmth", S, "cont", 0, 1, .25)
add("dr.level", "Level", S, "cont", 0, 1, .8)
add("dr.choke", "Hat choke", S, "bool", 0, 1, 1)
enum("dr.map", "Pad notes", S, ["GM drums", "Chromatic C1"], 0)
add("dr.mout", "MIDI out", S, "bool", 0, 1, 0)
add("dr.moch", "MIDI out channel", S, "int", 1, 16, 10)
S = "Delay"
enum("dr.dlydiv", "Time", S, [d[0] for d in DIVS], 4)
add("dr.dlyfb", "Feedback", S, "cont", 0, .9, .4)
add("dr.dlytone", "Tone", S, "cont", 0, 1, .5)
add("dr.dlypp", "Ping-pong", S, "bool", 0, 1, 1)
S = "Reverb"
add("dr.revsize", "Size", S, "cont", 0, 1, .6)
add("dr.revdamp", "Damping", S, "cont", 0, 1, .4)

for i, p in enumerate(P):
    p["id"] = i
CONST = lambda key: "VDR_" + re.sub(r"[^A-Za-z0-9]", "_", key).upper()


def write_c():
    lines = ["// Generated by tools/drumspec.py — do not edit.", "#pragma once", "#include <stdint.h>", "",
             f"#define VDR_NAME \"{NAME}\"", "#define VDR_TRACKS 16", "#define VDR_STEPS 16", "#define VDR_PATTERNS 8",
             "#define VDR_CHAIN 16", f"#define VDR_DIVS {len(DIVS)}", f"#define VDR_DEF_DIV {DEF_DIV}", "", "enum {"]
    lines += [f"    {CONST(p['key'])} = {p['id']}," for p in P]
    lines += [f"    VDR_PARAM_COUNT = {len(P)}", "};", "",
              "#ifdef __cplusplus", "struct VDRParamInfo { const char *key; float min, max, def; int smooth; };",
              "static const VDRParamInfo kVDRParams[VDR_PARAM_COUNT] = {"]
    lines += [f"    {{\"{p['key']}\", {float(p['min'])}f, {float(p['max'])}f, {float(p['default'])}f, {1 if p['kind'] == 'cont' else 0}}},"
              for p in P]
    lines += ["};", "static const double kVDRDivBeats[VDR_DIVS] = {" + ", ".join(repr(d[1]) for d in DIVS) + "};",
              "static const int kVDRNotes[VDR_TRACKS] = {" + ", ".join(map(str, NOTES)) + "};", "#endif", ""]
    open(os.path.join(ROOT, "native/Shared/DSP/drums_params.h"), "w").write("\n".join(lines))


def write_swift():
    kinds = {"cont": ".cont", "int": ".int", "enum": ".choice", "bool": ".toggle"}
    out = ["// Generated by tools/drumspec.py — do not edit.", "import Foundation", "",
           "public struct DrumParam: Sendable, Hashable {",
           "    public enum Kind: Sendable { case cont, int, choice, toggle }",
           "    public let id: Int32", "    public let key: String", "    public let name: String", "    public let section: String",
           "    public let kind: Kind", "    public let min: Float, max: Float, def: Float, log: Bool, unit: String, choices: [String]", "}", "",
           "public enum DrumParams {",
           f"    public static let name = {json.dumps(NAME)}",
           "    public static let tracks = 16, steps = 16, patterns = 8, chainMax = 16",
           f"    public static let sampleModes: [String] = {json.dumps(SAMPLE_MODES)}",
           f"    public static let models: [String] = {json.dumps(MODELS)}",
           f"    public static let divNames: [String] = {json.dumps([d[0] for d in DIVS])}",
           f"    public static let defaultDiv = {DEF_DIV}",
           f"    public static let notes: [Int] = {json.dumps(NOTES)}",
           "    public static let all: [DrumParam] = ["]
    for p in P:
        out.append(f"        .init(id: {p['id']}, key: {json.dumps(p['key'])}, name: {json.dumps(p['name'])}, section: {json.dumps(p['section'])}, "
                   f"kind: {kinds[p['kind']]}, min: {float(p['min'])}, max: {float(p['max'])}, def: {float(p['default'])}, "
                   f"log: {'true' if p['scale'] == 'log' else 'false'}, unit: {json.dumps(p['unit'])}, choices: {json.dumps(p['choices'])}),")
    out += ["    ]", "    public static let byKey: [String: DrumParam] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })", "}", ""]
    open(os.path.join(ROOT, "native/Shared/Model/DrumParams.generated.swift"), "w").write("\n".join(out))


def write_js():
    path = os.path.join(ROOT, "web/drums-dsp.js")
    rows = [[p["key"], p["name"], p["section"], p["kind"], p["min"], p["max"], p["default"], p["scale"], p["unit"], p["choices"]] for p in P]
    block = ("/* DRUM_PARAMS:BEGIN — generated by tools/drumspec.py (key, name, section, kind, min, max, default, scale, unit, choices) */\n"
             f"const DRUM_NAME = {json.dumps(NAME)};\n"
             f"const DRUM_PARAMS = {json.dumps(rows, ensure_ascii=False)};\n"
             f"const DRUM_DIVS = {json.dumps([d[0] for d in DIVS])};\n"
             f"const DRUM_DIV_BEATS = {json.dumps([d[1] for d in DIVS])};\n"
             f"const DRUM_DEF_DIV = {DEF_DIV};\n"
             f"const DRUM_NOTES = {json.dumps(NOTES)};\n"
             f"const DRUM_MODELS = {json.dumps(MODELS)};\n"
             "/* DRUM_PARAMS:END */")
    s = open(path).read() if os.path.exists(path) else "/* DRUM_PARAMS:BEGIN */\n/* DRUM_PARAMS:END */\n"
    s = re.sub(r"/\* DRUM_PARAMS:BEGIN.*?DRUM_PARAMS:END \*/", lambda m: block, s, flags=re.S)
    open(path, "w").write(s)


if __name__ == "__main__":
    write_c(); write_swift(); write_js()
    print(f"{NAME}: {len(P)} parameters")
