/* ============================================================ VISUAL LINK — Vektur Spectra ↔ visuals (web build)
   1 · The synth's live signals (envelopes, LFOs, note, velocity, keys held, note-on / note-off pulses, cutoff,
       resonance, morph, its own output level, voices, XY pad, macros) become modulation sources everywhere the
       app already takes them: every parameter's ~ button (while the synth is on) and the Visual Link routes.
   2 · Two new analysis features for ALL audio: spectral centroid (brightness) and spectral flux (change).
   3 · Visual Link routes: signal → visual target → amount. A target is a kind of control (scale, rotation, colour…)
       matched by name on every playing generator and effect, or a master control. Offsets are added per frame in
       effVal (never saved into the clips), so turning a route off leaves the set exactly as it was. */
const VL = { sig: {}, ons: -1, offs: -1, onPulse: 0, offPulse: 0, off: {}, active: false, prevSpec: new Float32Array(64), centroid: 0, flux: 0 };
// synth signals: key, label, short label for the ~ button
const VL_SYN = [['aenv', 'Amp envelope', 'AENV'], ['fenv', 'Filter envelope', 'FENV'], ['menv', 'Mod envelope', 'MENV'],
  ['lfo1', 'LFO 1', 'SLFO1'], ['lfo2', 'LFO 2', 'SLFO2'], ['lfo3', 'LFO 3', 'SLFO3'], ['note', 'Note pitch', 'NOTE'], ['vel', 'Velocity', 'VEL'],
  ['gate', 'Keys held', 'GATE'], ['on', 'Note-on pulse', 'N.ON'], ['off', 'Note-off pulse', 'N.OFF'], ['cutoff', 'Filter cutoff', 'CUT'],
  ['res', 'Resonance', 'RES'], ['morph', 'Osc morph', 'MRPH'], ['level', 'Synth level', 'SLVL'], ['voices', 'Voices', 'VOX'],
  ['x', 'XY pad X', 'XY.X'], ['y', 'XY pad Y', 'XY.Y'], ['ax', 'Morph pad X', 'MP.X'], ['ay', 'Morph pad Y', 'MP.Y'], ['m1', 'Macro Morph', 'MORPH'], ['m2', 'Macro Space', 'SPACE'], ['m3', 'Macro Energy', 'ENRGY'], ['m4', 'Macro Movement', 'MOVE']];
// Vektur Pulse: each drum track's envelope (a pulse on every hit) and the kit's level — signals while the drums are on
const VL_DRM = [['k1', 'Drum track 1', 'DR1'], ['k2', 'Drum track 2', 'DR2'], ['k3', 'Drum track 3', 'DR3'], ['k4', 'Drum track 4', 'DR4'],
  ['k5', 'Drum track 5', 'DR5'], ['k6', 'Drum track 6', 'DR6'], ['kl', 'Drum kit level', 'DRLV']];
const VL_AUD = [['low', 'Bass'], ['mid', 'Mid'], ['high', 'High'], ['level', 'Audio level'], ['beat', 'Beat'], ['onset', 'Transient'],
  ['centroid', 'Brightness (centroid)'], ['flux', 'Change (flux)'], ['pitch', 'Pitch (tracked)']];
// visual targets: key, label, parameter names it moves (lower case, exact) — or a master control
const VL_TARGETS = [['scale', 'Scale / size', ['scale', 'size', 'zoom', 'radius']],
  ['rotate', 'Rotation', ['spin', 'turn', 'angle', 'twist', 'auto spin', 'roll', 'yaw', 'swirl']],
  ['complex', 'Complexity', ['density', 'count', 'rings', 'layers', 'detail', 'lines', 'sides', 'segments', 'arms', 'symmetry', 'bands', 'cells', 'rows', 'grid', 'bars', 'rays', 'waves']],
  ['colour', 'Colour (hue)', ['hue', 'colour', 'pattern hue', 'tip hue', 'tint']],
  ['glow', 'Glow / impact', ['glow', 'intensity', 'light', 'lights', 'flash', 'strength', 'eye glow']],
  ['distort', 'Distortion', ['warp', 'wobble', 'amount', 'distortion', 'glitch', 'drift', 'bumps']],
  ['particles', 'Particle density', ['stars', 'count', 'density', 'orbs', 'sources', 'spread', 'trail']],
  ['camera', 'Camera movement', ['tilt', 'cam height', 'camera', 'orbit', 'pitch', 'yaw', 'fov', 'depth', 'sway']],
  ['ypos', 'Vertical position', ['y', 'height', 'cam height']],
  ['morph', 'Visual morph', ['morph', 'shape', 'auto morph', 'effect']],
  ['speed', 'Animation speed', ['speed']],
  ['thick', 'Line thickness', ['thickness', 'line', 'width', 'edges']],
  ['m.hue', 'Master hue shift', null], ['m.sat', 'Master saturation', null], ['m.bright', 'Master brightness', null], ['m.xf', 'Crossfader', null], ['m.speed', 'Master speed', null]];
