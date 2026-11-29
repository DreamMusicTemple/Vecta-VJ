/* ============================================================ AUDIO-REACTIVE MODIFIERS, PITCH, MIDI CLOCK, MACROS
   Custom modifiers are built from scratch in the set (S.modifiers) and appear in every parameter's ~ cycle.
   Kinds: envelope follower, beat envelope, synced LFO, step sequencer, pitch, expression.
   Same maths as native/Shared/Model/Modifiers.swift — keep them in step. */
const MODIFIER_KINDS = [['env', 'Envelope follower'], ['beatenv', 'Beat envelope'], ['lfo', 'Synced LFO'], ['steps', 'Step sequencer'], ['pitch', 'Pitch tracker'], ['expr', 'Expression']];
const MOD_BANDS = ['low', 'mid', 'high', 'level', 'pitch'];
const LFO_SHAPES = [['sine', 'Sine'], ['tri', 'Triangle'], ['saw', 'Saw'], ['square', 'Square'], ['random', 'Random S&H']];
function modifierDefaults(kind) {
  const base = { smooth: 0, curve: 1, invert: false, min: 0, max: 1 };
  switch (kind) {
    case 'env': return Object.assign(base, { band: 'low', attack: 10, release: 250, gain: 1.5 });
    case 'beatenv': return Object.assign(base, { every: 1, offset: 0, decay: 300, trigger: 'beat' });
    case 'lfo': return Object.assign(base, { shape: 'sine', beats: 4, phase: 0 });
    case 'steps': return Object.assign(base, { steps: [1, 0, .5, 0, 1, 0, .75, .25, 1, 0, .5, 0, 1, .5, .25, 0], length: 16, rate: 4, glide: 0 });
    case 'pitch': return Object.assign(base, { lo: 80, hi: 1000, conf: .5, smooth: .08 });
    default: return Object.assign(base, { expr: 'low * (1 - phase) + kick * 0.5' });
  }
}
function newModifier(kind) { const n = (S.modifiers || []).length + 1; return Object.assign({ id: 'm' + uid(), name: (MODIFIER_KINDS.find(k => k[0] === kind) || [0, 'Mod'])[1].split(' ')[0] + ' ' + n, kind }, modifierDefaults(kind)); }
function modHash(n) { const v = Math.sin(n * 12.9898) * 43758.5453; return v - Math.floor(v); }
function modNoise(x) { const i = Math.floor(x), f = x - i, u = f * f * (3 - 2 * f); return modHash(i) * (1 - u) + modHash(i + 1) * u; }
const fract = x => x - Math.floor(x);

