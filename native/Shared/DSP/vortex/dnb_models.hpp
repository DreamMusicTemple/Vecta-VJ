// Vektur Procedural Sound Designer: drum & bass / neurofunk / jump-up models (GENERATE expansion, Vektur VJ).
//
// Built the way these sounds are made by hand, as rules — no samples, no neural models:
//  • harmonic sources: FM (one oscillator modulating another, with feedback), detuned saws, digital shapes;
//  • textured noise: a little high-passed noise as "fur";
//  • midrange-focused drive: a band-pass / peak boost before an asymmetric (diode-like) saturator, so the upper
//    harmonics read on small speakers;
//  • talking motion: tempo-synced LFOs on FM index, formant (vowel) filters, notch and peak sweeps;
//  • resampling: the result goes through the chain again (a second, gentler stage) instead of one patch at maximum;
//  • multiband control: everything below ~110 Hz is replaced by a clean, mono sine sub that follows the note, and
//    the mids keep the grit — controlled saturation gives the missing-fundamental cues on small speakers.
// Controls: brightness (top end), intensity (drive), modulation (motion depth), speed (motion rate), resonance
// (filter peak), noise (fur), texture (source character), decay (length / envelope), pitch (semitones), width.
#pragma once
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

namespace vv { namespace sd { namespace models { namespace dnb {

inline double diode(double x, double d) {   // asymmetric soft clip: even + odd harmonics
    const double g = 1 + d * 10;
    const double y = x >= 0 ? std::tanh(x * g) : std::tanh(x * g * 0.72) * 1.12;
    return y / std::tanh(g * 0.9);
}
inline double fold(double x, double a) { return std::sin(x * (1 + a * 4) * 1.5707963); }   // wavefolder
struct OnePole { double y = 0; double lp(double x, double fc, double sr) { const double a = 1 - std::exp(-2 * kPi * fc / sr); y += (x - y) * a; return y; } };
struct Allpass { double z = 0; double run(double x, double a) { const double y = -a * x + z; z = x + a * y; return y; } };

inline double tempo(const Ctx& x) {
    for (int b = 70; b <= 200; b++) {
        const std::string s1 = std::to_string(b) + " bpm", s2 = std::to_string(b) + "bpm";
        if (x.p.find(s1) != std::string::npos || x.p.find(s2) != std::string::npos) return b;
    }
    return 174;
}
/// LFO rate in Hz: 1/4 … 1/32 notes at the tempo, from `speed`.
inline double motionHz(const Ctx& x) {
    static const double div[5] = {1, 2, 3, 4, 8};   // quarter, eighth, eighth-triplet, sixteenth, thirty-second
    const int i = std::max(0, std::min(4, (int)(x.c.speed * 5)));
    return tempo(x) / 60.0 * div[i];
}
/// Five vowels' first two formants (Hz): a e i o u.
inline void vowel(double v, double& f1, double& f2) {
    static const double F1[5] = {730, 530, 270, 570, 300}, F2[5] = {1090, 1840, 2290, 840, 870};
    v = std::max(0.0, std::min(3.999, v)); const int i = (int)v; const double t = v - i;
    f1 = F1[i] + (F1[i + 1] - F1[i]) * t; f2 = F2[i] + (F2[i + 1] - F2[i]) * t;
}

/// The multiband finish: a clean mono sine sub below the crossover (following `f0`), the processed mids above it.
struct SubSplit {
    OnePole lpL, lpR, lpL2, lpR2; double ph = 0;
    void run(Buf& b, int n, double l, double r, double f0, double subAmt, double env, double xover = 110) {
        const double ll = lpL2.lp(lpL.lp(l, xover, b.sr), xover, b.sr), rl = lpR2.lp(lpR.lp(r, xover, b.sr), xover, b.sr);
        const double ml = l - ll, mr = r - rl;
        ph += f0 / b.sr;
        const double s = std::sin(2 * kPi * ph);
        const double sub = (s + 0.06 * std::sin(4 * kPi * ph)) * subAmt * env;   // a touch of 2nd harmonic: heard on small speakers
        b.add(n, ml + sub, mr + sub);
    }
};

inline double envAD(double t, double T, double att, double decay) {
    return std::min(1.0, t / std::max(0.0005, att)) * (decay >= 0.95 ? std::min(1.0, (T - t) / 0.02) : std::exp(-t / (0.08 + 4 * decay * decay)) * std::min(1.0, (T - t) / 0.02));
}

// ------------------------------------------------------------------------------------------------- basses
/// Neurofunk bass: FM + detuned saws → moving band-pass peak → diode drive → notch sweep → second (resampled) drive.
inline void neuro(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const double f0 = 43.65 * x.semis() * x.vr(0.01);                  // F1
    const double rate = motionHz(x), depth = 0.3 + 0.7 * x.c.modulation;
    const double ratio = x.c.texture < 0.33 ? 1.0 : x.c.texture < 0.66 ? 2.0 : 3.5;   // FM ratio: hollow, vocal, metallic
    const double drive = 0.35 + 0.65 * x.c.intensity;
    double pc = 0, pm = 0, ps[3] = {}, fb = 0;
    Svf peak, notchA, hp, fur; Allpass ap1, ap2; SubSplit split;
    const double seedPh = std::fabs(x.var) * 7;
    for (int n = 0; n < N; n++) {
        const double t = n * dt;
        const double lfo = 0.5 - 0.5 * std::cos(2 * kPi * (rate * t + seedPh));
        const double lfo2 = 0.5 - 0.5 * std::cos(2 * kPi * (rate * 0.5 * t + 0.25));
        const double f = f0 * (1 + x.c.pitchMove * 0.5 * std::sin(2 * kPi * rate * 0.25 * t));
        // FM pair with modulator feedback; the index talks with the LFO
        pm += f * ratio * dt; const double m = std::sin(2 * kPi * pm + fb * 0.6); fb = m;
        pc += f * 2 * dt;
        const double index = 1.5 + 6 * depth * lfo;
        double s = std::sin(2 * kPi * pc + index * m) * 0.7;
        // detuned saws for body
        for (int k = 0; k < 3; k++) { ps[k] += f * (1 + (k - 1) * 0.011) * dt; s += saw(ps[k]) * 0.18; }
        // midrange peak boost (moving), then drive: the "talking" growl
        const double pf = 350 + 2200 * lfo2 * (0.4 + x.c.brightness);
        s += peak.run(s, pf, 2 + 8 * x.c.resonance, sr, 1) * (1.5 + 2 * x.c.resonance);
        s = diode(s * 1.3, drive);
        // notch sweep + allpass smear (phasey motion)
        const double nf = 600 + 3000 * lfo;
        s = s - notchA.run(s, nf, 1.2, sr, 1) * 0.8;
        s = 0.6 * s + 0.4 * ap2.run(ap1.run(s, 0.3 + 0.5 * lfo), 0.5 - 0.3 * lfo);
        // resample stage: a second, gentler drive and a wavefold for edge
        s = diode(fold(s * 0.8, 0.25 * drive), 0.25);
        // fur
        s += hp.run(x.rng.b(), 5000, 0.7, sr, 2) * 0.12 * x.c.noise;
        // top end
        s = fur.run(s, 3000 + 14000 * x.c.brightness, 0.7, sr, 0);
        const double e = envAD(t, x.T, 0.004, x.c.decay);
        const double wid = 0.25 * x.c.width;
        split.run(x.b, n, s * e * (1 + wid * std::sin(2 * kPi * 0.31 * t)), s * e * (1 - wid * std::sin(2 * kPi * 0.31 * t)), f0, 0.9, e);
    }
}
/// Reese: detuned saws with drifting phase, notch / phaser motion, a little drive; clean sub underneath.
inline void reese(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const double f0 = 41.2 * x.semis();
    const int V = 6; double ph[V] = {}; Svf lpL, lpR; Allpass a[4], b[4]; SubSplit split;
    for (int v = 0; v < V; v++) ph[v] = x.u();
    const double rate = 0.15 + 0.6 * x.c.speed, spread = 0.004 + 0.02 * x.c.modulation;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, slow = 0.5 - 0.5 * std::cos(2 * kPi * rate * t);
        double l = 0, r = 0;
        for (int v = 0; v < V; v++) {
            const double det = (v - (V - 1) / 2.0) / V * spread * (0.7 + 0.6 * slow);
            ph[v] += f0 * (1 + det) * dt;
            const double s = saw(ph[v]) * (x.c.texture > 0.6 ? 0.6 : 1) + (x.c.texture > 0.6 ? sq(ph[v] * 0.5) * 0.4 : 0);
            (v % 2 ? r : l) += s; (v % 2 ? l : r) += s * 0.4;
        }
        const double cut = 400 + 3500 * (0.3 + x.c.brightness) * (0.6 + 0.4 * slow);
        l = lpL.run(l / V, cut, 1 + 4 * x.c.resonance, sr, 0); r = lpR.run(r / V, cut * 1.02, 1 + 4 * x.c.resonance, sr, 0);
        double pl = l, pr = r; const double c = 0.2 + 0.6 * slow;
        for (int k = 0; k < 4; k++) { pl = a[k].run(pl, c); pr = b[k].run(pr, c * 0.95); }
        l = diode((l + pl) * 0.9, 0.2 + 0.5 * x.c.intensity); r = diode((r + pr) * 0.9, 0.2 + 0.5 * x.c.intensity);
        const double e = envAD(t, x.T, 0.01, x.c.decay);
        split.run(x.b, n, l * e, r * e, f0, 0.85, e);
    }
}
/// Talking bass: a saw / square source through moving vowel formants ("yoy", "wow"), then drive.
inline void talking(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const double f0 = 46.25 * x.semis(), rate = motionHz(x) * 0.5;
    double ph = 0, ph2 = 0; Svf f1, f2, f3, top; SubSplit split;
    // vowel sequence by word: "yoy"/"yoi" o→i→o, "wow" u→a→u, else a pattern from the seed
    const bool yoy = x.w("yoy") || x.w("yoi"), wow = x.w("wow") || x.w("wah");
    for (int n = 0; n < N; n++) {
        const double t = n * dt, c = std::fmod(t * rate, 1.0);
        double v;
        if (yoy) v = c < 0.5 ? 3 - 1 * (c * 2) : 2 + 1 * ((c - 0.5) * 2);           // o → i → o (index 3 ↔ 2)
        else if (wow) v = 4 - 4 * std::sin(kPi * c);                                // u → a → u
        else v = 2 + 2 * std::sin(2 * kPi * (c + std::fabs(x.var)));                 // wandering
        v = 2 + (v - 2) * (0.4 + 0.6 * x.c.modulation);
        double F1, F2; vowel(v, F1, F2);
        ph += f0 * dt; ph2 += f0 * 1.006 * dt;
        double s = saw(ph) * 0.6 + sq(ph2, 0.3 + 0.2 * std::sin(2 * kPi * rate * t)) * 0.4;
        double y = f1.run(s, F1, 6 + 10 * x.c.resonance, sr, 1) * 1.6 + f2.run(s, F2, 8 + 10 * x.c.resonance, sr, 1) * 1.1 + f3.run(s, 2600 + 600 * x.c.brightness, 8, sr, 1) * 0.4;
        y = diode(y * 2.2, 0.3 + 0.6 * x.c.intensity);
        y = top.run(y + s * 0.15, 2500 + 12000 * x.c.brightness, 0.7, sr, 0);
        const double e = envAD(t, x.T, 0.006, x.c.decay);
        split.run(x.b, n, y * e, y * e, f0, 0.8, e);
    }
}
/// Jump-up: a bouncy, wobbling square / FM bass with octave dips and pitch scoops on the beat grid.
inline void jumpUp(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const double bpm = tempo(x), step = 60.0 / bpm / 2;   // eighths
    static const int dip[8] = {0, 0, -12, 0, 0, 7, -12, 0};
    double ph = 0, pm = 0; Svf lp, bp; SubSplit split;
    const double f0 = 49 * x.semis();
    for (int n = 0; n < N; n++) {
        const double t = n * dt; const int s8 = (int)(t / step); const double c = std::fmod(t, step) / step;
        const int i = (s8 + (int)(std::fabs(x.var) * 13)) % 8;
        const double scoop = (1 - std::min(1.0, c * 6)) * (-5 * x.c.pitchMove - 3);   // each note scoops in
        const double f = f0 * std::pow(2.0, (dip[i] * (0.3 + 0.7 * x.c.modulation) + scoop) / 12.0);
        pm += f * 2 * dt; ph += f * dt;
        const double wob = 0.5 - 0.5 * std::cos(2 * kPi * c * (x.c.speed > 0.5 ? 2 : 1));
        double s = sq(ph, 0.5) * 0.5 + std::sin(2 * kPi * ph + (1 + 4 * wob) * std::sin(2 * kPi * pm)) * 0.6;
        s = lp.run(s, 200 + 3800 * wob * (0.4 + x.c.brightness), 2 + 8 * x.c.resonance, sr, 0);
        s += bp.run(s, 900 + 900 * wob, 3, sr, 1) * 0.8;
        s = diode(s * 1.4, 0.3 + 0.6 * x.c.intensity);
        const double e = envAD(t, x.T, 0.003, x.c.decay) * (0.75 + 0.25 * (1 - c));
        split.run(x.b, n, s * e, s * e, f, 0.9, e);
    }
}
/// FM growl: a feedback FM operator pair, index swept by an envelope and LFO, comb-coloured, then driven.
inline void growl(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const double f0 = 55 * x.semis(), rate = motionHz(x) * 0.5;
    double pc = 0, pm = 0, fb = 0; Svf bp, top; std::vector<double> comb((size_t)(sr / 200 + 2), 0.0); size_t ci = 0; SubSplit split;
    const double ratio = 0.5 + std::floor(x.c.texture * 4) * 0.5 + 0.007;   // slightly off → beating, "alive"
    for (int n = 0; n < N; n++) {
        const double t = n * dt, lfo = 0.5 - 0.5 * std::cos(2 * kPi * rate * t);
        pm += f0 * ratio * dt; const double m = std::sin(2 * kPi * pm + fb * (0.4 + 0.8 * x.c.modulation)); fb = m;
        pc += f0 * dt;
        const double idx = (2 + 8 * x.c.modulation * lfo) * (0.5 + 0.5 * std::exp(-t * 3));
        double s = std::sin(2 * kPi * pc + idx * m);
        const size_t len = (size_t)std::max(8.0, sr / (300 + 1200 * lfo)); const double d = comb[(ci + comb.size() - std::min(len, comb.size() - 1)) % comb.size()];
        comb[ci] = s + d * 0.5; ci = (ci + 1) % comb.size(); s = s + d * 0.6;
        s += bp.run(s, 500 + 2500 * lfo, 3 + 6 * x.c.resonance, sr, 1) * 1.5;
        s = diode(s, 0.4 + 0.6 * x.c.intensity);
        s = top.run(s, 3000 + 13000 * x.c.brightness, 0.7, sr, 0);
        s += x.rng.b() * 0.02 * x.c.noise;
        const double e = envAD(t, x.T, 0.004, x.c.decay);
        split.run(x.b, n, s * e, s * e, f0, 0.85, e);
    }
}
/// A clean DnB sub: sine with a little saturation (harmonics you hear on small speakers), optional glide.
inline void sub(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0;
    const double f0 = 43.65 * x.semis();
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T;
        const double f = f0 * std::pow(2.0, x.c.pitchMove * -12 * k / 12.0);
        ph += f * dt;
        double s = std::sin(2 * kPi * ph);
        s = std::tanh(s * (1 + 2.5 * x.c.intensity)) / std::tanh(1 + 2.5 * x.c.intensity);
        const double e = envAD(t, x.T, 0.003, x.c.decay);
        x.b.add(n, s * e, s * e);
    }
}
/// The resampled monster: a neuro bass rendered, then run through a second chain (band-pass, drive, comb,
/// sample-rate grit, a fresh sub) — the bounce-and-reprocess workflow in one pass.
inline void resampled(Ctx& x) {
    const int N = x.b.N, sr = x.b.sr; std::vector<float> L((size_t)N, 0.f), R((size_t)N, 0.f);
    Buf tmp{L, R, sr, N}; Ctx y{x.p, x.c, x.rng, tmp, x.T, x.var}; neuro(y);
    Svf bpL, bpR; double holdL = 0, holdR = 0, hph = 0; SubSplit split; const double dt = 1.0 / sr;
    const double f0 = 43.65 * x.semis(), rate = motionHz(x) * 0.25;
    std::vector<double> comb((size_t)(sr / 150 + 2), 0.0); size_t ci = 0;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, lfo = 0.5 - 0.5 * std::cos(2 * kPi * rate * t);
        double l = L[(size_t)n], r = R[(size_t)n];
        l += bpL.run(l, 700 + 1800 * lfo, 4, sr, 1) * 1.2; r += bpR.run(r, 760 + 1800 * lfo, 4, sr, 1) * 1.2;
        l = diode(l * 1.2, 0.3 + 0.4 * x.c.intensity); r = diode(r * 1.2, 0.3 + 0.4 * x.c.intensity);
        hph += (4000 + 14000 * x.c.brightness) * dt;                 // sample-and-hold grit
        if (hph >= 1) { hph -= 1; holdL = l; holdR = r; }
        l = l * 0.7 + holdL * 0.3 * x.c.texture; r = r * 0.7 + holdR * 0.3 * x.c.texture;
        const size_t len = (size_t)std::max(8.0, sr / (220 + 600 * lfo)); const double d = comb[(ci + comb.size() - std::min(len, comb.size() - 1)) % comb.size()];
        comb[ci] = 0.5 * (l + r) + d * 0.45; ci = (ci + 1) % comb.size();
        l += d * 0.35; r -= d * 0.35;
        const double e = envAD(t, x.T, 0.004, x.c.decay);
        split.run(x.b, n, l, r, f0, 0.9, e);
    }
}

// ------------------------------------------------------------------------------------------------- drums & hits
/// Punchy DnB kick: fast pitch sweep, a click on top, tight saturated body.
inline void kick(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0; Svf click;
    const double f1 = 52 * x.semis() * x.vr(0.02), f2 = 210 + 160 * x.c.transient, dec = 0.12 + 0.5 * x.c.decay;
    for (int n = 0; n < N; n++) {
        const double t = n * dt;
        const double f = f1 + (f2 - f1) * std::exp(-t * (40 + 30 * x.c.transient));
        ph += f * dt;
        double s = std::sin(2 * kPi * ph) * std::exp(-t / dec);
        if (t < 0.012) s += click.run(x.rng.b(), 3500 + 3000 * x.c.brightness, 1.2, sr, 1) * (1 - t / 0.012) * (0.5 + x.c.transient);
        s = std::tanh(s * (1.2 + 3 * x.c.intensity)) * 0.9;
        x.b.add(n, s, s);
    }
}
/// DnB snare crack: tuned body that drops in pitch, a bright crack transient and a hissing noise tail.
inline void snare(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double p1 = 0, p2 = 0; Svf crack, hiss, body;
    const double f = 185 * x.semis() * x.vr(0.02), tail = 0.08 + 0.4 * x.c.decay;
    for (int n = 0; n < N; n++) {
        const double t = n * dt;
        const double drop = 1 + 0.6 * std::exp(-t * 60);
        p1 += f * drop * dt; p2 += f * 1.78 * drop * dt;
        double s = (std::sin(2 * kPi * p1) + 0.5 * std::sin(2 * kPi * p2)) * std::exp(-t / 0.06) * 0.8;
        const double w = x.rng.b();
        s += crack.run(w, 4200 + 3000 * x.c.brightness, 2, sr, 1) * std::exp(-t / 0.008) * (1.5 + x.c.transient);
        s += hiss.run(w, 1800 + 4000 * x.c.brightness, 0.7, sr, 2) * std::exp(-t / tail) * (0.6 + 0.8 * x.c.noise);
        s = body.run(s, 12000, 0.7, sr, 0);
        s = diode(s * 1.1, 0.25 + 0.5 * x.c.intensity) * 0.9;
        x.b.addPan(n, s, 0);
    }
}
/// Neuro hit / stab: inharmonic FM metal with a fast index decay, a bass FM layer, noise and heavy drive.
inline void hit(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    double a = 0, am = 0, b = 0, bm = 0; Svf hp, top; SubSplit split;
    const double f = 87.3 * x.semis(), metal = 1.41 + 1.35 * x.c.texture;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, idx = 8 * std::exp(-t * (6 + 20 * (1 - x.c.decay))) + 1;
        am += f * metal * dt; a += f * 2 * dt; bm += f * dt; b += f * dt;
        double s = std::sin(2 * kPi * a + idx * std::sin(2 * kPi * am)) * 0.6 + std::sin(2 * kPi * b + 2 * std::sin(2 * kPi * bm)) * 0.5;
        s += hp.run(x.rng.b(), 3000, 0.8, sr, 2) * std::exp(-t * 25) * (0.3 + 0.6 * x.c.noise);
        s = diode(s * 1.5, 0.5 + 0.5 * x.c.intensity);
        s = top.run(s, 4000 + 12000 * x.c.brightness, 0.7, sr, 0);
        const double e = std::min(1.0, t * 3000) * std::exp(-t / (0.05 + 0.8 * x.c.decay));
        split.run(x.b, n, s * e, s * e, f * 0.5, 0.6, e);
    }
}

}}}} // namespace vv::sd::models::dnb