const VL_BY_NAME = {}; VL_TARGETS.forEach(([k, , names]) => (names || []).forEach(n => { (VL_BY_NAME[n] = VL_BY_NAME[n] || []).push(k); }));
const VL_STARTER = [['aud:low', 'scale', .25], ['aud:onset', 'glow', .5], ['syn:cutoff', 'colour', .25], ['syn:res', 'complex', .4],
  ['aud:high', 'particles', .4], ['syn:note', 'ypos', .4], ['syn:lfo1', 'camera', .3], ['syn:aenv', 'morph', .5]];

function vlLinks() { const s = synthState(); if (!Array.isArray(s.links)) s.links = []; while (s.links.length < 8) s.links.push({ src: '', dst: '', amt: .5 }); return s.links; }
/** Value 0…1 of 'syn:<key>' or 'aud:<key>'. */
function vlSignal(k) {
  if (k.startsWith('syn:')) return VL.sig[k.slice(4)] || 0;
  if (k.startsWith('aud:')) { const a = k.slice(4); return a === 'onset' ? A.onset : a === 'centroid' ? VL.centroid : a === 'flux' ? VL.flux : modVal(a); }
  return 0;
}
// spectral centroid and flux from the 64 log bands (same formula as the iPad app)
function vlSpectral(dt) {
  let sum = 0, wsum = 0, fl = 0;
  for (let i = 0; i < 64; i++) { const s = A.spec[i] / 255; sum += s; wsum += i * s; fl += Math.max(0, s - VL.prevSpec[i]); VL.prevSpec[i] = s; }
  const c = sum > 0.02 ? wsum / sum / 63 : 0, f = Math.min(1, fl / 64 * 10);
  const env = (cur, t) => t > cur ? cur + (t - cur) * Math.min(1, dt * 30) : cur + (t - cur) * Math.min(1, dt * 6);
  VL.centroid = env(VL.centroid, c); VL.flux = env(VL.flux, f);
}
// once per frame: synth signals (with pulses), then route offsets per target
function vlinkTick(dt) {
  const t = SYN.tel, on = !!(S.synth && S.synth.on && t);
  const sg = VL.sig;
  const keys = ['aenv', 'fenv', 'menv', 'lfo1', 'lfo2', 'lfo3', 'note', 'vel', 'gate'];
  keys.forEach((k, i) => { sg[k] = on ? t[i] : 0; });
  // decay first, so a new pulse shows at full on its own frame. The step per frame is capped (as if ≥ 20 fps), so at a
  // low frame rate a pulse still lasts several frames instead of vanishing after one.
  const pk = Math.pow(.001, Math.min(dt, .05) / .35); VL.onPulse *= pk; VL.offPulse *= pk;
  if (on) {
    if (VL.ons >= 0 && t[9] > VL.ons) VL.onPulse = 1; if (VL.offs >= 0 && t[10] > VL.offs) VL.offPulse = 1;
    VL.ons = t[9]; VL.offs = t[10];
    sg.cutoff = t[11]; sg.res = t[12]; sg.morph = t[13]; sg.level = t[14]; sg.voices = t[15];
  } else { sg.cutoff = sg.res = sg.morph = sg.level = sg.voices = 0; }
  sg.on = VL.onPulse; sg.off = VL.offPulse;
  if (S.synth) { sg.x = synthVal('xy.x'); sg.y = synthVal('xy.y'); sg.ax = synthVal('abcd.x'); sg.ay = synthVal('abcd.y'); for (let i = 1; i <= 4; i++) sg['m' + i] = synthVal(`mac${i}.val`); }
  const dt2 = S.drums && S.drums.on ? SYN.dtel : null;
  for (let i = 0; i < 6; i++) sg['k' + (i + 1)] = dt2 ? dt2[16 + i] : 0;
  sg.kl = dt2 ? dt2[3] : 0;
  const off = VL.off; for (const k in off) off[k] = 0;
  let any = false;
  if (S.synth && Array.isArray(S.synth.links)) S.synth.links.forEach(l => { if (!l || !l.src || !l.dst) return; off[l.dst] = (off[l.dst] || 0) + l.amt * vlSignal(l.src); any = true; });
  VL.active = any;
}
/** Offset (fraction of the range) the visual link adds to a parameter of this name. */
function vlinkOffset(name) {
  const cls = VL_BY_NAME[name.toLowerCase()]; if (!cls) return 0;
  let o = 0; for (const c of cls) o += VL.off[c] || 0; return o;
}
function vlMaster(k) { return VL.active ? (VL.off[k] || 0) : 0; }