/* ---------- expression language: numbers, + - * / % ^, comparisons, && || !, ?:, functions, variables */
const EXPR_FUNCS = {
  sin: [1, Math.sin], cos: [1, Math.cos], tan: [1, Math.tan], abs: [1, Math.abs], floor: [1, Math.floor], ceil: [1, Math.ceil], fract: [1, fract],
  sqrt: [1, x => Math.sqrt(Math.max(0, x))], exp: [1, Math.exp], log: [1, x => x > 0 ? Math.log(x) : 0], sign: [1, Math.sign],
  min: [2, Math.min], max: [2, Math.max], pow: [2, (a, b) => { const r = Math.pow(a, b); return isFinite(r) ? r : 0; }], mod: [2, (a, b) => b ? a - b * Math.floor(a / b) : 0],
  step: [2, (e, x) => x < e ? 0 : 1], clamp: [3, (x, a, b) => Math.min(Math.max(x, a), b)], mix: [3, (a, b, t) => a + (b - a) * t],
  smoothstep: [3, (a, b, x) => { const t = Math.min(Math.max((x - a) / ((b - a) || 1e-9), 0), 1); return t * t * (3 - 2 * t); }],
  noise: [1, modNoise], rand: [1, modHash], tri: [1, x => 1 - Math.abs(fract(x) * 2 - 1)], saw: [1, fract], sq: [1, x => fract(x) < .5 ? 1 : 0],
};
const EXPR_VARS = ['low', 'mid', 'high', 'level', 'kick', 'beat', 'onset', 'lfo', 'pitch', 'phase', 'bar', 'beats', 'bars', 'bpm', 'time', 'pi'];
function compileExpr(src) {
  const toks = []; const re = /\s*(?:(\d+\.?\d*(?:e[+-]?\d+)?|\.\d+(?:e[+-]?\d+)?)|([A-Za-z_]\w*)|(&&|\|\||<=|>=|==|!=|[-+*/%^<>!?:(),]))/y;
  let m, pos = 0; src = String(src);
  while (pos < src.length) { if (/^\s*$/.test(src.slice(pos))) break; re.lastIndex = pos; m = re.exec(src); if (!m) throw new Error('Unexpected “' + src.slice(pos).trim()[0] + '” at ' + (pos + 1)); pos = re.lastIndex; toks.push(m[1] != null ? { t: 'n', v: parseFloat(m[1]) } : m[2] != null ? { t: 'id', v: m[2] } : { t: 'op', v: m[3] }); }
  let i = 0; const peek = () => toks[i], eat = v => { if (toks[i] && toks[i].t === 'op' && toks[i].v === v) { i++; return true; } return false; };
  const need = v => { if (!eat(v)) throw new Error('Expected “' + v + '”'); };
  const b = x => x ? 1 : 0;
  function ternary() { const c = or(); if (eat('?')) { const a = ternary(); need(':'); const d = ternary(); return e => c(e) ? a(e) : d(e); } return c; }
  function or() { let l = and(); while (eat('||')) { const a = l, r = and(); l = e => b(a(e) || r(e)); } return l; }
  function and() { let l = cmp(); while (eat('&&')) { const a = l, r = cmp(); l = e => b(a(e) && r(e)); } return l; }
  function cmp() { const l = add(); const t = peek(); if (t && t.t === 'op' && ['<', '>', '<=', '>=', '==', '!='].includes(t.v)) { i++; const r = add(); const f = { '<': (x, y) => x < y, '>': (x, y) => x > y, '<=': (x, y) => x <= y, '>=': (x, y) => x >= y, '==': (x, y) => x === y, '!=': (x, y) => x !== y }[t.v]; return e => b(f(l(e), r(e))); } return l; }
  function add() { let l = mul(); for (;;) { if (eat('+')) { const a = l, r = mul(); l = e => a(e) + r(e); } else if (eat('-')) { const a = l, r = mul(); l = e => a(e) - r(e); } else return l; } }
  function mul() { let l = pw(); for (;;) { if (eat('*')) { const a = l, r = pw(); l = e => a(e) * r(e); } else if (eat('/')) { const a = l, r = pw(); l = e => { const d = r(e); return d ? a(e) / d : 0; }; } else if (eat('%')) { const a = l, r = pw(); l = e => { const d = r(e); return d ? a(e) - d * Math.floor(a(e) / d) : 0; }; } else return l; } }
  function pw() { const l = unary(); if (eat('^')) { const r = pw(); return e => { const v = Math.pow(l(e), r(e)); return isFinite(v) ? v : 0; }; } return l; }
  function unary() { if (eat('-')) { const a = unary(); return e => -a(e); } if (eat('+')) return unary(); if (eat('!')) { const a = unary(); return e => b(!a(e)); } return primary(); }
  function primary() {
    const t = toks[i++]; if (!t) throw new Error('Expression ends early');
    if (t.t === 'n') return () => t.v;
    if (t.t === 'id') {
      if (eat('(')) {
        const f = EXPR_FUNCS[t.v]; if (!f) throw new Error('Unknown function “' + t.v + '”');
        const args = []; if (!eat(')')) { do args.push(ternary()); while (eat(',')); need(')'); }
        if (args.length !== f[0]) throw new Error(`${t.v}() takes ${f[0]} argument${f[0] > 1 ? 's' : ''}`);
        const fn = f[1]; return e => fn(...args.map(a => a(e)));
      }
      if (!EXPR_VARS.includes(t.v)) throw new Error('Unknown variable “' + t.v + '”');
      const k = t.v; return k === 'pi' ? () => Math.PI : e => e[k];
    }
    if (t.v === '(') { const v = ternary(); need(')'); return v; }
    throw new Error('Unexpected “' + t.v + '”');
  }
  if (!toks.length) throw new Error('Empty expression');
  const f = ternary(); if (i < toks.length) throw new Error('Unexpected “' + (toks[i].v) + '”');
  return f;
}
const MODS = { state: new Map(), exprCache: new Map() };
/** Called once per frame (after audio analysis). Writes A.custom[id] = 0…1. */
function updateModifiers(dt) {
  A.custom = A.custom || {};
  const beats = Math.max(0, clock.phase);
  const vars = { low: A.low, mid: A.mid, high: A.high, level: A.level, kick: clock.pulse, beat: clock.pulse, onset: A.onset, lfo: modVal('lfo'), pitch: A.pitchN || 0, phase: fract(beats), bar: fract(beats / 4), beats, bars: beats / 4, bpm: S.bpm, time: frameTime, pi: Math.PI };
  for (const md of (S.modifiers || [])) A.custom[md.id] = evalModifier(md, dt, vars, beats);
}
function evalModifier(md, dt, vars, beats) {
  let st = MODS.state.get(md.id); if (!st) { st = { env: 0, level: 0, lastIdx: null, out: 0, onsetPrev: 0, held: 0 }; MODS.state.set(md.id, st); }
  let v = 0;
  switch (md.kind) {
    case 'env': {
      const src = md.band === 'pitch' ? (A.pitchN || 0) : (vars[md.band] ?? 0); const target = src * (md.gain ?? 1);
      const tc = (target > st.env ? md.attack : md.release) / 1000; st.env += (target - st.env) * (tc > 0 ? 1 - Math.exp(-dt / tc) : 1); v = st.env; break;
    }
    case 'beatenv': {
      let fire = false;
      if (md.trigger === 'onset') { if (A.onset > .9 && st.onsetPrev <= .9) fire = true; st.onsetPrev = A.onset; }
      else { const every = Math.max(.125, md.every || 1); const pos = (beats - (md.offset || 0)) / every; const idx = Math.floor(pos); if (pos >= 0 && idx !== st.lastIdx) { if (st.lastIdx !== null) fire = true; st.lastIdx = idx; } }
      if (fire) st.level = 1; else st.level *= Math.exp(-dt * 1000 / Math.max(5, md.decay || 300));
      v = st.level; break;
    }
    case 'lfo': {
      const ph = beats / Math.max(.0625, md.beats || 4) + (md.phase || 0);
      v = md.shape === 'tri' ? 1 - Math.abs(fract(ph) * 2 - 1) : md.shape === 'saw' ? fract(ph) : md.shape === 'square' ? (fract(ph) < .5 ? 1 : 0) : md.shape === 'random' ? modHash(Math.floor(ph) + 0.37) : .5 + .5 * Math.sin(ph * Math.PI * 2);
      break;
    }
    case 'steps': {
      const len = Math.max(1, Math.min(16, Math.round(md.length || 16))); const pos = beats * (md.rate || 4); const i0 = ((Math.floor(pos) % len) + len) % len; const f = fract(pos);
      const s = md.steps || []; v = s[i0] ?? 0; if ((md.glide || 0) > 0) { const nx = s[(i0 + 1) % len] ?? 0; const g = Math.min(1, md.glide); const t = Math.min(Math.max((f - (1 - g)) / Math.max(g, 1e-6), 0), 1); v = v + (nx - v) * t * t * (3 - 2 * t); }
      break;
    }
    case 'pitch': {
      if ((A.pitchConf || 0) >= (md.conf ?? .5) && A.pitchHz > 0) { const lo = Math.log2(Math.max(20, md.lo || 80)), hi = Math.log2(Math.max(md.lo + 1, md.hi || 1000)); st.held = Math.min(Math.max((Math.log2(A.pitchHz) - lo) / (hi - lo), 0), 1); }
      v = st.held; break;
    }
    case 'expr': {
      let f = MODS.exprCache.get(md.expr); if (f === undefined) { try { f = compileExpr(md.expr); } catch (e) { f = null; } MODS.exprCache.set(md.expr, f); }
      v = f ? f(vars) : 0; if (!isFinite(v)) v = 0; break;
    }
  }
  v = Math.min(Math.max(v, 0), 1);
  if (md.invert) v = 1 - v;
  v = Math.pow(v, Math.max(.05, md.curve ?? 1));
  const sm = md.smooth || 0; st.out += (v - st.out) * (sm > .001 ? 1 - Math.exp(-dt / sm) : 1);
  return (md.min ?? 0) + st.out * ((md.max ?? 1) - (md.min ?? 0));
}
/** Every source the ~ button cycles through: built-ins, then the set's modifiers. */
function modCycle() { return [...MOD_SRCS, 'pitch', ...(S.synth && S.synth.on ? VL_SYN.map(s => 'syn:' + s[0]) : []), ...(S.drums && S.drums.on ? VL_DRM.map(s => 'syn:' + s[0]) : []), ...(S.modifiers || []).map(m => 'mod:' + m.id)]; }
function modKey(m) { return m ? (m.src === 'mod' ? 'mod:' + m.mod : m.src === 'syn' ? 'syn:' + m.mod : m.src) : 'none'; }
function modLabel(m) { if (!m || m.src === 'none') return '~'; if (m.src === 'mod') { const md = (S.modifiers || []).find(x => x.id === m.mod); return md ? md.name.slice(0, 6).toUpperCase() : 'MOD?'; } if (m.src === 'syn') { const d = VL_SYN.find(x => x[0] === m.mod) || VL_DRM.find(x => x[0] === m.mod); return d ? d[2] : 'SYN?'; } return m.src === 'pitch' ? 'PITCH' : MOD_LBL[m.src]; }
function nextModFor(m) {
  const cyc = modCycle(); const k = cyc[(cyc.indexOf(modKey(m)) + 1) % cyc.length];
  const amt = m ? m.amt : .5;
  return k.startsWith('mod:') ? { src: 'mod', mod: k.slice(4), amt } : k.startsWith('syn:') ? { src: 'syn', mod: k.slice(4), amt } : { src: k, amt };
}
function modSourceValue(m) { return m.src === 'mod' ? ((A.custom || {})[m.mod] || 0) : m.src === 'syn' ? (VL.sig[m.mod] || 0) : modVal(m.src); }

