/* ============================================================ VEKTUR PULSE — drum machine: state, engine sync, panel (web build)
   The sound runs inside Vektur Spectra's AudioWorklet (web/drums-dsp.js, one node, one audio callback). This file
   keeps the set's drum data (S.drums), sends changes to the worklet, routes MIDI and pads, applies recorded steps,
   and draws the hardware-style panel. The panel updates from the existing frame loop only when something changed
   (a step moved, a pad lit) — nothing animates on its own, and nothing runs while the drums are off. */
const DRM = { trk: 0, step: -1, edit: false, clip: null, tel: null, lastTel: null, els: null, sent: null, armedRec: false };
const DP_ID = {}; DRUM_PARAMS.forEach((p, i) => { DP_ID[p[0]] = i; });
const DRUM_SHORT = ['KICK', 'SNARE', 'C.HAT', 'O.HAT', 'CLAP', 'TOM', 'RIM', 'BELL'];

function drumEmptyPattern() { return { bars: 1, tr: [0, 1, 2, 3, 4, 5].map(() => ({ len: 16, div: DRUM_DEF_DIV, s: new Array(16).fill(null) })) }; }
function drumStarterPattern() {   // pattern 1 of a new set: a simple groove, so PLAY makes sound straight away
  const p = drumEmptyPattern();
  [0, 4, 8, 12].forEach(k => { p.tr[0].s[k] = [.95, 0, 0, 1]; });
  [4, 12].forEach(k => { p.tr[1].s[k] = [.85, 0, 0, 1]; });
  for (let k = 0; k < 16; k += 2) p.tr[2].s[k] = [k % 4 ? .45 : .7, 0, 0, 1];
  p.tr[3].s[14] = [.6, 0, 0, 1]; p.tr[2].s[15] = [.5, 0, 0, 3];
  return p;
}
function drumState() {
  if (!S.drums) S.drums = { on: false, p: {}, pats: [drumStarterPattern(), ...new Array(7).fill(0).map(drumEmptyPattern)], chain: [], chainOn: false, sel: 0 };
  return S.drums;
}
function drumVal(k) { const v = drumState().p[k]; return v != null ? v : DRUM_PARAMS[DP_ID[k]][6]; }
function drumPost(a) { if (SYN.node) SYN.node.port.postMessage({ dr: a }); }
function drumSet(k, v, quiet) {
  const q = DRUM_PARAMS[DP_ID[k]]; if (!q) return;
  v = clamp(+v, q[4], q[5]); if (q[3] !== 'cont') v = Math.round(v);
  drumState().p[k] = v; drumPost(['p', DP_ID[k], v]);
  if (!quiet) dirty();
}
function drumNorm(q, v) { return synthNorm(q, v); }
function drumDenorm(q, t) { return synthDenorm(q, t); }
function drumSetNorm(k, t) { const q = DRUM_PARAMS[DP_ID[k]]; if (q) drumSet(k, drumDenorm(q, t)); }
function drumFmt(q, v) { return q[8] === 'st' ? (v > 0 ? '+' : '') + v.toFixed(Math.abs(v) < 10 ? 1 : 0) : synthFmt(q, v); }

// ---- engine sync (whole patterns go in one message)
/* A step is [velocity, pan, pitch, ratchet] plus, once any is set, [crush, delay, reverb, probability]
   (0…1 each; defaults 0, 0, 0, 1). */
const DRUM_STEP_DEF = [.8, 0, 0, 1, 0, 0, 0, 1];
function drumStepVal(s, i) { return s && s[i] != null ? s[i] : DRUM_STEP_DEF[i]; }
function drumStepFull(s) { while (s.length < 8) s.push(DRUM_STEP_DEF[s.length]); return s; }
function drumStepMsg(p, t, k, s) { return ['s', p, t, k, s ? 1 : 0, ...[0, 1, 2, 3, 4, 5, 6, 7].map(i => drumStepVal(s, i))]; }
function drumPatternArray(pt) {
  const a = new Float32Array(1 + 6 * (2 + 16 * 9)); a[0] = pt.bars; let i = 1;
  pt.tr.forEach(tr => { a[i++] = tr.len; a[i++] = tr.div; for (let k = 0; k < 16; k++) { const s = tr.s[k]; a[i++] = s ? 1 : 0; for (let f = 0; f < 8; f++) a[i++] = drumStepVal(s, f); } });
  return a;
}
function drumPushPattern(p) { drumPost(['P', p, drumPatternArray(drumState().pats[p])]); }
function drumPushChain() { const d = drumState(); drumPost(['c', d.chainOn ? 1 : 0, d.chain.slice(0, 16)]); }
function drumPushAll() {
  if (!SYN.node) return;
  const d = drumState();
  drumPost(['ps', Float32Array.from(DRUM_PARAMS, q => drumVal(q[0]))]);
  for (let p = 0; p < 8; p++) drumPushPattern(p);
  drumPushChain(); drumPost(['y', d.sel]); drumPost(['r', DRM.armedRec ? 1 : 0]); drumPost(['e', d.on ? 1 : 0]);
  if (typeof drumSamplesPush === 'function') drumSamplesPush(true);
  DRM.sent = S.drums;
  const r = $('#railDrums'); if (r) r.classList.toggle('live', !!d.on);
}
async function drumsSetOn(on) {
  const d = drumState(); d.on = !!on; dirty();
  if (on && !(await synthStart())) { d.on = false; renderDrums(); return; }
  drumPushAll(); drumPost(['e', on ? 1 : 0]);
  if (!on) { drumPost(['z', 0]); DRM.tel = null; }
  const r = $('#railDrums'); if (r) r.classList.toggle('live', !!on);
  renderDrums();
}
function drumTrackNote(t) { return DRUM_NOTES[t]; }
function drumStatusCh() { const ch = Math.round(drumVal('dr.ch')); return ch ? ch - 1 : 9; }
function drumHit(t, vel) { if (!drumState().on || !SYN.node) return; synthMidi(0x90 | drumStatusCh(), drumTrackNote(t), clamp(Math.round(vel), 1, 127)); drumFlashPad(t); }
/** MIDI in: notes on the drum channel play the drums (and record while REC is armed). */
function drumsTakeMidi(st, d1, d2) {
  const d = S.drums; if (!d || !d.on || !SYN.node || st >= 0xF0) return false;
  const t = st & 0xF0, ch = Math.round(drumVal('dr.ch'));
  if (!(t === 0x80 || t === 0x90) || (ch && (st & 0x0F) !== ch - 1)) return false;
  synthMidi(st, d1, d2); return true;
}