/* ---------------------------------------------------------------- Visual link tab (synth panel) */
function vlSourceOptions(sel) {
  const g1 = el('optgroup'); g1.label = 'Synth'; VL_SYN.forEach(([k, n]) => g1.appendChild(new Option(n, 'syn:' + k)));
  const gd = el('optgroup'); gd.label = 'Drums'; VL_DRM.forEach(([k, n]) => gd.appendChild(new Option(n, 'syn:' + k)));
  const g2 = el('optgroup'); g2.label = 'Audio (any input)'; VL_AUD.forEach(([k, n]) => g2.appendChild(new Option(n, 'aud:' + k)));
  sel.appendChild(new Option('— off —', '')); sel.append(g1, gd, g2);
}
function vlRoutesCard() {
  const card = cardShell('Visual routes', true);
  card.appendChild(el('div', 'clhelp', 'Each route sends a synth or audio signal to a kind of visual control. It moves every playing clip and effect control of that kind (for example Scale moves Scale, Size, Zoom and Radius), or a master control. Amount sets how far; − turns it upside down. Routes add on top of what you have set and are never written into your clips. For one specific control, use its ~ button: while the synth is on, the synth signals are in its list too.'));
  const grid = el('div', 'mmgrid vlgrid');
  ['', 'Signal', '', 'Visual target', 'Amount'].forEach(t => grid.appendChild(el('b', null, t)));
  vlLinks().forEach((l, i) => {
    grid.appendChild(el('span', 'mmn', i + 1));
    const src = el('select', 'tin'); vlSourceOptions(src); src.value = l.src || ''; src.onchange = () => { l.src = src.value; dirty(); };
    grid.appendChild(src); grid.appendChild(el('span', 'mmarrow', '→'));
    const dst = el('select', 'tin'); dst.appendChild(new Option('— none —', ''));
    VL_TARGETS.forEach(([k, n]) => dst.appendChild(new Option(n, k))); dst.value = l.dst || ''; dst.onchange = () => { l.dst = dst.value; dirty(); };
    grid.appendChild(dst);
    const a = el('div', 'mmamt'); slider(a, { label: '', min: -1, max: 1, def: .5, get: () => l.amt, set: v => { l.amt = v; dirty(); }, fmt: v => Math.round(v * 100) + '%' });
    grid.appendChild(a);
  });
  card.appendChild(grid);
  const row = el('div', 'row vlbtns');
  const st = el('button', 'cbtn', 'Starter routes'); st.title = 'Bass→Scale, Transient→Glow, Cutoff→Colour, Resonance→Complexity, High→Particles, Note→Vertical, LFO 1→Camera, Amp envelope→Morph';
  st.onclick = () => { synthState().links = VL_STARTER.map(([src, dst, amt]) => ({ src, dst, amt })); dirty(); renderSynth(); toast('Starter visual routes loaded'); };
  const clr = el('button', 'cbtn', 'Clear'); clr.onclick = () => { synthState().links = []; dirty(); renderSynth(); };
  row.append(st, clr); card.appendChild(row);
  return card;
}
function vlSignalsCard() {
  const card = cardShell('Live signals', true);
  card.appendChild(el('div', 'clhelp', 'What each signal is doing right now (0 to full). Play the synth or some audio to see them move.'));
  const wrap = el('div', 'vlmeters'); const bars = [];
  const add = (k, n) => { const r = el('div', 'vlm'); r.appendChild(el('span', null, n)); const t = el('i'); const f = el('b'); t.appendChild(f); r.appendChild(t); wrap.appendChild(r); bars.push([k, f]); };
  VL_SYN.forEach(([k, n]) => add('syn:' + k, n)); VL_DRM.forEach(([k, n]) => add('syn:' + k, n)); VL_AUD.forEach(([k, n]) => add('aud:' + k, n));
  card.appendChild(wrap);
  SYN.scopes.push(() => bars.forEach(([k, f]) => { f.style.width = (clamp(vlSignal(k), 0, 1) * 100).toFixed(1) + '%'; }));
  return card;
}
(function vlCSS() {
  const st = document.createElement('style');
  st.textContent = `.vlgrid{grid-template-columns:1.2rem minmax(7rem,1fr) 1rem minmax(7rem,1fr) minmax(6rem,1.2fr)!important}
.vlbtns{display:flex;gap:.4rem;margin-top:.5rem}.vlmeters{display:grid;grid-template-columns:repeat(auto-fill,minmax(11rem,1fr));gap:.2rem .8rem}
.vlm{display:flex;align-items:center;gap:.4rem;font-size:.72rem}.vlm span{flex:0 0 7.5rem;opacity:.8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.vlm i{flex:1;height:.42rem;background:rgba(255,255,255,.08);border-radius:.2rem;overflow:hidden}.vlm b{display:block;height:100%;width:0;background:var(--accent,#7cf)}
@media (max-width:640px){.vlgrid{grid-template-columns:1rem 1fr 1fr!important}.vlgrid .mmarrow,.vlgrid>b:nth-child(3){display:none}.vlgrid .mmamt{grid-column:2/4}}`;
  document.head.appendChild(st);
})();