/* ---------- pitch tracking (YIN on a 2:1 decimated window; same as Rust analyzer::pitch) */
const PITCH = { buf: null, dec: new Float32Array(1024), d: new Float32Array(512) };
function detectPitchFrame() {
  if (!A.an) { A.pitchConf = 0; return; }
  if (!PITCH.buf) PITCH.buf = new Float32Array(A.an.fftSize);
  A.an.getFloatTimeDomainData(PITCH.buf);
  const r = yinPitch(PITCH.buf, A.ctx.sampleRate);
  A.pitchConf = r.conf;
  if (r.hz > 0 && r.conf > .5) { A.pitchHz = A.pitchHz ? A.pitchHz * .7 + r.hz * .3 : r.hz; A.pitchN = Math.min(Math.max(Math.log2(A.pitchHz / 55) / 5, 0), 1); }
}
function yinPitch(x, sr) {
  const n = Math.min(2048, x.length), dec = PITCH.dec, sr2 = sr / 2;
  let rms = 0; for (let i = 0; i < 1024; i++) { const v = (x[n - 2048 + i * 2] + x[n - 2047 + i * 2]) * .5; dec[i] = v; rms += v * v; }
  if (Math.sqrt(rms / 1024) < .01) return { hz: 0, conf: 0 };
  const W = 512, tmin = Math.max(2, Math.floor(sr2 / 1000)), tmax = Math.min(511, Math.ceil(sr2 / 60)), d = PITCH.d;
  let run = 0; d[0] = 1;
  for (let t = 1; t <= tmax; t++) { let s = 0; for (let i = 0; i < W; i++) { const df = dec[i] - dec[i + t]; s += df * df; } run += s; d[t] = run > 0 ? s * t / run : 1; }
  let best = -1;
  for (let t = tmin; t <= tmax; t++) { if (d[t] < .15) { while (t + 1 <= tmax && d[t + 1] < d[t]) t++; best = t; break; } }
  if (best < 0) { let mv = 9; for (let t = tmin; t <= tmax; t++) if (d[t] < mv) { mv = d[t]; best = t; } if (mv > .35) return { hz: 0, conf: Math.max(0, 1 - mv) }; }
  let tt = best; if (best > tmin && best < tmax) { const a = d[best - 1], b2 = d[best], c = d[best + 1], den = a - 2 * b2 + c; if (Math.abs(den) > 1e-9) tt = best + .5 * (a - c) / den; }
  return { hz: sr2 / tt, conf: Math.min(1, Math.max(0, 1 - d[best])) };
}

