/* ============================================================ VEKTUR SPECTRA — audio wiring, panel, keyboard, MIDI (web build)
   The synth's DSP runs on the audio thread (AudioWorklet built from web/spectra-dsp.js). Its output goes to the speakers
   AND into the same analyser as every other source, so all existing audio-reactive visuals respond to it. Settings live
   in the set (S.synth = { on, p: { key: value } }) and are stored by key, so sets keep loading as parameters are added. */
const SYN = { tab: 'sound', scopes: [], xyDot: null, node: null, loading: null, voices: 0, peak: 0, sObj: null, expanded: false, oct: 4, vel: 100, hold: false, sus: false,
  down: new Map(), latched: new Set(), bend: 0, wheel: 0, collapsed: new Set(), meter: null, keysEl: null, built: false };
const SP_ID = {}; SPECTRA_PARAMS.forEach((p, i) => { SP_ID[p[0]] = i; });
const SP_BY_SECTION = {}; SPECTRA_PARAMS.forEach(p => { (SP_BY_SECTION[p[2]] = SP_BY_SECTION[p[2]] || []).push(p); });

function synthState() { if (!S.synth) S.synth = { on: false, p: {} }; if (!S.synth.p) S.synth.p = {}; return S.synth; }
function synthVal(k) { const v = synthState().p[k]; return v != null ? v : SPECTRA_PARAMS[SP_ID[k]][6]; }
function synthSet(k, v, quiet) {
  const q = SPECTRA_PARAMS[SP_ID[k]]; if (!q) return;
  v = clamp(+v, q[4], q[5]); if (q[3] !== 'cont') v = Math.round(v);
  synthState().p[k] = v;
  if (SYN.node) SYN.node.port.postMessage({ p: [SP_ID[k], v] });
  if (!quiet) dirty();
}
// 0…1 ↔ value, with an exponential taper for times and frequencies (cubic when the range starts at 0)
function synthNorm(q, v) { const [, , , , mn, mx, , sc] = q; if (sc === 'log') return mn > 0 ? Math.log(v / mn) / Math.log(mx / mn) : Math.cbrt(clamp(v / mx, 0, 1)); return (v - mn) / (mx - mn); }
function synthDenorm(q, t) { const [, , , , mn, mx, , sc] = q; t = clamp(t, 0, 1); if (sc === 'log') return mn > 0 ? mn * Math.pow(mx / mn, t) : mx * t * t * t; return mn + t * (mx - mn); }
function synthSetNorm(k, t) { const q = SPECTRA_PARAMS[SP_ID[k]]; if (q) synthSet(k, synthDenorm(q, t)); }
function synthFmt(q, v) {
  const u = q[8];
  if (q[3] === 'int') return Math.round(v) + (u ? ' ' + u : '');
  if (u === 'Hz') return v >= 1000 ? (v / 1000).toFixed(v >= 10000 ? 1 : 2) + ' kHz' : v.toFixed(v < 10 ? 2 : 0) + ' Hz';
  if (u === 's') return v < 1 ? (v * 1000).toFixed(v < .01 ? 1 : 0) + ' ms' : v.toFixed(2) + ' s';
  if (u === 'ct') return (v > 0 ? '+' : '') + v.toFixed(0) + ' ct';
  if (q[1] === 'Pan' || q[1].endsWith(' pan')) return Math.abs(v) < .01 ? 'C' : (v < 0 ? 'L ' : 'R ') + Math.round(Math.abs(v) * 100);
  return v.toFixed(2);
}
function synthPushAll() {
  if (!SYN.node) return;
  const a = new Float32Array(SPECTRA_PARAMS.length); SPECTRA_PARAMS.forEach((q, i) => { a[i] = synthVal(q[0]); });
  SYN.node.port.postMessage({ ps: a, on: synthState().on ? 1 : 0 }); SYN.sObj = S.synth;
  for (let i = 0; i < 4; i++) synthPushSnap(i);
}
async function synthStart() {
  audioEnsure(); if (!A.ctx) return false;
  if (SYN.node) return true;
  if (!A.ctx.audioWorklet || typeof AudioWorkletNode === 'undefined') { toast('This browser cannot run the synth (no AudioWorklet)'); return false; }
  if (!SYN.loading) SYN.loading = (async () => {
    // The module is built from this page's own code: a blob: URL on http(s); pages opened from a file have no origin,
    // so a data: URL is tried as well.
    const src = spectraProcessorSource();
    const url = URL.createObjectURL(new Blob([src], { type: 'application/javascript' }));
    if (SYN.modCtx !== A.ctx) {   // once per audio context (a processor name can only be registered once)
      try { await A.ctx.audioWorklet.addModule(url); }
      catch (e) { await A.ctx.audioWorklet.addModule('data:application/javascript;charset=utf-8,' + encodeURIComponent(src)); }
      finally { URL.revokeObjectURL(url); }
      SYN.modCtx = A.ctx;
    } else URL.revokeObjectURL(url);
    const n = new AudioWorkletNode(A.ctx, 'vektur-spectra', { numberOfInputs: 0, numberOfOutputs: 1, outputChannelCount: [2] });
    n.onprocessorerror = () => { SYN.dead = true; };
    n.port.onmessage = e => { SYN.voices = e.data.voices; SYN.peak = Math.max(SYN.peak * .7, e.data.peak); if (e.data.tel) SYN.tel = e.data.tel; SYN.dtel = e.data.dtel; if (e.data.drec) drumApplyRecorded(e.data.drec); };
    n.connect(A.gainNode);   // analysis: the synth drives every audio-reactive visual
    n.connect(audioOut());   // speakers (and recordings / the pop-out window, which tap the same output)
    SYN.node = n; synthPushAll(); if (S.drums) drumPushAll();
  })().catch(err => { SYN.loading = null; console.error(err); toast('The synth could not start'); });
  await SYN.loading; return !!SYN.node;
}
async function synthSetOn(on) {
  synthState().on = !!on; dirty();
  if (on && !(await synthStart())) { synthState().on = false; paintSynthHead(); return; }
  if (SYN.node) SYN.node.port.postMessage({ on: on ? 1 : 0 });
  if (!on) { SYN.down.clear(); SYN.latched.clear(); paintKeys(); }
  paintSynthHead();
}
function synthMidi(st, d1, d2) { if (SYN.node) SYN.node.port.postMessage({ m: [st, d1, d2] }); }
function synthPanic() { if (SYN.node) SYN.node.port.postMessage({ panic: 1 }); SYN.down.clear(); SYN.latched.clear(); paintKeys(); }
/* PANIC! (top bar, left of the audio chip): silences everything at once — every synth voice, hanging MIDI notes, the
   sustain pedal, the arpeggiator, the drum sequencer, recording and all effect tails — then restarts the audio: the
   context is resumed, the synth / drum engine is made again (its sound, patterns and settings are sent back to it) and
   the current input starts again. Same behaviour as the iPad app. */
