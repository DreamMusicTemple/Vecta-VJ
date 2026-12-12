#!/usr/bin/env python3
"""Vektur Spectra and Vektur Pulse — factory presets (32 sounds, 32 drum kits with grooves).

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
    # ---- added Dec 2026 (32 factory sounds)
    dict(name="Wobble Monolith", cat="Bass", sound={
        "o1.wave": "Saw", "o2.wave": "Square", "o2.oct": -1, "o2.level": .7, "sub.level": .5, "flt.type": "LP 24", "flt.cutoff": 500,
        "flt.res": .4, "flt.drive": .3, "lfo1.wave": "Sine", "lfo1.sync": 1, "lfo1.div": "1/8", "lfo1.dst": "Cutoff", "lfo1.amt": .6,
        "voice.mode": "Mono", "glide.time": .02, "mix.drive": .3, "aenv.s": 1, "aenv.r": .1, "mix.level": .8}),
    dict(name="Sub Quake", cat="Bass", sound={
        "o1.wave": "Sine", "o1.oct": -1, "o2.level": 0, "sub.wave": "Sine", "sub.level": 1, "flt.type": "LP 12", "flt.cutoff": 300,
        "flt.env": .1, "aenv.a": .002, "aenv.d": .8, "aenv.s": .6, "aenv.r": .15, "voice.mode": "Mono", "mix.drive": .2, "mix.level": .9}),
    dict(name="Dark Matter Pad", cat="Pad", sound={
        "o1.wave": "Morph", "o1.morph": .6, "o2.wave": "Saw", "o2.oct": -1, "o2.fine": 9, "o2.level": .6, "uni.voices": 3, "uni.detune": .2,
        "uni.spread": .9, "flt.type": "LP 36", "flt.cutoff": 800, "flt.res": .25, "lfo1.wave": "Smooth random", "lfo1.rate": .15,
        "lfo1.dst": "Morph 1", "lfo1.amt": .5, "aenv.a": 2.0, "aenv.s": .9, "aenv.r": 4.0, "rev.mix": .6, "rev.size": .9, "mix.level": .6}),
    dict(name="Shimmer Keys", cat="Keys", sound={
        "o1.wave": "Saw", "o2.wave": "Triangle", "o2.oct": 1, "o2.level": .5, "flt.type": "LP 24", "flt.cutoff": 2200, "flt.env": .4,
        "fenv.d": .6, "fenv.s": .3, "aenv.a": .005, "aenv.d": 1.2, "aenv.s": .5, "aenv.r": 1.0, "cho.mix": .4, "dly.mix": .2,
        "dly.div": "1/4.", "rev.mix": .5, "rev.size": .9}),
    dict(name="Analog Brass", cat="Keys", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 6, "o2.level": .8, "flt.type": "LP 24", "flt.cutoff": 1200, "flt.res": .15,
        "flt.env": .5, "fenv.a": .05, "fenv.d": .4, "fenv.s": .5, "aenv.a": .03, "aenv.s": .85, "aenv.r": .3, "cho.mix": .2, "rev.mix": .2}),
    dict(name="Lo-Fi Rhodes", cat="Keys", sound={
        "o1.wave": "Sine", "o2.wave": "Triangle", "o2.oct": 1, "o2.level": .3, "ring.level": .2, "flt.type": "LP 12", "flt.cutoff": 2500,
        "flt.vel": .6, "aenv.a": .003, "aenv.d": 1.6, "aenv.s": .3, "aenv.r": .5, "aenv.vel": .6, "cho.mix": .4, "cho.rate": .8,
        "mix.drive": .2}),
    dict(name="Hoover Rave", cat="Lead", sound={
        "o1.wave": "Saw", "o2.wave": "Pulse", "o2.pw": .2, "o2.pwm": .5, "o2.level": .7, "uni.voices": 7, "uni.detune": .6, "uni.spread": 1,
        "flt.type": "LP 24", "flt.cutoff": 3000, "flt.res": .2, "menv.dest": "Pitch", "menv.amt": -.15, "menv.a": .001, "menv.d": .3,
        "voice.mode": "Mono", "glide.time": .12, "cho.mix": .4, "mix.level": .65}),
    dict(name="Hollow Flute", cat="Lead", sound={
        "o1.wave": "Sine", "o2.level": 0, "noise.type": "Pink", "noise.level": .15, "flt.type": "LP 12", "flt.cutoff": 2500, "flt.env": .1,
        "aenv.a": .08, "aenv.s": .9, "aenv.r": .3, "wheel.vib": .5, "lfo2.rate": 5.0, "lfo2.dst": "Pitch", "lfo2.amt": .03,
        "lfo2.fade": 1.0, "voice.mode": "Legato", "glide.time": .05, "rev.mix": .35}),
    dict(name="Chiptune Pulse", cat="Lead", sound={
        "o1.wave": "Pulse", "o1.pw": .125, "o2.wave": "Square", "o2.oct": -1, "o2.level": .3, "flt.type": "LP 12", "flt.cutoff": 8000,
        "flt.env": 0, "aenv.a": .001, "aenv.d": .2, "aenv.s": .7, "aenv.r": .05, "voice.mode": "Mono", "mix.drive": .1, "dly.mix": .2,
        "dly.div": "1/16"}),
    dict(name="Pluto Bell", cat="Pluck", sound={
        "o1.wave": "Sine", "o2.wave": "Sine", "o2.oct": 1, "o2.semi": 7, "o2.level": .6, "ring.level": .4, "flt.type": "LP 12",
        "flt.cutoff": 6000, "flt.env": 0, "aenv.a": .001, "aenv.d": 1.5, "aenv.s": 0, "aenv.r": 1.2, "rev.mix": .4, "rev.size": .8}),
    dict(name="Metallic Rain", cat="Pluck", sound={
        "o1.wave": "Pulse", "o1.pw": .3, "noise.type": "Metallic", "noise.level": .3, "ring.level": .4, "flt.type": "BP 12", "flt.cutoff": 2000,
        "flt.res": .5, "flt.env": .4, "fenv.d": .15, "fenv.s": 0, "aenv.a": .001, "aenv.d": .25, "aenv.s": 0, "aenv.r": .3,
        "dly.mix": .4, "dly.div": "1/16", "dly.pp": 1, "rev.mix": .3}),
    dict(name="Comb Harp", cat="Pluck", sound={
        "o1.wave": "Saw", "o2.level": 0, "flt.type": "Comb", "flt.cutoff": 800, "flt.res": .8, "flt.env": .5, "fenv.d": .5, "fenv.s": 0,
        "aenv.a": .001, "aenv.d": .9, "aenv.s": 0, "aenv.r": .8, "rev.mix": .35}),
    dict(name="Ice Arp", cat="Arp", sound={
        "o1.wave": "Triangle", "o2.wave": "Sine", "o2.oct": 1, "o2.level": .5, "flt.type": "LP 24", "flt.cutoff": 3000, "flt.env": .3,
        "fenv.d": .15, "fenv.s": .1, "aenv.d": .25, "aenv.s": .1, "aenv.r": .2, "arp.on": 1, "arp.mode": "Up", "arp.oct": 3,
        "arp.div": "1/16", "arp.gate": .5, "dly.mix": .35, "dly.div": "1/8.", "dly.pp": 1, "rev.mix": .3}),
    dict(name="Tidal Drone", cat="Drone", sound={
        "voice.mode": "Drone", "o1.wave": "Saw", "o2.wave": "Saw", "o2.oct": -1, "o2.fine": 12, "flt.type": "SEM", "flt.cutoff": 600,
        "flt.res": .6, "lfo1.wave": "Sine", "lfo1.rate": .07, "lfo1.dst": "Cutoff", "lfo1.amt": .5, "lfo2.wave": "Triangle",
        "lfo2.rate": .13, "lfo2.dst": "Pan", "lfo2.amt": .4, "aenv.a": 3.0, "aenv.r": 5.0, "rev.mix": .7, "rev.size": .95, "mix.level": .6}),
    dict(name="Laser Zap", cat="FX", sound={
        "o1.wave": "Square", "o2.level": 0, "menv.dest": "Pitch", "menv.amt": 1, "menv.a": .001, "menv.d": .15, "menv.s": 0,
        "flt.type": "LP 12", "flt.cutoff": 6000, "aenv.a": .001, "aenv.d": .2, "aenv.s": 0, "aenv.r": .1, "dly.mix": .3, "dly.div": "1/16"}),
    dict(name="Riser Storm", cat="FX", sound={
        "noise.type": "White", "noise.level": 1, "o1.level": 0, "o2.level": 0, "flt.type": "HP 12", "flt.cutoff": 300, "flt.res": .4,
        "lfo1.wave": "Saw up", "lfo1.rate": .1, "lfo1.dst": "Cutoff", "lfo1.amt": .9, "aenv.a": 3.0, "aenv.s": 1, "aenv.r": 2.0,
        "pha.mix": .3, "rev.mix": .6, "rev.size": .9, "mix.level": .8}),
    # ---- 32 more (Vektur VJ 1.0): drum & bass, neurofunk and jump-up basses, plus leads, pads, keys and FX
    dict(name="Neuro Talker", cat="DnB Bass", sound={
        "o1.wave": "Saw", "o2.wave": "Square", "o1.oct": -1, "o2.oct": -1, "o2.fine": 9, "ring.level": .35, "sub.level": .7, "sub.wave": "Sine",
        "flt.type": "BP 24", "flt.cutoff": 900, "flt.res": .55, "flt.drive": .6, "flt.sat": .5, "mix.drive": .6,
        "lfo1.wave": "Sine", "lfo1.sync": 1, "lfo1.div": "1/8", "lfo1.dst": "Cutoff", "lfo1.amt": .6, "lfo1.retrig": "On each note",
        "lfo2.wave": "Triangle", "lfo2.sync": 1, "lfo2.div": "1/4", "lfo2.dst": "Ring mod", "lfo2.amt": .4,
        "voice.mode": "Mono", "glide.time": .03, "aenv.a": .002, "aenv.s": 1, "aenv.r": .06, "mix.level": .8}),
    dict(name="Reese Cathedral", cat="DnB Bass", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o1.oct": -1, "o2.oct": -1, "o2.fine": 24, "uni.voices": 5, "uni.detune": .45, "uni.spread": .6,
        "sub.level": .75, "flt.type": "Ladder", "flt.cutoff": 1100, "flt.res": .3, "flt.drive": .5,
        "lfo1.wave": "Smooth random", "lfo1.rate": .25, "lfo1.dst": "Unison detune", "lfo1.amt": .35, "pha.mix": .35, "pha.rate": .12,
        "voice.mode": "Mono", "glide.time": .05, "mix.drive": .45, "mix.level": .72, "aenv.r": .12}),
    dict(name="Yoi Machine", cat="DnB Bass", sound={
        "o1.wave": "Morph", "o1.morph": .6, "o2.wave": "Saw", "o1.oct": -1, "o2.oct": -1, "o2.level": .6, "sub.level": .7,
        "flt.type": "BP 12", "flt.cutoff": 700, "flt.res": .7, "flt.drive": .5, "flt.morph": .5,
        "lfo1.wave": "Triangle", "lfo1.sync": 1, "lfo1.div": "1/8 T", "lfo1.dst": "Cutoff", "lfo1.amt": .7, "lfo1.retrig": "On each note",
        "lfo2.wave": "Sine", "lfo2.sync": 1, "lfo2.div": "1/8 T", "lfo2.dst": "Morph 1", "lfo2.amt": .6, "lfo2.retrig": "On each note",
        "voice.mode": "Mono", "glide.time": .04, "mix.drive": .55, "mix.level": .78}),
    dict(name="Jump-Up Bouncer", cat="DnB Bass", sound={
        "o1.wave": "Square", "o2.wave": "Sine", "o1.oct": -1, "o2.oct": 0, "o2.level": .5, "sub.level": .8,
        "flt.type": "LP 24", "flt.cutoff": 500, "flt.res": .5, "flt.env": .6, "fenv.a": .001, "fenv.d": .12, "fenv.s": .1,
        "menv.dest": "Pitch", "menv.amt": .25, "menv.a": .001, "menv.d": .06, "menv.s": 0,
        "lfo1.wave": "Square", "lfo1.sync": 1, "lfo1.div": "1/16", "lfo1.dst": "Cutoff", "lfo1.amt": .4,
        "voice.mode": "Mono", "glide.time": .07, "mix.drive": .5, "mix.level": .82}),
    dict(name="FM Growl Engine", cat="DnB Bass", sound={
        "o1.wave": "Sine", "o2.wave": "Sine", "o1.oct": -1, "o2.oct": 0, "o2.semi": 7, "ring.level": .7, "o2.level": .6, "sub.level": .6,
        "flt.type": "Comb", "flt.cutoff": 1500, "flt.res": .6, "mix.drive": .7, "flt.drive": .6,
        "lfo1.wave": "Saw down", "lfo1.sync": 1, "lfo1.div": "1/8", "lfo1.dst": "Ring mod", "lfo1.amt": .5,
        "lfo2.wave": "Chaos", "lfo2.rate": 3, "lfo2.dst": "Cutoff", "lfo2.amt": .3, "voice.mode": "Mono", "mix.level": .75}),
    dict(name="Diode Monster", cat="DnB Bass", sound={
        "o1.wave": "Pulse", "o1.pw": .2, "o1.pwm": .5, "o2.wave": "Saw", "o1.oct": -1, "o2.oct": -1, "o2.fine": -12, "sub.level": .7,
        "noise.type": "Digital", "noise.level": .12, "flt.type": "SEM", "flt.cutoff": 1300, "flt.res": .4, "flt.morph": .7, "flt.drive": .8, "flt.sat": .7,
        "lfo1.wave": "Sample & hold", "lfo1.sync": 1, "lfo1.div": "1/16", "lfo1.dst": "Cutoff", "lfo1.amt": .45,
        "voice.mode": "Mono", "mix.drive": .8, "mix.level": .7}),
    dict(name="Liquid Roller Sub", cat="DnB Bass", sound={
        "o1.wave": "Sine", "o2.wave": "Triangle", "o1.oct": -1, "o2.oct": -1, "o2.level": .3, "sub.level": .9, "sub.wave": "Sine",
        "flt.type": "LP 24", "flt.cutoff": 600, "flt.res": .05, "mix.drive": .2, "voice.mode": "Legato", "glide.time": .08,
        "aenv.a": .004, "aenv.s": 1, "aenv.r": .2, "mix.level": .85}),
    dict(name="Wasp Neuro", cat="DnB Bass", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.sync": 1, "o2.semi": 12, "o1.oct": -1, "o2.oct": -1, "sub.level": .65,
        "flt.type": "BP 24", "flt.cutoff": 1600, "flt.res": .6, "flt.drive": .7, "mix.drive": .6,
        "menv.dest": "Sync sweep", "menv.amt": .8, "menv.a": .001, "menv.d": .25, "menv.s": .2,
        "lfo1.wave": "Triangle", "lfo1.sync": 1, "lfo1.div": "1/16 T", "lfo1.dst": "Sync sweep", "lfo1.amt": .5,
        "voice.mode": "Mono", "glide.time": .02, "mix.level": .72}),
    dict(name="Hollow Stab", cat="DnB Bass", sound={
        "o1.wave": "Square", "o2.wave": "Saw", "o2.semi": 7, "o2.level": .6, "flt.type": "BP 12", "flt.cutoff": 1200, "flt.res": .45,
        "flt.env": .5, "fenv.a": .001, "fenv.d": .15, "fenv.s": 0, "aenv.a": .001, "aenv.d": .25, "aenv.s": 0, "aenv.r": .1,
        "mix.drive": .55, "rev.mix": .2, "dly.mix": .2, "dly.div": "1/8 T", "mix.level": .8}),
    dict(name="Amen Laser Bass", cat="DnB Bass", sound={
        "o1.wave": "Saw", "o1.oct": -1, "o2.level": 0, "sub.level": .7, "flt.type": "Acid", "flt.cutoff": 450, "flt.res": .75, "flt.env": .8,
        "fenv.a": .001, "fenv.d": .1, "fenv.s": 0, "menv.dest": "Pitch", "menv.amt": .4, "menv.a": .001, "menv.d": .04, "menv.s": 0,
        "voice.mode": "Mono", "glide.time": .03, "mix.drive": .5, "mix.level": .8}),
    dict(name="Halftime Grit", cat="DnB Bass", sound={
        "o1.wave": "Morph", "o1.morph": .8, "o2.wave": "Pulse", "o2.pw": .1, "o1.oct": -1, "o2.oct": -1, "sub.level": .75,
        "noise.type": "Metallic", "noise.level": .1, "flt.type": "Notch", "flt.cutoff": 800, "flt.res": .5, "flt.drive": .7,
        "lfo1.wave": "Sine", "lfo1.sync": 1, "lfo1.div": "1/4", "lfo1.dst": "Cutoff", "lfo1.amt": .7,
        "voice.mode": "Mono", "mix.drive": .7, "mix.level": .72}),
    dict(name="Robot Throat", cat="DnB Bass", sound={
        "o1.wave": "Pulse", "o1.pw": .35, "o2.wave": "Morph", "o2.morph": .3, "o1.oct": -1, "o2.oct": -1, "sub.level": .7, "ring.level": .25,
        "flt.type": "BP 24", "flt.cutoff": 500, "flt.res": .8, "flt.drive": .5,
        "mm1.src": "Mod wheel", "mm1.dst": "Cutoff", "mm1.amt": .8, "mm2.src": "XY X", "mm2.dst": "Morph 2", "mm2.amt": .7,
        "lfo1.wave": "Smooth random", "lfo1.sync": 1, "lfo1.div": "1/8", "lfo1.dst": "Cutoff", "lfo1.amt": .35,
        "voice.mode": "Mono", "mix.drive": .6, "mix.level": .75}),
    dict(name="Supersaw Anthem", cat="Lead", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 10, "uni.voices": 7, "uni.detune": .4, "uni.spread": 1,
        "flt.type": "LP 24", "flt.cutoff": 6000, "flt.res": .15, "aenv.a": .01, "aenv.s": .9, "aenv.r": .4,
        "cho.mix": .3, "dly.mix": .25, "dly.div": "1/8.", "rev.mix": .35, "rev.size": .75, "mix.level": .65}),
    dict(name="Vowel Lead", cat="Lead", sound={
        "o1.wave": "Morph", "o1.morph": .4, "o2.wave": "Saw", "o2.level": .4, "flt.type": "BP 12", "flt.cutoff": 1400, "flt.res": .5,
        "lfo1.wave": "Triangle", "lfo1.rate": 1.2, "lfo1.dst": "Cutoff", "lfo1.amt": .45, "wheel.vib": .7, "voice.mode": "Legato", "glide.time": .08,
        "dly.mix": .2, "rev.mix": .2}),
    dict(name="Detroit Stab", cat="Keys", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.semi": 7, "o2.fine": 5, "flt.type": "LP 24", "flt.cutoff": 2200, "flt.res": .3, "flt.env": .5,
        "fenv.a": .001, "fenv.d": .2, "fenv.s": .1, "aenv.a": .001, "aenv.d": .35, "aenv.s": 0, "aenv.r": .2, "dly.mix": .3, "dly.div": "1/8.", "rev.mix": .3}),
    dict(name="Glass Mallets", cat="Keys", sound={
        "o1.wave": "Sine", "o2.wave": "Sine", "o2.oct": 2, "o2.semi": 7, "o2.level": .35, "ring.level": .2,
        "aenv.a": .001, "aenv.d": .8, "aenv.s": 0, "aenv.r": .6, "flt.type": "LP 12", "flt.cutoff": 8000, "rev.mix": .4, "rev.size": .7}),
    dict(name="Warm Juno Pad", cat="Pad", sound={
        "o1.wave": "Saw", "o2.wave": "Pulse", "o2.pw": .4, "o2.pwm": .5, "flt.type": "LP 24", "flt.cutoff": 1500, "flt.res": .1,
        "aenv.a": .9, "aenv.s": .9, "aenv.r": 2, "cho.mix": .6, "cho.depth": .6, "rev.mix": .35, "mix.level": .65}),
    dict(name="Frozen Horizon", cat="Pad", sound={
        "o1.wave": "Morph", "o1.morph": .1, "o2.wave": "Triangle", "o2.oct": 1, "o2.level": .4, "uni.voices": 3, "uni.detune": .2, "uni.spread": .9,
        "noise.type": "Pink", "noise.level": .08, "flt.type": "LP 12", "flt.cutoff": 2500, "aenv.a": 2.5, "aenv.s": 1, "aenv.r": 4,
        "lfo1.wave": "Smooth random", "lfo1.rate": .1, "lfo1.dst": "Morph 1", "lfo1.amt": .5, "pha.mix": .25, "rev.mix": .6, "rev.size": .95}),
    dict(name="Sacred Choir", cat="Pad", sound={
        "o1.wave": "Morph", "o1.morph": .35, "o2.wave": "Morph", "o2.morph": .65, "o2.fine": 6, "flt.type": "BP 12", "flt.cutoff": 1100, "flt.res": .3,
        "aenv.a": 1.2, "aenv.s": .9, "aenv.r": 3, "lfo1.wave": "Sine", "lfo1.rate": .15, "lfo1.dst": "Cutoff", "lfo1.amt": .25,
        "cho.mix": .5, "rev.mix": .55, "rev.size": .9, "mix.level": .65}),
    dict(name="Gated Trance Pad", cat="Pad", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 9, "uni.voices": 5, "uni.detune": .3, "uni.spread": .9, "flt.type": "LP 24", "flt.cutoff": 3500,
        "lfo1.wave": "Square", "lfo1.sync": 1, "lfo1.div": "1/16", "lfo1.dst": "Amp level", "lfo1.amt": .9, "lfo1.pol": "Unipolar +",
        "aenv.a": .05, "aenv.s": 1, "aenv.r": .6, "dly.mix": .2, "rev.mix": .35, "mix.level": .62}),
    dict(name="Twin Arp", cat="Arp", sound={
        "o1.wave": "Square", "o2.wave": "Saw", "o2.semi": 12, "o2.level": .4, "flt.type": "LP 24", "flt.cutoff": 2600, "flt.env": .4,
        "fenv.d": .15, "fenv.s": .1, "aenv.a": .001, "aenv.d": .2, "aenv.s": .3, "arp.on": 1, "arp.mode": "Up / Down", "arp.oct": 2, "arp.div": "1/16",
        "dly.mix": .3, "dly.div": "1/8.", "rev.mix": .2}),
    dict(name="Random Ritual Arp", cat="Arp", sound={
        "o1.wave": "Triangle", "o2.wave": "Sine", "o2.oct": 1, "o2.level": .5, "aenv.a": .001, "aenv.d": .3, "aenv.s": 0, "aenv.r": .3,
        "arp.on": 1, "arp.mode": "Random", "arp.oct": 3, "arp.div": "1/16 T", "arp.latch": 1, "pha.mix": .3, "dly.mix": .35, "dly.div": "1/4 T", "rev.mix": .4}),
    dict(name="Deep Organ", cat="Keys", sound={
        "o1.wave": "Sine", "o2.wave": "Sine", "o2.oct": 1, "o2.level": .6, "sub.level": .5, "sub.wave": "Sine", "aenv.a": .005, "aenv.s": 1, "aenv.r": .08,
        "lfo1.wave": "Sine", "lfo1.rate": 6, "lfo1.dst": "Amp level", "lfo1.amt": .1, "cho.mix": .4, "rev.mix": .25}),
    dict(name="Bit Lead", cat="Lead", sound={
        "o1.wave": "Pulse", "o1.pw": .25, "o2.wave": "Square", "o2.semi": 12, "o2.level": .3, "noise.type": "Digital", "noise.level": .05,
        "voice.mode": "Mono", "glide.time": .04, "flt.type": "LP 12", "flt.cutoff": 7000, "dly.mix": .25, "dly.div": "1/16", "mix.level": .65}),
    dict(name="Cosmic Sweep FX", cat="FX", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o2.fine": 30, "noise.type": "White", "noise.level": .3, "flt.type": "BP 24", "flt.cutoff": 400, "flt.res": .7,
        "lfo1.wave": "Saw up", "lfo1.rate": .15, "lfo1.dst": "Cutoff", "lfo1.amt": .95, "aenv.a": 1.5, "aenv.s": 1, "aenv.r": 3,
        "pha.mix": .4, "dly.mix": .3, "rev.mix": .6, "rev.size": .9}),
    dict(name="Alarm Siren FX", cat="FX", sound={
        "o1.wave": "Square", "o2.level": 0, "lfo1.wave": "Triangle", "lfo1.rate": 1.5, "lfo1.dst": "Pitch", "lfo1.amt": .5,
        "flt.type": "LP 12", "flt.cutoff": 4000, "aenv.s": 1, "dly.mix": .2, "rev.mix": .3}),
    dict(name="Impact Drop FX", cat="FX", sound={
        "o1.wave": "Sine", "o2.wave": "Saw", "o1.oct": -1, "o2.level": .3, "noise.type": "Pink", "noise.level": .4, "sub.level": .8,
        "menv.dest": "Pitch", "menv.amt": 1, "menv.a": .001, "menv.d": 1.2, "menv.s": 0, "flt.type": "LP 24", "flt.cutoff": 1500,
        "aenv.a": .001, "aenv.d": 2, "aenv.s": 0, "aenv.r": 1, "mix.drive": .5, "rev.mix": .45, "rev.size": .85}),
    dict(name="Dub Chord", cat="Keys", sound={
        "o1.wave": "Saw", "o2.wave": "Square", "o2.semi": 3, "o2.level": .6, "flt.type": "LP 24", "flt.cutoff": 1300, "flt.res": .35, "flt.env": .4,
        "fenv.d": .25, "fenv.s": .05, "aenv.a": .002, "aenv.d": .3, "aenv.s": 0, "aenv.r": .3, "dly.mix": .45, "dly.div": "1/4.", "dly.fb": .6, "rev.mix": .3}),
    dict(name="Shimmer Bells", cat="Keys", sound={
        "o1.wave": "Sine", "o2.wave": "Triangle", "o2.oct": 2, "o2.level": .4, "ring.level": .3, "aenv.a": .001, "aenv.d": 1.5, "aenv.s": 0, "aenv.r": 1.5,
        "cho.mix": .3, "dly.mix": .3, "dly.div": "1/8.", "rev.mix": .55, "rev.size": .9}),
    dict(name="Tape Wobble Keys", cat="Keys", sound={
        "o1.wave": "Triangle", "o2.wave": "Sine", "o2.oct": 1, "o2.level": .4, "lfo1.wave": "Smooth random", "lfo1.rate": .8, "lfo1.dst": "Fine tune", "lfo1.amt": .25,
        "flt.type": "LP 12", "flt.cutoff": 2500, "aenv.a": .003, "aenv.d": .8, "aenv.s": .3, "aenv.r": .5, "cho.mix": .35, "rev.mix": .25}),
    dict(name="Pulsar Drone", cat="Drone", sound={
        "o1.wave": "Saw", "o2.wave": "Saw", "o1.oct": -2, "o2.oct": -1, "o2.fine": 7, "sub.level": .5, "voice.mode": "Drone",
        "flt.type": "LP 36", "flt.cutoff": 500, "flt.res": .4, "lfo1.wave": "Sine", "lfo1.sync": 1, "lfo1.div": "1/4", "lfo1.dst": "Cutoff", "lfo1.amt": .4,
        "aenv.a": 2, "aenv.s": 1, "aenv.r": 4, "rev.mix": .5, "rev.size": .9, "mix.level": .7}),
    dict(name="Vortex Pluck", cat="Pluck", sound={
        "o1.wave": "Saw", "o2.wave": "Square", "o2.semi": 12, "o2.level": .3, "flt.type": "LP 24", "flt.cutoff": 900, "flt.res": .35, "flt.env": .7,
        "fenv.a": .001, "fenv.d": .18, "fenv.s": 0, "aenv.a": .001, "aenv.d": .3, "aenv.s": 0, "aenv.r": .25, "dly.mix": .3, "dly.div": "1/8.", "rev.mix": .3}),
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
    # ---- added Dec 2026 (32 factory kits)
    dict(name="Disco Inferno", cat="Disco", p=kit(
        [("Kick", 0, .45, .5, .4, .95, 0), ("Snare", 1, .25, .55, .55, .7, 0), ("Closed hat", 0, .05, .65, .3, .45, .2),
         ("Open hat", 0, .35, .6, .3, .45, .2), ("Clap", 0, .3, .5, .6, .55, 0), ("Tom", 2, .4, .45, .3, .5, -.3)],
        dict(swing=.15, warmth=.4), {"t4.rev": .2, "t6.bend": -4, "t6.brate": 0}),
        pats=[dict(t=["x...x...x...x...", "....x.......x...", "x.x.x.x.x.x.x.x.", "..x...x...x...x.", "....x.......x...", "................"]),
              dict(t=["x...x...x...x...", "....x.......x..o", "x.x.x.x.x.x.x.x.", "..x...x...x...x.", "....x.......x...", "............x.x."])],
        chain=[0, 0, 0, 1]),
    dict(name="Synthwave Drive", cat="Synthwave", p=kit(
        [("Kick", -1, .5, .45, .35, .95, 0), ("Snare", -2, .45, .45, .5, .85, 0), ("Closed hat", 0, .05, .6, .3, .4, .15),
         ("Open hat", 0, .3, .55, .3, .35, .15), ("Clap", 0, .4, .45, .55, .5, 0), ("Tom", -4, .5, .4, .35, .6, -.3)],
        dict(warmth=.35, revsize=.85, dlydiv=4, dlyfb=.35), {"t2.rev": .55, "t5.rev": .5, "t6.rev": .3}),
        pats=[dict(t=["x.......x.......", "....X.......X...", "x.x.x.x.x.x.x.x.", "................", "....x.......x...", "................"]),
              dict(t=["x.......x.x.....", "....X.......X...", "x.x.x.x.x.x.x.x.", "..............x.", "....x.......x...", "..........x.x.x."])],
        chain=[0, 0, 0, 1]),
    dict(name="Jungle Pressure", cat="Jungle", p=kit(
        [("Kick", -2, .5, .45, .4, .95, 0), ("Snare", 3, .2, .6, .75, .85, 0), ("Closed hat", 2, .04, .7, .35, .4, .2),
         ("Open hat", 0, .25, .65, .3, .35, .2), ("Rim", 4, .06, .6, .6, .45, -.2), ("Tom", -5, .3, .45, .35, .5, -.3)],
        dict(warmth=.45, swing=.1), {"t2.rev": .2, "t1.bits": 12}),
        pats=[dict(t=["x.........x.....", "....X..o.o..X...", "x.xxx.xxx.xxx.xx", "..........o.....", "..o.......o...o.", "................"]),
              dict(t=["x.x.......x.x...", "....X..o.o..X.Xo", "x.xxx.xxx.x2x.xx", "......o...o.....", "..o..o....o..o..", "..............o."])],
        chain=[0, 1]),
    dict(name="Footwork Frenzy", cat="Footwork", p=kit(
        [("Kick", -4, .7, .35, .35, .95, 0), ("Clap", 0, .25, .5, .65, .75, 0), ("Closed hat", 0, .04, .65, .3, .4, .2),
         ("Rim", 2, .06, .6, .55, .45, -.2), ("Tom", -6, .4, .4, .3, .55, .25), ("Bell", -3, .3, .45, .3, .3, -.3)],
        dict(warmth=.35)),
        pats=[dict(t=["x..x..x...x..x..", "....x.......x...", ("x.x.x.x.x.x.x.x.", "1/16"), "..x..x..x..x..x.", "x.....x.....x...", "...........o...."]),
              dict(t=["x..x..x.x.x..x.x", "....x.....x.x...", ("x.x.x2x.x.x.x3x.", "1/16"), "..x..x..x..x.xx.", "x.....x..x..x...", "...o.......o...."])],
        chain=[0, 1]),
    dict(name="UK Drill Smoke", cat="Drill", p=kit(
        [("Kick", -7, 1.4, .3, .3, 1.0, 0), ("Snare", -1, .3, .5, .6, .8, 0), ("Closed hat", 1, .04, .7, .35, .4, .15),
         ("Open hat", 0, .3, .6, .3, .35, .15), ("Rim", 0, .07, .6, .5, .45, -.2), ("Bell", -9, .5, .35, .3, .3, -.25)],
        dict(warmth=.4, swing=.1), {"t1.bend": -9, "t1.brate": 0, "t6.rev": .3}),
        pats=[dict(t=["x.....x...x.....", "......X.......X.", "x.x2x.x..x3x.x.x", "................", "...o......o.....", "x.........x....."]),
              dict(t=["x.....x...x..x..", "......X....o..X.", "x2x.x3x.x.x2x.x4", "..........x.....", "...o..o...o.....", "x.....o...x....."])],
        chain=[0, 0, 0, 1]),
    dict(name="Hardstyle Fury", cat="Hardstyle", p=kit(
        [("Kick", -3, .75, .25, .8, 1.0, 0), ("Clap", 0, .35, .45, .7, .75, 0), ("Closed hat", 0, .04, .7, .4, .4, .2),
         ("Open hat", 0, .25, .6, .35, .45, .2), ("Snare", 2, .2, .55, .7, .6, -.1), ("Tom", -10, .5, .3, .4, .5, -.25)],
        dict(warmth=.95, revsize=.6), {"t1.bits": 9, "t1.bend": -12, "t1.brate": 0, "t2.rev": .35}),
        pats=[dict(t=["x...x...x...x...", "....x.......x...", "..x...x...x...x.", "..x...x...x...x.", "................", "................"]),
              dict(t=["x...x...x...x.x.", "....x.......x...", "..x...x...x.x.xx", "..x...x...x...x.", "............2.4.", "..............x."])],
        chain=[0, 0, 0, 1]),
    dict(name="Amapiano Log", cat="Amapiano", p=kit(
        [("Kick", -2, .5, .4, .35, .9, 0), ("Rim", 0, .07, .55, .55, .5, .2), ("Closed hat", 0, .05, .6, .3, .4, -.15),
         ("Clap", 0, .3, .5, .55, .5, 0), ("Tom", -12, 1.2, .3, .25, .8, 0), ("Bell", 0, .3, .5, .3, .3, .3)],
        dict(swing=.3, warmth=.45, revsize=.7), {"t5.bend": -5, "t5.brate": 0, "t4.rev": .25, "t6.dly": .3}),
        pats=[dict(t=["x.......x.......", "...x..x....x..x.", "x.xxx.xxx.xxx.xx", "....x.......x...", "......x.......x.", "..x.......x....."]),
              dict(t=["x.......x...x...", "...x..x....x..xx", "x.xxx.xxx.xxx.x2", "....x.......x..o", "..x...x...x.x.x.", "..x...x...x....."])],
        chain=[0, 0, 0, 1]),
    dict(name="Jersey Bounce", cat="Jersey club", p=kit(
        [("Kick", 0, .45, .45, .45, .95, 0), ("Clap", 0, .25, .55, .65, .75, 0), ("Closed hat", 0, .04, .65, .3, .4, .2),
         ("Snare", 3, .2, .6, .65, .6, -.15), ("Rim", 0, .06, .6, .55, .45, .25), ("Tom", -3, .3, .45, .3, .5, -.3)],
        dict(warmth=.3)),
        pats=[dict(t=["x...x...x.x.x...", "....x.......x...", "..x...x...x...x.", "..........x.x.x.", "......o.......o.", "................"]),
              dict(t=["x...x...x.x.x.x.", "....x.....x.x...", "..x...x...x...x.", "..........x.x.x.", "...o..o...o...o.", "............o.o."])],
        chain=[0, 1]),
    dict(name="Baile Groove", cat="Baile funk", p=kit(
        [("Kick", -1, .5, .45, .4, .95, 0), ("Snare", 2, .22, .55, .65, .75, 0), ("Closed hat", 0, .05, .6, .3, .4, .15),
         ("Clap", 0, .3, .5, .6, .55, 0), ("Tom", -4, .35, .45, .35, .55, -.25), ("Bell", 5, .25, .55, .3, .3, .3)],
        dict(swing=.15, warmth=.5)),
        pats=[dict(t=["x..x..x...x..x..", "...x.......x....", "x.x.x.x.x.x.x.x.", "....x.......x...", "......x.......x.", "................"]),
              dict(t=["x..x..x...x..x.x", "...x..x....x..x.", "x.x.x.x.x.x.x.x.", "....x.......x...", "......x...x...x.", "..o.......o....."])],
        chain=[0, 0, 0, 1]),
    dict(name="Halftime Dubstep", cat="Dubstep", p=kit(
        [("Kick", -3, .55, .35, .45, 1.0, 0), ("Snare", -2, .4, .45, .7, .9, 0), ("Closed hat", 0, .05, .6, .3, .4, .2),
         ("Open hat", 0, .3, .55, .3, .35, .2), ("Rim", 0, .07, .55, .5, .4, -.2), ("Tom", -9, .4, .35, .3, .5, -.3)],
        dict(warmth=.55, revsize=.75), {"t2.rev": .4}),
        pats=[dict(t=["x.........x.....", "........X.......", "x.x.x.x.x.x.x.x.", "..............x.", "......o.........", "................"]),
              dict(t=["x.....x...x.....", "........X.....o.", "x.x.x.x.x.x.x2x.", "......x.......x.", "...o..o.........", "............o.oo"])],
        chain=[0, 0, 0, 1]),
    dict(name="Psy Spiral", cat="Psytrance", p=kit(
        [("Kick", -1, .35, .5, .55, 1.0, 0), ("Rim", 5, .05, .7, .65, .4, .3), ("Closed hat", 3, .03, .75, .4, .4, -.2),
         ("Open hat", 0, .2, .7, .35, .45, .2), ("Clap", 0, .25, .5, .6, .5, 0), ("Bell", 7, .2, .6, .4, .25, -.3)],
        dict(warmth=.3, dlydiv=6, dlyfb=.55, dlypp=1), {"t2.dly": .4, "t6.dly": .5}),
        pats=[dict(t=["x...x...x...x...", ".o.o.o.o.o.o.o.o", "x.x.x.x.x.x.x.x.", "..x...x...x...x.", "....x.......x...", "................"]),
              dict(t=["x...x...x...x...", ".o.o.o.o.o.o.ooo", "x.x.x.x.x.x.xxxx", "..x...x...x...x.", "....x.......x...", "...o...o...o...o"])],
        chain=[0, 0, 0, 1]),
    dict(name="Trance Gate", cat="Trance", p=kit(
        [("Kick", 0, .45, .45, .45, .95, 0), ("Clap", 0, .35, .5, .6, .7, 0), ("Closed hat", 2, .04, .7, .35, .45, .2),
         ("Open hat", 0, .3, .65, .3, .45, .2), ("Snare", 3, .25, .55, .6, .5, 0), ("Bell", 12, .25, .6, .3, .25, -.3)],
        dict(warmth=.3, revsize=.85), {"t2.rev": .4, "t6.rev": .4, "t6.dly": .3}),
        pats=[dict(t=["x...x...x...x...", "....x.......x...", "xxxxxxxxxxxxxxxx", "..x...x...x...x.", "................", "................"]),
              dict(t=["x...x...x...x...", "....x.......x...", "xxxxxxxxxxxxxxxx", "..x...x...x...x.", "....x.x.x.x.xxxx", "x.......x......."])],
        chain=[0, 0, 0, 1]),
    dict(name="Glitch Lattice", cat="IDM", p=kit(
        [("Kick", 3, .25, .6, .6, .9, 0), ("Snare", 7, .12, .7, .8, .7, .3), ("Closed hat", 8, .02, .8, .5, .4, -.3),
         ("Rim", 12, .04, .75, .7, .45, .4), ("Bell", 19, .1, .7, .5, .3, -.4), ("Tom", 5, .15, .6, .5, .5, .2)],
        dict(warmth=.2, dlydiv=8, dlyfb=.6), {"t2.bits": 6, "t3.rate": 4000, "t4.dly": .5, "t5.dly": .4, "t6.bits": 5}),
        pats=[dict(t=["x..x.....x.x....", "....x..2....x.3.", "x.3x.x..2.x.x..4", ".x...x.x..x...x.", "..........x.....", "......x.......x."]),
              dict(t=["x..x..x..x.x..x.", "..2.x..2....x.34", "x.3x.x2.2.x.x2.4", ".x.x.x.x..x.x.x.", "..o.......x...o.", "...x..x....x..x."])],
        chain=[0, 1]),
    dict(name="Motorik Highway", cat="Krautrock", p=kit(
        [("Kick", -1, .45, .45, .35, .9, 0), ("Snare", -1, .3, .45, .5, .75, 0), ("Closed hat", 0, .05, .55, .3, .45, .2),
         ("Open hat", 0, .35, .5, .3, .4, .2), ("Tom", -2, .4, .4, .3, .55, -.3), ("Tom", -7, .45, .35, .3, .55, .3)],
        dict(warmth=.5)),
        pats=[dict(t=["x...x.x.x...x.x.", "....x.......x...", "x.x.x.x.x.x.x.x.", "................", "................", "................"]),
              dict(t=["x...x.x.x...x.x.", "....x.......x...", "x.x.x.x.x.x.x...", "..............x.", "........x.x.....", "............x.x."])],
        chain=[0, 0, 0, 1]),
    dict(name="Gqom Shadow", cat="Gqom", p=kit(
        [("Kick", -5, .7, .3, .4, 1.0, 0), ("Tom", -8, .5, .35, .35, .75, .25), ("Closed hat", 0, .05, .6, .3, .35, -.2),
         ("Clap", 0, .3, .45, .55, .55, 0), ("Rim", 0, .07, .5, .5, .45, .3), ("Bell", -12, .6, .3, .3, .3, -.3)],
        dict(warmth=.6, revsize=.8, dlydiv=7), {"t2.rev": .3, "t4.rev": .4, "t6.dly": .4}),
        pats=[dict(t=["x..x....x..x....", "......x.......x.", "..x...x...x...x.", "....x.......x...", ".x.....x.x......", "................"]),
              dict(t=["x..x....x..x..x.", "...x..x.......x.", "..x...x...x.x.x.", "....x.......x..x", ".x.....x.x...x..", "x..........o...."])],
        chain=[0, 0, 0, 1]),
    dict(name="Bossa Pulse", cat="Latin", p=kit(
        [("Kick", -3, .4, .4, .25, .8, 0), ("Rim", 0, .07, .5, .5, .5, .2), ("Closed hat", -2, .05, .5, .25, .35, -.2),
         ("Snare", -4, .15, .4, .3, .35, .1), ("Tom", -5, .35, .4, .25, .45, -.3), ("Bell", 3, .3, .45, .25, .25, .3)],
        dict(swing=.2, warmth=.35, revsize=.6), {"t2.rev": .2}),
        pats=[dict(t=["x..x....x..x....", "x..x..x...x..x..", "x.xxx.xxx.xxx.xx", "................", "................", "................"]),
              dict(t=["x..x....x..x..x.", "x..x..x...x..x..", "x.xxx.xxx.xxx.xx", "......o.......o.", "...........o.o..", "..o.......o....."])],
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
    assert len(out) == 64 and len({o["name"] for o in out}) == 64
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
    assert len(out) == 32 and len({o["name"] for o in out}) == 32
    return out


def swift_steps(st):
    if st is None: return "nil"
    return f"DrumStep(vel: {st[0]}, pan: {st[1]}, pitch: {st[2]}, rat: {st[3]})"


def main():
    S, D = resolve_synth(), resolve_drums()
    js = ("/* Generated by tools/soundpresets.py — do not edit. Factory presets: 64 Vektur Spectra sounds, 32 Vektur Pulse kits with grooves. */\n"
          "const SYNTH_FACTORY = " + json.dumps(S, ensure_ascii=False) + ";\n"
          "const DRUM_FACTORY = " + json.dumps(D, ensure_ascii=False) + ";\n")
    open(os.path.join(ROOT, "web/sound-presets.js"), "w").write(js)
    sw = ["// Generated by tools/soundpresets.py — do not edit.", "import Foundation", "",
          "/// Factory presets: 64 Vektur Spectra sounds and 32 Vektur Pulse kits with their grooves.",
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