// ---- recorded steps come back from the audio thread (already playing there): copy them into the set
function drumApplyRecorded(list) {
  const d = drumState();
  list.forEach(([p, t, s, vel]) => { d.pats[p].tr[t].s[s] = [vel, 0, 0, 1]; if (DRM.els) paintStep(t, s); });
  dirty();
}

// ---- once per frame (from synthTick): the clock, telemetry → LEDs, Visual link signals
function drumsTick() {
  const d = S.drums;
  if (SYN.node && d !== DRM.sent && d) { drumPushAll(); if (drumsOpen()) renderDrums(); }
  if (!d || !d.on) return;
  const tel = SYN.dtel; if (!tel || tel === DRM.lastTel) return;
  DRM.lastTel = tel; DRM.tel = tel;
  if (drumsOpen()) paintDrumLive(tel);
}

/* ============================================================ panel */
(function drumCSS() {
  const css = `#drumModal.codelab{align-items:flex-end;background:transparent;pointer-events:none}
#drumModal.codelab .sheet{pointer-events:auto;width:min(80rem,99.5vw);max-height:84dvh;height:auto;border-radius:.7rem .7rem 0 0;padding:0;overflow:auto;background:none;border:0;box-shadow:0 -10px 34px rgba(0,0,0,.6)}
#drumModal.codelab.expanded{background:rgba(0,0,0,.55);align-items:center}#drumModal.codelab.expanded .sheet{max-height:97dvh;border-radius:.7rem}
/* chassis: graphite with a brushed-aluminium top strip, light from above */
.dm{--led:#ffb23d;--ledlo:#3a2a12;--red:#ff4d3d;--cyan:#3dd6ff;--ice:#bfe9ff;--print:#9a9ea6;color:#e4e1d8;
 background:linear-gradient(180deg,#2a2c30 0,#1c1d20 .5rem,#18191b 100%);border:1px solid #000;border-radius:.7rem .7rem 0 0;
 box-shadow:inset 0 1px 0 rgba(255,255,255,.14),inset 0 -2px 0 rgba(0,0,0,.6);padding:.55rem .65rem .7rem;font-family:inherit;min-width:min(100%,46rem)}
.dmtop{display:flex;align-items:center;gap:.6rem;margin:-.55rem -.65rem .5rem;padding:.35rem .65rem;border-radius:.7rem .7rem 0 0;
 background:repeating-linear-gradient(90deg,rgba(255,255,255,.035) 0 1px,transparent 1px 3px),linear-gradient(180deg,#7d8086,#55585d 55%,#45484c);
 box-shadow:inset 0 1px 0 rgba(255,255,255,.4),0 1px 0 #000}
.dmbrand{font-weight:800;letter-spacing:.32em;font-size:.82rem;color:#1a1b1d;text-shadow:0 1px 0 rgba(255,255,255,.35)}
.dmbrand small{font-weight:600;letter-spacing:.18em;font-size:.55rem;margin-left:.5rem;color:#2c2e31}
.dmpre{font-size:.68rem;font-weight:700;letter-spacing:.08em;color:#2c2e31;max-width:12rem;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;margin-right:.4rem}
.dmtop .sp{flex:1}
.dmrow{display:flex;gap:.5rem;flex-wrap:wrap;align-items:stretch;margin-bottom:.5rem}
/* recessed panel sections with small printed labels */
.dmsec{position:relative;background:linear-gradient(180deg,#111214,#16171a);border-radius:.45rem;padding:1.05rem .5rem .45rem;
 box-shadow:inset 0 2px 4px rgba(0,0,0,.75),inset 0 -1px 0 rgba(255,255,255,.05),0 1px 0 rgba(255,255,255,.06)}
.dmsec>h5{position:absolute;left:.55rem;top:.28rem;margin:0;font-size:.55rem;letter-spacing:.2em;color:var(--print);font-weight:700}
.dmsec>h5 em{font-style:normal;color:var(--led);margin-left:.4rem;letter-spacing:.12em}
.dmgrow{flex:1}
.dmknobs{display:flex;flex-wrap:wrap;gap:.15rem .1rem;align-items:flex-start}
/* raised hardware buttons with an LED */
.hb{position:relative;min-width:2.6rem;height:2.4rem;padding:0 .55rem;border:1px solid #050506;border-radius:.32rem;color:#d9d6cd;font-family:inherit;font-weight:700;font-size:.62rem;line-height:1;letter-spacing:.14em;
 background:linear-gradient(180deg,#45484d,#2b2d31 55%,#232528);box-shadow:inset 0 1px 0 rgba(255,255,255,.2),0 .15rem .2rem rgba(0,0,0,.7);cursor:pointer;touch-action:manipulation;user-select:none;-webkit-user-select:none}
.hb:active,.hb.down{transform:translateY(1px);background:linear-gradient(180deg,#26282b,#2f3135);box-shadow:inset 0 .12rem .25rem rgba(0,0,0,.8),0 0 0 rgba(0,0,0,0)}
.hb .led{position:absolute;top:.28rem;right:.3rem;width:.36rem;height:.36rem;border-radius:50%;background:var(--ledlo);box-shadow:inset 0 1px 1px rgba(0,0,0,.6)}
.hb.on .led{background:var(--led);box-shadow:0 0 4px var(--led)}
.hb.rec.on .led{background:var(--red);box-shadow:0 0 4px var(--red)}
.hb.cy.on .led{background:var(--cyan);box-shadow:0 0 4px var(--cyan)}
.hb.wide{min-width:3.6rem}.hb.sm{height:1.9rem;min-width:1.9rem;padding:0 .35rem;font-size:.58rem}
/* OLED */
.oled{background:#030506;border-radius:.3rem;padding:.3rem .5rem;min-width:13rem;font:600 .74rem/1.35 ui-monospace,Menlo,monospace;color:var(--cyan);
 box-shadow:inset 0 2px 5px rgba(0,0,0,.95),0 1px 0 rgba(255,255,255,.07);border:1px solid #000;white-space:pre}
.oled b{color:var(--ice);font-weight:700}.oled i{font-style:normal;color:var(--led)}
.oled select{background:#030506;color:var(--cyan);border:1px solid #1d2a30;border-radius:.2rem;font:inherit;height:1.6rem}
/* pattern buttons */
.dmpats{display:grid;grid-template-columns:repeat(8,2.5rem);gap:.3rem}
.dmpats .hb{min-width:0;padding:0;font-size:.8rem;letter-spacing:0}
.dmpats .hb.sel{outline:2px solid var(--cyan);outline-offset:1px}
.dmpats .hb.has::after{content:'';position:absolute;left:.3rem;top:.3rem;width:.22rem;height:.22rem;border-radius:50%;background:#6b6f76}
.dmchain{display:flex;gap:.25rem;align-items:center;flex-wrap:wrap;margin-top:.35rem;font:600 .66rem ui-monospace,Menlo,monospace;color:var(--print)}
.dmchain span{padding:.1rem .3rem;border-radius:.2rem;background:#090a0b;color:#cfcac0;box-shadow:inset 0 1px 2px rgba(0,0,0,.8)}
.dmchain span.now{color:#120d05;background:var(--led)}
/* sequencer: track rows of illuminated step buttons */
.dmseq{overflow-x:auto}
.dmtrk{display:grid;grid-template-columns:5.2rem 1.9rem 1.9rem minmax(0,1fr) 5.4rem 4.2rem;gap:.35rem;align-items:center;margin:.22rem 0;min-width:44rem}
/* bend: a small, quiet pair at the end of SOUND, set off by a hairline */
.dmbend{display:flex;gap:.05rem;align-items:flex-start;margin-left:.35rem;padding-left:.45rem;border-left:1px solid #26282c}
.dmbend .kcell{width:3.4rem}.dmbend .knob{width:2.15rem;height:2.15rem}.dmbend .klbl{font-size:.5rem;color:#7d8189}.dmbend .kval{font-size:.55rem;min-width:2.3rem}
.dmhdr{display:grid;grid-template-columns:5.2rem 1.9rem 1.9rem minmax(0,1fr) 5.4rem 4.2rem;gap:.35rem;min-width:44rem;font-size:.5rem;letter-spacing:.18em;color:#9a9ea6;font-weight:700;margin-top:.1rem}
.dmhdr span:nth-child(4){display:grid;grid-template-columns:repeat(4,1fr)}
.dmdiv select{width:100%;font-size:.68rem}
.dmname{height:2.4rem;justify-content:flex-start;text-align:left;padding:0 .45rem;font-size:.58rem;display:flex;flex-direction:column;align-items:flex-start;justify-content:center;gap:.08rem}
.dmname small{font-size:.5rem;color:var(--print);letter-spacing:.1em}
.dmname.sel{outline:2px solid var(--cyan);outline-offset:1px}
.dmsteps{display:grid;grid-template-columns:repeat(16,minmax(1.55rem,1fr));gap:.18rem}
.dmsteps .st:nth-child(4n+1){margin-left:.12rem}
.st{position:relative;height:2.4rem;border-radius:.25rem;border:1px solid #050506;cursor:pointer;touch-action:manipulation;
 background:linear-gradient(180deg,#34363b,#232528);box-shadow:inset 0 1px 0 rgba(255,255,255,.14),0 .12rem .18rem rgba(0,0,0,.7)}
.st::before{content:'';position:absolute;left:22%;right:22%;top:.3rem;height:.32rem;border-radius:.16rem;background:#1b1611;box-shadow:inset 0 1px 1px rgba(0,0,0,.7)}
.st.on::before{background:var(--led);box-shadow:0 0 5px rgba(255,178,61,.7)}
.st.acc::before{background:#ff7a2e;box-shadow:0 0 6px rgba(255,110,40,.8)}
.st.ph{background:linear-gradient(180deg,#54575d,#3a3c41)}
.st.ph::before{background:#fff3df;box-shadow:0 0 6px rgba(255,240,210,.8)}
.st.sel{outline:2px solid var(--cyan);outline-offset:0}
.st.off{opacity:.25;pointer-events:none}
.st.mute::before{filter:saturate(.2) brightness(.6)}
.st em{position:absolute;bottom:.22rem;left:0;right:0;text-align:center;font:600 .5rem ui-monospace,Menlo,monospace;color:#8b8f96;font-style:normal}
.st.down{transform:translateY(1px);box-shadow:inset 0 .12rem .25rem rgba(0,0,0,.8)}
.dmlen{display:flex;align-items:center;gap:.15rem}.dmlen .oled{min-width:0;padding:.15rem .3rem;text-align:center;width:1.9rem}
.dmdiv select{width:100%}
/* rubber performance pads */
.dmpads{display:grid;grid-template-columns:repeat(3,5.4rem);gap:.45rem}
.pad{position:relative;aspect-ratio:1/1;border-radius:.55rem;touch-action:none;user-select:none;-webkit-user-select:none;cursor:pointer;
 background:radial-gradient(120% 90% at 50% 0%,#3b3d40 0,#26282a 45%,#1d1e20 100%);border:1px solid #070708;
 box-shadow:inset 0 2px 1px rgba(255,255,255,.12),inset 0 -.35rem .5rem rgba(0,0,0,.5),0 .3rem .35rem rgba(0,0,0,.75),0 .05rem 0 #000}
.pad b{position:absolute;left:.45rem;top:.4rem;font-weight:700;font-size:.62rem;line-height:1;color:#8f939a;letter-spacing:.08em}
.pad span{position:absolute;left:0;right:0;bottom:.45rem;text-align:center;font-weight:700;font-size:.62rem;line-height:1;letter-spacing:.16em;color:#bdb9b0}
.pad i{position:absolute;left:30%;right:30%;top:.45rem;height:.22rem;border-radius:.11rem;background:#2b2015}
.pad.hit i{background:var(--led);box-shadow:0 0 6px var(--led)}
.pad.hit{background:radial-gradient(120% 90% at 50% 0%,#46484b 0,#2c2e30 45%,#202123 100%)}
.pad.down{transform:translateY(2px) scale(.985);box-shadow:inset 0 .2rem .45rem rgba(0,0,0,.7),0 .1rem .1rem rgba(0,0,0,.6)}
.pad.sel{outline:2px solid var(--cyan);outline-offset:2px}
.dmmodels{display:grid;grid-template-columns:repeat(4,1fr);gap:.22rem;margin-bottom:.35rem}
.dmmodels .hb{height:1.9rem;min-width:0;padding:0 .2rem;font-size:.54rem;letter-spacing:.08em}
.dmrat{display:flex;gap:.2rem;margin-top:.3rem}
.dmsteps .st .sfx{position:absolute;right:.22rem;top:.62rem;width:.22rem;height:.22rem;border-radius:50%;background:var(--cyan)}
.dmsmp{display:flex;flex-wrap:wrap;gap:.3rem .4rem;align-items:center;margin:.3rem 0}.dmsmp .hb{flex-shrink:0;white-space:nowrap;min-width:5.6rem}.dmsmp .dmnote{margin:0;flex:1 1 12rem;min-width:0;font-size:.62rem}.dmrat .hb{min-width:2.2rem}
.dmnote{font-size:.6rem;color:var(--print);margin-top:.35rem;max-width:17.2rem;line-height:1.35}
.dmrat .klbl{font-size:.58rem;letter-spacing:.14em;color:#9a9ea6;align-self:center;margin-right:.2rem}
@media (max-width:700px){.dmpads{grid-template-columns:repeat(3,1fr)}.oled{min-width:0}.dmpats{grid-template-columns:repeat(8,1fr)}}`;
  const st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
})();
function drumModal() { let m = $('#drumModal'); if (!m) { m = el('div', 'modal codelab'); m.id = 'drumModal'; m.appendChild(el('div', 'sheet')); document.body.appendChild(m); } return m; }
function drumsOpen() { const m = $('#drumModal'); return !!(m && m.classList.contains('open')); }
function openDrums() { drumModal().classList.add('open'); renderDrums(); }
function closeDrums() { const m = $('#drumModal'); if (m) m.classList.remove('open'); DRM.els = null; }
function toggleDrums() { if (drumsOpen()) closeDrums(); else openDrums(); }