async function audioPanic() {
  synthPanic();
  if (DRM.armedRec) { DRM.armedRec = false; drumPost(['r', 0]); }
  drumPost(['z', 0]);
  const b = $('#panicBtn'); if (b) { b.classList.add('on'); setTimeout(() => b.classList.remove('on'), 350); }
  if (!A.ctx) { audioEnsure(); }
  if (!A.ctx) { toast('Audio is not available in this browser'); return; }
  try { await A.ctx.resume(); } catch (e) { }
  // the synth / drum engine: a fresh node (and a fresh engine inside it) whenever the synth or the drums are on
  if (SYN.node) { try { SYN.node.port.onmessage = null; SYN.node.disconnect(); } catch (e) { } SYN.node = null; SYN.loading = null; SYN.dead = false; }
  if (synthState().on || drumState().on) await synthStart();
  if (SYN.node) { SYN.node.port.postMessage({ on: synthState().on ? 1 : 0 }); drumPost(['e', drumState().on ? 1 : 0]); }
  // the input: demo beat and microphone start again; a file keeps playing; the track keeps its place
  if (A.srcKind === 'demo' || A.srcKind === 'mic') await setAudioSource(A.srcKind);
  else if (A.srcKind === 'file' && A.mediaEl) A.mediaEl.play().catch(() => { });
  if (typeof paintSynthHead === 'function') paintSynthHead();
  if (typeof drumsOpen === 'function' && drumsOpen()) renderDrums();
  toast(A.ctx.state === 'running' ? 'Panic: all notes off · audio restarted' : 'Panic: all notes off · tap again to start the audio');
}
function synthChannelOK(st) { const ch = Math.round(synthVal('midi.ch')); return ch === 0 || (st & 15) === ch - 1; }
/* Called first by onMidi. Note-ons/offs on the synth's channel play the synth (and do not launch clips) while it is on;
   pitch bend, mod wheel, sustain and all-notes-off reach the synth and still pass on to MIDI Learn mappings. */
function synthTakesMidi(st, d1, d2) {
  const s = S.synth; if (!s || !s.on || !SYN.node || st >= 0xF0 || !synthChannelOK(st)) return false;
  const t = st & 0xF0;
  if (t === 0x80 || t === 0x90) { synthMidi(st, d1, d2); return true; }
  if (t === 0xE0 || (t === 0xB0 && (d1 === 1 || d1 === 64 || d1 === 120 || d1 === 123))) synthMidi(st, d1, d2);
  return false;
}
function synthStatusCh() { const ch = Math.round(synthVal('midi.ch')); return ch ? ch - 1 : 0; }
function kbOn(n) { synthMidi(0x90 | synthStatusCh(), n, SYN.vel); }
function kbOff(n) { synthMidi(0x80 | synthStatusCh(), n, 0); }
// Every frame: resend after a set is loaded; start the engine for a set that was saved with the synth on.
function synthTick() {
  const s = S.synth;
  if (SYN.node && s !== SYN.sObj) { synthPanic(); synthPushAll(); if ($('#synthModal') && $('#synthModal').classList.contains('open')) renderSynth(); }
  const drOn = !!(S.drums && S.drums.on);
  if ((s && s.on || drOn) && !SYN.node && !SYN.loading && A.ctx && A.ctx.state === 'running') synthStart();
  // tempo (for synced LFOs, the arpeggiator and the drum sequencer) and the app's audio analysis, once per frame while it plays
  if (typeof drumsTick === 'function') drumsTick();
  if (SYN.node && (s && s.on || drOn)) SYN.node.port.postMessage({ clk: [S.bpm, clock.phase], ext: [A.level, A.low, A.mid, A.high, A.onset] });
  if (SYN.scopes.length && $('#synthModal') && $('#synthModal').classList.contains('open')) SYN.scopes.forEach(f => f());
  if (SYN.xyDot && SYN.xyDot.isConnected) { SYN.xyDot.style.left = synthVal('xy.x') * 100 + '%'; SYN.xyDot.style.top = (1 - synthVal('xy.y')) * 100 + '%'; }
  if (SYN.meter && $('#synthModal').classList.contains('open')) {
    SYN.meter.querySelector('i').style.width = Math.min(100, SYN.peak * 125) + '%';
    const vEl = SYN.meter.nextSibling; if (vEl) vEl.textContent = (s && s.on ? SYN.voices : 0) + ' voice' + (SYN.voices === 1 ? '' : 's');
  }
}

/* ---------------------------------------------------------------- panel */
const SYN_TABS = [['sound', 'Sound', ['Osc 1', 'Osc 2', 'Oscillators', 'Sub', 'Noise', 'Mixer', 'Filter', 'Amp envelope', 'Filter envelope', 'Mod envelope']],
  ['mod', 'Modulation', ['LFO 1', 'LFO 2', 'LFO 3', 'Mod matrix']],
  ['perform', 'Perform', ['XY pad', 'Morph pad', 'Arpeggiator', 'Voices', 'Macros']],
  ['fx', 'Effects', ['Chorus', 'Phaser', 'Delay', 'Reverb']],
  ['link', 'Visual link', ['Linked presets', 'Visual routes', 'Live signals']]];
