//! Audio analysis + tempo clock. Mirrors the web build's behaviour so presets
//! react identically on both platforms.
//!
//! Threading: `push` and `process` are called from the same non-realtime thread
//! (the render loop drains the C++ realtime ring buffer, then calls `process`).
//! Neither allocates after construction.

use crate::fft::Fft;
use crate::pitch::{Pitch, PITCH_IN};

pub const FFT_N: usize = 2048;
pub const SPEC_BANDS: usize = 64;
pub const WAVE_POINTS: usize = 256;
const MAX_INTERVALS: usize = 12;
const MAX_TAPS: usize = 8;

/// Values handed to the renderer once per video frame.
#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Features {
    pub low: f32,
    pub mid: f32,
    pub high: f32,
    pub level: f32,
    /// Decaying pulse, 1.0 on each beat of the tempo clock.
    pub beat: f32,
    /// One slow sine cycle per bar (4 beats), 0..1.
    pub lfo: f32,
    /// Decaying pulse, 1.0 on each detected audio onset.
    pub onset: f32,
    pub bpm: f32,
    /// Beat position of the tempo clock (fractional beats since start).
    pub phase: f32,
    pub beat_count: u32,
    pub spectrum: [f32; SPEC_BANDS],
    pub waveform: [f32; WAVE_POINTS],
    /// Tracked pitch in Hz (0 until a pitched sound is heard; holds the last note).
    pub pitch_hz: f32,
    /// Confidence of the last pitch estimate, 0..1.
    pub pitch_conf: f32,
    /// Pitch mapped to 0..1 over 55 Hz – 1760 Hz (log scale).
    pub pitch_n: f32,
}

impl Default for Features {
    fn default() -> Self {
        Features {
            low: 0.0, mid: 0.0, high: 0.0, level: 0.0, beat: 0.0, lfo: 0.5, onset: 0.0,
            bpm: 120.0, phase: 0.0, beat_count: 0,
            spectrum: [0.0; SPEC_BANDS], waveform: [0.5; WAVE_POINTS],
            pitch_hz: 0.0, pitch_conf: 0.0, pitch_n: 0.0,
        }
    }
}

#[repr(i32)]
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum SyncMode {
    Internal = 0,
    Audio = 1,
    Host = 2,
}

impl SyncMode {
    pub fn from_i32(v: i32) -> Self {
        match v {
            1 => SyncMode::Audio,
            2 => SyncMode::Host,
            _ => SyncMode::Internal,
        }
    }
}

/// Modulation sources, numbered as in the Swift/JS models.
#[repr(i32)]
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum ModSource {
    None = 0,
    Low = 1,
    Mid = 2,
    High = 3,
    Level = 4,
    Beat = 5,
    Lfo = 6,
}

impl ModSource {
    pub fn from_i32(v: i32) -> Self {
        match v {
            1 => ModSource::Low,
            2 => ModSource::Mid,
            3 => ModSource::High,
            4 => ModSource::Level,
            5 => ModSource::Beat,
            6 => ModSource::Lfo,
            _ => ModSource::None,
        }
    }
}

pub fn mod_value(f: &Features, src: ModSource) -> f32 {
    match src {
        ModSource::None => 0.0,
        ModSource::Low => f.low,
        ModSource::Mid => f.mid,
        ModSource::High => f.high,
        ModSource::Level => f.level,
        ModSource::Beat => f.beat,
        ModSource::Lfo => f.lfo,
    }
}

/// base + amount * source * (max - min), clamped to [min, max].
pub fn mod_apply(f: &Features, base: f32, min: f32, max: f32, amount: f32, src: ModSource) -> f32 {
    let v = base + amount * mod_value(f, src) * (max - min);
    v.clamp(min.min(max), max.max(min))
}

pub struct Analyzer {
    sr: f32,
    fft: Fft,
    window: Vec<f32>,
    hist: Vec<f32>,
    write: usize,
    filled: usize,
    re: Vec<f32>,
    im: Vec<f32>,
    smooth: Vec<f32>,
    norm: Vec<f32>,
    gain: f32,
    sens: f32,
    time: f64,
    avg_low: f32,
    prev_low: f32,
    last_onset: f64,
    intervals: [f32; MAX_INTERVALS],
    n_intervals: usize,
    taps: [f64; MAX_TAPS],
    n_taps: usize,
    host_beat: f64,
    host_time: f64,
    host_valid: bool,
    sync: SyncMode,
    last_beat: i64,
    pitch: Pitch,
    pitch_buf: Vec<f32>,
    pub features: Features,
}

