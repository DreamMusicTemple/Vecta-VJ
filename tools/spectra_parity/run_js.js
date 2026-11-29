// Renders events.txt through the JavaScript (web) engine → out_js.f32, then compares with out_cpp.f32.
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '../../web/spectra-dsp.js'), 'utf8');
const dsrc = fs.readFileSync(path.join(__dirname, '../../web/drums-dsp.js'), 'utf8');
const { spectraMakeEngine, SPECTRA_PARAMS, SPECTRA_DIV_BEATS } = new Function(src + '; return { spectraMakeEngine, SPECTRA_PARAMS, SPECTRA_DIV_BEATS };')();
const DR = new Function(dsrc + '; return { drumsMakeEngine, DRUM_PARAMS, DRUM_DIV_BEATS, DRUM_NOTES, DRUM_DEF_DIV };')();
const Synth = spectraMakeEngine(SPECTRA_PARAMS, SPECTRA_DIV_BEATS, DR.drumsMakeEngine(DR.DRUM_PARAMS, DR.DRUM_DIV_BEATS, DR.DRUM_NOTES, DR.DRUM_DEF_DIV)), s = new Synth(48000); s.setEnabled(1);
const drumEv = a => { const d = s.drums, n = a.slice(3).map(Number);
  if (a[2] === 'p') d.setParam(n[0], n[1]); else if (a[2] === 's') d.setStep(n[0], n[1], n[2], n[3], Math.fround(n[4]), Math.fround(n[5]), Math.fround(n[6]), n[7]);
  else if (a[2] === 'k') d.setTrack(n[0], n[1], n[2], n[3]); else if (a[2] === 'b') d.setBars(n[0], n[1]); else if (a[2] === 'c') d.setChain(n.slice(2, 2 + n[1]), n[1], n[0]);
  else if (a[2] === 'y') d.select(n[0]); else if (a[2] === 'z') d.play(n[0]); else if (a[2] === 'r') d.recOn = n[0]; else if (a[2] === 'e') d.enabledFlag = n[0];
  else if (a[2] === 'f') d.setStepFx(n[0], n[1], n[2], Math.fround(n[3]), Math.fround(n[4]), Math.fround(n[5]), Math.fround(n[6]));
  else if (a[2] === 'w') { const [tr, len, hz, dec, rate] = n; if (len <= 0) d.setSample(tr, null, 0); else { const x = new Float32Array(len); for (let i = 0; i < len; i++) x[i] = Math.sin(2.0 * 3.141592653589793 * hz * i / rate) * Math.exp(-i / (dec * rate)) * (1.0 - i / len); d.setSample(tr, x, rate); } } };
const lines = fs.readFileSync(path.join(__dirname, 'events.txt'), 'utf8').trim().split('\n');
const out = []; let pos = 0; const L = new Float32Array(128), R = new Float32Array(128);
const renderTo = target => { while (pos < target) { const n = Math.min(128 - pos % 128, target - pos); s.render(L, R, n); for (let i = 0; i < n; i++) out.push(L[i], R[i]); pos += n; } };
for (const ln of lines) { const a = ln.split(' ');
  if (a[0] === 'END') { renderTo(+a[1]); break; }
  renderTo(+a[0]); if (a[1] === 'P') s.setParam(+a[2], +a[3]); else if (a[1] === 'C') s.setTempo(+a[2], +a[3]); else if (a[1] === 'S') s.setSnapshot(+a[2], +a[3] ? a.slice(4, 4 + +a[3]).map(Number) : null); else if (a[1] === 'D') drumEv(a); else if (a[1] === 'E') s.setFeatures(+a[2], +a[3], +a[4], +a[5], +a[6]); else s.midi(+a[2], +a[3], +a[4]); }
const js = Float32Array.from(out); fs.writeFileSync(path.join(__dirname, 'out_js.f32'), Buffer.from(js.buffer));
const rd = f => { const b = fs.readFileSync(path.join(__dirname, f)); return new Float32Array(b.buffer, b.byteOffset, b.length / 4); };
const cpp = rd('out_cpp.f32'), noise = fs.existsSync(path.join(__dirname, 'out_cpp_fm.f32')) ? rd('out_cpp_fm.f32') : null;
if (cpp.length !== js.length) { console.log('LENGTH MISMATCH', cpp.length, js.length); process.exit(1); }
// Compare in 0.1 s windows. Where the music is chaotic (very high-gain saturating feedback), tiny rounding differences
// grow: the C++ engine built with different floating-point rounding (out_cpp_fm) shows how much. A window fails only
// if JS differs from C++ by more than 4× that self-difference (and more than 1e-4).
const W = 4800 * 2; let worst = 0, fails = [], chaotic = 0, maxd = 0, exactWin = 0, nWin = 0;
for (let w0 = 0; w0 < js.length; w0 += W) {
  let d = 0, self = 0;
  for (let i = w0; i < Math.min(js.length, w0 + W); i++) { d = Math.max(d, Math.abs(js[i] - cpp[i])); if (noise) self = Math.max(self, Math.abs(noise[i] - cpp[i])); }
  nWin++; maxd = Math.max(maxd, d); if (d < 1e-5) exactWin++;
  if (self > 1e-4) chaotic++;
  if (d > Math.max(1e-4, 4 * self)) fails.push(`${(w0 / 2 / 48000).toFixed(1)} s (${d.toExponential(1)} vs self ${self.toExponential(1)})`);
}
console.log(`JS vs C++: ${js.length / 2} frames in ${nWin} windows · ${exactWin} windows within 1e-5 · ${chaotic} chaotic windows (C++ differs from itself there too) · max |diff| ${maxd.toExponential(2)}`);
if (fails.length) { console.log('FAIL in', fails.join(', ')); process.exit(1); }
console.log('parity OK');