(function synthCSS() {
  const css = `#synthModal.codelab{align-items:flex-end;background:transparent;pointer-events:none}
#synthModal.codelab .sheet{pointer-events:auto;width:min(76rem,99vw);max-height:74dvh;height:74dvh;border-radius:.6rem .6rem 0 0;box-shadow:0 -8px 30px rgba(0,0,0,.5);display:flex;flex-direction:column;overflow:hidden;padding:.6rem .8rem}
#synthModal.codelab.expanded{background:rgba(0,0,0,.55);align-items:center}
#synthModal.codelab.expanded .sheet{max-height:96dvh;height:96dvh;border-radius:.6rem}
.synbody{flex:1;overflow:auto;min-height:6rem}
.syngrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(17rem,1fr));gap:.5rem}
.syncard{border:1px solid var(--line);border-radius:.4rem;padding:.35rem .55rem .45rem;background:var(--panel2)}
.syncard h4{margin:0 0 .2rem;font-size:.75rem;letter-spacing:.08em;text-transform:uppercase;color:var(--accent);display:flex;align-items:center;cursor:pointer;user-select:none}
.syncard h4 span{flex:1}.syncard h4 em{font-style:normal;color:var(--muted)}
.syncard.shut>*:not(h4){display:none}
.syncard .prow label{min-width:5.6rem}
.syncard .chips{margin:.15rem 0}.syncard .chip{min-height:2rem;padding:0 .55rem;font-size:.72rem}
.syncard select.tin{height:2.2rem}
.synenv{width:100%;height:3.2rem;display:block;margin:.2rem 0}
.synhead{display:flex;gap:.4rem;align-items:center;flex-wrap:wrap;margin:0 0 .45rem}
.synhead h2{margin:0;font-size:1rem;letter-spacing:.1em;color:var(--accent)}
.synmeter{width:5rem;height:.45rem;border-radius:.2rem;background:var(--line);overflow:hidden}.synmeter i{display:block;height:100%;width:0;background:var(--accent2)}
.synvoices{font-size:.72rem;color:var(--muted);min-width:4.2rem}
.synpre{max-width:16rem;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.synplay{display:flex;gap:.4rem;align-items:stretch;margin-top:.45rem}
.synctl{display:flex;flex-direction:column;gap:.3rem;width:8.4rem;flex:none}
.synctl .row{display:flex;gap:.3rem;align-items:center}
.synctl .row .cbtn{flex:1;min-width:0;height:2.1rem}
.synctl .chip{min-height:2.1rem;flex:1;padding:0 .3rem;font-size:.72rem}
.synctl .lbl{font-size:.68rem;color:var(--muted)}
.synstrip{width:2.4rem;flex:none;border:1px solid var(--line);border-radius:.3rem;background:var(--bg);position:relative;touch-action:none}
.synstrip i{position:absolute;left:2px;right:2px;height:.5rem;border-radius:.2rem;background:var(--accent)}
.synstrip span{position:absolute;top:.2rem;left:0;right:0;text-align:center;font-size:.6rem;color:var(--muted);pointer-events:none}
.synkeys{position:relative;flex:1;height:7.5rem;display:flex;touch-action:none;user-select:none;-webkit-user-select:none}
.synkeys .wk{flex:1;border:1px solid #222;border-radius:0 0 .3rem .3rem;background:#ececec;margin:0 1px 0 0;position:relative}
.synkeys .wk.on,.synkeys .bk.on{background:var(--accent)}
.synkeys .wk b{position:absolute;bottom:.2rem;left:0;right:0;text-align:center;font-size:.6rem;color:#555;font-weight:600}
.synkeys .bk{position:absolute;top:0;height:60%;background:#111;border:1px solid #000;border-radius:0 0 .25rem .25rem;z-index:2}
.synkeys .lat{box-shadow:inset 0 -.35rem 0 var(--accent2)}
.rbtn.live{color:var(--accent2)}
.syntabs{margin:0 0 .4rem}.syntabs .chip{min-height:2.1rem}
.syncard.wide{grid-column:1/-1}
.mmgrid{display:grid;grid-template-columns:1.6rem minmax(7rem,1fr) 1.2rem minmax(7rem,1fr) minmax(8rem,1.4fr) minmax(6rem,.8fr);gap:.3rem .45rem;align-items:center}
.mmgrid b{font-size:.68rem;color:var(--muted);font-weight:600}.mmgrid .mmn{font-size:.75rem;color:var(--accent);text-align:center}.mmgrid .mmarrow{color:var(--muted);text-align:center}
.mmgrid select.tin,.mactgt select.tin{height:2.2rem;padding:0 .3rem;font-size:.75rem}
.mmamt .prow,.maccol .prow,.mactgt .prow{margin:0}.mmamt .prow label,.maccol .prow label,.mactgt .prow label{display:none}
.macrow{display:grid;grid-template-columns:repeat(auto-fit,minmax(12rem,1fr));gap:.6rem}
.maccol{border:1px solid var(--line);border-radius:.35rem;padding:.4rem}
.macname{font-size:.8rem;letter-spacing:.12em;color:var(--accent);font-weight:700;margin-bottom:.2rem}
.mactgt{margin-top:.25rem;display:grid;grid-template-columns:minmax(6.5rem,1fr) minmax(5rem,1fr);gap:.3rem;align-items:center}
.xypad{position:relative;aspect-ratio:1/1;max-height:15rem;margin:.3rem auto;border:1px solid var(--line);border-radius:.35rem;background:
 linear-gradient(var(--line),var(--line)) center/1px 100% no-repeat,linear-gradient(90deg,var(--line),var(--line)) center/100% 1px no-repeat,var(--bg);touch-action:none}
.xypad i{position:absolute;width:1.4rem;height:1.4rem;margin:-.7rem 0 0 -.7rem;border-radius:50%;background:var(--accent);box-shadow:0 0 12px var(--accent);pointer-events:none}
.xyl{position:absolute;font-size:.65rem;color:var(--muted)}.xyl.x{right:.3rem;bottom:.2rem}.xyl.y{left:.3rem;top:.2rem}`;
  const st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
})();
function synthModal() {
  let m = $('#synthModal');
  if (!m) { m = el('div', 'modal codelab'); m.id = 'synthModal'; m.appendChild(el('div', 'sheet')); document.body.appendChild(m); }
  return m;
}
function openSynth() { const m = synthModal(); m.classList.add('open'); m.classList.toggle('expanded', SYN.expanded); renderSynth(); }
function closeSynth() { const m = $('#synthModal'); if (m) m.classList.remove('open'); }
function toggleSynth() { const m = $('#synthModal'); if (m && m.classList.contains('open')) closeSynth(); else openSynth(); }

