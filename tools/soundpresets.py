#!/usr/bin/env python3
"""Vektur Spectra and Vektur Pulse — factory presets (16 sounds, 16 drum kits with grooves).

A synth preset is a sound: parameter overrides on top of the defaults. A drum preset is a kit (sound parameters) plus
its patterns and chain. Both builds read the same table, checked here against the parameter specs:

  web/sound-presets.js                                  (inlined into web/vecta-vj.html by tools/build_web.py)
  native/Shared/Model/SoundPresets.generated.swift

Presets never carry a MIDI channel (`midi.ch`, `dr.ch`): loading one keeps the channel you play on.

Drum pattern notation, one string per track (16 steps, or `len` steps for a shorter track):
  .  rest      -  soft (0.4)      o  medium (0.6)      x  normal (0.8)      X  accent (1.0)
  2 / 3 / 4  ratchet ×2 / ×3 / ×4 at 0.7
A track may be a tuple (steps, division) — division by name, e.g. "1/16T" — and its length is the string's length.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synthspec as ss
import drumspec as ds

ROOT = ss.ROOT
SBY = {p["key"]: p for p in ss.P}
DBY = {p["key"]: p for p in ds.P}
DIVN = [d[0] for d in ds.DIVS]
EXCLUDE_SYNTH = {"midi.ch"}
EXCLUDE_DRUMS = {"dr.ch"}

# ------------------------------------------------------------------------------------------------ Vektur Spectra
SYNTH = [
    dict(name="Temple Sub", cat="Bass", sound={
        "o1.wave": "Triangle", "o1.oct": -1, "o1.level": .7, "o2.level": 0, "sub.level": .8, "sub.wave": "Sine",
        "flt.type": "LP 24", "flt.cutoff": 900, "flt.res": .1, "flt.env": .2, "fenv.d": .3, "fenv.s": .2,
        "aenv.a": .003, "aenv.d": .4, "aenv.s": .9, "aenv.r": .12, "voice.mode": "Mono", "glide.time": .03, "mix.level": .85}),
    dict(name="Rubber Acid", cat="Bass", sound={
        "o1.wave": "Square", "o2.level": 0, "flt.type": "Acid", "flt.cutoff": 380, "flt.res": .82, "flt.env": .75,
        "fenv.a": .001, "fenv.d": .18, "fenv.s": 0, "aenv.s": .9, "aenv.r": .08, "voice.mode": "Mono", "glide.time": .05,
        "mix.drive": .3, "mix.level": .85, "dly.mix": .15, "dly.div": "1/8."}),
    dict(name="Reese Grinder", cat="Bass", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o1.oct": -1, "o2.oct": -1, "o2.fine": 18, "o2.level": .8,
        "uni.voices": 3, "uni.detune": .3, "uni.spread": .5, "flt.type": "Ladder", "flt.cutoff": 700, "flt.res": .35,
        "flt.drive": .4, "flt.env": .15, "lfo1.rate": .3, "lfo1.dst": "Cutoff", "lfo1.amt": .25,
        "voice.mode": "Mono", "glide.time": .04, "mix.drive": .35, "mix.level": .75, "aenv.r": .15}),
    dict(name="Velvet Pad", cat="Pad", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 8, "uni.voices": 5, "uni.detune": .3, "uni.spread": .9,
        "flt.type": "LP 24", "flt.cutoff": 1800, "flt.res": .15, "flt.env": .1,
        "aenv.a": 1.2, "aenv.d": 1.0, "aenv.s": .85, "aenv.r": 2.5, "cho.mix": .4, "rev.mix": .45, "rev.size": .8, "mix.level": .65}),
    dict(name="Glass Choir", cat="Pad", sound={
        "o1.wave": "Morph", "o1.morph": .2, "o2.wave": "Sine", "o2.oct": 1, "o2.level": .4, "o2.fine": 4,
        "flt.type": "LP 12", "flt.cutoff": 3000, "flt.env": 0, "aenv.a": .8, "aenv.s": .9, "aenv.r": 3.0,
        "lfo1.rate": .2, "lfo1.dst": "Morph 1", "lfo1.amt": .4, "pha.mix": .3, "pha.rate": .15, "rev.mix": .5, "rev.size": .85}),
    dict(name="Nebula Strings", cat="Pad", sound={
        "o1.wave": "Saw", "o2.wave": "Pulse", "o2.pw": .3, "o2.pwm": .4, "uni.voices": 4, "uni.detune": .25, "uni.spread": .8,
        "flt.type": "LP 24", "flt.cutoff": 2600, "flt.env": .1, "aenv.a": .6, "aenv.s": .9, "aenv.r": 1.8,
        "wheel.vib": .7, "cho.mix": .5, "rev.mix": .35, "mix.level": .65}),
    dict(name="Solar Lead", cat="Lead", sound={
        "o1.wave": "Saw", "o2.wave": "Square", "o2.semi": 12, "o2.level": .5, "o2.fine": 3,
        "voice.mode": "Legato", "glide.time": .06, "flt.type": "LP 24", "flt.cutoff": 3500, "flt.res": .3, "flt.env": .35,
        "fenv.d": .5, "fenv.s": .4, "wheel.vib": .6, "dly.mix": .25, "dly.div": "1/8", "rev.mix": .2}),
    dict(name="Sync Screamer", cat="Lead", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.sync": 1, "o2.semi": 7, "o2.level": .8, "o1.level": .5,
        "menv.dest": "Sync sweep", "menv.amt": .6, "menv.a": .005, "menv.d": .4, "flt.type": "LP 12", "flt.cutoff": 5000,
        "flt.res": .2, "voice.mode": "Mono", "glide.time": .03, "mix.drive": .25, "dly.mix": .2, "dly.div": "1/8."}),
    dict(name="Square Hero", cat="Lead", sound={
        "o1.wave": "Square", "o2.wave": "Square", "o2.oct": -1, "o2.fine": 5, "o2.level": .5, "o1.pwm": .3, "pwm.rate": .4,
        "flt.type": "LP 24", "flt.cutoff": 2800, "flt.env": .25, "voice.mode": "Legato", "glide.time": .04, "rev.mix": .2}),
    dict(name="Crystal Pluck", cat="Pluck", sound={
        "o1.wave": "Triangle", "o2.wave": "Sine", "o2.oct": 1, "o2.level": .5, "flt.type": "LP 24", "flt.cutoff": 1200,
        "flt.env": .8, "fenv.a": .001, "fenv.d": .25, "fenv.s": 0, "aenv.a": .001, "aenv.d": .5, "aenv.s": 0, "aenv.r": .4,
        "dly.mix": .3, "dly.div": "1/8.", "rev.mix": .3}),
    dict(name="Kalimba Drops", cat="Pluck", sound={
        "o1.wave": "Sine", "o2.wave": "Sine", "o2.oct": 2, "o2.level": .3, "ring.level": .3, "flt.type": "LP 12",
        "flt.cutoff": 5000, "flt.env": 0, "aenv.a": .001, "aenv.d": .35, "aenv.s": 0, "aenv.r": .5, "aenv.curve": .8,
        "dly.mix": .2, "dly.div": "1/8", "rev.mix": .25}),
    dict(name="Pyramid Arp", cat="Arp", sound={
        "o1.wave": "Pulse", "o1.pw": .25, "o2.wave": "Saw", "o2.fine": -5, "flt.type": "LP 24", "flt.cutoff": 900,
        "flt.res": .3, "flt.env": .7, "fenv.d": .22, "fenv.s": .05, "aenv.d": .3, "aenv.s": .2, "aenv.r": .2,
        "arp.on": 1, "arp.mode": "Up / Down", "arp.oct": 2, "arp.div": "1/16", "arp.gate": .45,
        "dly.mix": .3, "dly.div": "1/8.", "dly.pp": 1}),
    dict(name="Electric Tines", cat="Keys", sound={
        "o1.wave": "Sine", "o2.wave": "Triangle", "o2.oct": 1, "o2.level": .35, "ring.level": .15, "flt.type": "LP 12",
        "flt.cutoff": 4500, "flt.env": .1, "flt.vel": .5, "aenv.a": .002, "aenv.d": 1.4, "aenv.s": .25, "aenv.r": .6,
        "aenv.vel": .7, "cho.mix": .3, "pha.mix": .2}),
    dict(name="Dusty Organ", cat="Keys", sound={
        "o1.wave": "Square", "o2.wave": "Square", "o2.oct": 1, "o2.fine": 0, "o2.level": .5, "sub.level": .4, "sub.wave": "Square",
        "flt.type": "LP 12", "flt.cutoff": 4000, "flt.res": .1, "flt.env": 0, "aenv.a": .005, "aenv.d": .1, "aenv.s": 1,
        "aenv.r": .08, "cho.mix": .5, "cho.rate": 4.5, "cho.depth": .4, "mix.drive": .15}),
    dict(name="Stargate Drone", cat="Drone", sound={
        "voice.mode": "Drone", "o1.wave": "Morph", "o2.wave": "Saw", "o2.oct": -1, "flt.type": "SEM", "flt.cutoff": 900,
        "flt.res": .5, "lfo1.wave": "Chaos", "lfo1.rate": .2, "lfo1.dst": "Cutoff", "lfo1.amt": .4,
        "lfo2.wave": "Smooth random", "lfo2.rate": .1, "lfo2.dst": "Morph (both)", "lfo2.amt": .5,
        "aenv.a": 2.0, "aenv.r": 4.0, "rev.mix": .6, "rev.size": .9, "mix.level": .6}),
    dict(name="Cymatic Sweep", cat="FX", sound={
        "noise.type": "Pink", "noise.level": 1, "o1.wave": "Saw", "o1.level": .6, "o2.level": 0, "mix.level": 1, "mix.drive": .3,
        "flt.type": "BP 12", "flt.cutoff": 600, "flt.res": .7, "flt.env": 0, "lfo1.wave": "Saw up", "lfo1.rate": .25,
        "lfo1.dst": "Cutoff", "lfo1.amt": .8, "pha.mix": .5, "rev.mix": .5, "rev.size": .8, "aenv.a": .3, "aenv.r": 3.0}),
]

# ------------------------------------------------------------------------------------------------ Vektur Pulse
M = {m: i for i, m in enumerate(ds.MODELS)}
TRK_KEYS = ["model", "tune", "decay", "tone", "snap", "level", "pan"]


def kit(tracks, master=None, extra=None):
    """tracks: six tuples (model, tune, decay, tone, snap, level, pan); master: dr.* overrides; extra: t*.x overrides."""
    p = {}
    for t, row in enumerate(tracks, 1):
        for k, v in zip(TRK_KEYS, row):
            p[f"t{t}.{k}"] = M[v] if k == "model" else v
    for k, v in (master or {}).items():
        p["dr." + k] = v
    p.update(extra or {})
    return p


DRUMS = [
    dict(name="Temple House", cat="House", p=kit(
        [("Kick", 0, .5, .45, .35, .95, 0), ("Clap", 0, .3, .5, .6, .7, 0), ("Closed hat", 0, .05, .65, .3, .5, .15),
         ("Open hat", 0, .35, .6, .3, .45, .15), ("Rim", 0, .08, .5, .5, .45, -.2), ("Tom", -5, .4, .4, .3, .55, -.25)],
        dict(swing=.1, warmth=.3), {"t2.rev": .25, "t5.dly": .3}),
        pats=[dict(t=["x...x...x...x...", "....x.......x...", "x.x.x.x.x.x.x.x.", "..x...x...x...x.", "......x.......x.", "................"]),
              dict(t=["x...x...x...x..o", "....x.......x.x.", "x.x.x.x.x.x.x2x3", "..x...x...x...x.", "......x...x...x.", "............x.o."])],
        chain=[0, 0, 0, 1]),
    dict(name="Warehouse Techno", cat="Techno", p=kit(
        [("Kick", -2, .6, .4, .45, 1.0, 0), ("Rim", 0, .07, .6, .6, .5, .1), ("Closed hat", 2, .04, .7, .35, .45, -.1),
         ("Open hat", 0, .25, .65, .3, .45, .1), ("Clap", 0, .35, .45, .6, .6, 0), ("Tom", -9, .5, .3, .3, .5, -.2)],
        dict(warmth=.45, dlydiv=4, dlyfb=.5), {"t2.dly": .35, "t5.rev": .35}),
        pats=[dict(t=["x...x...x...x...", "...o..o...o..o..", "..x...x...x...x.", "......o.......o.", "....x.......x...", "x..........o...."]),
              dict(t=["x...x...x...x...", "...o..o...o..oo.", "o.x.o.x.o.x.o.xo", "......o...o...o.", "....x.......x..o", "x.....o....o.o.."])],
        chain=[0, 0, 0, 1]),
    dict(name="Breakbeat Halo", cat="Breaks", p=kit(
        [("Kick", 0, .45, .5, .45, .95, 0), ("Snare", 0, .25, .55, .65, .8, 0), ("Closed hat", 0, .05, .6, .3, .5, .1),
         ("Open hat", 0, .3, .6, .3, .45, .1), ("Clap", 0, .3, .5, .6, .5, -.1), ("Tom", -3, .35, .45, .35, .55, -.2)],
        dict(swing=.15, warmth=.35), {"t2.rev": .2}),
        pats=[dict(t=["x.x.......x..x..", "....X.......X...", "x.x.x.x.x.x.x.x.", ".............x..", "................", "................"]),
              dict(t=["x.x.......x.x...", "....X..o....X.Xo", "x.x.x.x.x.x.x...", "..............x.", "............x...", "..........o.o.x."])],
        chain=[0, 1]),
    dict(name="Dusty Boom Bap", cat="Hip-hop", p=kit(
        [("Kick", -1, .55, .4, .3, .95, 0), ("Snare", -2, .3, .45, .55, .85, 0), ("Closed hat", 0, .06, .55, .25, .45, .15),
         ("Open hat", 0, .3, .5, .25, .4, .15), ("Rim", 0, .08, .45, .45, .4, -.2), ("Bell", -12, .3, .4, .3, .3, .25)],
        dict(swing=.35, warmth=.6), {f"t{t}.bits": 12 for t in range(1, 7)} | {f"t{t}.rate": 22000 for t in range(1, 7)}),
        pats=[dict(t=["x......x..x.....", "....X.......X...", "x.x.x.x.x.x.x.x.", "................", "..............o.", "................"]),
              dict(t=["x......x..x..x..", "....X.......X..o", "x.x.x.x.x.x.x.xo", "..............x.", "......o.......o.", "........o......."])],
        chain=[0, 0, 0, 1]),
    dict(name="Trap Ritual", cat="Trap", p=kit(
        [("Kick", -5, 1.6, .3, .3, 1.0, 0), ("Clap", 0, .3, .5, .7, .8, 0), (("Closed hat", 1, .04, .7, .35, .45, .1)),
         ("Open hat", 0, .3, .6, .3, .4, .1), ("Rim", 0, .07, .6, .5, .4, -.2), ("Bell", -5, .5, .35, .3, .3, -.25)],
        dict(warmth=.4), {"t1.bend": -7, "t6.rev": .3}),
        pats=[dict(t=["x......x..x.....", "........X.......", ("x.x.x2x.x.x3x.x.", "1/16"), "..............x.", "................", "x...........o..."]),
              dict(t=["x......x..x...x.", "........X.......", ("x2x.x3x.x4x.xxxx", "1/16"), "......x.......x.", "...o.......o....", "x.....o.....o..."])],
        chain=[0, 0, 0, 1]),
    dict(name="Liquid D&B", cat="Drum & bass", p=kit(
        [("Kick", 0, .4, .5, .45, .95, 0), ("Snare", 2, .2, .6, .7, .85, 0), ("Closed hat", 0, .04, .7, .3, .45, .15),
         ("Open hat", 0, .25, .65, .3, .4, .15), ("Rim", 0, .07, .55, .5, .4, -.2), ("Tom", -2, .3, .45, .3, .45, -.25)],
        dict(warmth=.3, revsize=.7), {"t2.rev": .3, "t3.dly": .15}),
        pats=[dict(t=["x.........x.....", "....X.......X...", "x.xxx.xxx.xxx.xx", "......o.........", "................", "................"]),
              dict(t=["x.........x..x..", "....X..o....X.o.", "x.xxx.xxx.xxx.x2", "......o.......o.", ".......o........", "............o.o."])],
        chain=[0, 1]),
    dict(name="Dub Chamber", cat="Dub techno", p=kit(
        [("Kick", -3, .7, .35, .3, .9, 0), ("Rim", 0, .08, .5, .5, .5, .1), ("Closed hat", 0, .05, .55, .3, .4, -.1),
         ("Open hat", 0, .4, .5, .3, .35, .1), ("Clap", 0, .3, .45, .5, .5, 0), ("Bell", -7, .6, .35, .3, .3, -.2)],
        dict(warmth=.35, dlydiv=4, dlyfb=.65, dlytone=.35, revsize=.85),
        {"t2.dly": .6, "t5.dly": .4, "t5.rev": .4, "t6.dly": .5, "t6.rev": .5}),
        pats=[dict(t=["x...x...x...x...", "......x.......o.", "..x...x...x...x.", "................", "....o.......o...", "...........o...."]),
              dict(t=["x...x...x...x...", "...o..x....o..o.", "..x...x...x...x.", "..............o.", "....o.......o...", "...o.......o...."])],
        chain=[0, 0, 0, 1]),
    dict(name="Neon Electro", cat="Electro", p=kit(
        [("Kick", 2, .35, .55, .5, .95, 0), ("Clap", 0, .25, .55, .7, .8, 0), ("Closed hat", 3, .04, .7, .4, .45, .2),
         ("Open hat", 0, .2, .7, .35, .4, .2), ("Rim", 5, .06, .65, .6, .45, -.2), ("Tom", 0, .25, .5, .4, .5, -.3)],
        dict(warmth=.2), {"t5.bits": 8}),
        pats=[dict(t=["x......x..x.....", "....X.......X...", "x.x.x.x.x.x.x.x.", "................", "...o.....o......", "................"]),
              dict(t=["x......x..x..x..", "....X.......X..X", "x.x.x.x.x.x.x.x.", "......x.........", "...o.....o..o...", "............o.oo"])],
        chain=[0, 0, 0, 1]),
    dict(name="Afro Shuffle", cat="Afro", p=kit(
        [("Kick", 0, .45, .45, .35, .9, 0), ("Rim", 0, .08, .55, .55, .55, .2), ("Closed hat", 0, .05, .6, .3, .45, -.15),
         ("Bell", 0, .35, .5, .3, .4, .25), ("Clap", 0, .3, .5, .6, .55, 0), ("Tom", -4, .35, .45, .3, .55, -.3)],
        dict(swing=.25, warmth=.3), {"t4.rev": .2}),
        pats=[dict(t=[("x.....x.....", "1/16T"), ("..x..x..x.x.", "1/16T"), ("x.xx.xx.xx.x", "1/16T"), ("x..x..x.x..x", "1/16T"), ("......x.....", "1/16T"), ("....o.....o.", "1/16T")]),
              dict(t=[("x.....x..x..", "1/16T"), ("..x..x..x.xx", "1/16T"), ("x.xx.xx.xx.x", "1/16T"), ("x..x..x.x..x", "1/16T"), ("...x..x.....", "1/16T"), ("o...o.o...oo", "1/16T")])],
        chain=[0, 1]),
    dict(name="Dembow Heat", cat="Dembow", p=kit(
        [("Kick", 0, .45, .5, .4, .95, 0), ("Snare", 3, .2, .6, .65, .75, 0), ("Closed hat", 0, .05, .65, .3, .45, .15),
         ("Open hat", 0, .25, .6, .3, .4, .15), ("Rim", 0, .07, .6, .5, .5, -.2), ("Tom", -3, .3, .45, .3, .5, -.2)],
        dict(warmth=.3)),
        pats=[dict(t=["x...x...x...x...", "...x..x....x..x.", "x.x.x.x.x.x.x.x.", "................", "................", "................"]),
              dict(t=["x...x...x...x...", "...x..x....x..xx", "x.x.x.x.x.x.x.x.", "..............x.", "...o..o.........", "............o.o."])],
        chain=[0, 0, 0, 1]),
    dict(name="Lo-Fi Tape", cat="Lo-fi", p=kit(
        [("Kick", -2, .5, .35, .25, .9, 0), ("Snare", -3, .3, .4, .5, .75, 0), ("Closed hat", -2, .06, .45, .25, .4, .2),
         ("Open hat", -2, .3, .45, .25, .35, .2), ("Rim", 0, .08, .4, .4, .4, -.2), ("Bell", -14, .4, .35, .25, .25, -.2)],
        dict(swing=.4, warmth=.75, level=.75), {f"t{t}.bits": 10 for t in range(1, 7)} | {f"t{t}.rate": 12000 for t in range(1, 7)} | {"t2.rev": .3}),
        pats=[dict(t=["x.....x...x.....", "....x.......x...", "x.x.x.x.x.x.x.x.", "................", "..............o.", "........o......."]),
              dict(t=["x.....x...x..x..", "....x.......x...", "x.x.x.x.x.x.x.x.", "..............x.", "......o.......o.", "........o...o..."])],
        chain=[0, 0, 0, 1]),
    dict(name="Iron Foundry", cat="Industrial", p=kit(
        [("Kick", -4, .55, .3, .6, 1.0, 0), ("Snare", -5, .3, .35, .8, .85, 0), ("Closed hat", -5, .06, .4, .6, .5, .2),
         ("Rim", -7, .1, .3, .8, .55, -.2), ("Clap", -3, .35, .35, .8, .6, 0), ("Tom", -12, .45, .25, .5, .6, -.3)],
        dict(warmth=.9, revsize=.5), {"t1.bits": 8, "t2.bits": 6, "t3.bits": 5, "t4.rate": 6000, "t2.rev": .25, "t6.bend": -5}),
        pats=[dict(t=["x..x..x...x..x..", "....X.......X...", "x.x.x.x.x.x.x.x.", "..o...o...o...o.", "................", "x.........x....."]),
              dict(t=["x..x..x...x..x.x", "....X.......X.X.", "x2x.x2x.x2x.x2x.", "..o...o...o.o.o.", "....x.......x...", "x.....x...x..x.."])],
        chain=[0, 0, 0, 1]),
    dict(name="Minimal Click", cat="Minimal", p=kit(
        [("Kick", 0, .35, .5, .5, .9, 0), ("Rim", 7, .05, .7, .7, .45, .3), ("Closed hat", 5, .03, .75, .4, .35, -.2),
         ("Bell", 12, .15, .6, .5, .25, .3), ("Clap", 0, .2, .55, .6, .45, 0), ("Tom", 0, .2, .55, .4, .4, -.3)],
        dict(swing=.2, warmth=.15, dlydiv=6), {"t2.dly": .3, "t4.dly": .4}),
        pats=[dict(t=["x...x...x...x...", ".o....o..o....o.", "..x...x...x...x.", "...........o....", "........x.......", "................"]),
              dict(t=["x...x...x...x...", ".o..o.o..o..o.o.", "..x...x...x.x.x.", "...o.......o....", "........x.......", "......o.......o."])],
        chain=[0, 1]),
    dict(name="Downtempo Haze", cat="Downtempo", p=kit(
        [("Kick", -2, .6, .4, .3, .9, 0), ("Snare", -1, .35, .45, .45, .7, 0), ("Closed hat", 0, .06, .55, .25, .4, .2),
         ("Open hat", 0, .45, .5, .25, .35, .2), ("Rim", 0, .08, .5, .4, .4, -.2), ("Bell", -5, .5, .4, .3, .25, -.3)],
        dict(swing=.3, warmth=.5, revsize=.8), {"t2.rev": .35, "t6.rev": .4, "t6.dly": .3}),
        pats=[dict(t=["x.......x.x.....", "....x.......x...", "x.xxx.x.x.xxx.x.", "..............o.", "................", "...........o...."]),
              dict(t=["x.......x.x..x..", "....x.......x..o", "x.xxx.x.x.xxx.x2", "......o.......o.", "......o.........", "...o.......o...."])],
        chain=[0, 0, 0, 1]),
    dict(name="Two-Step Garage", cat="UK garage", p=kit(
        [("Kick", 0, .4, .5, .45, .95, 0), ("Snare", 2, .22, .6, .65, .75, 0), ("Closed hat", 0, .04, .7, .3, .45, .2),
         ("Open hat", 0, .25, .65, .3, .4, .2), ("Rim", 0, .07, .6, .5, .45, -.2), ("Clap", 0, .25, .55, .6, .55, 0)],
        dict(swing=.45, warmth=.3), {"t6.rev": .2}),
        pats=[dict(t=["x.........x.....", "....x.......x...", "..x...x...x...x.", "......x.......x.", "...o......o.....", "....x.......x..."]),
              dict(t=["x......x..x.....", "....x.......x..x", "..x...x.x.x...xx", "......x.......x.", "...o..o...o..o..", "....x.......x..."])],
        chain=[0, 0, 0, 1]),
    dict(name="Cymatic Ritual", cat="Ritual", p=kit(
        [("Tom", -7, .6, .35, .35, .85, -.3), ("Tom", 0, .45, .4, .4, .7, .3), ("Bell", 0, .8, .5, .3, .4, .2),
         ("Rim", 0, .08, .55, .55, .45, -.2), ("Clap", 0, .3, .45, .5, .45, 0), ("Kick", -5, .7, .3, .25, .9, 0)],
        dict(swing=.1, warmth=.4, revsize=.9, dlydiv=7), {"t3.rev": .5, "t3.dly": .35, "t1.rev": .2, "t2.rev": .2, "t3.brate": 3, "t3.bend": 2}),
        pats=[dict(t=[("x..x..x..x..", "1/16T"), ("..x..x...x.x", "1/16T"), ("x...........", "1/16T"), ("x.x.x.x.x.x.", "1/16T"), ("......x.....", "1/16T"), ("x.....x.....", "1/16T")]),
              dict(t=[("x..x..x.xx.x", "1/16T"), ("..x..xx..x.x", "1/16T"), ("x.....x.....", "1/16T"), ("x.x.x.x.x2x3", "1/16T"), ("...x..x...x.", "1/16T"), ("x.....x..x..", "1/16T")])],
        chain=[0, 0, 0, 1]),
]

VEL = {"-": .4, "o": .6, "x": .8, "X": 1.0}


def resolve_synth():
    out = []
    for pr in SYNTH:
        p = {}
        for k, v in pr["sound"].items():
            assert k in SBY and k not in EXCLUDE_SYNTH, (pr["name"], "parameter", k)
            q = SBY[k]
            if q["kind"] == "enum" and isinstance(v, str):
                assert v in q["choices"], (pr["name"], k, v)
                v = q["choices"].index(v)
            assert q["min"] <= v <= q["max"], (pr["name"], k, v)
            p[k] = float(v)
        out.append(dict(name=pr["name"], cat=pr["cat"], p=p))
    assert len(out) == 16 and len({o["name"] for o in out}) == 16
    return out


def track(spec):
    s, div = (spec, "1/16") if isinstance(spec, str) else spec
    assert 1 <= len(s) <= 16, (s, len(s))
    steps = []
    for ch in s:
        if ch == ".": steps.append(None)
        elif ch in VEL: steps.append([VEL[ch], 0, 0, 1])
        elif ch in "234": steps.append([.7, 0, 0, int(ch)])
        else: raise AssertionError(("bad step", ch, s))
    steps += [None] * (16 - len(steps))
    return dict(len=len(s), div=DIVN.index(div), s=steps)


def resolve_drums():
    out = []
    for pr in DRUMS:
        p = {}
        for k, v in pr["p"].items():
            assert k in DBY and k not in EXCLUDE_DRUMS, (pr["name"], "parameter", k)
            q = DBY[k]
            assert q["min"] <= v <= q["max"], (pr["name"], k, v)
            p[k] = float(v)
        pats = []
        for pt in pr["pats"]:
            assert len(pt["t"]) == 6, pr["name"]
            pats.append(dict(bars=1, tr=[track(t) for t in pt["t"]]))
        chain = pr.get("chain", [])
        assert all(0 <= c < len(pats) for c in chain) and len(chain) <= 16
        out.append(dict(name=pr["name"], cat=pr["cat"], p=p, pats=pats, chain=chain, chainOn=len(set(chain)) > 1))
    assert len(out) == 16 and len({o["name"] for o in out}) == 16
    return out


def swift_steps(st):
    if st is None: return "nil"
    return f"DrumStep(vel: {st[0]}, pan: {st[1]}, pitch: {st[2]}, rat: {st[3]})"


def main():
    S, D = resolve_synth(), resolve_drums()
    js = ("/* Generated by tools/soundpresets.py — do not edit. Factory presets: 16 Vektur Spectra sounds, 16 Vektur Pulse kits with grooves. */\n"
          "const SYNTH_FACTORY = " + json.dumps(S, ensure_ascii=False) + ";\n"
          "const DRUM_FACTORY = " + json.dumps(D, ensure_ascii=False) + ";\n")
    open(os.path.join(ROOT, "web/sound-presets.js"), "w").write(js)
    sw = ["// Generated by tools/soundpresets.py — do not edit.", "import Foundation", "",
          "/// Factory presets: 16 Vektur Spectra sounds and 16 Vektur Pulse kits with their grooves.",
          "public enum SoundPresetsFactory {",
          "    public static let synth: [SynthPreset] = ["]
    for r in S:
        p = ", ".join(f"{json.dumps(k)}: {v}" for k, v in r["p"].items())
        sw.append(f"        SynthPreset(name: {json.dumps(r['name'])}, cat: {json.dumps(r['cat'])}, p: [{p}]),")
    sw += ["    ]", "    public static let drums: [DrumPreset] = ["]
    for r in D:
        p = ", ".join(f"{json.dumps(k)}: {v}" for k, v in r["p"].items())
        pats = []
        for pt in r["pats"]:
            trs = []
            for t in pt["tr"]:
                trs.append(f"DrumTrackSeq(len: {t['len']}, div: {t['div']}, s: [{', '.join(swift_steps(x) for x in t['s'])}])")
            pats.append(f"DrumPattern(bars: {pt['bars']}, tr: [\n                {(',' + chr(10) + '                ').join(trs)}])")
        sw.append(f"        DrumPreset(name: {json.dumps(r['name'])}, cat: {json.dumps(r['cat'])}, p: [{p}],")
        sw.append(f"            pats: [{', '.join(pats)}],")
        sw.append(f"            chain: {json.dumps(r['chain'])}, chainOn: {'true' if r['chainOn'] else 'false'}),")
    sw += ["    ]", "}", ""]
    open(os.path.join(ROOT, "native/Shared/Model/SoundPresets.generated.swift"), "w").write("\n".join(sw))
    print(f"factory presets: {len(S)} synth, {len(D)} drum kits")


if __name__ == "__main__":
    main()
