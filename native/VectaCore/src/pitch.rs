//! Monophonic pitch tracking (YIN) on a 2:1 decimated 2048-sample window.
//! Same algorithm and constants as the web build's `yinPitch` (web/modifiers.js).

pub const PITCH_IN: usize = 2048;
const DEC: usize = 1024;
const W: usize = 512;

pub struct Pitch {
    dec: Vec<f32>,
    d: Vec<f32>,
}

impl Default for Pitch {
    fn default() -> Self { Self::new() }
}

impl Pitch {
    pub fn new() -> Self { Pitch { dec: vec![0.0; DEC], d: vec![0.0; W] } }

    /// `x` = the most recent 2048 samples, oldest first. Returns (Hz, confidence 0..1); Hz = 0 when unpitched.
    pub fn detect(&mut self, x: &[f32], sr: f32) -> (f32, f32) {
        if x.len() < PITCH_IN { return (0.0, 0.0); }
        let x = &x[x.len() - PITCH_IN..];
        let sr2 = sr / 2.0;
        let mut rms = 0.0f32;
        for i in 0..DEC {
            let v = (x[i * 2] + x[i * 2 + 1]) * 0.5;
            self.dec[i] = v;
            rms += v * v;
        }
        if (rms / DEC as f32).sqrt() < 0.01 { return (0.0, 0.0); }
        let tmin = ((sr2 / 1000.0).floor() as usize).max(2);
        let tmax = ((sr2 / 60.0).ceil() as usize).min(W - 1);
        let d = &mut self.d;
        d[0] = 1.0;
        let mut run = 0.0f32;
        for t in 1..=tmax {
            let mut s = 0.0f32;
            for i in 0..W { let df = self.dec[i] - self.dec[i + t]; s += df * df; }
            run += s;
            d[t] = if run > 0.0 { s * t as f32 / run } else { 1.0 };
        }
        let mut best: Option<usize> = None;
        let mut t = tmin;
        while t <= tmax {
            if d[t] < 0.15 {
                while t + 1 <= tmax && d[t + 1] < d[t] { t += 1; }
                best = Some(t);
                break;
            }
            t += 1;
        }
        let best = match best {
            Some(b) => b,
            None => {
                let (mut mv, mut bi) = (9.0f32, tmin);
                for t in tmin..=tmax { if d[t] < mv { mv = d[t]; bi = t; } }
                if mv > 0.35 { return (0.0, (1.0 - mv).max(0.0)); }
                bi
            }
        };
        let mut tt = best as f32;
        if best > tmin && best < tmax {
            let (a, b, c) = (d[best - 1], d[best], d[best + 1]);
            let den = a - 2.0 * b + c;
            if den.abs() > 1e-9 { tt = best as f32 + 0.5 * (a - c) / den; }
        }
        (sr2 / tt, (1.0 - d[best]).clamp(0.0, 1.0))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn sine(f: f32, sr: f32) -> Vec<f32> { (0..PITCH_IN).map(|i| 0.5 * (2.0 * std::f32::consts::PI * f * i as f32 / sr).sin()).collect() }
    #[test]
    fn finds_notes() {
        let mut p = Pitch::new();
        for &(f, sr) in &[(220.0f32, 48_000.0f32), (110.0, 44_100.0), (440.0, 48_000.0), (82.4, 48_000.0)] {
            let (hz, conf) = p.detect(&sine(f, sr), sr);
            assert!((hz - f).abs() < f * 0.01, "{} → {}", f, hz);
            assert!(conf > 0.8);
        }
    }
    #[test]
    fn silence_and_noise_are_unpitched() {
        let mut p = Pitch::new();
        assert_eq!(p.detect(&vec![0.0; PITCH_IN], 48_000.0).0, 0.0);
        let mut s = 1234567u32;
        let noise: Vec<f32> = (0..PITCH_IN).map(|_| { s ^= s << 13; s ^= s >> 17; s ^= s << 5; (s as f32 / u32::MAX as f32) - 0.5 }).collect();
        let (_, conf) = p.detect(&noise, 48_000.0);
        assert!(conf < 0.8);
    }
}

#[cfg(test)]
mod layout {
    #[test]
    fn features_size_matches_c_header_and_bridge() {
        // 10 scalars + 64 spectrum + 256 waveform + 3 pitch = 333 × 4 bytes (VD_BRIDGE_PAYLOAD_BYTES)
        assert_eq!(std::mem::size_of::<crate::analyzer::Features>(), 1332);
    }
}