function paintSynthHead() {
  const b = $('#synOn'); if (b) { const on = !!(S.synth && S.synth.on); b.classList.toggle('on', on); b.textContent = on ? 'ON' : 'OFF'; }
  const r = $('#railSynth'); if (r) r.classList.toggle('live', !!(S.synth && S.synth.on));
}
function renderSynth() {
  const sh = synthModal().querySelector('.sheet'); sh.innerHTML = '';
  const head = el('div', 'synhead');
  head.appendChild(el('h2', null, SPECTRA_NAME.toUpperCase()));
  const on = el('button', 'chip'); on.id = 'synOn'; on.onclick = () => synthSetOn(!(S.synth && S.synth.on)); head.appendChild(on);
  SYN.meter = el('div', 'synmeter'); SYN.meter.appendChild(el('i')); head.appendChild(SYN.meter);
  head.appendChild(el('span', 'synvoices', '0 voices'));
  head.appendChild(el('span', 'spacer'));
  const panic = el('button', 'cbtn', 'Panic'); panic.title = 'Stop every note'; panic.onclick = synthPanic;
  const init = el('button', 'cbtn', 'Init'); init.title = 'Back to the default sound';
  init.onclick = () => { synthState().p = {}; synthPushAll(); dirty(); renderSynth(); toast('Synth reset to the default sound'); };
  const exp = el('button', 'cbtn', SYN.expanded ? 'Dock' : 'Expand');
  exp.onclick = () => { SYN.expanded = !SYN.expanded; $('#synthModal').classList.toggle('expanded', SYN.expanded); exp.textContent = SYN.expanded ? 'Dock' : 'Expand'; };
  const x = el('button', 'cbtn', 'Close'); x.onclick = closeSynth;
  const pre = el('button', 'cbtn synpre', 'Presets' + (synthState().preset ? ' · ' + synthState().preset : '')); pre.title = 'Factory sounds and your own (saved with the set); export and import';
  pre.onclick = () => openPresets('synth');
  head.append(pre, panic, init, exp, x); sh.appendChild(head);
  paintSynthHead();

  const tabs = el('div', 'chips seg syntabs');
  SYN_TABS.forEach(([k, n]) => { const b = el('button', 'chip' + (SYN.tab === k ? ' on' : ''), n); b.onclick = () => { SYN.tab = k; renderSynth(); }; tabs.appendChild(b); });
  sh.appendChild(tabs);
  SYN.scopes = []; SYN.xyDot = null;
  const body = el('div', 'synbody'), grid = el('div', 'syngrid'); body.appendChild(grid); sh.appendChild(body);
  SYN_TABS.find(t => t[0] === SYN.tab)[2].forEach(sec => grid.appendChild(sec === 'Mod matrix' ? matrixCard() : sec === 'Macros' ? macrosCard() : sec === 'XY pad' ? xyCard() : sec === 'Morph pad' ? morphCard() : sec === 'Linked presets' ? vlPresetsCard() : sec === 'Visual routes' ? vlRoutesCard() : sec === 'Live signals' ? vlSignalsCard() : synthCard(sec)));
  sh.appendChild(synthPlayBar());
}
function synthCard(sec) {
  const card = el('div', 'syncard' + (SYN.collapsed.has(sec) ? ' shut' : ''));
  const h = el('h4'); h.appendChild(el('span', null, sec)); h.appendChild(el('em', null, SYN.collapsed.has(sec) ? '▸' : '▾'));
  h.onclick = () => { if (SYN.collapsed.has(sec)) SYN.collapsed.delete(sec); else SYN.collapsed.add(sec); card.classList.toggle('shut'); h.lastChild.textContent = card.classList.contains('shut') ? '▸' : '▾'; };
  card.appendChild(h);
  let envCv = null;
  const repaintEnv = () => { if (envCv) drawEnv(envCv, sec); };
  (SP_BY_SECTION[sec] || []).forEach(q => synthControl(card, q, repaintEnv));
  if (sec.startsWith('LFO ')) { const cv = el('canvas', 'synenv'); cv.width = 600; cv.height = 96; card.insertBefore(cv, card.children[1]); SYN.scopes.push(() => drawLfo(cv, +sec.slice(4))); }
  if (sec.endsWith('envelope')) { envCv = el('canvas', 'synenv'); envCv.width = 600; envCv.height = 96; card.insertBefore(envCv, card.children[1]); requestAnimationFrame(repaintEnv); }
  if (sec === 'Arpeggiator') card.appendChild(el('div', 'clhelp', 'Hold a chord and the arpeggiator plays it as a pattern, in time with the set’s tempo (or the host’s). Latch keeps it going after you let go; a new chord replaces it. Every step is a new note, so the note-on pulse in Visual link fires on each one.'));
  if (sec === 'Delay') card.appendChild(el('div', 'clhelp', 'Tempo sync on: the delay uses Division at the set’s tempo. Off: it uses Time.'));
  if (sec === 'Voices') card.appendChild(el('div', 'clhelp', `MIDI: notes on the synth's channel play it while it is on (instead of launching clips); pitch bend, mod wheel (vibrato) and sustain pedal work too. Tap a slider with MIDI Learn on to map a knob.`));
  return card;
}
function synthControl(card, q, onChange) {
  const [k, name, , kind, mn, mx, def, , , choices] = q;
  if (kind === 'enum' || kind === 'bool') {
    const opts = kind === 'bool' ? ['Off', 'On'] : choices;
    if (opts.length > 12 || opts.join('').length > 64) {
      const row = el('div', 'prow'); row.appendChild(el('label', null, name));
      const s = el('select', 'tin'); s.setAttribute('aria-label', name);
      opts.forEach((o, i) => { const op = el('option', null, o); op.value = i; if (Math.round(synthVal(k)) === i) op.selected = true; s.appendChild(op); });
      s.onchange = () => { synthSet(k, +s.value); onChange(); }; row.appendChild(s); card.appendChild(row); return;
    }
    const row = el('div', 'prow'); row.appendChild(el('label', null, name));
    const c = el('div', 'chips seg');
    opts.forEach((o, i) => { const b = el('button', 'chip' + (Math.round(synthVal(k)) === i ? ' on' : ''), o);
      b.onclick = () => { if (macroCatch('synth:' + k)) return; if (midiLearn) { learnPath = 'synth:' + k; toast('Move a MIDI control to map'); return; }
        synthSet(k, i); c.querySelectorAll('.chip').forEach((x, j) => x.classList.toggle('on', j === i)); onChange(); };
      c.appendChild(b); });
    row.appendChild(c); card.appendChild(row); return;
  }
  slider(card, { label: name, min: 0, max: 1, def: synthNorm(q, def), path: 'synth:' + k,
    get: () => synthNorm(q, synthVal(k)), set: t => { synthSet(k, synthDenorm(q, t)); onChange(); }, fmt: t => synthFmt(q, synthDenorm(q, t)) });
}
function drawEnv(cv, sec) {
  const pre = sec === 'Amp envelope' ? 'aenv' : sec === 'Filter envelope' ? 'fenv' : 'menv';
  const a = synthVal(pre + '.a'), d = synthVal(pre + '.d'), s = synthVal(pre + '.s'), r = synthVal(pre + '.r'), cu = synthVal(pre + '.curve');
  const g = cv.getContext('2d'), W = cv.width, H = cv.height, pad = 6;
  const tot = a + d + r + Math.max(.25, (a + d + r) * .35), x = t => pad + t / tot * (W - pad * 2), y = v => H - pad - v * (H - pad * 2);
  const css = getComputedStyle(document.body);
  g.clearRect(0, 0, W, H); g.lineWidth = 3; g.strokeStyle = css.getPropertyValue('--accent') || '#c8ff3c'; g.beginPath();
  // same RC shapes as the engine: curve 0 ≈ linear, 1 = strongly exponential
  const ra = Math.pow(10, 2 - 2.5 * cu), rd = Math.pow(10, 2 - 5.5 * cu);
  const seg = (t0, len, from, to, ratio, rise) => { for (let i = 0; i <= 40; i++) { const f = i / 40; const shape = rise ? (1 + ratio) * (1 - Math.exp(-f * Math.log((1 + ratio) / ratio))) : (1 - (1 + ratio) * (1 - Math.exp(-f * Math.log((1 + ratio) / ratio)))); const v = rise ? from + (to - from) * Math.min(1, shape) : to + (from - to) * Math.max(0, shape); g.lineTo(x(t0 + f * len), y(v)); } };
  g.moveTo(x(0), y(0)); seg(0, a, 0, 1, ra, true); seg(a, d, 1, s, rd, false);
  const hold = Math.max(.25, (a + d + r) * .35); g.lineTo(x(a + d + hold), y(s)); seg(a + d + hold, r, s, 0, rd, false); g.stroke();
  g.fillStyle = css.getPropertyValue('--muted') || '#888'; g.font = '20px system-ui';
  g.fillText(`A ${synthFmt(SPECTRA_PARAMS[SP_ID[pre + '.a']], a)} · D ${synthFmt(SPECTRA_PARAMS[SP_ID[pre + '.d']], d)} · S ${s.toFixed(2)} · R ${synthFmt(SPECTRA_PARAMS[SP_ID[pre + '.r']], r)}`, pad + 4, 22);
}

