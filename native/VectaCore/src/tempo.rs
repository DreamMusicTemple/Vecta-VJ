//! Offline tempo and downbeat-phase detection for imported tracks.
//!
//! 1. 100 frames/s onset envelope from low-band and full-band log energy rises.
//! 2. Autocorrelation over 54–240 BPM with a comb (L + 2L) and a prior centred on
//!    120 BPM, folded into the 70–180 BPM range.
//! 3. Fine search (±2 BPM in 0.02 steps) of a beat comb over the whole track,
//!    which also yields the first-beat offset.
//!
//! The web build (`detectTempo` in vecta-vj.html) runs the same steps.

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct TempoResult {
    pub bpm: f32,
    /// Seconds from the start of the file to the first beat.
    pub offset: f32,
    /// Peak-to-mean ratio of the beat comb; above ~1.5 is a confident result.
    pub confidence: f32,
}

const FPS: f32 = 100.0;

pub fn onset_envelope(samples: &[f32], sr: f32) -> Vec<f32> {
    let hop = (sr / FPS).round().max(1.0) as usize;
    let n = samples.len() / hop;
    let a = 1.0 - (-2.0 * std::f32::consts::PI * 150.0 / sr).exp();
    let mut lp = 0.0f32;
    let mut low = Vec::with_capacity(n);
    let mut all = Vec::with_capacity(n);
    for f in 0..n {
        let (mut el, mut ea) = (0.0f32, 0.0f32);
        for &x in &samples[f * hop..(f + 1) * hop] {
            lp += a * (x - lp);
            el += lp * lp;
            ea += x * x;
        }
        low.push((1.0 + el * 1000.0 / hop as f32).ln());
        all.push((1.0 + ea * 1000.0 / hop as f32).ln());
    }
    let mut onset = vec![0.0f32; n];
    for i in 1..n {
        onset[i] = (low[i] - low[i - 1]).max(0.0) + 0.5 * (all[i] - all[i - 1]).max(0.0);
    }
    // remove the slowly varying mean (0.5 s window) so loud sections don't dominate
    let w = 25usize;
    let mut prefix = vec![0.0f32; n + 1];
    for i in 0..n {
        prefix[i + 1] = prefix[i] + onset[i];
    }
    (0..n)
        .map(|i| {
            let a0 = i.saturating_sub(w);
            let b0 = (i + w + 1).min(n);
            let mean = (prefix[b0] - prefix[a0]) / (b0 - a0) as f32;
            (onset[i] - mean).max(0.0)
        })
        .collect()
}

fn interp(env: &[f32], x: f32) -> f32 {
    if x < 0.0 {
        return 0.0;
    }
    let i = x.floor() as usize;
    if i + 1 >= env.len() {
        return 0.0;
    }
    let f = x - i as f32;
    env[i] * (1.0 - f) + env[i + 1] * f
}

/// Best phase (frames) and comb score for a period in frames.
fn comb(env: &[f32], period: f32) -> (f32, f32, f32) {
    let mut best = (0.0f32, 0.0f32);
    let mut total = 0.0f32;
    let mut count = 0usize;
    let mut ph = 0.0f32;
    while ph < period {
        let mut s = 0.0f32;
        let mut t = ph;
        let mut k = 0;
        while (t as usize) + 1 < env.len() {
            s += interp(env, t);
            t += period;
            k += 1;
        }
        if k > 0 {
            s /= k as f32;
        }
        total += s;
        count += 1;
        if s > best.1 {
            best = (ph, s);
        }
        ph += 0.5;
    }
    let mean = if count > 0 { total / count as f32 } else { 0.0 };
    (best.0, best.1, mean)
}