impl Analyzer {
    pub fn new(sample_rate: f32) -> Self {
        let sr = if sample_rate > 1000.0 { sample_rate } else { 48_000.0 };
        let window = (0..FFT_N)
            .map(|i| 0.5 - 0.5 * (2.0 * std::f32::consts::PI * i as f32 / FFT_N as f32).cos())
            .collect();
        Analyzer {
            sr,
            fft: Fft::new(FFT_N),
            window,
            hist: vec![0.0; FFT_N],
            write: 0,
            filled: 0,
            re: vec![0.0; FFT_N],
            im: vec![0.0; FFT_N],
            smooth: vec![0.0; FFT_N / 2],
            norm: vec![0.0; FFT_N / 2],
            gain: 1.0,
            sens: 1.35,
            time: 0.0,
            avg_low: 0.0,
            prev_low: 0.0,
            last_onset: -10.0,
            intervals: [0.0; MAX_INTERVALS],
            n_intervals: 0,
            taps: [0.0; MAX_TAPS],
            n_taps: 0,
            host_beat: 0.0,
            host_time: 0.0,
            host_valid: false,
            sync: SyncMode::Internal,
            last_beat: -1,
            pitch: Pitch::new(),
            pitch_buf: vec![0.0; PITCH_IN],
            features: Features::default(),
        }
    }

    pub fn sample_rate(&self) -> f32 {
        self.sr
    }
    pub fn set_gain(&mut self, g: f32) {
        self.gain = g.clamp(0.0, 16.0);
    }
    pub fn set_sensitivity(&mut self, s: f32) {
        self.sens = s.clamp(1.0, 4.0);
    }
    pub fn set_bpm(&mut self, bpm: f32) {
        self.features.bpm = bpm.clamp(20.0, 300.0);
    }
    pub fn set_sync(&mut self, m: SyncMode) {
        self.sync = m;
        if m != SyncMode::Host {
            self.host_valid = false;
        }
    }
    pub fn sync(&self) -> SyncMode {
        self.sync
    }

    /// Host musical context (AUv3 `musicalContextBlock`): current beat position and tempo.
    pub fn set_host_beat(&mut self, beat_position: f64, tempo: f64) {
        self.host_beat = beat_position;
        self.host_time = self.time;
        self.host_valid = true;
        if tempo > 1.0 {
            self.features.bpm = tempo as f32;
        }
    }

    /// Tap tempo. `t` is seconds on any monotonic clock.
    pub fn tap(&mut self, t: f64) {
        // drop taps older than 2.5 s
        let mut k = 0;
        for i in 0..self.n_taps {
            if t - self.taps[i] < 2.5 {
                self.taps[k] = self.taps[i];
                k += 1;
            }
        }
        self.n_taps = k;
        if self.n_taps == MAX_TAPS {
            self.taps.copy_within(1.., 0);
            self.n_taps -= 1;
        }
        self.taps[self.n_taps] = t;
        self.n_taps += 1;
        if self.n_taps >= 2 {
            let d = (self.taps[self.n_taps - 1] - self.taps[0]) / (self.n_taps - 1) as f64;
            if d > 0.0 {
                self.features.bpm = ((600.0 / d).round() / 10.0).clamp(40.0, 220.0) as f32;
            }
        }
        self.features.phase = (self.features.phase - 0.5).ceil();
    }

    /// Feed mono samples (any block size).
    pub fn push(&mut self, samples: &[f32]) {
        for &s in samples {
            self.hist[self.write] = s * self.gain;
            self.write = (self.write + 1) % FFT_N;
        }
        self.filled = (self.filled + samples.len()).min(FFT_N);
    }

    #[inline]
    fn sample_ago(&self, k: usize) -> f32 {
        // k = 0 is the most recent sample
        self.hist[(self.write + FFT_N - 1 - (k % FFT_N)) % FFT_N]
    }

    fn band(&self, f0: f32, f1: f32) -> f32 {
        let bin = self.sr / FFT_N as f32;
        let n = FFT_N / 2;
        let a = ((f0 / bin).floor() as usize).max(1);
        let b = ((f1 / bin).ceil() as usize).min(n - 1);
        if b < a {
            return 0.0;
        }
        let mut s = 0.0;
        for i in a..=b {
            s += self.norm[i];
        }
        s / (b - a + 1) as f32
    }