/* ---------------------------------------------------------------- modulation views */
// One cycle of the LFO's shape, and a dot running at its real rate (tempo-synced ones follow the beat).
function drawLfo(cv, k) {
  const g = cv.getContext('2d'), W = cv.width, H = cv.height, css = getComputedStyle(document.body);
  const wave = Math.round(synthVal(`lfo${k}.wave`)), ph = synthVal(`lfo${k}.phase`), uni = Math.round(synthVal(`lfo${k}.pol`)) === 1;
  const sync = Math.round(synthVal(`lfo${k}.sync`)) === 1, div = SPECTRA_DIV_BEATS[Math.round(synthVal(`lfo${k}.div`))];
  const rate = sync ? S.bpm / 60 / div : synthVal(`lfo${k}.rate`);
  const shape = p => { p = ((p % 1) + 1) % 1;
    switch (wave) { case 0: return Math.sin(2 * Math.PI * p); case 1: return p < .25 ? 4 * p : p < .75 ? 2 - 4 * p : 4 * p - 4; case 2: return 2 * p - 1; case 3: return 1 - 2 * p;
      case 4: return p < .5 ? 1 : -1; case 5: return p < .25 ? 1 : -1;
      default: { const seg = Math.floor(p * 6), f = p * 6 - seg, r = i => Math.sin(i * 12.9898 + k * 7.1) * 43758.5453 % 1; const a = r(seg), b = r(seg + 1); return wave === 7 || wave === 9 ? a + (b - a) * f * f * (3 - 2 * f) : a; } } };
  const y = v => (uni ? 1 - (v * .5 + .5) : .5 - v * .5) * (H - 12) + 6;
  g.clearRect(0, 0, W, H); g.strokeStyle = css.getPropertyValue('--line') || '#333'; g.lineWidth = 1; g.beginPath(); g.moveTo(0, y(0)); g.lineTo(W, y(0)); g.stroke();
  g.strokeStyle = css.getPropertyValue('--accent') || '#c8ff3c'; g.lineWidth = 3; g.beginPath();
  for (let i = 0; i <= 120; i++) { const p = i / 120; const v = shape(p + ph); if (i) g.lineTo(p * W, y(v)); else g.moveTo(0, y(v)); }
  g.stroke();
  const t = sync ? (clock.phase / div) % 1 : (performance.now() / 1000 * rate) % 1;
  g.fillStyle = css.getPropertyValue('--accent2') || '#fff'; g.beginPath(); g.arc(t * W, y(shape(t + ph)), 7, 0, Math.PI * 2); g.fill();
  g.fillStyle = css.getPropertyValue('--muted') || '#888'; g.font = '20px system-ui';
  g.fillText(sync ? `${PARAM_CHOICES(`lfo${k}.div`)[Math.round(synthVal(`lfo${k}.div`))]} · ${rate.toFixed(2)} Hz` : `${rate.toFixed(2)} Hz`, 8, 22);
}
function PARAM_CHOICES(k) { return SPECTRA_PARAMS[SP_ID[k]][9]; }
function synthSelect(k, onPick) {
  const q = SPECTRA_PARAMS[SP_ID[k]], s = el('select', 'tin'); s.setAttribute('aria-label', q[1]);
  q[9].forEach((o, i) => { const op = el('option', null, o); op.value = i; if (Math.round(synthVal(k)) === i) op.selected = true; s.appendChild(op); });
  s.onchange = () => { synthSet(k, +s.value); if (onPick) onPick(); }; return s;
}
function synthMiniSlider(host, k, label) {
  const q = SPECTRA_PARAMS[SP_ID[k]];
  slider(host, { label, min: 0, max: 1, def: synthNorm(q, q[6]), path: 'synth:' + k, get: () => synthNorm(q, synthVal(k)), set: t => synthSet(k, synthDenorm(q, t)), fmt: t => synthFmt(q, synthDenorm(q, t)) });
}
function cardShell(title, wide) {
  const card = el('div', 'syncard' + (wide ? ' wide' : '')); const h = el('h4'); h.appendChild(el('span', null, title)); card.appendChild(h); return card;
}
function matrixCard() {
  const card = cardShell('Mod matrix', true);
  card.appendChild(el('div', 'clhelp', 'Each slot sends a source to a destination. Amount sets how far (− turns it upside down); Curve shapes the response. LFOs, Pitch bend, Note and Random per note swing both ways; the others go from 0 up.'));
  const grid = el('div', 'mmgrid');
  ['', 'Source', '', 'Destination', 'Amount', 'Curve'].forEach(t => grid.appendChild(el('b', null, t)));
  for (let i = 1; i <= 8; i++) {
    grid.appendChild(el('span', 'mmn', i));
    grid.appendChild(synthSelect(`mm${i}.src`));
    grid.appendChild(el('span', 'mmarrow', '→'));
    grid.appendChild(synthSelect(`mm${i}.dst`));
    const a = el('div', 'mmamt'); synthMiniSlider(a, `mm${i}.amt`, ''); grid.appendChild(a);
    grid.appendChild(synthSelect(`mm${i}.curve`));
  }
  card.appendChild(grid); return card;
}
function macrosCard() {
  const card = cardShell('Macros', true);
  card.appendChild(el('div', 'clhelp', 'Four performance macros. Each moves up to three targets at once (pick them below each fader); they can also be used as sources in the Mod matrix, mapped to MIDI knobs, or driven by the app’s own macros.'));
  const row = el('div', 'macrow');
  SPECTRA_MACRO_NAMES.forEach((nm, i) => {
    const m = el('div', 'maccol'); m.appendChild(el('div', 'macname', nm.toUpperCase()));
    synthMiniSlider(m, `mac${i + 1}.val`, '');
    for (let j = 1; j <= 3; j++) { const t = el('div', 'mactgt'); t.appendChild(synthSelect(`mac${i + 1}.d${j}`)); synthMiniSlider(t, `mac${i + 1}.a${j}`, ''); m.appendChild(t); }
    row.appendChild(m);
  });
  card.appendChild(row); return card;
}
function xyCard() {
  const card = cardShell('XY pad', false);
  const pad = el('div', 'xypad'); const dot = el('i'); pad.appendChild(dot); SYN.xyDot = dot;
  pad.appendChild(el('span', 'xyl x', 'X')); pad.appendChild(el('span', 'xyl y', 'Y'));
  const paint = () => { dot.style.left = synthVal('xy.x') * 100 + '%'; dot.style.top = (1 - synthVal('xy.y')) * 100 + '%'; };
  const at = e => { const r = pad.getBoundingClientRect(); synthSet('xy.x', clamp((e.clientX - r.left) / r.width, 0, 1)); synthSet('xy.y', clamp(1 - (e.clientY - r.top) / r.height, 0, 1)); paint(); };
  pad.addEventListener('pointerdown', e => { audioEnsure(); if (macroCatch('synth:xy.x')) return; if (midiLearn) { learnPath = 'synth:xy.x'; toast('Move a MIDI control to map X (use the Y slider below for Y)'); return; } pad.setPointerCapture(e.pointerId); at(e); });
  pad.addEventListener('pointermove', e => { if (pad.hasPointerCapture(e.pointerId)) at(e); });
  pad.addEventListener('dblclick', () => { synthSet('xy.x', .5); synthSet('xy.y', .5); paint(); });
  card.appendChild(pad); requestAnimationFrame(paint);
  card.appendChild(el('div', 'clhelp', 'The centre is “no change”; double-tap to return there. Drag to sweep two destinations at once.'));
  const r1 = el('div', 'prow'); r1.appendChild(el('label', null, 'X →')); r1.appendChild(synthSelect('xy.xdst')); card.appendChild(r1); synthMiniSlider(card, 'xy.xamt', 'X amount');
  const r2 = el('div', 'prow'); r2.appendChild(el('label', null, 'Y →')); r2.appendChild(synthSelect('xy.ydst')); card.appendChild(r2); synthMiniSlider(card, 'xy.yamt', 'Y amount');
  synthMiniSlider(card, 'xy.x', 'X'); synthMiniSlider(card, 'xy.y', 'Y');
  return card;
}