/* ---------- MIDI clock (24 ppqn): Start / Continue / Stop / Song Position; SYNC · MIDI follows it */
const midiClock = { ticks: 0, running: false, last: 0, iv: 0, bpm: 0, seen: 0 };
function midiRealtime(st, data, t) {
  if (st === 0xF8) {
    if (midiClock.last) { const d = t - midiClock.last; if (d > 0 && d < .2) midiClock.iv = midiClock.iv ? midiClock.iv * .9 + d * .1 : d; }
    midiClock.last = t; midiClock.seen = t; if (midiClock.running) midiClock.ticks++;
    if (midiClock.iv) midiClock.bpm = Math.round(600 / (midiClock.iv * 24)) / 10;
    return true;
  }
  if (st === 0xFA) { midiClock.ticks = 0; midiClock.running = true; return true; }
  if (st === 0xFB) { midiClock.running = true; return true; }
  if (st === 0xFC) { midiClock.running = false; return true; }
  if (st === 0xF2 && data && data.length >= 3) { midiClock.ticks = ((data[2] << 7) | data[1]) * 6; return true; }
  return false;
}
/** Beat position from MIDI clock (interpolated between ticks), or null when no clock is arriving. */
function midiClockBeat(now) {
  if (S.sync !== 'midi' || !midiClock.running || now - midiClock.seen > .5 || !midiClock.iv) return null;
  const frac = Math.min(1, (now - midiClock.last) / midiClock.iv);
  return (midiClock.ticks + frac) / 24;
}