/* ---------------------------------------------------------------- synth-linked presets */
// A linked preset = a sound (synth settings) + Visual routes (+ a paired factory visual for the factory ones).
// Factory presets come from tools/linkpresets.py (VL_PRESETS); your own are saved in the set (synth.saved).
async function vlLoadPreset(pr, withVisual) {
  const s = synthState();
  const ch = s.p['midi.ch'];   // your MIDI channel stays as it is
  s.p = Object.assign({}, pr.p); if (ch != null) s.p['midi.ch'] = ch; s.links = (pr.links || []).map(l => ({ src: l.src, dst: l.dst, amt: l.amt }));
  synthPushAll();
  if (!s.on) await synthSetOn(true);
  if (withVisual && pr.visual) { const v = PRESETS.find(x => x.name === pr.visual); if (v) loadIntoSel(presetClip(v)); }
  dirty(); renderSynth(); toast(`${pr.name} loaded${withVisual && pr.visual ? ' with ' + pr.visual : ''}`);
}
function vlPresetsCard() {
  const card = cardShell('Linked presets', true);
  card.appendChild(el('div', 'clhelp', 'Each preset is a sound and its visual routes, made to play together. Load sets the synth and the routes; + Visual also puts the paired visual into the selected clip slot. Save your own sound and routes with the set below.'));
  const list = el('div', 'vlpresets');
  const item = (pr, mine, i) => {
    const r = el('div', 'vlp'); const t = el('div', 'vlpt'); t.appendChild(el('b', null, pr.name));
    t.appendChild(el('small', null, mine ? `${(pr.links || []).filter(l => l.src && l.dst).length} routes` : `${pr.blurb} · Visual: ${pr.visual}`)); r.appendChild(t);
    const b1 = el('button', 'cbtn', 'Load'); b1.onclick = () => vlLoadPreset(pr, false); r.appendChild(b1);
    if (pr.visual) { const b2 = el('button', 'cbtn', '+ Visual'); b2.title = 'Also load ' + pr.visual + ' into the selected clip slot'; b2.onclick = () => vlLoadPreset(pr, true); r.appendChild(b2); }
    if (mine) { const d = el('button', 'cbtn', 'Delete'); d.onclick = () => { synthState().saved.splice(i, 1); dirty(); renderSynth(); }; r.appendChild(d); }
    list.appendChild(r);
  };
  VL_PRESETS.forEach(pr => item(pr, false));
  const saved = synthState().saved || (synthState().saved = []);
  if (saved.length) { list.appendChild(el('div', 'vlph', 'Yours (saved with the set)')); saved.forEach((pr, i) => item(pr, true, i)); }
  card.appendChild(list);
  const row = el('div', 'row vlbtns'); const sv = el('button', 'cbtn', 'Save current…');
  sv.onclick = () => { const n = prompt('Name for this linked preset', 'My linked preset'); if (n == null) return; const s = synthState();
    (s.saved = s.saved || []).push({ name: n.trim().slice(0, 60) || 'My linked preset', p: Object.assign({}, s.p), links: vlLinks().filter(l => l.src && l.dst).map(l => ({ ...l })), visual: '' }); dirty(); renderSynth(); toast('Linked preset saved with the set'); };
  row.appendChild(sv); card.appendChild(row);
  return card;
}
(function vlpCSS() {
  const st = document.createElement('style');
  st.textContent = `.vlpresets{display:grid;grid-template-columns:repeat(auto-fill,minmax(21rem,1fr));gap:.35rem .8rem}
.vlp{display:flex;align-items:center;gap:.35rem;padding:.3rem .4rem;border:1px solid var(--line,#333);border-radius:.4rem}
.vlpt{flex:1;min-width:0;display:flex;flex-direction:column}.vlpt b{font-size:.8rem}.vlpt small{font-size:.66rem;opacity:.7;line-height:1.25}
.vlph{grid-column:1/-1;font-size:.7rem;opacity:.7;margin-top:.3rem;text-transform:uppercase;letter-spacing:.06em}
@media (max-width:640px){.vlpresets{grid-template-columns:1fr}}`;
  document.head.appendChild(st);
})();