function hbtn(label, cls, onclick, led) {
  const b = el('button', 'hb' + (cls ? ' ' + cls : ''), label); if (led) b.appendChild(el('i', 'led'));
  b.onclick = onclick; return b;
}
function sec(title, extra) { const s = el('div', 'dmsec'); const h = el('h5', null, title); if (extra) h.appendChild(el('em', null, extra)); s.appendChild(h); return s; }
function dKnob(host, key, label, o = {}) {
  const q = DRUM_PARAMS[DP_ID[key]];
  return slider(host, Object.assign({ knob: true, label: label || q[1], min: 0, max: 1, def: drumNorm(q, q[6]), path: 'drums:' + key,
    bipolar: q[4] < 0 && q[5] > 0, center: q[4] < 0 && q[5] > 0 ? drumNorm(q, 0) : undefined, get: () => drumNorm(q, drumVal(key)), set: t => { drumSet(key, drumDenorm(q, t), true); paintOled(); },
    fmt: t => drumFmt(q, drumDenorm(q, t)), step: q[3] === 'int' ? 1 / (q[5] - q[4]) : undefined }, o));
}
/** The model's short name — or, when the track plays an imported sample, the sample's name. */
function drumTrackName(t) {
  const sn = typeof drumSampleName === 'function' ? drumSampleName(t) : null;
  if (sn) return sn.toUpperCase().slice(0, 10);
  return DRUM_SHORT[Math.round(drumVal(`t${t + 1}.model`))] || 'T' + (t + 1);
}

