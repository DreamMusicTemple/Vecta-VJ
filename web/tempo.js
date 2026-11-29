/* Vektur VJ tempo detection — JavaScript port of native/VectaCore/src/tempo.rs.
   Inlined into vecta-vj.html between TEMPO:BEGIN/END by tools/build_web.py. */
/* TEMPO:BEGIN */
function detectTempo(samples, sr) {
  const FPS = 100, fallback = { bpm: 120, offset: 0, confidence: 0 };
  if (sr < 1000 || samples.length < sr * 4) return fallback;
  const hop = Math.max(1, Math.round(sr / FPS)), n = Math.floor(samples.length / hop);
  const a = 1 - Math.exp(-2 * Math.PI * 150 / sr);
  let lp = 0; const low = new Float32Array(n), all = new Float32Array(n);
  for (let f = 0; f < n; f++) {
    let el = 0, ea = 0;
    for (let i = f * hop, e = (f + 1) * hop; i < e; i++) { const x = samples[i]; lp += a * (x - lp); el += lp * lp; ea += x * x; }
    low[f] = Math.log(1 + el * 1000 / hop); all[f] = Math.log(1 + ea * 1000 / hop);
  }
  const raw = new Float32Array(n);
  for (let i = 1; i < n; i++) raw[i] = Math.max(0, low[i] - low[i - 1]) + 0.5 * Math.max(0, all[i] - all[i - 1]);
  const pre = new Float64Array(n + 1); for (let i = 0; i < n; i++) pre[i + 1] = pre[i] + raw[i];
  const env = new Float32Array(n), w = 25;
  for (let i = 0; i < n; i++) { const a0 = Math.max(0, i - w), b0 = Math.min(n, i + w + 1); env[i] = Math.max(0, raw[i] - (pre[b0] - pre[a0]) / (b0 - a0)); }
  if (n < 400) return fallback;

  const minLag = 25, maxLag = 112, ac = new Float32Array(2 * maxLag + 2);
  for (let lag = minLag; lag < ac.length; lag++) { let s = 0; for (let i = 0; i < n - lag; i++) s += env[i] * env[i + lag]; ac[lag] = s / (n - lag); }
  let bestLag = 50, bestScore = -Infinity;
  for (let lag = minLag; lag <= maxLag; lag++) {
    const bpm = 60 * FPS / lag, prior = Math.exp(-0.5 * Math.pow(Math.log2(bpm / 120) / 0.7, 2));
    const score = (ac[lag] + 0.5 * (ac[2 * lag] || 0)) * prior;
    if (score > bestScore) { bestScore = score; bestLag = lag; }
  }
  let bpm = 60 * FPS / bestLag; while (bpm < 70) bpm *= 2; while (bpm > 180) bpm /= 2;

  const interp = x => { if (x < 0) return 0; const i = Math.floor(x); if (i + 1 >= n) return 0; const f = x - i; return env[i] * (1 - f) + env[i + 1] * f; };
  const comb = period => {
    let bp = 0, bs = 0, total = 0, count = 0;
    for (let ph = 0; ph < period; ph += 0.5) {
      let s = 0, k = 0; for (let t = ph; Math.floor(t) + 1 < n; t += period) { s += interp(t); k++; }
      if (k) s /= k; total += s; count++; if (s > bs) { bs = s; bp = ph; }
    }
    return [bp, bs, count ? total / count : 0];
  };
  let best = [bpm, 0, 0, 1];
  for (let b = bpm - 2; b <= bpm + 2 + 1e-6; b += 0.02) { const [ph, s, m] = comb(60 * FPS / b); if (s > best[2]) best = [b, ph, s, Math.max(m, 1e-9)]; }
  const dbl = best[0] * 2;
  if (dbl <= 185) { const [ph2, s2, m2] = comb(60 * FPS / dbl); if (s2 >= 0.7 * best[2]) best = [dbl, ph2, s2, Math.max(m2, 1e-9)]; }
  let out = Math.round(best[0] * 10) / 10; if (Math.abs(out - Math.round(out)) < 0.12) out = Math.round(out);
  return { bpm: out, offset: best[1] / FPS, confidence: best[2] / best[3] };
}
/* TEMPO:END */
if (typeof module !== 'undefined') module.exports = { detectTempo };