pub fn detect_tempo(samples: &[f32], sr: f32) -> TempoResult {
    let fallback = TempoResult { bpm: 120.0, offset: 0.0, confidence: 0.0 };
    if sr < 1000.0 || samples.len() < (sr * 4.0) as usize {
        return fallback;
    }
    let env = onset_envelope(samples, sr);
    let n = env.len();
    if n < 400 {
        return fallback;
    }

    // ---- coarse: autocorrelation
    let min_lag = 25usize; // 240 BPM
    let max_lag = 112usize; // ~54 BPM
    let mut ac = vec![0.0f32; 2 * max_lag + 2];
    for (lag, slot) in ac.iter_mut().enumerate().skip(min_lag) {
        let mut s = 0.0;
        for i in 0..n - lag {
            s += env[i] * env[i + lag];
        }
        *slot = s / (n - lag) as f32;
    }
    let mut best_lag = 50usize;
    let mut best_score = f32::MIN;
    for lag in min_lag..=max_lag {
        let bpm = 60.0 * FPS / lag as f32;
        let prior = (-0.5 * ((bpm / 120.0).log2() / 0.7).powi(2)).exp();
        let score = (ac[lag] + 0.5 * ac.get(2 * lag).copied().unwrap_or(0.0)) * prior;
        if score > best_score {
            best_score = score;
            best_lag = lag;
        }
    }
    let mut bpm = 60.0 * FPS / best_lag as f32;
    while bpm < 70.0 {
        bpm *= 2.0;
    }
    while bpm > 180.0 {
        bpm /= 2.0;
    }

    // ---- fine: beat comb over the whole track
    let mut best = (bpm, 0.0f32, 0.0f32, 1.0f32);
    let mut b = bpm - 2.0;
    while b <= bpm + 2.0 {
        let (ph, score, mean) = comb(&env, 60.0 * FPS / b);
        if score > best.2 {
            best = (b, ph, score, mean.max(1e-9));
        }
        b += 0.02;
    }
    // half/double-time check: prefer the faster reading when every beat of it is
    // nearly as strong (drum & bass at 174 rather than 87)
    let dbl = best.0 * 2.0;
    if dbl <= 185.0 {
        let (ph2, s2, m2) = comb(&env, 60.0 * FPS / dbl);
        if s2 >= 0.7 * best.2 {
            best = (dbl, ph2, s2, m2.max(1e-9));
        }
    }
    let mut out_bpm = (best.0 * 10.0).round() / 10.0;
    if (out_bpm - out_bpm.round()).abs() < 0.12 {
        out_bpm = out_bpm.round();
    }
    TempoResult { bpm: out_bpm, offset: best.1 / FPS, confidence: best.2 / best.3 }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SR: f32 = 44_100.0;

    /// Kick on every beat, snare on 2 and 4, closed hats on 8ths, a sustained pad.
    fn track(bpm: f32, offset: f32, seconds: f32, hat_level: f32) -> Vec<f32> {
        let n = (SR * seconds) as usize;
        let beat = 60.0 / bpm;
        let mut out = vec![0.0f32; n];
        let mut seed = 1u32;
        for (i, s) in out.iter_mut().enumerate() {
            let t = i as f32 / SR;
            *s += 0.08 * (2.0 * std::f32::consts::PI * 220.0 * t).sin();
            if t < offset {
                continue;
            }
            let tb = (t - offset) % beat;
            let beat_idx = ((t - offset) / beat) as i64;
            let env = (-tb * 16.0).exp();
            let f = 50.0 + 100.0 * (-tb * 35.0).exp();
            *s += 0.8 * env * (2.0 * std::f32::consts::PI * f * tb).sin();
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            let noise = (seed as f32 / u32::MAX as f32) * 2.0 - 1.0;
            if beat_idx % 2 == 1 {
                *s += 0.4 * (-tb * 25.0).exp() * noise;
            }
            let th = (t - offset) % (beat / 2.0);
            *s += hat_level * (-th * 90.0).exp() * noise;
        }
        out
    }

    fn check(bpm: f32, offset: f32, hats: f32) {
        let r = detect_tempo(&track(bpm, offset, 24.0, hats), SR);
        assert!((r.bpm - bpm).abs() <= 0.5, "expected {bpm} got {:?}", r);
        let period = 60.0 / bpm;
        let mut d = (r.offset - offset).rem_euclid(period);
        if d > period / 2.0 {
            d -= period;
        }
        assert!(d.abs() < 0.03, "offset expected {offset} got {:?} (diff {d})", r);
        assert!(r.confidence > 1.3, "low confidence {:?}", r);
    }

    #[test]
    fn detects_common_tempos() {
        check(124.0, 0.31, 0.15);
        check(90.0, 0.05, 0.15);
        check(140.0, 0.6, 0.15);
        check(174.0, 0.2, 0.1);
    }

    #[test]
    fn loud_hats_do_not_double_the_tempo() {
        check(120.0, 0.12, 0.45);
    }

    #[test]
    fn short_or_silent_input_falls_back() {
        assert_eq!(detect_tempo(&[0.0; 1000], SR).bpm, 120.0);
        let r = detect_tempo(&vec![0.0; (SR * 6.0) as usize], SR);
        assert_eq!(r.bpm.round(), r.bpm);
    }
}