/* ---------- macros: 16 sliders, each drives any parameter path (MIDI / OSC / AUv3 automation in the app) */
let macroLearn = null;
function macroList() { if (!Array.isArray(S.macros) || S.macros.length !== 16) S.macros = Array.from({ length: 16 }, (_, i) => Object.assign({ name: 'Macro ' + (i + 1), path: null, v: 0 }, (S.macros || [])[i] || {})); return S.macros; }
function setMacro(i, v) { const m = macroList()[i]; m.v = clamp(v, 0, 1); if (m.path) applyPath(m.path, m.v); }
function macrosCard(body) {
  const card = el('div', 'card'); card.style.width = '22rem'; card.innerHTML = '<div class="chead"><h3>Macros</h3></div>'; const b = el('div', 'cbody');
  macroList().forEach((m, i) => {
    const s = slider(b, { label: m.name, min: 0, max: 1, def: 0, path: 'macro:' + i, get: () => m.v, set: v => setMacro(i, v) }); inspRefreshers.push(s.paint);
    const as = el('button', 'mod' + (macroLearn === i ? ' on' : ''), macroLearn === i ? '…' : (m.path ? '✓' : 'Set')); as.title = m.path ? 'Assigned to ' + m.path + ' — tap to reassign, hold to clear' : 'Assign: tap here, then touch any slider';
    as.onclick = () => { macroLearn = macroLearn === i ? null : i; toast(macroLearn === i ? `Touch the slider Macro ${i + 1} should control` : 'Cancelled'); renderInspector(); };
    as.oncontextmenu = e => { e.preventDefault(); m.path = null; dirty(); renderInspector(); };
    s.row.appendChild(as);
    if (m.path) { const p = el('div', 'macropath'); p.textContent = '→ ' + m.path; b.appendChild(p); }
  });
  b.appendChild(el('div', 'empty-note', 'In the iPad app each macro is also an AUv3 parameter, so a host can automate it.'));
  card.appendChild(b); body.appendChild(card);
}
/** Clip launch: quantise (when a tapped clip or scene starts) and the transition between clips on a layer. */
function launchCard(body) {
  const card = el('div', 'card'); card.innerHTML = '<div class="chead"><h3>Clip launch</h3></div>'; const b = el('div', 'cbody'), L0 = LS();
  const row = (title, opts, key) => { b.appendChild(el('div', 'libh', title)); const c = el('div', 'chips'); opts.forEach(([v, n]) => { const x = el('button', 'chip' + (L0[key] === v ? ' on' : ''), n); x.onclick = () => { L0[key] = v; dirty(); renderInspector(); }; c.appendChild(x); }); b.appendChild(c); };
  row('Start on', [[0, 'Now'], [1, 'Next beat'], [4, 'Next bar'], [16, 'Next 4 bars']], 'quant');
  row('Transition', [[0, 'Cut'], [.5, '½ beat'], [1, '1 beat'], [2, '2 beats'], [4, '1 bar'], [8, '2 bars']], 'trans');
  row('Style', [[0, 'Fade'], [1, 'Wipe'], [2, 'Luma'], [3, 'Glitch']], 'style');
  b.appendChild(el('div', 'empty-note', 'Applies to tapped clips and scenes, MIDI and macros. The scene sequencer always changes on its own bar grid, using the same transition.'));
  card.appendChild(b); body.appendChild(card);
}
/** Slider touched while a macro is waiting for its target. Returns true if handled. */
function macroCatch(path) {
  if (macroLearn == null || !path || path.startsWith('macro:')) return false;
  const m = macroList()[macroLearn]; m.path = path; toast(`Macro ${macroLearn + 1} → ${path}`); macroLearn = null; dirty(); renderInspector(); return true;
}

