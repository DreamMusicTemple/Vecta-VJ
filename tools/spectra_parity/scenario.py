#!/usr/bin/env python3
"""Writes events.txt: one scripted performance that exercises every part of Vektur Spectra.
Lines: '<frame> P <param id> <value>' or '<frame> M <status> <data1> <data2>'; last line 'END <frames>'."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import synthspec as S
ID = S.IDS
SR = 48000
ev = []
t = 0
def p(k, v): ev.append((t, "P", ID[k], v))
def m(a, b, c): ev.append((t, "M", a, b, c))
def wait(sec):
    global t; t += int(sec * SR)
def chord(notes, hold, vel=100, ch=0):
    for n in notes: m(0x90 | ch, n, vel)
    wait(hold)
    for n in notes: m(0x80 | ch, n, 0)
seg = 0
def reset():
    for q in S.P: p(q["key"], q["default"])
# 1 · every wave on both oscillators, unison, sync, ring, sub, noise types
for w in range(6):
    reset(); p("o1.wave", w); p("o2.wave", (w + 3) % 6); p("o2.sync", w % 2); p("uni.voices", 1 + w); p("ring.level", .4); p("sub.level", .5)
    p("noise.type", w % 4); p("noise.level", .3); p("noise.color", (w - 2.5) / 3); p("o1.pwm", .5); p("o1.morph", w / 6)
    chord([36 + w * 7, 48 + w * 7, 55 + w * 7], .6, 70 + w * 9); wait(.25)
# 2 · every filter with envelope sweeps, resonance, drive and stereo spread
for f in range(12):
    reset(); p("flt.type", f); p("flt.res", .3 + (f % 4) * .2); p("flt.drive", .4); p("flt.env", .8 if f % 2 else -.6); p("flt.spread", .5); p("flt.os", f % 2)
    p("flt.cutoff", 300 + f * 150); p("fenv.d", .25); p("flt.morph", .6)
    chord([40, 52, 59], .45, 110); wait(.2)
# 3 · voice modes, glide, priority, pedal, bend, wheel, drone, stealing
reset(); p("voice.mode", 1); p("glide.time", .15); chord([48], .2); m(0x90, 52, 90); wait(.15); m(0x90, 55, 90); wait(.15); m(0x80, 55, 0); wait(.15); m(0x80, 52, 0); m(0x80, 48, 0); wait(.4)
p("voice.mode", 2); p("voice.prio", 2); m(0x90, 60, 100); wait(.1); m(0x90, 67, 100); wait(.1); m(0x80, 67, 0); wait(.1); m(0x80, 60, 0); wait(.4)
p("voice.mode", 0); p("voice.count", 3); p("aenv.r", .6)
for i in range(10): m(0x90, 50 + i * 2, 60 + i * 5); wait(.05)
m(0xB0, 64, 127); wait(.1)
for i in range(10): m(0x80, 50 + i * 2, 0)
m(0xE0, 0, 100); m(0xB0, 1, 127); wait(.5); m(0xB0, 64, 0); m(0xE0, 0, 64); m(0xB0, 1, 0); wait(.8)
p("voice.mode", 3); m(0x90, 45, 100); m(0x80, 45, 0); wait(.5); m(0x90, 45, 100); wait(.6)
# 4 · mod envelope to every destination (looping), osc phase reset, live parameter moves
reset(); p("menv.loop", 1); p("osc.reset", 1); p("o1.phase", .25); p("menv.a", .05); p("menv.d", .1)
for d in range(11):
    p("menv.dest", d); p("menv.amt", .6 if d % 2 else -.5); m(0x90, 57, 100); wait(.2); p("flt.cutoff", 4000 if d % 2 else 500); wait(.1); m(0x80, 57, 0); wait(.15)
reset(); p("midi.ch", 2); m(0x90, 60, 100); m(0x91, 64, 100); wait(.3); m(0x80, 60, 0); m(0x81, 64, 0); m(0xB1, 123, 0); wait(.5)
# 5 · stage 2 — LFOs (every wave, synced and free, retrigger, fade), matrix with curves, XY pad, macros, aftertouch, CCs, audio sources
def clk(bpm, beat): ev.append((t, "C", bpm, beat))
def ext(*v): ev.append((t, "E") + tuple(v))
D = S.MOD_DESTS.index; Sx = S.MOD_SOURCES.index
clk(128, 0.0)
for w in range(10):
    reset(); p("lfo1.wave", w); p("lfo1.rate", 3 + w); p("lfo1.dst", D("Cutoff")); p("lfo1.amt", .5); p("lfo1.retrig", w % 2); p("lfo1.phase", w / 10)
    p("lfo2.wave", (w + 4) % 10); p("lfo2.sync", 1); p("lfo2.div", w % 14); p("lfo2.dst", D("Pitch")); p("lfo2.amt", .05); p("lfo2.pol", w % 2)
    p("lfo3.wave", 9 - w); p("lfo3.fade", .2); p("lfo3.dst", D("Amp level")); p("lfo3.amt", -.6)
    chord([45, 57, 64], .5, 100); wait(.15); clk(128, (t / SR) * 128 / 60)
reset()
for i, (src, dst, amt, cur) in enumerate([("LFO 1", "Morph (both)", .8, 0), ("Velocity", "Cutoff", .5, 1), ("Aftertouch", "Resonance", .6, 2), ("Mod wheel", "Osc 2 pitch", .3, 3),
                                          ("CC 2 Breath", "Noise level", .9, 0), ("Bass", "Pan", -.7, 1), ("Random per note", "Fine tune", 1, 2), ("Note", "Osc mix", .5, 3)], 1):
    p(f"mm{i}.src", Sx(src)); p(f"mm{i}.dst", D(dst)); p(f"mm{i}.amt", amt); p(f"mm{i}.curve", cur)
p("noise.level", .1); p("lfo1.rate", 5)
ext(.5, .8, .3, .2, .9)
for n, vel in ((48, 30), (55, 90), (62, 127)):
    m(0x90, n, vel); wait(.1)
m(0xD0, 90, 0); m(0xA0, 55, 127); m(0xB0, 1, 100); m(0xB0, 2, 120); m(0xB0, 11, 60); m(0xB0, 74, 30); wait(.4)
ext(.1, .1, .9, .7, 0); p("xy.x", .9); p("xy.y", .2); wait(.3)
for k in range(1, 5): p(f"mac{k}.val", 1)
wait(.4)
for k in range(1, 5): p(f"mac{k}.val", 0)
p("xy.x", .5); p("xy.y", .5); wait(.2)
for n in (48, 55, 62): m(0x80, n, 0)
wait(.8)
# 6 · stage 4 — arpeggiator (every pattern, octaves, repeats, swing, gate, latch, velocity), A/B/C/D morph pad
#     sweeps between four stored sounds, and every effect (chorus, phaser, synced / free / ping-pong delay, reverb)
def snapshot(slot, over):
    vals = [q["default"] for q in S.P]
    for k, v in over.items(): vals[ID[k]] = v
    ev.append((t, "S", slot, len(vals)) + tuple(vals))
reset(); clk(124, (t / SR) * 124 / 60)
p("arp.on", 1); p("aenv.r", .05); p("cho.mix", .6); p("dly.mix", .4); p("dly.fb", .5)
for mode in range(7):
    p("arp.mode", mode); p("arp.oct", 1 + mode % 3); p("arp.rep", 1 + mode % 2); p("arp.swing", .3 if mode % 2 else 0); p("arp.vel", mode % 3)
    p("arp.gate", .3 + .1 * mode); p("arp.div", [11, 9, 6, 12, 10, 11, 9][mode])
    for n in (48, 55, 60, 63): m(0x90, n, 70 + mode * 7)
    wait(.9)
    for n in (48, 55, 60, 63): m(0x80, n, 0)
    wait(.25)
p("arp.latch", 1); p("arp.mode", 0); m(0x90, 50, 100); m(0x90, 57, 100); m(0x80, 50, 0); m(0x80, 57, 0); wait(.8)
m(0x90, 45, 100); m(0x80, 45, 0); wait(.5); p("arp.latch", 0); wait(.3); p("arp.on", 0); wait(.3)
reset(); p("pha.mix", .8); p("pha.fb", .6); p("rev.mix", .5); p("rev.size", .7); p("dly.mix", .5); p("dly.sync", 0); p("dly.time", .18); p("dly.pp", 1); p("dly.tone", .3)
snapshot(0, {"flt.cutoff": 300, "o1.wave": 3, "flt.type": 1})
snapshot(1, {"flt.cutoff": 6000, "o1.wave": 0, "uni.voices": 3, "flt.res": .6})
snapshot(3, {"flt.type": 9, "flt.cutoff": 900, "flt.res": .8, "rev.mix": .2})
p("abcd.on", 1); p("abcd.x", 0); p("abcd.y", 1)
m(0x90, 48, 100); m(0x90, 55, 100)
for i in range(20):
    p("abcd.x", (i % 5) / 4); p("abcd.y", 1 - (i // 5) / 3); wait(.12)
m(0x80, 48, 0); m(0x80, 55, 0); wait(1.5)
snapshot(1, None) if False else ev.append((t, "S", 1, 0))
p("abcd.x", .8); m(0x90, 52, 100); wait(.4); m(0x80, 52, 0); wait(2.0)
# 7 · Vektur Pulse (the drum machine inside the same engine): every model, steps with velocity / pan / pitch / ratchet,
#     per-track length and division (triplets, dotted), swing, crush, rate, sends, bend moves, warmth, patterns
#     chained and selected, 2-bar pattern, pad hits and recording, stop / start, mute / solo
import drumspec as D
DID = {q["key"]: i for i, q in enumerate(D.P)}
def dp(k, v): ev.append((t, "D", "p", DID[k], v))
def dstep(pt, tr, st, vel=.8, pan=0, pitch=0, rat=1, on=1): ev.append((t, "D", "s", pt, tr, st, on, vel, pan, pitch, rat))
def dtrk(pt, tr, ln, dv): ev.append((t, "D", "k", pt, tr, ln, dv))
reset(); clk(126, (t / SR) * 126 / 60)
ev.append((t, "D", "e", 1))
for k in range(0, 16, 4): dstep(0, 0, k, .95)
dstep(0, 1, 4, .9, pitch=2); dstep(0, 1, 12, .85, pan=.3, rat=2)
for k in range(16): dstep(0, 2, k, .4 + .4 * (k % 2), pan=(k % 4 - 1.5) / 2, pitch=(k % 3) - 1, rat=3 if k == 14 else 1)
dtrk(0, 3, 5, 4); dstep(0, 3, 2, .7); dstep(0, 3, 4, .6, pitch=-3)
dtrk(0, 4, 12, 6); [dstep(0, 4, k, .5 + k / 30) for k in (0, 3, 7, 10)]
dtrk(0, 5, 16, 3); [dstep(0, 5, k, .6, pitch=k - 6, pan=(k - 6) / 8) for k in range(0, 16, 2)]
for k in (0, 6, 10): dstep(1, 0, k, 1)
for k in range(0, 16, 2): dstep(1, 2, k, .7, rat=4 if k == 8 else 1)
dstep(1, 4, 4, .9); dstep(1, 4, 12, .9); dtrk(1, 2, 16, 8)
ev.append((t, "D", "b", 2, 2)); for_k = [dstep(2, 1, k, .8) for k in range(0, 16, 3)]; dtrk(2, 1, 16, 2)
dp("dr.swing", .3); dp("t2.dly", .4); dp("t3.rev", .5); dp("t5.rev", .4); dp("t6.dly", .3); dp("dr.dlydiv", 3); dp("dr.dlyfb", .5)
dp("t3.bits", 6); dp("t5.rate", 6000); dp("dr.warmth", .6); dp("t6.brate", 3.5); dp("t6.bend", 7)
ev.append((t, "D", "c", 1, 3, 0, 1, 2))
ev.append((t, "D", "z", 1))
for i in range(24):
    wait(.25); dp("t1.bend", (i % 7 - 3) * 2); dp("t6.tune", (i % 5) - 2)
    if i == 8: dp("t2.model", 6); dp("t6.model", 7); dp("t4.solo", 0)
    if i == 12: dp("t3.mute", 1)
    if i == 15: dp("t3.mute", 0); dp("t4.model", 4)
wait(4)
ev.append((t, "D", "r", 1)); ev.append((t, "D", "c", 0, 0)); ev.append((t, "D", "y", 0))
for i in range(12):
    m(0x99, [36, 38, 42, 46, 39, 45][i % 6], 60 + i * 5); wait(.31)
wait(2); ev.append((t, "D", "r", 0)); ev.append((t, "D", "z", 0)); wait(1.5)
for mdl in range(8): dp("t1.model", mdl); dp("t1.decay", .1 + mdl * .1); dp("t1.snap", mdl / 7); dp("t1.tone", 1 - mdl / 7); m(0x99, 36, 120); wait(.3)
ev.append((t, "D", "y", 2)); ev.append((t, "D", "z", 1)); wait(4.5); ev.append((t, "D", "z", 0)); wait(2.5)
# per-step crush / delay / reverb, probability, and imported samples (generated the same way in both runners)
def dfx(pt, tr, st, cr, dl, rv, pr): ev.append((t, "D", "f", pt, tr, st, cr, dl, rv, pr))
for k in range(16): dstep(3, 0, k, .7 + (k % 4) * .07, rat=2 if k == 6 else 1); dfx(3, 0, k, (k % 5) / 4, (k % 3) / 2, (k % 4) / 3, 1 if k % 4 == 0 else .3 + (k % 7) / 10)
for k in range(0, 16, 2): dstep(3, 1, k, .8, pitch=k % 5 - 2); dfx(3, 1, k, 0, .5 if k == 4 else 0, .7 if k == 8 else 0, .5)
for k in range(0, 16, 4): dstep(3, 5, k, .9); dfx(3, 5, k, 1 if k == 12 else 0, 0, 0, 1)
ev.append((t, "D", "w", 1, 9000, 220, .08, 44100)); ev.append((t, "D", "w", 5, 30000, 55, .3, 22050))
dp("t2.tone", .4); dp("t6.decay", 3); dp("t6.tone", 1)
ev.append((t, "D", "y", 3)); ev.append((t, "D", "z", 1)); wait(2)
dp("t2.tune", 7); dp("t2.bend", -5); dp("t2.brate", 2); wait(2)
ev.append((t, "D", "w", 1, 0, 0, 0, 0)); wait(1.5)
for i in range(6): m(0x99, 45, 70 + i * 9); wait(.27)
ev.append((t, "D", "z", 0)); wait(2.5)
ev.sort(key=lambda e: e[0])
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "events.txt"), "w") as f:
    for e in ev: f.write(" ".join(str(x) for x in e) + "\n")
    f.write(f"END {t + SR}\n")
print(f"{len(ev)} events, {(t + SR) / SR:.1f} s")
