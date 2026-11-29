//! Song-section detection for the track timeline ("split the song into scenes").
//!
//! 1. `energy_envelope` turns a mono track into a small envelope: every 100 ms, the log energy of the bass
//!    (one-pole low-pass at 150 Hz), of the whole signal, and of the treble (signal minus bass). A five-minute
//!    song becomes 3 000 × 3 numbers, so it can be kept and re-analysed when the tempo is corrected.
//! 2. `detect_sections` averages the envelope per bar (using the detected tempo and first downbeat), then scores
//!    every bar line by how different the bars after it sound from the bars before it (novelty). Bar lines on
//!    4- and 8-bar phrase boundaries are preferred, as in most dance music. It returns the first bar of each
//!    section (always starting with bar 0).
//!
//! The web build carries a line-for-line JavaScript port (`web/features.js`, `energyEnvelope` / `detectSections`).

pub const HOP_SECONDS: f32 = 0.1;

/// [bass, all, treble] log energies per 100 ms frame.
pub fn energy_envelope(samples: &[f32], sample_rate: f32) -> Vec<[f32; 3]> {
    if sample_rate < 1000.0 || samples.is_empty() {
        return Vec::new();
    }
    let hop = (sample_rate * HOP_SECONDS).round().max(1.0) as usize;
    let n = samples.len() / hop;
    let a = 1.0 - (-2.0 * std::f32::consts::PI * 150.0 / sample_rate).exp();
    let mut lp = 0.0f32;
    let mut out = Vec::with_capacity(n);
    for f in 0..n {
        let (mut el, mut ea, mut eh) = (0.0f32, 0.0f32, 0.0f32);
        for &x in &samples[f * hop..(f + 1) * hop] {
            lp += a * (x - lp);
            el += lp * lp;
            ea += x * x;
            let h = x - lp;
            eh += h * h;
        }
        let k = 1000.0 / hop as f32;
        out.push([(1.0 + el * k).ln(), (1.0 + ea * k).ln(), (1.0 + eh * k).ln()]);
    }
    out
}

fn phrase_weight(bar: usize) -> f32 {
    if bar % 8 == 0 {
        1.0
    } else if bar % 4 == 0 {
        0.85
    } else if bar % 2 == 0 {
        0.55
    } else {
        0.35
    }
}