/* ---------- modifier editor */
function openModifierEditor(id) {
  if (!S.modifiers) S.modifiers = [];
  let md = S.modifiers.find(x => x.id === id);
  if (!md) { md = newModifier('env'); S.modifiers.push(md); dirty(); }
  const modal = $('#modModal'); const sh = $('#modSheet'); sh.innerHTML = '';
  const h = el('h2'); h.innerHTML = 'Audio modifier<span class="spacer"></span>'; const x = el('button', 'cbtn', 'Done'); x.onclick = () => { modal.classList.remove('open'); renderInspector(); if (libSection === 'shaders') renderLib(); }; h.appendChild(x); sh.appendChild(h);
  const nm = el('input', 'tin'); nm.value = md.name; nm.setAttribute('aria-label', 'Modifier name'); nm.oninput = () => { md.name = nm.value; dirty(); }; sh.appendChild(nm);
  const meter = el('div', 'modmeter'); const fill = el('i'); meter.appendChild(fill); sh.appendChild(meter);
  const tick = () => { if (!modal.classList.contains('open')) return; const v = (A.custom || {})[md.id] || 0; fill.style.width = Math.round(clamp(v, 0, 1) * 100) + '%'; requestAnimationFrame(tick); };
  sh.appendChild(el('h4', null, 'Type'));
  const kc = el('div', 'chips'); MODIFIER_KINDS.forEach(([k, n]) => { const b = el('button', 'chip' + (md.kind === k ? ' on' : ''), n); b.onclick = () => { const keep = { id: md.id, name: md.name }; Object.keys(md).forEach(k2 => delete md[k2]); Object.assign(md, keep, { kind: k }, modifierDefaults(k)); MODS.state.delete(md.id); dirty(); openModifierEditor(md.id); }; kc.appendChild(b); }); sh.appendChild(kc);
  const body = el('div', 'modbody'); sh.appendChild(body);
  const sl = (label, key, min, max, def, fmt) => slider(body, { label, min, max, def, get: () => md[key] ?? def, set: v => { md[key] = v; dirty(); }, fmt });
  const chips = (label, key, opts) => { body.appendChild(el('h4', null, label)); const c = el('div', 'chips'); opts.forEach(([k, n]) => { const b = el('button', 'chip' + (String(md[key]) === String(k) ? ' on' : ''), n); b.onclick = () => { md[key] = k; dirty(); openModifierEditor(md.id); }; c.appendChild(b); }); body.appendChild(c); };
  if (md.kind === 'env') { chips('Follows', 'band', MOD_BANDS.map(b => [b, b === 'level' ? 'Level' : b[0].toUpperCase() + b.slice(1)])); sl('Attack ms', 'attack', 1, 500, 10, v => v.toFixed(0)); sl('Release ms', 'release', 10, 3000, 250, v => v.toFixed(0)); sl('Gain', 'gain', 0, 4, 1.5); }
  if (md.kind === 'beatenv') { chips('Trigger', 'trigger', [['beat', 'Beat clock'], ['onset', 'Detected kick']]); if (md.trigger !== 'onset') chips('Every', 'every', [[.25, '1/16'], [.5, '1/8'], [1, '1 beat'], [2, '2 beats'], [4, '1 bar'], [8, '2 bars'], [16, '4 bars']]); sl('Offset (beats)', 'offset', 0, 4, 0); sl('Decay ms', 'decay', 20, 4000, 300, v => v.toFixed(0)); }
  if (md.kind === 'lfo') { chips('Shape', 'shape', LFO_SHAPES); chips('Cycle', 'beats', [[.25, '1/16'], [.5, '1/8'], [1, '1 beat'], [2, '2 beats'], [4, '1 bar'], [8, '2 bars'], [16, '4 bars'], [32, '8 bars']]); sl('Phase', 'phase', 0, 1, 0); }
  if (md.kind === 'steps') {
    body.appendChild(el('h4', null, 'Steps (drag up / down)'));
    const grid = el('div', 'stepgrid'); const len = () => Math.round(md.length || 16);
    const paintSteps = () => [...grid.children].forEach((c, i) => { c.firstChild.style.height = Math.round(md.steps[i] * 100) + '%'; c.classList.toggle('off', i >= len()); });
    for (let i = 0; i < 16; i++) { const c = el('div', 'step'); c.appendChild(el('i')); const set = e => { const r = c.getBoundingClientRect(); md.steps[i] = Math.round(clamp(1 - (e.clientY - r.top) / r.height, 0, 1) * 20) / 20; paintSteps(); dirty(); }; c.addEventListener('pointerdown', e => { c.setPointerCapture(e.pointerId); set(e); c.onpointermove = set; c.onpointerup = () => { c.onpointermove = null; }; }); grid.appendChild(c); }
    body.appendChild(grid); paintSteps();
    sl('Length', 'length', 1, 16, 16, v => v.toFixed(0)); chips('Rate', 'rate', [[.5, '1/2 beat'], [1, '1/4'], [2, '1/8'], [4, '1/16']]); sl('Glide', 'glide', 0, 1, 0);
  }
  if (md.kind === 'pitch') { sl('Low Hz', 'lo', 30, 500, 80, v => v.toFixed(0)); sl('High Hz', 'hi', 200, 4000, 1000, v => v.toFixed(0)); sl('Min confidence', 'conf', 0, 1, .5); body.appendChild(el('div', 'empty-note', 'Best on a single voice or lead line. Holds the last note while nothing pitched is playing.')); }
  if (md.kind === 'expr') {
    const ta = el('textarea', 'tin txtarea mono'); ta.value = md.expr; ta.rows = 2; ta.setAttribute('aria-label', 'Expression'); const lg = el('div', 'empty-note');
    const check = () => { try { compileExpr(ta.value); lg.textContent = 'OK'; lg.classList.remove('err'); md.expr = ta.value; dirty(); } catch (e) { lg.textContent = e.message; lg.classList.add('err'); } };
    ta.oninput = check; body.append(ta, lg); check();
    body.appendChild(el('div', 'empty-note', 'Variables: low mid high level kick onset lfo pitch phase (0–1 in the beat) bar (0–1 in the bar) beats bars bpm time pi. Functions: sin cos abs floor fract min max clamp mix step smoothstep pow sqrt exp log mod noise rand tri saw sq. Operators: + - * / % ^ < > == && || ! ?:'));
  }
  sh.appendChild(el('h4', null, 'Output'));
  const ob = el('div', 'modbody'); sh.appendChild(ob);
  const osl = (label, key, min, max, def) => slider(ob, { label, min, max, def, get: () => md[key] ?? def, set: v => { md[key] = v; dirty(); } });
  osl('Smooth s', 'smooth', 0, 2, 0); osl('Curve', 'curve', .2, 4, 1); osl('Min', 'min', 0, 1, 0); osl('Max', 'max', 0, 1, 1);
  const inv = el('button', 'chip' + (md.invert ? ' on' : ''), 'Invert'); inv.onclick = () => { md.invert = !md.invert; inv.classList.toggle('on', md.invert); dirty(); }; ob.appendChild(inv);
  const foot = el('div', 'chips'); foot.style.marginTop = '.8rem';
  const del = el('button', 'chip', 'Delete modifier'); del.onclick = () => { if (!confirm('Delete this modifier? Parameters using it go back to manual.')) return; S.modifiers = S.modifiers.filter(x => x !== md); const strip = o => { for (const k in o.mods) if (o.mods[k].src === 'mod' && o.mods[k].mod === md.id) delete o.mods[k]; }; S.layers.forEach(L => { L.fx.forEach(strip); L.clips.forEach(c => { if (c) { strip(c); c.fx.forEach(strip); } }); }); S.master.fx.forEach(strip); dirty(); modal.classList.remove('open'); renderInspector(); if (libSection === 'shaders') renderLib(); };
  foot.appendChild(del); sh.appendChild(foot);
  sh.appendChild(el('div', 'empty-note', 'Use it from any parameter: tap the ~ button beside the slider until it shows this modifier’s name.'));
  modal.classList.add('open'); requestAnimationFrame(tick);
}