/* ---------------------------------------------------------------- on-screen keyboard */
function synthPlayBar() {
  const bar = el('div', 'synplay');
  const ctl = el('div', 'synctl');
  const r1 = el('div', 'row'); const dn = el('button', 'cbtn', 'Oct −'), up = el('button', 'cbtn', 'Oct +');
  const octL = el('span', 'lbl', 'C' + SYN.oct);
  dn.onclick = () => { SYN.oct = Math.max(0, SYN.oct - 1); octL.textContent = 'C' + SYN.oct; buildKeys(); };
  up.onclick = () => { SYN.oct = Math.min(8, SYN.oct + 1); octL.textContent = 'C' + SYN.oct; buildKeys(); };
  r1.append(dn, up); ctl.appendChild(r1);
  const r2 = el('div', 'row'); const hold = el('button', 'chip' + (SYN.hold ? ' on' : ''), 'Hold'); const sus = el('button', 'chip' + (SYN.sus ? ' on' : ''), 'Sustain');
  hold.title = 'Latch: tap a key to start it, tap again to stop it';
  hold.onclick = () => { SYN.hold = !SYN.hold; hold.classList.toggle('on', SYN.hold); if (!SYN.hold) { SYN.latched.forEach(n => kbOff(n)); SYN.latched.clear(); paintKeys(); } };
  sus.onclick = () => { SYN.sus = !SYN.sus; sus.classList.toggle('on', SYN.sus); synthMidi(0xB0 | synthStatusCh(), 64, SYN.sus ? 127 : 0); };
  r2.append(hold, sus); ctl.appendChild(r2);
  const vrow = el('div'); slider(vrow, { label: 'Vel', min: 1, max: 127, def: 100, get: () => SYN.vel, set: v => { SYN.vel = Math.round(v); }, fmt: v => Math.round(v) + '' });
  vrow.querySelector('label').style.minWidth = '1.8rem'; ctl.appendChild(vrow);
  ctl.appendChild(octL);
  bar.appendChild(ctl);
  // pitch bend (springs back) and mod wheel strips
  const strip = (name, spring, get, set) => {
    const s = el('div', 'synstrip'); const knob = el('i'); s.appendChild(knob); s.appendChild(el('span', null, name));
    const paint = () => { knob.style.top = `calc(${(1 - get()) * 100}% - .25rem)`; };
    const at = e => { const r = s.getBoundingClientRect(); set(clamp(1 - (e.clientY - r.top) / r.height, 0, 1)); paint(); };
    s.addEventListener('pointerdown', e => { audioEnsure(); s.setPointerCapture(e.pointerId); at(e); });
    s.addEventListener('pointermove', e => { if (s.hasPointerCapture(e.pointerId)) at(e); });
    const end = () => { if (spring) { set(.5); paint(); } };
    s.addEventListener('pointerup', end); s.addEventListener('pointercancel', end);
    requestAnimationFrame(paint); return s;
  };
  bar.appendChild(strip('Bend', true, () => SYN.bend * .5 + .5, v => { SYN.bend = v * 2 - 1; const b = Math.round(clamp(v, 0, 1) * 16383); synthMidi(0xE0 | synthStatusCh(), b & 127, b >> 7); }));
  bar.appendChild(strip('Mod', false, () => SYN.wheel, v => { SYN.wheel = v; synthMidi(0xB0 | synthStatusCh(), 1, Math.round(v * 127)); }));
  const keys = el('div', 'synkeys'); SYN.keysEl = keys; bar.appendChild(keys);
  buildKeys();
  // pointer play: multi-touch, glide across keys, Hold latches
  const noteAt = e => { const t = document.elementFromPoint(e.clientX, e.clientY); const k = t && t.closest ? t.closest('[data-n]') : null; return k && keys.contains(k) ? +k.dataset.n : null; };
  keys.addEventListener('pointerdown', e => {
    e.preventDefault(); if (!(S.synth && S.synth.on)) { synthSetOn(true).then(() => keyDown(e, noteAt(e))); } else keyDown(e, noteAt(e));
    try { keys.setPointerCapture(e.pointerId); } catch (_) { }
  });
  keys.addEventListener('pointermove', e => { if (!SYN.down.has(e.pointerId) || SYN.hold) return; const n = noteAt(e); if (n != null && n !== SYN.down.get(e.pointerId)) { kbOff(SYN.down.get(e.pointerId)); SYN.down.set(e.pointerId, n); kbOn(n); paintKeys(); } });
  const lift = e => { const n = SYN.down.get(e.pointerId); if (n == null) return; SYN.down.delete(e.pointerId); if (!SYN.hold) kbOff(n); paintKeys(); };
  keys.addEventListener('pointerup', lift); keys.addEventListener('pointercancel', lift); keys.addEventListener('lostpointercapture', lift);
  return bar;
}
function keyDown(e, n) {
  if (n == null) return;
  if (SYN.hold) { if (SYN.latched.has(n)) { SYN.latched.delete(n); kbOff(n); } else { SYN.latched.add(n); kbOn(n); } SYN.down.set(e.pointerId, n); paintKeys(); return; }
  SYN.down.set(e.pointerId, n); kbOn(n); paintKeys();
}
function buildKeys() {
  const k = SYN.keysEl; if (!k) return;
  // release anything held on the old range first, so a re-layout never leaves a note hanging
  SYN.down.forEach(n => kbOff(n)); SYN.down.clear();
  k.innerHTML = '';
  const span = innerWidth > 1100 ? 3 : 2, base = 12 * (SYN.oct + 1);
  const whites = [], blacks = [];
  for (let n = base; n <= base + span * 12; n++) { const pc = n % 12; ([1, 3, 6, 8, 10].includes(pc) ? blacks : whites).push(n); }
  whites.forEach(n => { const w = el('div', 'wk'); w.dataset.n = n; if (n % 12 === 0) w.appendChild(el('b', null, 'C' + (Math.floor(n / 12) - 1))); k.appendChild(w); });
  const ww = 100 / whites.length;
  blacks.forEach(n => { const i = whites.indexOf(n - 1); const b = el('div', 'bk'); b.dataset.n = n; b.style.left = `calc(${(i + 1) * ww}% - ${ww * .3}%)`; b.style.width = ww * .6 + '%'; k.appendChild(b); });
  paintKeys();
}
function paintKeys() {
  if (!SYN.keysEl) return;
  const down = new Set(SYN.down.values());
  SYN.keysEl.querySelectorAll('[data-n]').forEach(x => { const n = +x.dataset.n; x.classList.toggle('on', down.has(n) || SYN.latched.has(n)); x.classList.toggle('lat', SYN.latched.has(n)); });
}