function renderDrums() {
  const m = drumModal(); if (!m.classList.contains('open')) return;
  const sh = m.querySelector('.sheet'); sh.innerHTML = '';
  const d = drumState(), pat = d.pats[d.sel];
  const root = el('div', 'dm'); sh.appendChild(root);
  DRM.els = { steps: [], pads: [], names: [], pats: [], lastStep: new Array(6).fill(-2), lastHit: new Array(6).fill(false), lastPat: -1 };
  // ---- top strip
  const top = el('div', 'dmtop');
  top.appendChild(el('span', 'dmbrand', DRUM_NAME.toUpperCase())); top.lastChild.appendChild(el('small', null, '6-TRACK DRUM SYNTH'));
  top.appendChild(el('span', 'sp'));
  if (d.preset) top.appendChild(el('span', 'dmpre', d.preset));
  const pw = hbtn(d.on ? 'ON' : 'OFF', 'sm' + (d.on ? ' on' : ''), () => drumsSetOn(!d.on), true); pw.setAttribute('aria-pressed', d.on); top.appendChild(pw);
  const pre = hbtn('PRESETS', 'sm', () => openPresets('drums')); pre.title = 'Factory kits with grooves and your own (saved with the set); export and import';
  top.appendChild(pre);
  const exp = hbtn(m.classList.contains('expanded') ? 'DOCK' : 'EXPAND', 'sm', () => { m.classList.toggle('expanded'); renderDrums(); });
  top.append(exp, hbtn('CLOSE', 'sm', closeDrums));
  root.appendChild(top);
  // ---- transport · display · pattern · master
  const r1 = el('div', 'dmrow');
  const tr = sec('TRANSPORT'); const trb = el('div', 'dmknobs'); trb.style.gap = '.3rem';
  const play = hbtn('PLAY', 'wide', () => { if (!d.on) { drumsSetOn(true).then(() => drumPost(['z', 1])); return; } drumPost(['z', 1]); }, true);
  const stop = hbtn('STOP', 'wide', () => drumPost(['z', 0]));
  const rec = hbtn('REC', 'wide rec' + (DRM.armedRec ? ' on' : ''), () => { DRM.armedRec = !DRM.armedRec; rec.classList.toggle('on', DRM.armedRec); drumPost(['r', DRM.armedRec ? 1 : 0]); }, true);
  play.title = 'Starts on the next beat, in time with the set'; rec.title = 'While playing, pad hits and MIDI notes are written into the pattern (to the nearest step)';
  trb.append(play, stop, rec); tr.appendChild(trb); DRM.els.play = play;
  const disp = sec('DISPLAY'); const ol = el('div', 'oled'); disp.appendChild(ol); DRM.els.oled = ol;
  const pt = sec('PATTERN', d.chainOn ? 'CHAIN' : 'LOOP');
  const pg = el('div', 'dmpats');
  for (let p = 0; p < 8; p++) {
    const b = hbtn(String(p + 1), (p === d.sel ? 'sel' : '') + (drumPatHas(p) ? ' has' : ''), () => { d.sel = p; drumPost(['y', p]); dirty(); renderDrums(); }, true);
    b.setAttribute('aria-label', 'Pattern ' + (p + 1)); pg.appendChild(b); DRM.els.pats.push(b);
  }
  pt.appendChild(pg);
  const cr = el('div', 'dmchain');
  cr.appendChild(hbtn('CHAIN', 'sm cy' + (d.chainOn ? ' on' : ''), () => { d.chainOn = !d.chainOn; drumPushChain(); dirty(); renderDrums(); }, true));
  cr.appendChild(hbtn('+ ' + (d.sel + 1), 'sm', () => { if (d.chain.length < 16) { d.chain.push(d.sel); drumPushChain(); dirty(); renderDrums(); } }));
  cr.appendChild(hbtn('⌫', 'sm', () => { d.chain.pop(); drumPushChain(); dirty(); renderDrums(); }));
  const chainSpans = d.chain.map(p => { const s = el('span', null, String(p + 1)); cr.appendChild(s); return s; });
  if (!d.chain.length) cr.appendChild(el('span', null, 'no chain — tap + to add the selected pattern'));
  DRM.els.chain = chainSpans; pt.appendChild(cr);
  const bars = el('div', 'dmchain'); bars.appendChild(document.createTextNode('BARS'));
  [1, 2, 4].forEach(n => bars.appendChild(hbtn(String(n), 'sm' + (pat.bars === n ? ' on' : ''), () => { pat.bars = n; drumPushPattern(d.sel); dirty(); renderDrums(); }, true)));
  bars.appendChild(hbtn('COPY', 'sm', () => { DRM.clip = JSON.parse(JSON.stringify(pat)); toast('Pattern ' + (d.sel + 1) + ' copied'); }));
  bars.appendChild(hbtn('PASTE', 'sm', () => { if (!DRM.clip) return; d.pats[d.sel] = JSON.parse(JSON.stringify(DRM.clip)); drumPushPattern(d.sel); dirty(); renderDrums(); }));
  bars.appendChild(hbtn('CLEAR', 'sm', () => { d.pats[d.sel] = drumEmptyPattern(); drumPushPattern(d.sel); dirty(); renderDrums(); }));
  pt.appendChild(bars);
  const ms = sec('MASTER'); const mk = el('div', 'dmknobs');
  dKnob(mk, 'dr.swing', 'Swing'); dKnob(mk, 'dr.warmth', 'Warmth'); dKnob(mk, 'dr.level', 'Level'); ms.appendChild(mk);
  r1.append(tr, disp, pt, ms); root.appendChild(r1);
  // ---- sequencer
  const sq = sec('SEQUENCER', 'PATTERN ' + (d.sel + 1)); sq.classList.add('dmseq');
  const edit = hbtn('EDIT', 'sm cy' + (DRM.edit ? ' on' : ''), () => { DRM.edit = !DRM.edit; edit.classList.toggle('on', DRM.edit); }, true);
  edit.title = 'On: tapping a step selects it for editing instead of switching it on or off (or hold a step)';
  edit.style.cssText = 'position:absolute;right:.5rem;top:.2rem;height:1.5rem'; sq.appendChild(edit);
  const hdr = el('div', 'dmhdr'); ['TRACK', 'M', 'S', null, 'LENGTH', 'DIV'].forEach(x => {
    if (x) { hdr.appendChild(el('span', null, x)); return; } const g = el('span'); ['1', '5', '9', '13'].forEach(n => g.appendChild(el('span', null, n))); hdr.appendChild(g); });
  sq.appendChild(hdr);
  for (let t = 0; t < 6; t++) {
    const row = el('div', 'dmtrk'), tk = pat.tr[t];
    const nm = hbtn('', 'dmname' + (t === DRM.trk ? ' sel' : ''), () => { if (nm.dataset.lp) { delete nm.dataset.lp; return; } DRM.trk = t; renderDrums(); }, true);
    drumLongPress(nm, t); nm.title = 'Touch and hold (or right-click) to import a WAV or FLAC sample';
    nm.innerHTML = ''; nm.appendChild(document.createTextNode(drumTrackName(t))); nm.appendChild(el('small', null, 'TRACK ' + (t + 1))); nm.appendChild(el('i', 'led'));
    DRM.els.names.push(nm);
    const mu = hbtn('M', 'sm' + (drumVal(`t${t + 1}.mute`) ? ' on' : ''), () => { drumSet(`t${t + 1}.mute`, drumVal(`t${t + 1}.mute`) ? 0 : 1); renderDrums(); }, true);
    const so = hbtn('S', 'sm cy' + (drumVal(`t${t + 1}.solo`) ? ' on' : ''), () => { drumSet(`t${t + 1}.solo`, drumVal(`t${t + 1}.solo`) ? 0 : 1); renderDrums(); }, true);
    mu.setAttribute('aria-label', 'Mute track ' + (t + 1)); so.setAttribute('aria-label', 'Solo track ' + (t + 1));
    const steps = el('div', 'dmsteps'); DRM.els.steps.push([]);
    for (let s = 0; s < 16; s++) { const b = el('button', 'st'); b.setAttribute('aria-label', `Track ${t + 1} step ${s + 1}`); stepEvents(b, t, s); steps.appendChild(b); DRM.els.steps[t].push(b); }
    const ln = el('div', 'dmlen'); const lv = el('div', 'oled', String(tk.len).padStart(2, '0'));
    ln.append(hbtn('−', 'sm', () => { tk.len = Math.max(1, tk.len - 1); drumPushPattern(d.sel); dirty(); renderDrums(); }), lv,
      hbtn('+', 'sm', () => { tk.len = Math.min(16, tk.len + 1); drumPushPattern(d.sel); dirty(); renderDrums(); }));
    ln.title = 'Track length: 1–16 steps';
    const dv = el('div', 'dmdiv'); const sel = el('select'); sel.setAttribute('aria-label', `Track ${t + 1} timing division`);
    DRUM_DIVS.forEach((n, i) => { const o = new Option(n, i); if (i === tk.div) o.selected = true; sel.appendChild(o); });
    sel.onchange = () => { tk.div = +sel.value; drumPushPattern(d.sel); dirty(); };
    const dvw = el('div', 'oled'); dvw.style.padding = '.1rem'; dvw.appendChild(sel); dv.appendChild(dvw);
    row.append(nm, mu, so, steps, ln, dv);
    sq.appendChild(row);
  }
  root.appendChild(sq);
  // ---- performance pads · sound · step · effects
  const r3 = el('div', 'dmrow');
  const pf = sec('PERFORMANCE'); const pads = el('div', 'dmpads');
  for (let t = 0; t < 6; t++) {
    const p = el('div', 'pad' + (t === DRM.trk ? ' sel' : '')); p.append(el('b', null, String(t + 1)), el('i'), el('span', null, drumTrackName(t)));
    p.setAttribute('role', 'button'); p.setAttribute('aria-label', `Pad ${t + 1}, ${drumTrackName(t)}`); p.tabIndex = 0;
    p.addEventListener('pointerdown', e => {
      e.preventDefault(); audioEnsure();
      const r = p.getBoundingClientRect(), vel = 50 + 77 * clamp(1 - (e.clientY - r.top) / r.height, 0, 1);   // higher on the pad = harder
      drumHit(t, vel); p.classList.add('down');
      if (DRM.trk !== t) { DRM.trk = t; renderDrumSound(); DRM.els.pads.forEach((x, i) => x.classList.toggle('sel', i === t)); DRM.els.names.forEach((x, i) => x.classList.toggle('sel', i === t)); }
    });
    const up = () => p.classList.remove('down'); p.addEventListener('pointerup', up); p.addEventListener('pointercancel', up); p.addEventListener('pointerleave', up);
    p.addEventListener('keydown', e => { if (e.key === ' ' || e.key === 'Enter') { drumHit(t, 100); e.preventDefault(); } });
    drumLongPress(p, t);
    pads.appendChild(p); DRM.els.pads.push(p);
  }
  pf.appendChild(pads);
  pf.appendChild(el('div', 'dmnote', 'Higher on a pad plays harder. With REC lit and the pattern playing, hits are written to the nearest step. MIDI notes on channel ' + (Math.round(drumVal('dr.ch')) || 'any') + ' (36, 38, 42, 46, 39, 45) play the pads too.'));
  const sd = sec('SOUND'); sd.classList.add('dmgrow'); DRM.els.sound = sd;
  const stp = sec('STEP'); DRM.els.stepSec = stp;
  const fx = sec('EFFECTS'); const fk = el('div', 'dmknobs');
  const dd = el('div', 'kcell'); dd.appendChild(el('span', 'klbl', 'Delay')); const dsel = el('select'); dsel.setAttribute('aria-label', 'Delay time');
  DRUM_DIVS.forEach((n, i) => { const o = new Option(n, i); if (i === Math.round(drumVal('dr.dlydiv'))) o.selected = true; dsel.appendChild(o); });
  dsel.onchange = () => drumSet('dr.dlydiv', +dsel.value); const dol = el('div', 'oled'); dol.style.cssText = 'min-width:0;padding:.1rem'; dol.appendChild(dsel); dd.appendChild(dol); fk.appendChild(dd);
  dKnob(fk, 'dr.dlyfb', 'Feedback'); dKnob(fk, 'dr.dlytone', 'D.Tone'); dKnob(fk, 'dr.revsize', 'Rev Size'); dKnob(fk, 'dr.revdamp', 'Damping');
  fx.appendChild(fk);
  const sw = el('div', 'dmchain');
  sw.appendChild(hbtn('PING-PONG', 'sm' + (drumVal('dr.dlypp') ? ' on' : ''), () => { drumSet('dr.dlypp', drumVal('dr.dlypp') ? 0 : 1); renderDrums(); }, true));
  sw.appendChild(hbtn('HAT CHOKE', 'sm' + (drumVal('dr.choke') ? ' on' : ''), () => { drumSet('dr.choke', drumVal('dr.choke') ? 0 : 1); renderDrums(); }, true));
  const chs = el('select'); chs.setAttribute('aria-label', 'Drum MIDI channel'); for (let c = 0; c <= 16; c++) { const o = new Option(c ? 'MIDI CH ' + c : 'MIDI ANY', c); if (c === Math.round(drumVal('dr.ch'))) o.selected = true; chs.appendChild(o); }
  chs.onchange = () => { drumSet('dr.ch', +chs.value); }; const cho = el('div', 'oled'); cho.style.cssText = 'min-width:0;padding:.1rem'; cho.appendChild(chs); sw.appendChild(cho);
  fx.appendChild(sw);
  r3.append(pf, sd, stp, fx); root.appendChild(r3);
  renderDrumSound(); renderDrumStep();
  for (let t = 0; t < 6; t++) for (let s = 0; s < 16; s++) paintStep(t, s);
  paintOled(); if (DRM.tel) paintDrumLive(DRM.tel);
}
function drumPatHas(p) { return drumState().pats[p].tr.some(tr => tr.s.some(Boolean)); }
function renderDrumSound() {
  const sd = DRM.els && DRM.els.sound; if (!sd) return;
  const t = DRM.trk, k = `t${t + 1}`;
  sd.innerHTML = ''; const h = el('h5', null, 'SOUND'); h.appendChild(el('em', null, `TRACK ${t + 1} · ${drumTrackName(t)}`)); sd.appendChild(h);
  const mg = el('div', 'dmmodels');
  const sampled = !!drumSampleName(t);
  DRUM_MODELS.forEach((n, i) => mg.appendChild(hbtn(DRUM_SHORT[i], 'sm' + (!sampled && Math.round(drumVal(k + '.model')) === i ? ' on' : ''), () => { if (sampled) drumRemoveSample(t); drumSet(k + '.model', i); renderDrums(); }, true)));
  sd.appendChild(mg);
  const sr = el('div', 'dmsmp');
  const sb = hbtn(sampled ? 'SAMPLE ✓' : 'SAMPLE…', 'sm' + (sampled ? ' on' : ''), () => drumSampleMenu(t, sb), true); sb.title = 'Import a WAV or FLAC sample for this track (or touch and hold the track name)';
  sr.appendChild(sb);
  if (sampled) sr.appendChild(el('span', 'dmnote', 'Tune, decay (full = play to the end), tone (low-pass), level, pan, crush and sends shape the sample.'));
  sd.appendChild(sr);
  const kn = el('div', 'dmknobs');
  [['tune', 'Tune'], ['decay', 'Decay'], ['tone', 'Tone'], ['snap', 'Snap'], ['level', 'Level'], ['pan', 'Pan'], ['bits', 'Bits'], ['rate', 'Rate'], ['dly', 'Delay'], ['rev', 'Reverb']]
    .forEach(([x, n]) => dKnob(kn, `${k}.${x}`, n));
  const bd = el('div', 'dmbend'); bd.title = 'Bend: pitch up or down an octave. Bend rate 0 Hz holds it; above that the pitch swings ± the bend at that rate, restarting on each hit.';
  dKnob(bd, `${k}.bend`, 'Bend'); dKnob(bd, `${k}.brate`, 'Bend rate'); kn.appendChild(bd);
  sd.appendChild(kn);
}
function drumStepData(t, s) { const d = drumState(); return d.pats[d.sel].tr[t].s[s]; }
function renderDrumStep() {
  const sp = DRM.els && DRM.els.stepSec; if (!sp) return;
  sp.innerHTML = ''; const t = DRM.trk, s = DRM.step;
  const h = el('h5', null, 'STEP'); h.appendChild(el('em', null, s >= 0 ? `T${t + 1} · ${String(s + 1).padStart(2, '0')}` : '—')); sp.appendChild(h);
  if (s < 0) { sp.appendChild(el('div', 'dmnote', 'Hold a step (or turn EDIT on and tap one) to set its velocity, pan, pitch, ratchet, crush, delay, reverb and chance.')); return; }
  const d = drumState(), pat = d.pats[d.sel];
  const cur = () => pat.tr[t].s[s];
  const ensure = () => { if (!pat.tr[t].s[s]) pat.tr[t].s[s] = [.8, 0, 0, 1]; return pat.tr[t].s[s]; };
  const push = () => { drumPost(drumStepMsg(d.sel, t, s, cur())); paintStep(t, s); };
  const fxSet = (i, v) => { drumStepFull(ensure())[i] = v; push(); };
  const kn = el('div', 'dmknobs');
  slider(kn, { knob: true, label: 'Velocity', min: 0, max: 1, def: .8, get: () => (cur() ? cur()[0] : .8), set: v => { ensure()[0] = v; push(); }, fmt: v => Math.round(v * 127) + '' });
  slider(kn, { knob: true, label: 'Pan', min: -1, max: 1, def: 0, get: () => (cur() ? cur()[1] : 0), set: v => { ensure()[1] = Math.abs(v) < .03 ? 0 : v; push(); }, fmt: v => Math.abs(v) < .03 ? 'C' : (v < 0 ? 'L' : 'R') + Math.round(Math.abs(v) * 100) });
  slider(kn, { knob: true, label: 'Pitch', min: -12, max: 12, def: 0, step: 1, get: () => (cur() ? cur()[2] : 0), set: v => { ensure()[2] = Math.round(v); push(); }, fmt: v => (v > 0 ? '+' : '') + Math.round(v) + ' st' });
  sp.appendChild(kn);
  // the step's own effects and its chance of playing
  const kf = el('div', 'dmknobs');
  slider(kf, { knob: true, label: 'Crush', min: 0, max: 1, def: 0, get: () => drumStepVal(cur(), 4), set: v => fxSet(4, v < .02 ? 0 : v), fmt: v => v <= 0 ? 'OFF' : (16 - Math.round(v * 14)) + ' bit' });
  slider(kf, { knob: true, label: 'Delay', min: 0, max: 1, def: 0, get: () => drumStepVal(cur(), 5), set: v => fxSet(5, v < .01 ? 0 : v), fmt: v => Math.round(v * 100) + '' });
  slider(kf, { knob: true, label: 'Reverb', min: 0, max: 1, def: 0, get: () => drumStepVal(cur(), 6), set: v => fxSet(6, v < .01 ? 0 : v), fmt: v => Math.round(v * 100) + '' });
  slider(kf, { knob: true, label: 'Chance', min: 0, max: 1, def: 1, get: () => drumStepVal(cur(), 7), set: v => fxSet(7, v > .99 ? 1 : v), fmt: v => Math.round(v * 100) + '%' });
  sp.appendChild(kf);
  const rt = el('div', 'dmrat'); rt.appendChild(el('span', 'klbl', 'RATCHET'));
  [1, 2, 3, 4].forEach(n => rt.appendChild(hbtn('×' + n, 'sm' + ((cur() ? cur()[3] : 1) === n ? ' on' : ''), () => { ensure()[3] = n; push(); dirty(); renderDrumStep(); }, true)));
  sp.appendChild(rt);
  sp.appendChild(hbtn(cur() ? 'STEP ON' : 'STEP OFF', 'sm' + (cur() ? ' on' : ''), () => { pat.tr[t].s[s] = cur() ? null : [.8, 0, 0, 1]; push(); dirty(); renderDrumStep(); }, true));
}
function stepEvents(b, t, s) {
  let timer = null, held = false;
  b.addEventListener('pointerdown', e => {
    e.preventDefault(); audioEnsure(); b.classList.add('down'); held = false;
    timer = setTimeout(() => { held = true; selectStep(t, s); }, 380);   // hold: select for editing (one-shot, cleared on release)
  });
  const end = toggle => { clearTimeout(timer); b.classList.remove('down'); if (!toggle || held) return;
    if (DRM.edit) { selectStep(t, s); return; }
    const d = drumState(), tr = d.pats[d.sel].tr[t];
    tr.s[s] = tr.s[s] ? null : [.8, 0, 0, 1];
    const v = tr.s[s]; drumPost(drumStepMsg(d.sel, t, s, v)); dirty();
    if (v) selectStep(t, s, true); else paintStep(t, s);
  };
  b.addEventListener('pointerup', () => end(true)); b.addEventListener('pointercancel', () => end(false)); b.addEventListener('pointerleave', () => end(false));
  b.addEventListener('keydown', e => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); end(true); } });
}
function selectStep(t, s, quiet) {
  const prevT = DRM.trk, prevS = DRM.step; DRM.step = s;
  if (prevT !== t) { DRM.trk = t; renderDrums(); return; }
  if (prevS >= 0) paintStep(prevT, prevS); paintStep(t, s); renderDrumStep();
  if (!quiet) toast(`Editing track ${t + 1}, step ${s + 1}`);
}
function paintStep(t, s) {
  const b = DRM.els && DRM.els.steps[t] && DRM.els.steps[t][s]; if (!b) return;
  const d = drumState(), tr = d.pats[d.sel].tr[t], v = tr.s[s];
  b.classList.toggle('on', !!v); b.classList.toggle('acc', !!v && v[0] >= .9);
  b.classList.toggle('off', s >= tr.len); b.classList.toggle('sel', t === DRM.trk && s === DRM.step);
  b.classList.toggle('mute', !!drumVal(`t${t + 1}.mute`));
  const pr = drumStepVal(v, 7), fx = v && (drumStepVal(v, 4) > 0 || drumStepVal(v, 5) > 0 || drumStepVal(v, 6) > 0);
  const mark = v ? (v[3] > 1 ? '×' + v[3] : '') + (v[2] ? (v[2] > 0 ? '+' : '') + v[2] : '') + (pr < 1 ? Math.round(pr * 100) + '%' : '') : '';
  const key = mark + (fx ? '•' : '');
  if (b.dataset.m !== key) { b.dataset.m = key; b.innerHTML = (mark ? `<em>${mark}</em>` : '') + (fx ? '<i class="sfx"></i>' : ''); }
}
function paintOled() {
  const o = DRM.els && DRM.els.oled; if (!o) return;
  const d = drumState(), tel = DRM.tel, playing = tel && tel[0] === 1, waiting = tel && tel[0] === .5;
  const cur = tel ? Math.round(tel[1]) : d.sel;
  const st = playing ? Math.max(0, tel[4 + DRM.trk]) + 1 : 0, len = d.pats[d.sel].tr[DRM.trk].len;
  const line1 = `${playing ? '▶' : waiting ? '…' : '■'} PAT <b>${String(cur + 1).padStart(2, '0')}</b>  ${d.chainOn && d.chain.length ? `CHAIN ${(tel ? Math.round(tel[2]) : 0) + 1}/${d.chain.length}` : 'LOOP'}`;
  const line2 = `<i>${(S.bpm || 120).toFixed(1)}</i> BPM   STEP ${String(st).padStart(2, '0')}/${String(len).padStart(2, '0')}`;
  const line3 = `T${DRM.trk + 1} ${drumTrackName(DRM.trk).padEnd(6)} ${DRM.armedRec ? '<i>● REC</i>' : ''}${d.on ? '' : '  OFF'}`;
  const html = line1 + '\n' + line2 + '\n' + line3;
  if (o.dataset.h !== html) { o.dataset.h = html; o.innerHTML = html; }
}
function drumFlashPad(t) { const p = DRM.els && DRM.els.pads[t]; if (p) p.classList.add('hit'); }
function paintDrumLive(tel) {
  const E = DRM.els; if (!E) return;
  const playing = tel[0] === 1;
  E.play.classList.toggle('on', tel[0] > 0);
  for (let t = 0; t < 6; t++) {
    const s = playing ? tel[4 + t] : -1;
    if (s !== E.lastStep[t]) { const old = E.lastStep[t]; if (old >= 0 && E.steps[t][old]) E.steps[t][old].classList.remove('ph'); if (s >= 0 && E.steps[t][s]) E.steps[t][s].classList.add('ph'); E.lastStep[t] = s; }
    const hit = tel[4 + 12 + t] > .08;
    if (hit !== E.lastHit[t]) { E.lastHit[t] = hit; E.pads[t].classList.toggle('hit', hit); E.names[t].classList.toggle('on', hit); }
  }
  const cp = Math.round(tel[1]);
  if (cp !== E.lastPat) { E.lastPat = cp; E.pats.forEach((b, i) => b.classList.toggle('on', playing && i === cp)); }
  if (E.chain.length) { const ci = Math.round(tel[2]); E.chain.forEach((sp, i) => sp.classList.toggle('now', playing && drumState().chainOn && i === ci)); }
  paintOled();
}