/* ---------------------------------------------------------------- ~ button: source tree (one tap to any source)
   None · Audio · Synth (envelopes, LFOs, notes, filter & sound, pads & macros) · Drums (by track sound) · Modifiers.
   Synth and drum signals are listed even while those are off (marked "off"), so a link can be set up first.
   Type to filter, ↑ ↓ to move, → ← to open / close a group, Enter to pick, Esc to close. Built on open, removed on
   close — nothing is kept or updated in the background. */
function modFromKey(k, amt) { return k.startsWith('mod:') ? { src: 'mod', mod: k.slice(4), amt } : k.startsWith('syn:') ? { src: 'syn', mod: k.slice(4), amt } : { src: k, amt }; }
function modTree() {
  const SY = Object.fromEntries(VL_SYN.map(s => [s[0], s])), it = (k, n, sh) => ({ k, n, sh });
  const sy = keys => keys.filter(k => SY[k]).map(k => it('syn:' + k, SY[k][1], SY[k][2]));
  const synOn = !!(S.synth && S.synth.on), drOn = !!(S.drums && S.drums.on);
  const drName = i => { try { return DRUM_MODELS[Math.round(drumVal(`t${i + 1}.model`))]; } catch (e) { return ''; } };
  return [
    it('none', 'None', '~'),
    { n: 'Audio', kids: [it('low', 'Bass', 'LOW'), it('mid', 'Mid', 'MID'), it('high', 'High', 'HI'), it('level', 'Level', 'LVL'), it('beat', 'Beat', 'BEAT'),
      it('lfo', 'LFO (tempo)', 'LFO'), it('centroid', 'Brightness', 'BRITE'), it('flux', 'Change', 'FLUX'), it('pitch', 'Pitch', 'PITCH')] },
    { n: 'Synth', off: !synOn, kids: [{ n: 'Envelopes', kids: sy(['aenv', 'fenv', 'menv']) }, { n: 'LFOs', kids: sy(['lfo1', 'lfo2', 'lfo3']) },
      { n: 'Notes', kids: sy(['note', 'vel', 'gate', 'on', 'off']) }, { n: 'Filter & sound', kids: sy(['cutoff', 'res', 'morph', 'level', 'voices']) },
      { n: 'Pads & macros', kids: sy(['x', 'y', 'ax', 'ay', 'm1', 'm2', 'm3', 'm4']) }] },
    { n: 'Drums', off: !drOn, kids: VL_DRM.map((d, i) => it('syn:' + d[0], i < 6 ? `Track ${i + 1} · ${drName(i)}` : d[1], d[2])) },
    { n: 'Modifiers', kids: [...(S.modifiers || []).map(m => it('mod:' + m.id, m.name, m.name.slice(0, 6).toUpperCase())), { k: '+new', n: 'New modifier…', sh: '+' }] },
  ];
}
const MODTREE_OPEN = new Set(['Audio']);   // groups you opened stay open next time (this session)
function openModTree(anchor, current, pick) {
  closeModTree();
  const cur = current && current.src !== 'none' ? modKey(current) : 'none';
  const tree = modTree();
  // open the group (and sub-group) holding the current source
  const findPath = (nodes, path) => { for (const n of nodes) { if (n.k === cur) return path; if (n.kids) { const p = findPath(n.kids, [...path, n.n]); if (p) return p; } } return null; };
  (findPath(tree, []) || []).forEach(n => MODTREE_OPEN.add(n));
  const pop = el('div', 'modtree'); pop.id = 'modTree'; pop.setAttribute('role', 'tree'); pop.setAttribute('aria-label', 'Modulation source');
  const q = el('input', 'tin mtq'); q.placeholder = 'Search sources…'; q.setAttribute('aria-label', 'Search sources'); pop.appendChild(q);
  const list = el('div', 'mtlist'); pop.appendChild(list);
  let rows = [], focus = 0;
  const render = () => {
    list.innerHTML = ''; rows = [];
    const f = q.value.trim().toLowerCase();
    const walk = (nodes, depth, trail) => nodes.forEach(n => {
      if (n.kids) {
        const match = f && JSON.stringify(n.kids).toLowerCase().includes(f);
        if (f && !match) return;
        const open = f ? true : MODTREE_OPEN.has(n.n);
        const r = el('div', 'mtrow grp' + (n.off ? ' off' : '')); r.style.paddingLeft = (0.5 + depth * 0.9) + 'rem';
        r.setAttribute('role', 'treeitem'); r.setAttribute('aria-expanded', open);
        r.appendChild(el('b', 'mtcar', open ? '▾' : '▸')); r.appendChild(el('span', null, n.n + (n.off ? ' (off)' : '')));
        const cnt = (function c(k) { return k.reduce((a, x) => a + (x.kids ? c(x.kids) : 1), 0); })(n.kids); r.appendChild(el('small', null, String(cnt)));
        r.onclick = () => { if (MODTREE_OPEN.has(n.n)) MODTREE_OPEN.delete(n.n); else MODTREE_OPEN.add(n.n); render(); };
        r._toggle = open2 => { if (open2) MODTREE_OPEN.add(n.n); else MODTREE_OPEN.delete(n.n); render(); };
        list.appendChild(r); rows.push(r);
        if (open) walk(n.kids, depth + 1, [...trail, n.n]);
      } else {
        if (f && !(n.n.toLowerCase().includes(f) || (n.sh || '').toLowerCase().includes(f) || trail.join(' ').toLowerCase().includes(f))) return;
        const r = el('div', 'mtrow' + (n.k === cur ? ' cur' : '') + (n.k === '+new' ? ' add' : '')); r.style.paddingLeft = (0.5 + depth * 0.9 + 0.95) + 'rem';
        r.setAttribute('role', 'treeitem'); r.setAttribute('aria-selected', n.k === cur);
        r.appendChild(el('span', null, n.n)); r.appendChild(el('small', null, n.k === cur ? '✓' : n.sh));
        r.onclick = () => { closeModTree(); pick(n.k); };
        list.appendChild(r); rows.push(r);
      }
    });
    walk(tree, 0, []);
    focus = Math.max(0, rows.findIndex(r => r.classList.contains('cur')));
    if (f) focus = rows.findIndex(r => !r.classList.contains('grp')); if (focus < 0) focus = 0;
    paintFocus(true);
  };
  const paintFocus = scroll => { rows.forEach((r, i) => r.classList.toggle('kf', i === focus)); if (scroll && rows[focus]) rows[focus].scrollIntoView({ block: 'nearest' }); };
  q.oninput = render;
  q.onkeydown = e => {
    const r = rows[focus];
    if (e.key === 'ArrowDown') { focus = Math.min(rows.length - 1, focus + 1); paintFocus(true); e.preventDefault(); }
    else if (e.key === 'ArrowUp') { focus = Math.max(0, focus - 1); paintFocus(true); e.preventDefault(); }
    else if ((e.key === 'ArrowRight' || e.key === 'ArrowLeft') && r && r._toggle && !q.value) { r._toggle(e.key === 'ArrowRight'); e.preventDefault(); }
    else if (e.key === 'Enter' && r) { r.click(); e.preventDefault(); }
    else if (e.key === 'Escape') { closeModTree(); anchor.focus(); }
  };
  document.body.appendChild(pop);
  render();
  // place it beside the button, inside the window
  const a = anchor.getBoundingClientRect(), w = pop.offsetWidth, h = Math.min(pop.offsetHeight, innerHeight - 16);
  let left = a.right - w, top = a.bottom + 4;
  if (top + h > innerHeight - 8) top = Math.max(8, a.top - h - 4);
  pop.style.left = Math.max(8, Math.min(left, innerWidth - w - 8)) + 'px'; pop.style.top = top + 'px'; pop.style.maxHeight = (innerHeight - top - 8) + 'px';
  setTimeout(() => { document.addEventListener('pointerdown', modTreeOutside, true); }, 0);
  if (matchMedia('(pointer: fine)').matches) q.focus();
}
function modTreeOutside(e) { const p = $('#modTree'); if (p && !p.contains(e.target)) closeModTree(); }
function closeModTree() { const p = $('#modTree'); if (p) p.remove(); document.removeEventListener('pointerdown', modTreeOutside, true); }
(function modTreeCSS() {
  const st = document.createElement('style');
  st.textContent = `.modtree{position:fixed;z-index:200;width:min(17rem,calc(100vw - 16px));display:flex;flex-direction:column;background:var(--panel,#1b1b1d);border:1px solid var(--line,#333);
 border-radius:.5rem;box-shadow:0 12px 32px rgba(0,0,0,.55);overflow:hidden}
.modtree .mtq{margin:.4rem;height:2.1rem}
.mtlist{overflow-y:auto;padding-bottom:.3rem;overscroll-behavior:contain}
.mtrow{display:flex;align-items:center;gap:.35rem;min-height:2.3rem;padding-right:.6rem;cursor:pointer;font-size:.86rem;color:var(--text,#ddd)}
.mtrow span{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.mtrow small{font-size:.66rem;color:var(--muted,#888);font-weight:700;letter-spacing:.05em}
.mtrow.grp{font-weight:700;color:var(--muted,#aaa);text-transform:uppercase;font-size:.72rem;letter-spacing:.1em}
.mtrow.grp.off span{opacity:.6}
.mtrow .mtcar{width:.8rem;font-size:.7rem;color:var(--muted,#888)}
.mtrow.cur{color:var(--accent2,#f80)}.mtrow.cur small{color:var(--accent2,#f80)}
.mtrow.add span{color:var(--muted,#999)}
.mtrow:hover,.mtrow.kf{background:var(--panel2,#262629)}`;
  document.head.appendChild(st);
})();