/// First bar of every section. `count` = 0 picks the number of sections automatically; otherwise it aims for
/// exactly `count` sections (fewer if the song is too short). Bar 0 starts at `offset` seconds.
pub fn detect_sections(env: &[[f32; 3]], hop: f32, bpm: f32, offset: f32, count: usize) -> Vec<u32> {
    let bar_len = 240.0 / bpm.max(1.0);
    let dur = env.len() as f32 * hop;
    let nb = ((dur - offset.max(0.0)) / bar_len).floor().max(0.0) as usize;
    if nb < 8 || env.is_empty() {
        return vec![0];
    }
    // mean features per bar
    let mut bars = vec![[0.0f32; 3]; nb];
    let mut cnt = vec![0u32; nb];
    for (i, e) in env.iter().enumerate() {
        let t = (i as f32 + 0.5) * hop - offset;
        if t < 0.0 {
            continue;
        }
        let b = (t / bar_len) as usize;
        if b >= nb {
            break;
        }
        for d in 0..3 {
            bars[b][d] += e[d];
        }
        cnt[b] += 1;
    }
    for b in 0..nb {
        if cnt[b] > 0 {
            for d in 0..3 {
                bars[b][d] /= cnt[b] as f32;
            }
        }
    }
    // z-score each dimension so bass, level and treble count equally
    for d in 0..3 {
        let mean = bars.iter().map(|v| v[d]).sum::<f32>() / nb as f32;
        let var = bars.iter().map(|v| (v[d] - mean).powi(2)).sum::<f32>() / nb as f32;
        let sd = var.sqrt().max(1e-4);
        for v in bars.iter_mut() {
            v[d] = (v[d] - mean) / sd;
        }
    }
    // novelty at each bar line b (between bar b-1 and bar b)
    let mut score = vec![0.0f32; nb];
    for b in 2..nb.saturating_sub(1) {
        let w = 4.min(b).min(nb - b);
        let mut l = [0.0f32; 3];
        let mut r = [0.0f32; 3];
        for k in 0..w {
            for d in 0..3 {
                l[d] += bars[b - 1 - k][d];
                r[d] += bars[b + k][d];
            }
        }
        let nov: f32 = (0..3).map(|d| ((r[d] - l[d]) / w as f32).abs()).sum();
        score[b] = nov * phrase_weight(b);
    }
    let cand: Vec<usize> = (2..nb.saturating_sub(1)).collect();
    if cand.is_empty() {
        return vec![0];
    }
    let mean = cand.iter().map(|&b| score[b]).sum::<f32>() / cand.len() as f32;
    let sd = (cand.iter().map(|&b| (score[b] - mean).powi(2)).sum::<f32>() / cand.len() as f32).sqrt();
    let (want, min_gap, threshold) = if count == 0 {
        (31usize, 8usize, mean + 0.5 * sd)
    } else {
        let want = count.clamp(1, 32) - 1;
        let gap = (nb / (count.max(1) * 2)).clamp(2, 8);
        (want, gap, f32::MIN)
    };
    let mut order: Vec<usize> = cand
        .iter()
        .copied()
        .filter(|&b| {
            let local_max = score[b] >= score[b - 1] && score[b] >= score.get(b + 1).copied().unwrap_or(0.0);
            score[b] > threshold && (count > 0 || local_max)
        })
        .collect();
    order.sort_by(|&a, &b| score[b].partial_cmp(&score[a]).unwrap_or(std::cmp::Ordering::Equal).then(a.cmp(&b)));
    let mut picked: Vec<usize> = Vec::new();
    for b in order {
        if picked.len() >= want {
            break;
        }
        if b < min_gap.min(4) || nb - b < min_gap.min(4) {
            continue;
        }
        if picked.iter().all(|&p| (p as i64 - b as i64).unsigned_abs() as usize >= min_gap) {
            picked.push(b);
        }
    }
    picked.sort_unstable();
    let mut out = vec![0u32];
    out.extend(picked.into_iter().map(|b| b as u32));
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// 120 BPM (2 s bars) song made of distinct parts: quiet hats, loud bass + hats, a breakdown, the drop again.
    fn song(sr: f32, parts: &[(usize, u8)]) -> Vec<f32> {
        let bar = (2.0 * sr) as usize;
        let mut out = Vec::new();
        let mut seed = 1u32;
        let mut noise = || {
            seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
            (seed >> 9) as f32 / (1u32 << 23) as f32 * 2.0 - 1.0
        };
        for &(bars, kind) in parts {
            for i in 0..bars * bar {
                let t = i as f32 / sr;
                let x = match kind {
                    0 => 0.05 * noise(),                                               // intro: soft hiss
                    1 => 0.6 * (2.0 * std::f32::consts::PI * 55.0 * t).sin() + 0.1 * noise(), // drop: big bass
                    2 => 0.15 * (2.0 * std::f32::consts::PI * 440.0 * t).sin(),          // breakdown: a pad
                    _ => 0.0,
                };
                out.push(x);
            }
        }
        out
    }

    #[test]
    fn finds_the_part_changes() {
        let sr = 8000.0;
        let s = song(sr, &[(16, 0), (16, 1), (16, 2), (16, 1)]);
        let env = energy_envelope(&s, sr);
        let secs = detect_sections(&env, HOP_SECONDS, 120.0, 0.0, 0);
        assert_eq!(secs, vec![0, 16, 32, 48], "auto: {secs:?}");
    }

    #[test]
    fn honours_a_requested_count() {
        let sr = 8000.0;
        let s = song(sr, &[(16, 0), (16, 1), (16, 2), (16, 1)]);
        let env = energy_envelope(&s, sr);
        let two = detect_sections(&env, HOP_SECONDS, 120.0, 0.0, 2);
        assert_eq!(two.len(), 2);
        assert_eq!(two[0], 0);
        assert!([16, 32, 48].contains(&two[1]), "{two:?}");
        let ten = detect_sections(&env, HOP_SECONDS, 120.0, 0.0, 10);
        eprintln!("two {two:?} ten {ten:?}");
        assert_eq!(ten.len(), 10, "{ten:?}");
        assert!(ten.windows(2).all(|w| w[1] > w[0]));
        for b in [16, 32, 48] {
            assert!(ten.contains(&b), "the real changes are kept: {ten:?}");
        }
    }

    #[test]
    fn short_or_silent_tracks_are_one_section() {
        assert_eq!(detect_sections(&[], HOP_SECONDS, 120.0, 0.0, 0), vec![0]);
        let env = vec![[0.0f32; 3]; 100]; // 10 s = 5 bars
        assert_eq!(detect_sections(&env, HOP_SECONDS, 120.0, 0.0, 0), vec![0]);
        let flat = vec![[1.0f32; 3]; 1000]; // 100 s, no changes
        assert_eq!(detect_sections(&flat, HOP_SECONDS, 120.0, 0.0, 0), vec![0]);
    }
}