    /// Advance by `dt` seconds (one video frame) and refresh `features`.
    pub fn process(&mut self, dt: f32) -> Features {
        let dt = dt.clamp(0.0, 0.1);
        self.time += dt as f64;

        // ---- spectrum (matches WebAudio AnalyserNode defaults: τ=0.55, -100..-30 dB)
        for i in 0..FFT_N {
            // oldest .. newest
            let s = self.hist[(self.write + i) % FFT_N];
            self.re[i] = s * self.window[i];
            self.im[i] = 0.0;
        }
        self.fft.forward(&mut self.re, &mut self.im);
        let inv_n = 1.0 / FFT_N as f32;
        for k in 0..FFT_N / 2 {
            let m = (self.re[k] * self.re[k] + self.im[k] * self.im[k]).sqrt() * inv_n;
            self.smooth[k] = 0.55 * self.smooth[k] + 0.45 * m;
            let db = 20.0 * (self.smooth[k] + 1e-12).log10();
            self.norm[k] = ((db + 100.0) / 70.0).clamp(0.0, 1.0);
        }

        // ---- pitch (YIN), same as the web build
        for i in 0..PITCH_IN {
            self.pitch_buf[i] = self.hist[(self.write + FFT_N - PITCH_IN + i) % FFT_N];
        }
        let (hz, conf) = self.pitch.detect(&self.pitch_buf, self.sr);
        self.features.pitch_conf = conf;
        if hz > 0.0 && conf > 0.5 {
            let p = &mut self.features.pitch_hz;
            *p = if *p > 0.0 { *p * 0.7 + hz * 0.3 } else { hz };
            self.features.pitch_n = ((*p / 55.0).log2() / 5.0).clamp(0.0, 1.0);
        }

        let env = |cur: f32, target: f32| {
            if target > cur {
                cur + (target - cur) * (dt * 30.0).min(1.0)
            } else {
                cur + (target - cur) * (dt * 6.0).min(1.0)
            }
        };
        let lo = self.band(20.0, 150.0);
        let mi = self.band(150.0, 2000.0);
        let hi = self.band(2000.0, 12000.0);
        let f = &mut self.features;
        f.low = env(f.low, (lo * 1.4).clamp(0.0, 1.0));
        f.mid = env(f.mid, (mi * 1.8).clamp(0.0, 1.0));
        f.high = env(f.high, (hi * 2.4).clamp(0.0, 1.0));

        let mut rms = 0.0;
        for k in 0..1024 {
            let v = self.sample_ago(k);
            rms += v * v;
        }
        rms = (rms / 1024.0).sqrt();
        let lvl = env(self.features.level, (rms * 3.0).clamp(0.0, 1.0));
        self.features.level = lvl;

        let lo_f = 30.0f32;
        let hi_f = 16_000.0f32;
        for i in 0..SPEC_BANDS {
            let f0 = lo_f * (hi_f / lo_f).powf(i as f32 / SPEC_BANDS as f32);
            let f1 = lo_f * (hi_f / lo_f).powf((i + 1) as f32 / SPEC_BANDS as f32);
            self.features.spectrum[i] = (self.band(f0, f1) * 1.3).clamp(0.0, 1.0);
        }
        for i in 0..WAVE_POINTS {
            let v = self.sample_ago((WAVE_POINTS - 1 - i) * 4);
            self.features.waveform[i] = (v * 0.5 + 0.5).clamp(0.0, 1.0);
        }

        // ---- onset detection on the low band
        self.avg_low = self.avg_low * 0.96 + lo * 0.04;
        let rise = lo - self.prev_low;
        self.prev_low = lo;
        let now = self.time;
        if lo > self.avg_low * self.sens && rise > 0.015 && lo > 0.12 && now - self.last_onset > 0.22 {
            let iv = (now - self.last_onset) as f32;
            self.last_onset = now;
            self.features.onset = 1.0;
            if iv > 0.25 && iv < 1.5 {
                if self.n_intervals == MAX_INTERVALS {
                    self.intervals.copy_within(1.., 0);
                    self.n_intervals -= 1;
                }
                self.intervals[self.n_intervals] = iv;
                self.n_intervals += 1;
            }
            if self.sync == SyncMode::Audio {
                self.features.phase = self.features.phase.round();
                if self.n_intervals >= 6 {
                    let mut s = self.intervals;
                    let n = self.n_intervals;
                    s[..n].sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
                    let mut b = 60.0 / s[n / 2];
                    while b < 75.0 {
                        b *= 2.0;
                    }
                    while b > 170.0 {
                        b /= 2.0;
                    }
                    let bpm = self.features.bpm * 0.7 + b * 0.3;
                    self.features.bpm = (bpm * 10.0).round() / 10.0;
                }
            }
        }
        self.features.onset *= 0.001f32.powf(dt);

        // ---- tempo clock
        if self.sync == SyncMode::Host && self.host_valid {
            self.features.phase =
                (self.host_beat + (self.time - self.host_time) * self.features.bpm as f64 / 60.0) as f32;
        } else {
            self.features.phase += dt * self.features.bpm / 60.0;
        }
        let bi = self.features.phase.floor() as i64;
        if bi != self.last_beat {
            self.last_beat = bi;
            self.features.beat = 1.0;
            self.features.beat_count = self.features.beat_count.wrapping_add(1);
        }
        self.features.beat *= 0.004f32.powf(dt);
        self.features.lfo = 0.5 + 0.5 * (self.features.phase * std::f32::consts::FRAC_PI_2).sin();
        self.features
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SR: f32 = 48_000.0;
    const FPS: f32 = 60.0;

    fn run_frames(a: &mut Analyzer, mut gen: impl FnMut(usize) -> f32, seconds: f32) -> Vec<Features> {
        let per_frame = (SR / FPS) as usize;
        let mut out = vec![];
        let mut n = 0usize;
        let mut buf = vec![0.0; per_frame];
        for _ in 0..(seconds * FPS) as usize {
            for b in buf.iter_mut() {
                *b = gen(n);
                n += 1;
            }
            a.push(&buf);
            out.push(a.process(1.0 / FPS));
        }
        out
    }

    #[test]
    fn silence_is_quiet() {
        let mut a = Analyzer::new(SR);
        let f = run_frames(&mut a, |_| 0.0, 1.0).pop().unwrap();
        assert!(f.low < 0.01 && f.mid < 0.01 && f.high < 0.01 && f.level < 0.01);
    }

    #[test]
    fn tone_lands_in_the_right_band() {
        let mut a = Analyzer::new(SR);
        let f = run_frames(&mut a, |n| 0.5 * (2.0 * std::f32::consts::PI * 800.0 * n as f32 / SR).sin(), 1.0).pop().unwrap();
        assert!(f.mid > f.low && f.mid > f.high, "mid {} low {} high {}", f.mid, f.low, f.high);
        let mut b = Analyzer::new(SR);
        let g = run_frames(&mut b, |n| 0.5 * (2.0 * std::f32::consts::PI * 60.0 * n as f32 / SR).sin(), 1.0).pop().unwrap();
        assert!(g.low > g.mid && g.low > g.high, "low {} mid {} high {}", g.low, g.mid, g.high);
        assert!(g.level > 0.5);
    }

    fn kick(n: usize, bpm: f32) -> f32 {
        let period = (SR * 60.0 / bpm) as usize;
        let t = (n % period) as f32 / SR;
        let env = (-t * 18.0).exp();
        let freq = 50.0 + 90.0 * (-t * 30.0).exp();
        0.9 * env * (2.0 * std::f32::consts::PI * freq * t).sin()
    }

    #[test]
    fn follows_audio_tempo() {
        let mut a = Analyzer::new(SR);
        a.set_bpm(100.0);
        a.set_sync(SyncMode::Audio);
        let frames = run_frames(&mut a, |n| kick(n, 128.0), 12.0);
        let f = frames.last().unwrap();
        assert!((f.bpm - 128.0).abs() < 3.0, "estimated {} bpm", f.bpm);
        let onsets = frames.windows(2).filter(|w| w[1].onset > w[0].onset + 0.5).count();
        assert!(onsets > 15, "only {onsets} onsets");
    }

    #[test]
    fn internal_clock_counts_beats() {
        let mut a = Analyzer::new(SR);
        a.set_bpm(120.0);
        let frames = run_frames(&mut a, |_| 0.0, 4.0);
        let f = frames.last().unwrap();
        assert!((f.phase - 8.0).abs() < 0.05, "phase {}", f.phase);
        assert!(f.beat_count >= 8 && f.beat_count <= 9);
    }

    #[test]
    fn tap_tempo() {
        let mut a = Analyzer::new(SR);
        for i in 0..4 {
            a.tap(10.0 + i as f64 * 0.5);
        }
        assert!((a.features.bpm - 120.0).abs() < 0.2, "{}", a.features.bpm);
    }

    #[test]
    fn host_sync_tracks_host_beats() {
        let mut a = Analyzer::new(SR);
        a.set_sync(SyncMode::Host);
        a.set_host_beat(32.0, 140.0);
        let f = a.process(0.05);
        assert!((f.bpm - 140.0).abs() < 1e-3);
        assert!((f.phase - (32.0 + 0.05 * 140.0 / 60.0) as f32).abs() < 1e-3);
    }

    #[test]
    fn modulation_is_clamped() {
        let mut f = Features::default();
        f.low = 1.0;
        assert_eq!(mod_apply(&f, 0.9, 0.0, 1.0, 1.0, ModSource::Low), 1.0);
        assert!((mod_apply(&f, 0.2, 0.0, 2.0, 0.25, ModSource::Low) - 0.7).abs() < 1e-6);
        assert_eq!(mod_apply(&f, 0.5, 0.0, 1.0, 1.0, ModSource::None), 0.5);
    }
}