/* ---------------------------------------------------------------- A/B/C/D morph pad (stage 4)
   Four stored sounds sit in the corners (A top-left, B top-right, C bottom-left, D bottom-right). With the pad on, the
   synth blends between them as you move the dot: smooth controls glide, switches and choices take the nearest corner.
   An empty corner follows the current sound. Snapshots are saved with the set (synth.snaps) and hold only the sound —
   voices, MIDI channel, the arpeggiator, the pad itself, the XY pad and the macro faders are left alone. */
const SNAP_NAMES = ['A', 'B', 'C', 'D'];
function synthSnaps() { const s = synthState(); if (!Array.isArray(s.snaps)) s.snaps = [null, null, null, null]; while (s.snaps.length < 4) s.snaps.push(null); return s.snaps; }
function synthPushSnap(i) {
  if (!SYN.node) return;
  const sn = synthSnaps()[i];
  if (!sn) { SYN.node.port.postMessage({ snap: [i, null] }); return; }
  const a = new Float32Array(SPECTRA_PARAMS.length);
  SPECTRA_PARAMS.forEach((q, j) => { const v = sn.p ? sn.p[q[0]] : null; a[j] = v != null ? v : q[6]; });
  SYN.node.port.postMessage({ snap: [i, a] });
}
function synthStoreSnap(i) {
  const p = {}; const cur = synthState().p;
  SPECTRA_PARAMS.forEach(q => { if (q[10] && cur[q[0]] != null) p[q[0]] = cur[q[0]]; });
  synthSnaps()[i] = { p }; synthPushSnap(i); dirty(); toast(`Sound stored in corner ${SNAP_NAMES[i]}`);
}
function synthRecallSnap(i) {
  const sn = synthSnaps()[i]; if (!sn) return;
  const s = synthState(), np = {};
  for (const k in s.p) { const q = SPECTRA_PARAMS[SP_ID[k]]; if (q && !q[10]) np[k] = s.p[k]; }   // keep the performance settings
  Object.assign(np, sn.p); s.p = np; synthPushAll(); dirty(); renderSynth(); toast(`Corner ${SNAP_NAMES[i]} is now the current sound`);
}
function synthClearSnap(i) { synthSnaps()[i] = null; synthPushSnap(i); dirty(); renderSynth(); }
function morphCard() {
  const card = cardShell('Morph pad', false);
  const top = el('div', 'prow'); top.appendChild(el('label', null, 'Morph'));
  const segs = el('div', 'chips seg');
  ['Off', 'On'].forEach((o, i) => { const b = el('button', 'chip' + (Math.round(synthVal('abcd.on')) === i ? ' on' : ''), o); b.onclick = () => { synthSet('abcd.on', i); renderSynth(); }; segs.appendChild(b); });
  top.appendChild(segs); card.appendChild(top);
  const snaps = synthSnaps();
  const pad = el('div', 'xypad mpad' + (synthVal('abcd.on') ? '' : ' dim')); const dot = el('i'); pad.appendChild(dot);
  [['A', 'tl'], ['B', 'tr'], ['C', 'bl'], ['D', 'br']].forEach(([n, c], i) => pad.appendChild(el('b', 'mcorner ' + c + (snaps[i] ? ' full' : ''), n)));
  const paint = () => { dot.style.left = synthVal('abcd.x') * 100 + '%'; dot.style.top = (1 - synthVal('abcd.y')) * 100 + '%'; };
  const at = e => { const r = pad.getBoundingClientRect(); synthSet('abcd.x', clamp((e.clientX - r.left) / r.width, 0, 1)); synthSet('abcd.y', clamp(1 - (e.clientY - r.top) / r.height, 0, 1)); paint(); };
  pad.addEventListener('pointerdown', e => { audioEnsure(); if (macroCatch('synth:abcd.x')) return; if (midiLearn) { learnPath = 'synth:abcd.x'; toast('Move a MIDI control to map morph X (use the Y slider below for Y)'); return; } pad.setPointerCapture(e.pointerId); at(e); });
  pad.addEventListener('pointermove', e => { if (pad.hasPointerCapture(e.pointerId)) at(e); });
  pad.addEventListener('dblclick', () => { synthSet('abcd.x', .5); synthSet('abcd.y', .5); paint(); });
  card.appendChild(pad); requestAnimationFrame(paint); SYN.scopes.push(paint);
  const grid = el('div', 'mrows');
  SNAP_NAMES.forEach((n, i) => {
    const r = el('div', 'mrow'); r.appendChild(el('b', null, n)); r.appendChild(el('small', null, snaps[i] ? 'stored' : 'empty — follows the current sound'));
    const st = el('button', 'cbtn', 'Store'); st.title = `Store the current sound in ${n}`; st.onclick = () => { synthStoreSnap(i); renderSynth(); };
    const rc = el('button', 'cbtn', 'Recall'); rc.title = `Make ${n} the current sound (to edit it, then Store it again)`; rc.disabled = !snaps[i]; rc.onclick = () => synthRecallSnap(i);
    const cl = el('button', 'cbtn', 'Clear'); cl.disabled = !snaps[i]; cl.onclick = () => synthClearSnap(i);
    r.append(st, rc, cl); grid.appendChild(r);
  });
  card.appendChild(grid);
  card.appendChild(el('div', 'clhelp', 'Shape a sound and Store it in a corner; do the same for the others, then switch Morph on and drag between them. While Morph is on you hear the blend, not the panel’s sliders — Recall a corner to edit it. The pad position can be mapped to MIDI, automated by a host, and used as a Visual link signal.'));
  synthMiniSlider(card, 'abcd.x', 'X'); synthMiniSlider(card, 'abcd.y', 'Y');
  return card;
}
(function morphCSS() {
  const st = document.createElement('style');
  st.textContent = `.mpad.dim{opacity:.55}.mpad .mcorner{position:absolute;font-size:.7rem;padding:.1rem .3rem;border-radius:.25rem;border:1px solid var(--line,#444);opacity:.6;pointer-events:none}
.mpad .mcorner.full{opacity:1;background:var(--accent,#7cf);color:#000;border-color:transparent}
.mpad .tl{left:.3rem;top:.3rem}.mpad .tr{right:.3rem;top:.3rem}.mpad .bl{left:.3rem;bottom:.3rem}.mpad .br{right:.3rem;bottom:.3rem}
.mrows{display:grid;gap:.25rem;margin:.4rem 0}.mrow{display:flex;align-items:center;gap:.35rem}.mrow b{width:1.2rem}.mrow small{flex:1;opacity:.7;font-size:.68rem}`;
  document.head.appendChild(st);
})();
