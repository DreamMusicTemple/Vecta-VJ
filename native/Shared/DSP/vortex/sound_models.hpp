// From Vektur Vortex (DMT CYMATICS), Core/include/vv/sound_models.hpp — the GENERATE sound designer, used here by permission of its owner.
// Vektur Procedural Sound Designer: dedicated sound models (GENERATE expansion).
//
// Each model is an original, physically or acoustically inspired synthesis recipe for one family of sounds: bubble resonances
// for water (Minnaert / van den Doel), modal resonators for struck glass, wood and metal, a moving source with distance,
// air absorption, equal-power panning and Doppler for pass-bys, formant (source-filter) voices for singing, choirs, whispers
// and radio chatter, pitch-contour models for birds, cats, whales and dolphins, and classic subtractive / FM designs for
// hoovers, 808 drops and acid sweeps. No recordings, sample libraries or neural models are used; everything is computed from
// these rules, so the output is original. NOT AI. Runs on a background queue only, never on the audio thread.
//
// Included by sound_designer.hpp; called from renderLayer() for kinds >= K_FIRST_MODEL.
#pragma once
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

namespace vv { namespace sd { namespace models {

inline double clamp01(double x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
inline double mix(double a, double b, double t) { return a + (b - a) * t; }

struct Buf {
    std::vector<float>& L; std::vector<float>& R; int sr; int N;
    void add(int n, double l, double r) { if (n >= 0 && n < N) { L[(size_t)n] += (float)l; R[(size_t)n] += (float)r; } }
    void addPan(int n, double x, double pan) {   // pan -1 left ... +1 right, equal power
        const double a = (pan + 1) * 0.25 * kPi; add(n, x * std::cos(a) * 1.4142, x * std::sin(a) * 1.4142);
    }
};

/// One damped sinusoid with a linearly rising frequency: a bubble (Minnaert) or a single struck mode.
inline void addMode(Buf& b, double t0, double f0, double amp, double decay, double rise, double pan, double maxT = 3) {
    const int n0 = (int)(t0 * b.sr); const int len = (int)(std::min(maxT, 7.0 / std::max(0.5, decay)) * b.sr);
    double ph = 0; const double dt = 1.0 / b.sr;
    for (int i = 0; i < len; i++) {
        const double t = i * dt, f = f0 * (1 + rise * t);
        if (f >= b.sr * 0.45) break;
        ph += f * dt; const double e = std::exp(-decay * t) * std::min(1.0, t * b.sr / 6.0);
        b.addPan(n0 + i, std::sin(2 * kPi * ph) * amp * e, pan);
    }
}
/// A bubble from its radius-dependent frequency (van den Doel's damping, rising pitch as it reaches the surface).
inline void addBubble(Buf& b, double t0, double f0, double amp, double riseAmt, double pan) {
    const double d = 0.043 * f0 + 0.0014 * std::pow(f0, 1.5);
    addMode(b, t0, f0, amp, d, riseAmt * 0.1 * d, pan, 0.4);
}
/// Short noise burst (a click, crack or splash body) through a band-pass.
inline void addBurst(Buf& b, Rng& rng, double t0, double fc, double q, double amp, double decay, double pan, int mode = 1) {
    Svf f; const int n0 = (int)(t0 * b.sr), len = (int)(std::min(2.0, 7.0 / decay) * b.sr); const double dt = 1.0 / b.sr;
    for (int i = 0; i < len; i++) { const double t = i * dt; b.addPan(n0 + i, f.run(rng.b(), fc, q, b.sr, mode) * amp * std::exp(-decay * t) * std::min(1.0, t * b.sr / 4.0), pan); }
}
/// Struck object: a set of modes with material-specific ratios and damping.
inline void addStrike(Buf& b, Rng& rng, double t0, double f0, int material, double amp, double decayMul, double pan) {
    // 0 wood, 1 metal, 2 glass, 3 ceramic, 4 rubber, 5 stone
    static const double ratios[6][6] = {{1, 2.76, 5.4, 8.9, 13.3, 18.6}, {1, 2.32, 4.25, 6.63, 9.38, 12.6}, {1, 2.31, 4.12, 6.27, 8.86, 11.9},
                                        {1, 2.43, 4.41, 6.9, 9.7, 12.8}, {1, 1.6, 2.4, 3.3, 4.4, 5.6}, {1, 1.88, 3.12, 4.6, 6.4, 8.3}};
    static const double decays[6] = {38, 2.2, 1.6, 14, 55, 30};   // 1/s for the fundamental
    const int m = std::max(0, std::min(5, material));
    for (int i = 0; i < 6; i++) {
        const double f = f0 * ratios[m][i] * (1 + rng.b() * 0.01);
        const double d = decays[m] * (1 + i * (m == 1 || m == 2 ? 0.35 : 0.9)) / std::max(0.1, decayMul);
        addMode(b, t0, f, amp / (1 + i * (m == 4 ? 1.5 : 0.7)), d, 0, pan, m == 1 || m == 2 ? 4 : 1.5);
    }
    addBurst(b, rng, t0, m == 4 ? 900 : 3500, 0.8, amp * (m == 4 ? 0.3 : 0.5), m == 4 ? 60 : 250, pan);
}

/// Formant voice (source-filter): glottal pulse + aspiration through three formant band-passes.
struct Voice {
    Svf f[3]; Svf brf; double ph = 0, lp = 0;
    // vowel formants (Hz) a e i o u; female and male sets
    static void formants(int vowel, bool female, double out[3]) {
        static const double m[5][3] = {{730, 1090, 2440}, {530, 1840, 2480}, {270, 2290, 3010}, {570, 840, 2410}, {300, 870, 2240}};
        static const double w[5][3] = {{850, 1220, 2810}, {610, 2330, 2990}, {310, 2790, 3310}, {590, 920, 2710}, {370, 950, 2670}};
        const int v = std::max(0, std::min(4, vowel)); for (int k = 0; k < 3; k++) out[k] = female ? w[v][k] : m[v][k];
    }
    /// One sample. f0: pitch; F: formants; breath: 0..1 aspiration; scale: formant scale (child > 1).
    double run(double f0, const double F[3], double breath, double noise, int sr, double voiced = 1) {
        ph += f0 / sr; if (ph >= 1) ph -= 1;
        const double g = ph < 0.6 ? std::sin(kPi * ph / 0.6) * std::sin(kPi * ph / 0.6) : 0;   // Rosenberg-like glottal pulse
        const double dg = (g - lp) * 4; lp = g;                                             // its derivative (brighter, speech-like)
        const double src = dg * voiced + noise * breath * (0.4 + 0.6 * g);
        static const double gainK[3] = {1.0, 0.7, 0.4};
        double y = 0; for (int k = 0; k < 3; k++) y += f[k].run(src, F[k], F[k] / (60.0 + 25 * k), sr, 1) * gainK[k];
        return y;
    }
};

// ------------------------------------------------------------------------------------------------------------- the models
struct Ctx {
    const std::string& p; const Controls& c; Rng& rng; Buf& b; double T; double var;   // var: per-seed variation, scaled by Controls.variation
    bool w(const char* s) const { return p.find(s) != std::string::npos; }
    double u() { return rng.u(); }
    double vr(double amount) { return 1 + rng.b() * amount * (0.25 + 1.5 * c.variation); }   // controlled randomisation
    double semis() const { return std::pow(2.0, c.pitchSemis / 12.0); }
};

// ---- water
inline void droplet(Ctx& x) {
    const bool drip = x.w("drip"), rainy = x.w("rain");
    const double size = clamp01(0.5 - x.c.pitchSemis / 48.0 + (x.w("large") || x.w("big") ? 0.25 : 0) - (x.w("tiny") || x.w("small") ? 0.25 : 0));
    // container resonance: where the drop lands
    double res = 0, resQ = 0; int mat = -1;
    if (x.w("cup") || x.w("mug")) { res = 1400; resQ = 18; mat = 3; } else if (x.w("glass")) { res = 2100; resQ = 40; mat = 2; }
    else if (x.w("bucket") || x.w("metal") || x.w("pan") || x.w("sink")) { res = 900; resQ = 25; mat = 1; } else if (x.w("puddle") || x.w("pool")) { res = 0; }
    const int count = rainy ? (int)(x.T * (20 + 60 * x.c.intensity)) : drip ? std::max(2, (int)(x.T * (0.8 + 3 * x.c.intensity))) : std::max(1, (int)(1 + x.c.layers + (x.c.intensity > 0.7 ? 2 : 0)));
    for (int i = 0; i < count; i++) {
        const double t = rainy ? x.u() * x.T * 0.95 : drip ? (i + 0.15 + 0.3 * x.u() * x.c.variation) * x.T / count * 0.95 : (i == 0 ? 0.02 : 0.02 + x.u() * 0.25);
        const double f0 = (350 + 2600 * (1 - size)) * x.vr(0.25) * x.semis();
        const double pan = (x.u() * 2 - 1) * (rainy ? 0.9 : 0.25) * x.c.width * 2;
        const double a = (i == 0 || drip || rainy ? 0.8 : 0.35) * x.vr(0.3) * (0.6 + 0.4 * x.c.intensity);
        addBubble(x.b, t, f0, a, 1.2 + x.c.pitchMove * 2 + 0.6 * x.u(), pan);
        addBurst(x.b, x.rng, t, 2500 + 2000 * (1 - size), 0.9, a * 0.25 * (0.5 + x.c.transient), 400, pan);
        if (mat >= 0) addStrike(x.b, x.rng, t, res * x.vr(0.05), mat, a * 0.25, 0.6 + x.c.decay, pan);
    }
}
inline void pour(Ctx& x) {
    // dense bubble stream + turbulence; the container's air column shortens as it fills, so its resonance rises
    const bool glass = x.w("glass"), fill = x.w("fill") || x.w("cup") || glass || x.w("bottle") || x.w("jug") || x.w("container") || x.w("pour");
    const bool splatter = x.w("splatter") || x.w("spill");
    const int sr = x.b.sr, N = x.b.N; Svf tf, cf, cf2; const double dt = 1.0 / sr;
    const double rate = 120 + 600 * x.c.intensity;
    double nextB = 0;
    const double res0 = glass ? 500 : 380, res1 = glass ? 2600 : 1900;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T, env = std::min(1.0, t / 0.08) * std::min(1.0, (x.T - t) / 0.15);
        const double flow = env * (0.7 + 0.3 * std::sin(2 * kPi * (3.1 + x.var) * t) * x.c.modulation);
        double s = tf.run(x.rng.b(), 900 + 1800 * x.c.brightness, 0.7, sr, 1) * 0.35 * flow;   // stream turbulence
        if (fill) { const double fr = res0 + (res1 - res0) * std::pow(k, 1.3) * (1 + x.c.pitchMove); s += cf.run(s * 3, fr, 10 + 30 * x.c.resonance, sr, 1) * 0.5 + cf2.run(s * 2, fr * 2.1, 14, sr, 1) * 0.2; }
        x.b.add(n, s, s);
        if (t >= nextB && env > 0.05) {
            nextB = t + -std::log(std::max(1e-6, x.u())) / rate;
            const double f0 = (500 + 3500 * std::pow(x.u(), 1.6)) * x.semis();
            addBubble(x.b, t, f0, 0.12 * flow * x.vr(0.4), 1 + x.u(), (x.u() * 2 - 1) * 0.3 * x.c.width * 2);
        }
    }
    if (splatter) for (int i = 0; i < 25; i++) addBurst(x.b, x.rng, x.T * (0.2 + 0.75 * x.u()), 1500 + 3000 * x.u(), 1.2, 0.25 * x.u(), 60, x.u() * 2 - 1);
}
inline void splash(Ctx& x) {
    const bool large = x.w("large") || x.w("big") || x.w("huge") || x.w("cannonball") || x.c.intensity > 0.75;
    const double sz = large ? 1 : 0.4 + 0.4 * x.c.intensity;
    const int sr = x.b.sr; Svf lo; const double dt = 1.0 / sr;
    // entry thump (air cavity collapse)
    for (int i = 0; i < (int)(0.4 * sr); i++) { const double t = i * dt; const double s = lo.run(x.rng.b(), 120 + 200 * (1 - sz), 1.2, sr, 0) * std::exp(-t * (14 - 6 * sz)) * 1.8 * sz; x.b.add(i, s, s); }
    addBurst(x.b, x.rng, 0.0, 1800, 0.5, 1.2 * sz, 7 - 3 * sz, -0.2 * x.c.width);   // spray body
    addBurst(x.b, x.rng, 0.01, 4500, 0.6, 0.8 * sz, 9 - 4 * sz, 0.2 * x.c.width);
    const int drops = (int)(30 + 120 * sz * (0.5 + x.c.layers / 8.0));
    for (int i = 0; i < drops; i++) {
        const double t = 0.05 + std::pow(x.u(), 1.7) * (0.6 + 1.2 * sz);
        if (t > x.T - 0.05) continue;
        addBubble(x.b, t, (600 + 3000 * x.u()) * x.semis(), 0.18 * x.u() * std::exp(-t * 1.5), 1 + x.u(), (x.u() * 2 - 1) * x.c.width * 1.6);
        if (x.u() < 0.4) addBurst(x.b, x.rng, t, 3000 + 3000 * x.u(), 1, 0.12 * x.u(), 120, x.u() * 2 - 1);
    }
}
inline void bubbles(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; Svf lp, lp2; const double dt = 1.0 / sr;
    const double rate = 3 + 40 * x.c.intensity * (0.5 + x.c.density);
    double nextB = 0.02;
    std::vector<float> tmpL((size_t)N, 0.f), tmpR((size_t)N, 0.f); Buf tb{tmpL, tmpR, sr, N};
    while (nextB < x.T - 0.1) {
        const bool burst = x.u() < 0.15;
        const int k = burst ? 4 + (int)(x.u() * 10) : 1;
        for (int i = 0; i < k; i++) addBubble(tb, nextB + i * 0.012 * x.u(), (180 + 1400 * std::pow(x.u(), 2)) * x.semis(), 0.4 * x.vr(0.4), 1.5 + x.u() * 2, (x.u() * 2 - 1) * x.c.width * 1.6);
        nextB += -std::log(std::max(1e-6, x.u())) / rate;
    }
    for (int n = 0; n < N; n++) {   // underwater: muffled, with a low rumble bed
        const double bed = lp2.run(x.rng.b(), 180, 0.7, sr, 0) * 0.25 * x.c.noise;
        const double l = lp.run(tmpL[(size_t)n], 1800 + 2500 * x.c.brightness, 0.7, sr, 0);
        x.b.add(n, l + bed, tmpR[(size_t)n] * 0.8 + l * 0.2 + bed);
    }
}
inline void stream(Ctx& x) {
    const bool pool = x.w("pool") || x.w("slosh") || x.w("lap") || x.w("bath");
    const int sr = x.b.sr, N = x.b.N; Svf a, bq, c2; Pink pk; const double dt = 1.0 / sr;
    const double rate = pool ? 6 + 20 * x.c.intensity : 60 + 250 * x.c.intensity;
    double nextB = 0, slosh = x.u();
    for (int n = 0; n < N; n++) {
        const double t = n * dt; slosh += (0.18 + 0.1 * x.c.modulation) * dt;
        const double sw = pool ? 0.5 + 0.5 * std::sin(2 * kPi * slosh) : 1;
        const double bed = a.run(pk.run(x.rng.b()), pool ? 500 + 700 * sw : 1400 + 1800 * x.c.brightness, 0.6, sr, 1) * (pool ? 0.25 * sw : 0.18);
        const double low = pool ? c2.run(x.rng.b(), 220, 0.8, sr, 0) * 0.6 * sw * sw : 0;
        x.b.add(n, bed + low, bq.run(bed, 2500, 0.5, sr, 0) * 0.3 + bed * 0.7 + low);
        if (t >= nextB) { nextB = t + -std::log(std::max(1e-6, x.u())) / rate; addBubble(x.b, t, (pool ? 300 + 900 * x.u() : 700 + 3300 * std::pow(x.u(), 1.4)) * x.semis(), (pool ? 0.15 : 0.08) * x.vr(0.5), 1 + x.u(), (x.u() * 2 - 1) * x.c.width * 1.8); }
    }
}
inline void clink(Ctx& x) {
    const bool ceramic = x.w("ceramic") || x.w("mug") || x.w("plate") || x.w("cup") || x.w("bowl") || x.w("pottery");
    const bool kitchen = x.w("kitchen") || x.w("cutlery") || x.w("dish");
    const int mat = ceramic ? 3 : 2;
    const int hits = kitchen ? 6 + (int)(x.c.intensity * 8) : std::max(1, (int)(1 + x.c.layers * 0.5 + (x.w("clink") ? 1 : 0)));
    for (int i = 0; i < hits; i++) {
        const double t = i == 0 ? 0.01 : 0.01 + x.u() * (kitchen ? x.T * 0.85 : 0.35);
        const int m = kitchen ? (int)(x.u() * 4) % 4 : mat;   // wood / metal / glass / ceramic in a kitchen
        addStrike(x.b, x.rng, t, (m == 2 ? 1900 : m == 3 ? 1300 : m == 1 ? 1600 : 700) * x.vr(0.2) * x.semis(), m, 0.5 * x.vr(0.3) * (0.5 + 0.5 * x.c.intensity), 0.5 + x.c.decay, (x.u() * 2 - 1) * x.c.width);
    }
}

// ---- impacts
inline void whip(Ctx& x) {
    const int sr = x.b.sr; Svf sw; const double dt = 1.0 / sr;
    const double crackT = 0.18 + 0.12 * x.u();
    for (int i = 0; i < (int)(crackT * sr); i++) {   // the swing: rising band-passed air
        const double t = i * dt, k = t / crackT; const double s = sw.run(x.rng.b(), 400 + 3000 * k * k, 2, sr, 1) * k * k * 0.5;
        x.b.addPan(i, s, (k - 0.5) * x.c.width * 1.4);
    }
    // the crack: the tip breaks the sound barrier (an N-shaped shock, then a bright burst and a short slap-back)
    const int n0 = (int)(crackT * sr);
    for (int i = 0; i < (int)(0.0012 * sr); i++) { const double k = (double)i / (0.0012 * sr); x.b.add(n0 + i, (1 - 2 * k) * 1.6, (1 - 2 * k) * 1.6); }
    addBurst(x.b, x.rng, crackT, 5000, 0.5, 1.0 * (0.6 + 0.6 * x.c.intensity), 90, 0.1, 2);
    addBurst(x.b, x.rng, crackT + 0.06 + 0.04 * x.c.distance, 3000, 0.6, 0.25, 60, -0.3, 1);
}
inline void boing(Ctx& x) {
    const bool bounce = x.w("bounc") || x.w("ball") || x.w("rubber");
    if (bounce) {   // a ball: each bounce lower and sooner (restitution)
        double t = 0.02, gap = 0.45 * x.vr(0.2), a = 1;
        const double e = 0.72 + 0.12 * x.c.decay;
        while (t < x.T - 0.05 && a > 0.03) { addStrike(x.b, x.rng, t, 180 * x.semis() * x.vr(0.05), 4, a * 0.8, 1, (x.u() * 2 - 1) * 0.2 * x.c.width); t += gap; gap *= e; a *= e; }
        return;
    }
    // spring: a decaying pitch wobble around the note, with a twangy upper partial
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0, ph2 = 0;
    const double f0 = 220 * x.semis() * x.vr(0.1), rate = 6 + 8 * x.c.modulation, depth = 0.35 + 0.4 * x.c.intensity;
    const double dec = 1.2 + 4 * (1 - x.c.decay);
    for (int n = 0; n < N; n++) {
        const double t = n * dt, e = std::exp(-t * dec), wob = std::sin(2 * kPi * rate * t * (1 + 0.15 * t)) * depth * e;
        const double f = f0 * (1 + wob) * (1 + x.c.pitchMove * 0.5 * t);
        ph += f * dt; ph2 += f * 2.97 * dt;
        const double s = (std::sin(2 * kPi * ph) + 0.25 * std::sin(2 * kPi * ph2) * e) * e * std::min(1.0, t * 400);
        x.b.add(n, s, s);
    }
}
inline void bat(Ctx& x) {
    const bool metal = x.w("aluminium") || x.w("aluminum") || x.w("metal") || x.w("ping");
    const bool foul = x.w("foul") || x.w("tip") || x.w("weak");
    const double a = foul ? 0.5 : 1.0;
    addStrike(x.b, x.rng, 0.02, (metal ? 1150 : 620) * x.semis() * x.vr(0.08), metal ? 1 : 0, 0.9 * a, metal ? 0.35 : 1.2, 0);
    addStrike(x.b, x.rng, 0.0205, 1900 * x.vr(0.1), 5, 0.35 * a, 1, 0.05);   // the ball's leather and core
    addBurst(x.b, x.rng, 0.02, metal ? 6000 : 3800, 0.6, 1.1 * a * (0.5 + x.c.transient), 180, 0, 2);
    if (x.w("crowd") || x.w("stadium") || x.c.distance > 0.6) { Svf f; for (int n = (int)(0.05 * x.b.sr); n < x.b.N; n++) { const double t = (double)n / x.b.sr; const double s = f.run(x.rng.b(), 900, 0.4, x.b.sr, 1) * 0.12 * std::min(1.0, (t - 0.05) * 1.5) * std::exp(-std::max(0.0, t - 1.5)); x.b.add(n, s * (1 + 0.3 * std::sin(t * 7)), s); } }
}
inline void materialHit(Ctx& x) {
    int mat = 0; if (x.w("metal") || x.w("steel") || x.w("iron") || x.w("pipe")) mat = 1; else if (x.w("glass")) mat = 2; else if (x.w("ceramic")) mat = 3;
    else if (x.w("rubber")) mat = 4; else if (x.w("stone") || x.w("rock") || x.w("concrete") || x.w("brick")) mat = 5;
    const bool heavy = x.w("heavy") || x.w("drop") || x.w("thud") || x.w("crate") || x.w("body") || x.w("sack");
    const double f0 = (mat == 1 ? 340 : mat == 2 ? 1500 : mat == 3 ? 1100 : mat == 4 ? 140 : mat == 5 ? 260 : 420) * (heavy ? 0.45 : 1) * x.semis() * x.vr(0.1);
    addStrike(x.b, x.rng, 0.01, f0, mat, 0.9 * (0.5 + 0.5 * x.c.intensity), 0.4 + 1.2 * x.c.decay, 0);
    if (heavy) {   // floor thump and a little debris
        const int sr = x.b.sr; Svf lo; for (int i = 0; i < (int)(0.5 * sr); i++) { const double t = i / (double)sr; const double s = lo.run(x.rng.b(), 90, 1.5, sr, 0) * std::exp(-t * 9) * 2.5; x.b.add((int)(0.01 * sr) + i, s, s); }
        for (int i = 0; i < 6 + (int)(x.c.layers * 2); i++) addStrike(x.b, x.rng, 0.04 + x.u() * 0.4, f0 * (2 + 3 * x.u()), mat == 4 ? 0 : mat, 0.12 * x.u(), 0.4, x.u() * 2 - 1);
    }
    if (x.w("spring") || x.w("boing")) boing(x);
}
inline void cineHit(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    const bool distant = x.w("distant") || x.w("far") || x.c.distance > 0.6;
    const int layers = std::max(2, (int)(2 + x.c.layers));
    Svf lo, rumble; double ph = 0;
    const double fSub = 48 * x.semis() * x.vr(0.08), dec = 0.45 + 2.6 * (1 - x.c.decay);   // 1/s: about 2 s of boom and rumble at the default
    const int off = (int)(0.008 * sr);   // start just after the 5 ms edge fade so the hit keeps its full transient
    for (int n = 0; n + off < N; n++) {   // sub boom with a pitch drop
        const double t = n * dt, f = fSub * (1 + 2.2 * std::exp(-t * 18)) * (1 - 0.25 * std::min(1.0, t));
        ph += f * dt; double s = std::sin(2 * kPi * ph) * std::exp(-t * dec) * 1.4;
        s += rumble.run(x.rng.b(), 70 + 60 * x.c.brightness, 0.8, sr, 0) * std::exp(-t * dec * 0.6) * 1.5 * x.c.noise;   // rumble tail
        x.b.add(n + off, s, s);
    }
    if (!distant) addBurst(x.b, x.rng, 0.008, 2500, 0.4, 1.4 * (0.4 + x.c.transient), 30, 0, 1);   // crack
    if (layers > 2) addStrike(x.b, x.rng, 0.0, 95 * x.vr(0.1), 1, 0.45, 0.6 + x.c.decay, -0.2 * x.c.width);   // metal body
    if (layers > 3) addStrike(x.b, x.rng, 0.002, 140 * x.vr(0.1), 5, 0.4, 0.8, 0.2 * x.c.width);
    if (layers > 4) for (int i = 0; i < 12; i++) addBurst(x.b, x.rng, 0.03 + x.u() * 0.4, 1500 + 4000 * x.u(), 2, 0.1 * x.u(), 25, x.u() * 2 - 1);   // debris
    if (distant) { Svf lp; for (int n = 0; n < N; n++) { x.b.L[(size_t)n] = (float)lp.run(x.b.L[(size_t)n], 400, 0.7, sr, 0); } x.b.R = x.b.L; }
}

// ---- vehicles
/// A moving source: the engine is synthesised at the Doppler-shifted frequency, with 1/r level, air absorption and panning.
inline void passby(Ctx& x) {
    int type = 0;   // 0 car, 1 motorbike, 2 race car, 3 jet, 4 fighter, 5 spaceship, 6 truck, 7 propeller plane
    if (x.w("motorbike") || x.w("motorcycle") || x.w("bike")) type = 1; else if (x.w("race") || x.w("f1") || x.w("formula")) type = 2;
    else if (x.w("fighter") || x.w("military jet")) type = 4; else if (x.w("jet") || x.w("airliner") || x.w("aircraft") || x.w("plane")) type = x.w("propeller") || x.w("prop ") ? 7 : 3;
    else if (x.w("spaceship") || x.w("starship") || x.w("ufo") || x.w("space ship")) type = 5; else if (x.w("truck") || x.w("lorry") || x.w("bus")) type = 6;
    double dir = x.c.direction != 0 ? (x.c.direction > 0 ? 1 : -1) : (x.w("right to left") || x.w("right-to-left") ? -1 : 1);
    const double speeds[8] = {25, 30, 70, 120, 220, 160, 18, 70};   // m/s at speed 0.5
    const double v = speeds[type] * (0.4 + 1.2 * x.c.speed);
    const double d = (type >= 3 && type != 6 ? 60 : 6) * (0.4 + 2.6 * x.c.distance);   // closest distance (m)
    const double tc = x.T * (0.15 + 0.7 * x.c.timing);                                   // when it passes
    const double cs = 343, dop = 0.25 + 1.5 * x.c.doppler;
    const double base[8] = {38, 55, 140, 0, 0, 70, 28, 22};                              // engine firing frequency
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    Svf air, body, roar, whine, f5; double ph[6] = {}; double rpmPh = 0; const double vary = x.vr(0.05);
    const double rev = (x.w("rev") || x.w("accelerat")) ? 0.35 : 0.12;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, xp = v * (t - tc) * dir, r = std::sqrt(xp * xp + d * d);
        const double vr = v * (t - tc) / std::max(1e-3, r) * v;                       // radial velocity (+ = receding)
        const double shift = std::pow(cs / (cs + vr), dop);                           // Doppler (scaled by the control)
        const double gain = std::min(1.0, d * 1.3 / r) * std::min(1.0, t / 0.2) * std::min(1.0, (x.T - t) / 0.2);
        const double cut = 18000 / (1 + r / 40);                                       // air absorption
        double s = 0;
        rpmPh += dt * 0.7;
        const double rpm = 1 + rev * std::sin(2 * kPi * rpmPh) * x.c.modulation + (x.w("accelerat") ? 0.6 * t / x.T : 0);
        if (type <= 2 || type == 6 || type == 7) {   // piston engine: firing pulses + harmonics, rough
            const double f = base[type] * rpm * shift * x.semis() * vary;
            ph[0] += f * dt; ph[1] += f * 2 * dt; ph[2] += f * 0.5 * dt;
            const double pulse = std::pow(0.5 + 0.5 * std::sin(2 * kPi * ph[0]), type == 1 ? 9 : 5);
            s = pulse * 1.2 + saw(ph[1]) * (type == 2 ? 0.6 : 0.3) + saw(ph[2]) * 0.3 * (1 - x.c.texture * 0.5);
            s += roar.run(x.rng.b(), 600 * shift, 0.7, sr, 1) * (0.2 + 0.4 * x.c.noise);
            if (type == 7) s = s * 0.5 + sq(ph[2] * 0.25) * 0.6;   // propeller chop
            s = shape(s, 0.15 + 0.5 * x.c.texture);
        } else if (type == 3 || type == 4) {   // jet: broadband roar + turbine whine
            s = roar.run(x.rng.b(), (type == 4 ? 900 : 600) * shift, 0.5, sr, 1) * 1.2 + f5.run(x.rng.b(), 160 * shift, 0.7, sr, 0) * 1.5;
            ph[3] += (type == 4 ? 3100 : 2400) * shift * x.semis() * dt; s += std::sin(2 * kPi * ph[3]) * 0.12 * (0.5 + x.c.brightness);
            if (type == 4) s = shape(s, 0.3);
        } else {   // spaceship: synthetic hum, beating oscillators, plasma noise
            const double f = base[5] * shift * x.semis(); ph[0] += f * dt; ph[1] += f * 1.503 * dt; ph[2] += f * 4.01 * dt;
            s = saw(ph[0]) * 0.5 + saw(ph[1]) * 0.4 + std::sin(2 * kPi * ph[2]) * 0.3 + whine.run(x.rng.b(), 2000 * shift, 2, sr, 1) * 0.3;
        }
        s = air.run(s, cut, 0.6, sr, 0) * gain;
        const double pan = std::max(-1.0, std::min(1.0, xp / std::max(1.0, d * 1.2))) * (0.3 + 0.7 * x.c.width);
        x.b.addPan(n, s, pan);
    }
}
inline void skid(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf a, b2, c3; double ph = 0, jit = 0;
    const double f0 = (900 + 600 * x.u()) * x.semis();
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T, env = std::min(1.0, t / 0.05) * std::pow(1 - k, 0.6);
        jit += (x.rng.b() * 40 - jit * 3) * dt * 50;
        ph += (f0 * (1 - 0.25 * k * (1 + x.c.pitchMove)) + jit) * dt;
        const double squeal = (std::sin(2 * kPi * ph) + 0.4 * std::sin(4 * kPi * ph)) * (0.6 + 0.4 * std::sin(t * 23));
        const double scrub = a.run(x.rng.b(), 1800, 0.8, sr, 1) * 0.6 + b2.run(x.rng.b(), 250, 0.9, sr, 0) * 0.5;
        const double s = (squeal * 0.5 * (0.4 + x.c.intensity) + scrub) * env;
        x.b.addPan(n, c3.run(s, 8000, 0.6, sr, 0), (k - 0.5) * x.c.width * (x.c.direction < 0 ? -1.4 : 1.4));
    }
}

// ---- animals
inline void bird(Ctx& x) {
    const bool chorus = x.w("chorus") || x.w("dawn") || x.w("birds") || x.w("forest") || x.c.layers >= 3;
    const int birds = chorus ? std::max(3, (int)(2 + x.c.layers)) : 1;
    for (int b = 0; b < birds; b++) {
        Rng r2(x.rng.s + 977 * (uint32_t)(b + 1)); auto u = [&] { return r2.u(); };
        const double base = (2200 + 3200 * u()) * x.semis(), pan = birds > 1 ? (u() * 2 - 1) * x.c.width * 1.8 : 0;
        const double amp = birds > 1 ? 0.25 + 0.45 * u() : 0.9;
        const int songType = (int)(u() * 4);   // whistle, trill, chirp series, warble
        double t = 0.05 + u() * (birds > 1 ? x.T * 0.5 : 0.1);
        while (t < x.T - 0.2) {
            const int sylls = 2 + (int)(u() * 6);
            for (int s = 0; s < sylls && t < x.T - 0.1; s++) {
                const double len = songType == 1 ? 0.025 : 0.04 + 0.12 * u(), up = (u() * 2 - 1) * (0.3 + 0.5 * x.c.modulation);
                const int n0 = (int)(t * x.b.sr), L = (int)(len * x.b.sr); double ph = 0;
                for (int i = 0; i < L; i++) {
                    const double k = (double)i / L, e = std::sin(kPi * k);
                    double f = base * (1 + up * (songType == 2 ? (1 - k) : k)) * (1 + x.c.pitchMove * 0.3 * k);
                    if (songType == 3) f *= 1 + 0.12 * std::sin(2 * kPi * 38 * k * len);
                    ph += f / x.b.sr; const double fm = std::sin(2 * kPi * ph * 2) * 0.15;   // a little FM gives the syringeal timbre
                    x.b.addPan(n0 + i, std::sin(2 * kPi * ph + fm) * e * e * amp, pan);
                }
                t += len + (songType == 1 ? 0.012 : 0.03 + 0.08 * u());
            }
            t += 0.25 + 1.2 * u() * (1.2 - x.c.density);
        }
    }
}
inline void cat(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    if (x.w("purr")) {   // ~25 Hz laryngeal pulses on inhale and exhale
        Svf f1, f2; double ph = 0;
        const double rate = 24 * x.vr(0.1) * x.semis();
        for (int n = 0; n < N; n++) {
            const double t = n * dt, cyc = std::fmod(t, 1.6 * x.vr(0.05)) / 1.6, breath = cyc < 0.45 ? 1.0 : 0.75;
            ph += rate * dt; const double pulse = std::pow(0.5 + 0.5 * std::sin(2 * kPi * ph), 8);
            const double src = x.rng.b() * 0.6 + pulse * 2;
            const double s = (f1.run(src, 180, 2, sr, 1) + f2.run(src, 520, 3, sr, 1) * 0.4) * pulse * breath * std::min(1.0, t / 0.2) * std::min(1.0, (x.T - t) / 0.2);
            x.b.add(n, s, s);
        }
        return;
    }
    // meow: "m-i-a-ow" - a pitch arch and a vowel glide, nasal start
    Voice v; const int meows = std::max(1, (int)(x.T / 1.6));
    for (int m = 0; m < meows; m++) {
        const double t0 = m * x.T / meows + 0.05, len = std::min(x.T / meows - 0.1, 0.6 + 0.6 * x.u() + 0.4 * x.c.decay);
        const double f0 = (480 + 220 * x.u()) * x.semis(), peak = 1.35 + 0.3 * x.u();
        const int n0 = (int)(t0 * sr), L = (int)(len * sr);
        for (int i = 0; i < L; i++) {
            const double k = (double)i / L, arch = k < 0.35 ? mix(1, peak, k / 0.35) : mix(peak, 0.75 + 0.2 * x.c.pitchMove, (k - 0.35) / 0.65);
            double F[3], Fa[3], Fb[3]; const int va = k < 0.25 ? 2 : k < 0.6 ? 0 : 4, vb = k < 0.25 ? 0 : k < 0.6 ? 3 : 4;
            Voice::formants(va, true, Fa); Voice::formants(vb, true, Fb); const double kk = k < 0.25 ? k / 0.25 : k < 0.6 ? (k - 0.25) / 0.35 : 1;
            for (int j = 0; j < 3; j++) F[j] = mix(Fa[j], Fb[j], kk) * 1.25;
            const double e = std::sin(kPi * std::min(1.0, k * 1.1)) * (k < 0.08 ? 0.5 : 1);
            const double s = v.run(f0 * arch * (1 + 0.01 * std::sin(t0 + i * 0.002)), F, 0.25 + 0.4 * x.c.noise, x.rng.b(), sr) * e * 0.5;
            x.b.add(n0 + i, s, s);
        }
    }
}
inline void bigCat(Ctx& x) {   // tiger / lion: a low, rough, pulsed growl that swells into a roar
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Voice v; Svf rasp;
    const bool roarW = x.w("roar");
    double jit = 0;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T;
        const double swell = roarW ? std::sin(kPi * std::min(1.0, k * 1.2)) : 0.6 + 0.4 * std::sin(2 * kPi * k * 1.5 + 1);
        jit += (x.rng.b() * 0.5 - jit) * 0.01;
        const double f0 = (roarW ? 90 + 120 * swell : 55 + 30 * swell) * x.semis() * (1 + jit * 0.2);
        const double am = 0.65 + 0.35 * std::sin(2 * kPi * (28 + 10 * x.c.texture) * t);   // vocal-fold roughness
        double F[3] = {roarW ? 600.0 : 380.0, roarW ? 1150.0 : 900.0, 2300.0};
        const double s = v.run(f0, F, 0.5 + 0.4 * x.c.noise, x.rng.b(), sr) * am + rasp.run(x.rng.b(), 700, 1.5, sr, 1) * 0.4 * swell * x.c.noise;
        const double e = std::min(1.0, t / 0.15) * std::min(1.0, (x.T - t) / 0.3) * swell;
        x.b.add(n, shape(s * 0.7, 0.2 + 0.4 * x.c.intensity) * e, shape(s * 0.68, 0.2 + 0.4 * x.c.intensity) * e);
    }
}
inline void whale(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0, ph2 = 0; Svf lp;
    // a song phrase: slow glides between pitches, with harmonics and a breathy moan
    const int notes = 2 + (int)(x.u() * 3); double tgt[6]; for (int i = 0; i < 6; i++) tgt[i] = (110 + 400 * x.u()) * x.semis();
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T * notes, i = std::floor(k), fr = k - i, sm = fr * fr * (3 - 2 * fr);
        const double f = mix(tgt[(int)i % 6], tgt[((int)i + 1) % 6], sm) * (1 + 0.004 * std::sin(2 * kPi * 4.5 * t) * x.c.modulation);
        ph += f * dt; ph2 += f * 2.01 * dt;
        const double e = std::pow(std::sin(kPi * fr), 0.6) * std::min(1.0, (x.T - t) / 0.4);
        const double s = (std::sin(2 * kPi * ph) + 0.35 * std::sin(2 * kPi * ph2) + 0.12 * std::sin(6 * kPi * ph)) * e + lp.run(x.rng.b(), f * 2, 4, sr, 1) * 0.3 * e * x.c.noise;
        x.b.add(n, s * 0.6, s * 0.6);
    }
}
inline void dolphin(Ctx& x) {
    const bool clicks = !x.w("whistle") || x.w("click");
    const bool whistles = !x.w("click") || x.w("whistle");
    if (clicks) {   // echolocation click trains, accelerating into a buzz
        double t = 0.05;
        while (t < x.T - 0.1) {
            const int k = 8 + (int)(x.u() * 30); double gap = 0.02 + 0.05 * x.u();
            for (int i = 0; i < k && t < x.T - 0.05; i++) { addBurst(x.b, x.rng, t, 9000 + 5000 * x.u(), 3, 0.5, 2500, (x.u() - 0.5) * x.c.width); t += gap; gap *= 0.93; }
            t += 0.2 + 0.6 * x.u();
        }
    }
    if (whistles) {   // signature whistles: fast, looping frequency contours
        double t = 0.1;
        while (t < x.T - 0.3) {
            const double len = 0.3 + 0.6 * x.u(), f0 = (7000 + 5000 * x.u()) * x.semis(), depth = 0.2 + 0.3 * x.u(), loops = 1 + (int)(x.u() * 3);
            const int n0 = (int)(t * x.b.sr), L = (int)(len * x.b.sr); double ph = 0;
            for (int i = 0; i < L; i++) { const double k = (double)i / L, f = f0 * (1 + depth * std::sin(2 * kPi * loops * k + 0.5)) * (1 + x.c.pitchMove * 0.3 * k);
                ph += f / x.b.sr; x.b.add(n0 + i, std::sin(2 * kPi * ph) * std::sin(kPi * k) * 0.35, std::sin(2 * kPi * ph) * std::sin(kPi * k) * 0.3); }
            t += len + 0.3 + 0.8 * x.u();
        }
    }
}
inline void babyLaugh(Ctx& x) {
    const int sr = x.b.sr; Voice v;
    double t = 0.05;
    while (t < x.T - 0.3) {
        const int has = 3 + (int)(x.u() * 5);
        for (int h = 0; h < has && t < x.T - 0.15; h++) {   // "ha" syllables: breathy onset, open vowel, falling pitch through the run
            const double len = 0.09 + 0.06 * x.u(), f0 = (420 + 120 * x.u()) * (1 - 0.05 * h) * x.semis();
            const int n0 = (int)(t * sr), L = (int)(len * sr);
            for (int i = 0; i < L; i++) {
                const double k = (double)i / L; double F[3]; Voice::formants(0, true, F); for (double& q : F) q *= 1.25;   // child vocal tract
                const double voiced = k < 0.25 ? k / 0.25 : 1, e = std::sin(kPi * k);
                const double s = v.run(f0 * (1 + 0.15 * (1 - k)), F, 0.6 * (1 - voiced) + 0.25, x.rng.b(), sr, voiced) * e * 0.6;
                x.b.add(n0 + i, s, s);
            }
            t += len + 0.05 + 0.04 * x.u();
        }
        // a quick inhale (squeak) between runs
        addBurst(x.b, x.rng, t, 2500, 4, 0.08, 18, 0);
        t += 0.35 + 0.4 * x.u();
    }
}
inline void breath(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf a, b2;
    const bool animal = x.w("animal") || x.w("dog") || x.w("horse") || x.w("beast") || x.w("pant");
    const double rate = (animal ? 1.5 : 0.25) * (0.6 + 0.8 * x.c.speed);
    for (int n = 0; n < N; n++) {
        const double t = n * dt, cyc = std::fmod(t * rate, 1.0), inhale = cyc < 0.45;
        const double e = inhale ? std::sin(kPi * cyc / 0.45) : 0.8 * std::sin(kPi * (cyc - 0.45) / 0.55);
        const double nz = x.rng.b();
        const double s = (a.run(nz, inhale ? 1800 : 1100, 2, sr, 1) + b2.run(nz, inhale ? 3200 : 600, 2, sr, 1) * 0.5) * e * e * 0.9;
        x.b.add(n, s, s);
    }
}

// ---- voices
inline void voice(Ctx& x) {
    const bool male = x.w("male") && !x.w("female"), mixed = x.w("mixed") || (x.w("choir") && !x.w("male") && !x.w("female") && x.w("mixed"));
    const bool choir = x.w("choir") || x.w("ensemble") || x.w("chorus") || x.c.layers >= 2;
    const bool pad = x.w("pad") || x.w("ethereal") || x.w("angelic") || x.w("heavenly") || x.w("texture");
    const int voices = choir ? std::max(4, (int)(3 + x.c.layers * 2)) : 1;
    int vowel = x.w(" ooh") || x.w("oo ") ? 4 : x.w(" ahh") || x.w("aah") ? 0 : x.w("eee") ? 2 : x.w("ohh") || x.w(" oh ") ? 3 : (pad ? 4 : 0);
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr;
    static const int chord[6] = {0, 7, 12, 4, 16, 19};
    for (int vi = 0; vi < voices; vi++) {
        Rng r2(x.rng.s + 131 * (uint32_t)(vi + 1)); Voice v;
        const bool fem = mixed ? (vi % 2 == 0) : !male;
        const double root = (fem ? 330 : 130.8) * x.semis();
        const int interval = choir ? chord[vi % (fem == !male || !mixed ? 3 : 6)] : 0;
        const double f0 = root * std::pow(2.0, (interval + (r2.u() * 2 - 1) * 0.12) / 12.0);   // ±12 cents chorus spread
        const double vibR = 4.8 + r2.u() * 1.2, vibD = (pad ? 0.004 : 0.012) * (0.5 + x.c.modulation), onset = choir ? r2.u() * 0.12 : 0;
        const double pan = voices > 1 ? (r2.u() * 2 - 1) * x.c.width * 1.6 : 0;
        double jit = 0; int vow = vowel; double vowelT = 0;
        for (int n = (int)(onset * sr); n < N; n++) {
            const double t = n * dt, k = t / x.T;
            jit += (r2.b() - jit) * 0.002;
            // melody: a sung phrase steps through a few notes unless it is a pad
            const int step = pad || choir ? 0 : (int)(k * 4);
            static const int mel[4] = {0, 2, 4, 2};
            const double f = f0 * std::pow(2.0, (mel[step % 4] + x.c.pitchMove * 5 * k) / 12.0) * (1 + vibD * std::sin(2 * kPi * vibR * t) * std::min(1.0, t * 2) + jit * 0.003);
            if (!pad && (int)(k * 4) != (int)vowelT) { vowelT = (int)(k * 4); vow = (vowel + (int)(r2.u() * 3)) % 5; }
            double F[3]; Voice::formants(vow, fem, F);
            const double e = std::min(1.0, (t - onset) / (pad ? 0.6 : 0.12)) * std::min(1.0, (x.T - t) / 0.35);
            const double s = v.run(f, F, (pad ? 0.35 : 0.15) + 0.3 * x.c.noise, r2.b(), sr) * e * (1.0 / std::sqrt((double)voices)) * 0.7;
            x.b.addPan(n, s, pan);
        }
    }
}
inline void whisper(Ctx& x) {   // unvoiced syllables: noise shaped by changing vowel formants (not intelligible speech)
    const int sr = x.b.sr; Voice v;
    double t = 0.05;
    while (t < x.T - 0.15) {
        const double len = 0.08 + 0.14 * x.u(); const int vow = (int)(x.u() * 5); const bool sib = x.u() < 0.35; const double pan = (x.u() - 0.5) * 0.2 * x.c.width;
        const int n0 = (int)(t * sr), L = (int)(len * sr);
        for (int i = 0; i < L; i++) {
            const double k = (double)i / L; double F[3]; Voice::formants(vow, !x.w("male"), F);
            double s = v.run(100, F, 1.0, x.rng.b(), sr, 0) * std::sin(kPi * k) * 0.8;
            if (sib && k < 0.4) s += x.rng.b() * 0.08 * (1 - k / 0.4);
            x.b.addPan(n0 + i, s, pan);
        }
        t += len + (x.u() < 0.2 ? 0.2 + 0.3 * x.u() : 0.02);
    }
}
/// Radio chatter: speech-like syllables (pitch prosody + vowel changes) through a narrow radio band, with static and squelch tones.
inline void radio(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Voice v; Svf hp, lp, st;
    const bool astro = x.w("astronaut") || x.w("space") || x.w("mission") || x.w("nasa") || x.w("houston");
    std::vector<float> dry((size_t)N, 0.f);
    double t = astro ? 0.35 : 0.1; const double end = x.T - (astro ? 0.35 : 0.1);
    const double f0 = (x.w("female") ? 210 : 115) * x.semis();
    while (t < end) {
        const int words = 2 + (int)(x.u() * 5);
        for (int w = 0; w < words && t < end; w++) {
            const int syl = 1 + (int)(x.u() * 3);
            for (int s = 0; s < syl && t < end; s++) {
                const double len = 0.07 + 0.12 * x.u(); const int vow = (int)(x.u() * 5); const double pitch = f0 * (1 + 0.25 * (x.u() - 0.3));
                const int n0 = (int)(t * sr), L = (int)(len * sr);
                for (int i = 0; i < L && n0 + i < N; i++) { const double k = (double)i / L; double F[3]; Voice::formants(vow, x.w("female"), F);
                    dry[(size_t)(n0 + i)] += (float)(v.run(pitch * (1 - 0.1 * k), F, 0.2, x.rng.b(), sr) * std::sin(kPi * k) * 0.8); }
                t += len;
            }
            t += 0.04 + 0.12 * x.u();
        }
        t += 0.3 + 0.5 * x.u();
    }
    for (int n = 0; n < N; n++) {
        const double s = dry[(size_t)n];
        double y = lp.run(hp.run(s, 350, 0.7, sr, 2), 2800, 0.9, sr, 0);
        y = shape(y * 2.5, 0.35 + 0.4 * x.c.texture) * 0.6 + st.run(x.rng.b(), 3000, 0.4, sr, 1) * 0.05 * (0.5 + x.c.noise);   // overdrive + static
        x.b.add(n, y, y);
    }
    if (astro) {   // squelch / "end of transmission" tones at the start and end (original pitches)
        for (int i = 0; i < (int)(0.22 * sr); i++) { const double t2 = i * dt; const double s = std::sin(2 * kPi * 2475 * t2) * 0.3 * std::min(1.0, t2 * 200) * std::min(1.0, (0.22 - t2) * 200); x.b.add((int)(0.05 * sr) + i, s, s); }
        const int e0 = (int)((x.T - 0.3) * sr);
        for (int i = 0; i < (int)(0.22 * sr); i++) { const double t2 = i * dt; const double s = std::sin(2 * kPi * 2525 * t2) * 0.3 * std::min(1.0, t2 * 200) * std::min(1.0, (0.22 - t2) * 200); x.b.add(e0 + i, s, s); }
    }
}

// ---- sci-fi
/// Energy blade: two slightly detuned low buzzes and a rectified hum; swings move pitch, level and brightness like a passing source.
inline void saber(Ctx& x) {
    const bool ignite = x.w("ignit") || x.w(" on") || x.w("activat") || x.w("power up");
    const bool off = x.w("shut") || x.w("off") || x.w("retract") || x.w("power down");
    const bool swing = x.w("swing") || x.w("swoosh") || x.w("swish") || x.w("clash") || (!ignite && !off);
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f1, f2; double ph[4] = {};
    const double base = 88 * x.semis() * x.vr(0.03);
    std::vector<double> swings; if (swing) { double t = ignite ? 0.6 : 0.15; while (t < x.T - (off ? 0.8 : 0.3)) { swings.push_back(t); t += 0.35 + 0.6 * x.u() * (1.2 - x.c.speed); } }
    for (int n = 0; n < N; n++) {
        const double t = n * dt;
        double lvl = 1, pm = 1;
        if (ignite && t < 0.5) { const double k = t / 0.5; lvl = k; pm = 0.5 + 0.5 * k; }
        if (off && t > x.T - 0.6) { const double k = (x.T - t) / 0.6; lvl = std::max(0.0, k); pm = 0.4 + 0.6 * k; }
        double sw = 0; for (double s0 : swings) { const double d = (t - s0) / (0.18 + 0.15 * (1 - x.c.speed)); if (d > -1.5 && d < 1.5) sw += std::exp(-d * d * 2.5) * (d < 0 ? 1 : 0.8); }
        const double f = base * pm * (1 + 0.12 * sw * x.c.doppler * 2);
        ph[0] += f * dt; ph[1] += f * 1.012 * dt; ph[2] += f * 2.003 * dt;
        double s = saw(ph[0]) * 0.5 + saw(ph[1]) * 0.45 + std::fabs(std::sin(2 * kPi * ph[2])) * 0.4;
        s = f1.run(s, 400 + 2500 * (0.3 * x.c.brightness + 0.6 * sw), 1.2 + 2 * x.c.resonance, sr, 0);
        s += f2.run(x.rng.b(), 1500 + 3000 * sw, 1.5, sr, 1) * (0.05 + 0.4 * sw) * (0.5 + x.c.noise);   // air on the swing
        if (ignite && t < 0.25) s += x.rng.b() * 0.3 * (1 - t / 0.25);                               // ignition crackle
        s = shape(s * (0.6 + 0.9 * sw), 0.25) * lvl * std::min(1.0, t / 0.01);
        x.b.addPan(n, s, std::sin(sw * 1.3) * 0.6 * x.c.width);
    }
}
inline void sonar(Ctx& x) {
    const bool radar = x.w("radar") && !x.w("sonar");
    const double f0 = (radar ? 1800 : 1250) * x.semis();
    const double period = radar ? 0.6 + 0.6 * (1 - x.c.speed) : 2.2 + 1.5 * (1 - x.c.speed);
    for (double t = 0.05; t < x.T - 0.2; t += period) {
        addMode(x.b, t, f0, radar ? 0.4 : 0.8, radar ? 25 : 2.5 + 3 * (1 - x.c.decay), 0, 0, 3);
        if (!radar) for (int e = 1; e <= 4; e++) addMode(x.b, t + e * (0.32 + 0.1 * x.c.distance), f0 * (1 - 0.003 * e), 0.35 / e, 3.5, 0, (e % 2 ? -0.4 : 0.4) * x.c.width, 2);   // returning echoes
        else addMode(x.b, t + 0.09, f0 * 1.5, 0.25, 30, 0, 0, 0.3);
    }
    if (!radar) { Svf lo; for (int n = 0; n < x.b.N; n++) { const double s = lo.run(x.rng.b(), 120, 0.7, x.b.sr, 0) * 0.35 * x.c.noise; x.b.add(n, s, s); } }   // the hull
}
inline void modem(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0, ph2 = 0; Svf nb;
    const bool data = x.w("data") || x.w("transmission") || x.w("computer") || x.w("fax");
    const double tDial = data ? 0 : 0.8, tAns = tDial + (data ? 0 : 0.9), tTrain = tAns + (data ? 0 : 1.2);
    int bit = 0; double nextBit = 0;
    for (int n = 0; n < N; n++) {
        const double t = n * dt; double s = 0;
        if (t < tDial) { s = (std::sin(2 * kPi * 350 * t) + std::sin(2 * kPi * 440 * t)) * 0.25; }      // dial tone
        else if (t < tAns) { const int d = (int)((t - tDial) / 0.11); static const double lo[4] = {697, 770, 852, 941}, hi[3] = {1209, 1336, 1477};   // tone dialling
            if (std::fmod(t - tDial, 0.11) < 0.07) s = (std::sin(2 * kPi * lo[(d * 3) % 4] * t) + std::sin(2 * kPi * hi[(d * 7) % 3] * t)) * 0.25; }
        else if (t < tTrain) { const double k = t - tAns; ph += (2100 + (std::fmod(k, 0.45) < 0.01 ? 0 : 0)) * dt; s = std::sin(2 * kPi * ph + (std::fmod(k, 0.45) < 0.225 ? 0 : kPi)) * 0.35; }   // answer tone, phase reversals
        else {   // negotiation: frequency-shift keyed bits, warbling probes and scrambled bursts
            if (t >= nextBit) { bit = x.u() < 0.5; nextBit = t + 1.0 / (data ? 1200 * (0.5 + x.c.speed) : 300); }
            ph += (bit ? 1270 : 1070) * dt; ph2 += (2025 + 200 * std::sin(2 * kPi * 7 * t)) * dt;
            const double seg = std::fmod(t - tTrain, 1.4);
            s = seg < 0.6 ? std::sin(2 * kPi * ph) * 0.3 + std::sin(2 * kPi * ph2) * 0.15 : nb.run(x.rng.b(), 1800, 0.5, sr, 1) * 0.5 * (std::fmod(t * 9, 1) < 0.7 ? 1 : 0.3);
        }
        s *= std::min(1.0, (x.T - t) / 0.05);
        x.b.add(n, s, s);
    }
}
inline void teleport(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf sw; const int parts = 10 + (int)(x.c.layers * 4);
    std::vector<double> f0(parts), ph(parts, 0.0), pan(parts); for (int i = 0; i < parts; i++) { f0[i] = (300 + 2500 * x.u()) * x.semis(); pan[i] = (x.u() * 2 - 1) * x.c.width * 1.6; }
    const bool out = x.w(" out") || x.w("away") || x.w("vanish") || x.w("dematerial");
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = out ? 1 - t / x.T : t / x.T, env = std::sin(kPi * std::min(1.0, t / x.T * 1.02));
        for (int i = 0; i < parts; i++) { ph[i] += f0[i] * (1 + 1.5 * k * (1 + x.c.pitchMove)) * dt; const double g = 0.5 + 0.5 * std::sin(2 * kPi * (5 + i) * t);   // shimmering, rising partials
            x.b.addPan(n, std::sin(2 * kPi * ph[i]) * g * env * 0.12, pan[i]); }
        const double s = sw.run(x.rng.b(), 300 + 7000 * k, 3, sr, 1) * env * 0.4 * (0.5 + x.c.noise);
        x.b.add(n, s, s);
    }
    addMode(x.b, out ? 0.02 : x.T - 0.6, 2600 * x.semis(), 0.4, 6, 0.4, 0);   // the arrival / departure ping
}
inline void scanner(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f; double ph = 0;
    const double sweepHz = 0.4 + 1.6 * x.c.speed;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, sweep = 0.5 + 0.5 * std::sin(2 * kPi * sweepHz * t - kPi / 2);
        ph += (800 + 2200 * sweep) * x.semis() * dt;
        double s = sq(ph, 0.3) * 0.25 + f.run(x.rng.b(), 1000 + 6000 * sweep, 6, sr, 1) * 0.25;
        s *= 0.4 + 0.6 * (std::fmod(t * 24, 1) < 0.55 ? 1 : 0);                 // digital gating
        if (std::fmod(t, 1.0 / sweepHz) < 0.04) s += std::sin(2 * kPi * 3200 * t) * 0.4;   // beep at each pass
        x.b.addPan(n, s * std::min(1.0, (x.T - t) / 0.05), (sweep * 2 - 1) * 0.7 * x.c.width);
    }
}
inline void uiBlips(Ctx& x) {
    const int count = std::max(1, (int)(1 + x.c.layers + (x.w("sequence") || x.w("menu") ? 3 : 0)));
    static const int steps[5] = {0, 7, 12, 4, 9};
    const bool err = x.w("error") || x.w("denied") || x.w("fail"); const double base = x.vr(0.25);
    for (int i = 0; i < count; i++) {
        const double t = 0.02 + i * 0.09 * x.vr(0.15), f = (err ? 300 : 1200) * x.semis() * base * std::pow(2.0, (err ? -steps[i % 5] : steps[i % 5]) / 12.0);
        addMode(x.b, t, f, 0.5, 18 + 30 * (1 - x.c.decay), x.c.pitchMove * 2, (i % 2 ? 0.15 : -0.15) * x.c.width, 0.5);
        addMode(x.b, t, f * 2, 0.15, 40, 0, 0, 0.3);
    }
}
inline void transform(Ctx& x) {   // servo whirs, ratchets, clanks and pneumatic hiss, in an order that "builds" the machine
    const int sr = x.b.sr; double t = 0.05;
    while (t < x.T - 0.3) {
        const double r = x.u();
        if (r < 0.4) {   // servo
            const double len = 0.2 + 0.5 * x.u(), f0 = (120 + 300 * x.u()) * x.semis(), up = x.u() < 0.5 ? 1.6 : 0.6;
            Svf f; double ph = 0; const int n0 = (int)(t * sr), L = (int)(len * sr);
            const double pan = (x.u() - 0.5) * 0.3; for (int i = 0; i < L; i++) { const double k = (double)i / L; ph += f0 * mix(1, up, k) / sr; const double s = f.run(saw(ph) + 0.3 * sq(ph * 3), 1500, 2, sr, 0) * std::sin(kPi * k) * 0.4; x.b.addPan(n0 + i, s, pan); }
            t += len * 0.8;
        } else if (r < 0.65) { for (int i = 0; i < 5 + (int)(x.u() * 8); i++) { addStrike(x.b, x.rng, t, 2200 * x.vr(0.1), 1, 0.15, 0.1, 0.2); t += 0.025; } }   // ratchet
        else if (r < 0.85) { addStrike(x.b, x.rng, t, (180 + 200 * x.u()) * x.semis(), 1, 0.6, 0.5 + x.c.decay, (x.u() - 0.5) * x.c.width); t += 0.2; }   // clank
        else { addBurst(x.b, x.rng, t, 4500, 0.5, 0.35, 5, 0); t += 0.3; }   // hiss
        t += 0.05 + 0.15 * x.u();
    }
}
inline void energy(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f; double ph = 0, ph2 = 0;
    const double rate = (1.5 + 6 * x.c.speed) * x.vr(0.2), pv = x.vr(0.15); const bool charge = x.w("charg") || x.w("build");
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T, cyc = std::fmod(t * rate, 1.0);
        const double f0 = 90 * pv * x.semis() * (charge ? 1 + 3 * k : 1);
        ph += f0 * dt; ph2 += f0 * 3.01 * dt;
        double s = saw(ph) * 0.5 + std::sin(2 * kPi * ph2 + 2 * std::sin(2 * kPi * ph)) * 0.5;
        s = f.run(s, 300 + 5000 * std::exp(-cyc * 8) * (0.5 + x.c.brightness), 3 + 6 * x.c.resonance, sr, 0) * (0.3 + 0.7 * std::exp(-cyc * 4));
        x.b.addPan(n, shape(s, 0.3) * std::min(1.0, (x.T - t) / 0.05), std::sin(2 * kPi * 0.3 * t) * 0.4 * x.c.width);
    }
}

// ---- synth
inline void hoover(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf fl, fr;
    const int voices = std::max(3, (int)(3 + x.c.layers)); std::vector<double> ph(voices * 2, 0.0), det(voices);
    for (int v = 0; v < voices; v++) det[v] = (v - (voices - 1) / 2.0) / voices * 0.045 * (0.5 + x.c.intensity) + x.rng.b() * 0.002;
    const double f0 = 110 * x.semis();
    const double bend = -12 + x.c.pitchMove * 12;   // classic: swoop up from an octave below
    double pwm = 0;
    for (int n = 0; n < N; n++) {
        const double t = n * dt;
        const double glide = std::min(1.0, t / (0.12 + 0.3 * x.c.decay)), fall = t > x.T - 0.6 ? (x.T - t) / 0.6 : 1;
        const double f = f0 * std::pow(2.0, (bend * (1 - glide) - (1 - fall) * 5) / 12.0);
        pwm += (0.4 + 2 * x.c.modulation) * dt;
        double l = 0, r = 0;
        for (int v = 0; v < voices; v++) {
            ph[v] += f * (1 + det[v]) * dt; ph[voices + v] += f * 0.5 * (1 + det[v] * 0.7) * dt;
            const double s = saw(ph[v]) - saw(ph[v] + 0.25 + 0.2 * std::sin(2 * kPi * pwm + v)) * 0.6 + saw(ph[voices + v]) * 0.7;   // PWM-like saw pair + sub
            (v % 2 ? r : l) += s; (v % 2 ? l : r) += s * 0.35;
        }
        const double cut = 700 + 5000 * x.c.brightness * (0.6 + 0.4 * glide);
        l = fl.run(l / voices, cut, 0.9 + x.c.resonance * 2, sr, 0); r = fr.run(r / voices, cut, 0.9 + x.c.resonance * 2, sr, 0);
        const double e = std::min(1.0, t / 0.01) * std::min(1.0, (x.T - t) / 0.05);
        x.b.add(n, shape(l * 1.4, 0.3) * e, shape(r * 1.4, 0.3) * e);
    }
}
inline void sub808(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; double ph = 0;
    const bool drop = x.w("drop") || x.w("dive") || x.c.pitchMove < -0.2;
    const double f0 = 49 * x.semis() * x.vr(0.03), dec = 0.3 + 3.5 * x.c.decay;
    const double drive = x.w("distort") || x.w("dirty") ? 0.6 : 0.1 + 0.5 * x.c.intensity;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T;
        double f = f0 * (1 + (1.5 + 2 * x.c.transient) * std::exp(-t * 35));                          // the kick's pitch snap
        if (drop) f *= std::pow(2.0, -(2 + 10 * std::fabs(std::min(0.0, x.c.pitchMove)) + (x.w("sub drop") ? 10 : 0)) * k / 12.0 * (x.w("sub drop") ? 1.6 : 1));
        ph += f * dt;
        const double e = std::exp(-t / dec) * std::min(1.0, t * 2000);
        double s = std::sin(2 * kPi * ph) * e;
        s += std::sin(4 * kPi * ph) * 0.15 * e * drive;
        s = shape(s, drive);
        if (t < 0.004) s += x.rng.b() * 0.3 * x.c.transient * (1 - t / 0.004);                          // click
        x.b.add(n, s, s);
    }
}
inline void fall(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f, nf; double ph[3] = {};
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T;
        const double fr = 900 * x.semis() * std::pow(2.0, -(24 + 12 * x.c.pitchMove) * k / 12.0);
        ph[0] += fr * dt; ph[1] += fr * 1.007 * dt; ph[2] += fr * 0.5 * dt;
        double s = (saw(ph[0]) + saw(ph[1]) + saw(ph[2]) * 0.6) * 0.35;
        s = f.run(s, 6000 * std::pow(1 - k, 2) + 150, 1 + 3 * x.c.resonance, sr, 0) + nf.run(x.rng.b(), 8000 * (1 - k) + 200, 0.8, sr, 0) * 0.3 * x.c.noise;
        const double e = std::min(1.0, t / 0.02) * std::pow(1 - k, 0.5);
        x.b.addPan(n, s * e, std::sin(2 * kPi * 0.4 * t) * 0.5 * x.c.width);
    }
}
inline void acid(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f; double ph = 0, env = 0;
    const double bpm = 128, step = 60.0 / bpm / 4;
    static const int pat[16] = {0, 0, 12, 0, 3, 0, 15, 7, 0, 10, 0, 12, 3, 0, 5, 7};
    static const bool acc[16] = {1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0};
    int last = -1; double cutoffSweep = 0;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T; const int s16 = (int)(t / step);
        const int i = (s16 + (int)(std::fabs(x.var) * 37)) % 16;
        if (s16 != last) { last = s16; env = acc[i] ? 1.4 : 1; }
        env *= std::exp(-dt / (0.08 + 0.25 * x.c.decay));
        cutoffSweep = 0.5 - 0.5 * std::cos(2 * kPi * k * (0.5 + x.c.modulation));
        ph += 55 * x.semis() * std::pow(2.0, pat[i] / 12.0) * dt;
        double s = x.c.texture > 0.5 ? sq(ph) : saw(ph);
        s = f.run(s, 120 + (400 + 4000 * cutoffSweep) * env, 4 + 14 * x.c.resonance, sr, 0);
        x.b.add(n, shape(s * 0.8, 0.2 + 0.5 * x.c.intensity) * std::min(1.0, env), shape(s * 0.8, 0.2 + 0.5 * x.c.intensity) * std::min(1.0, env));
    }
}
inline void drone(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf fl, fr, nz; double ph[6] = {};
    const double f0 = 41 * x.semis(); static const double ratios[6] = {1, 1.004, 1.5, 2.003, 0.5, 2.997};
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / x.T, slow = 0.5 + 0.5 * std::sin(2 * kPi * (0.07 + 0.1 * x.c.modulation) * t);
        double l = 0, r = 0; for (int i = 0; i < 6; i++) { ph[i] += f0 * ratios[i] * (1 + 0.003 * std::sin(t * (0.3 + i * 0.11))) * dt; const double s = saw(ph[i]) / (1 + i * 0.4); (i % 2 ? r : l) += s; (i % 2 ? l : r) += s * 0.5; }
        const double cut = 120 + 900 * slow * (0.4 + x.c.brightness) + 300 * k * x.c.pitchMove;
        l = fl.run(l, cut, 1 + 3 * x.c.resonance, sr, 0); r = fr.run(r, cut * 1.05, 1 + 3 * x.c.resonance, sr, 0);
        const double air = nz.run(x.rng.b(), 400 + 600 * slow, 2, sr, 1) * 0.15 * x.c.noise;
        const double e = std::min(1.0, t / 1.0) * std::min(1.0, (x.T - t) / 1.0);
        x.b.add(n, (l * 0.5 + air) * e, (r * 0.5 + air) * e);
    }
}
inline void pulses(Ctx& x) {
    const int sr = x.b.sr, N = x.b.N; const double dt = 1.0 / sr; Svf f; double ph[3] = {};
    double bpm = 120; for (int b2 = 70; b2 <= 180; b2 += 1) { if (x.p.find(std::to_string(b2) + " bpm") != std::string::npos || x.p.find(std::to_string(b2) + "bpm") != std::string::npos) { bpm = b2; break; } }
    const double step = 60.0 / bpm / (x.c.speed > 0.6 ? 4 : 2);
    static const double chords[3][3] = {{1, 1.189, 1.498}, {1, 1.26, 1.498}, {1, 1.189, 1.335}};   // minor, major, sus4-ish
    const double* chord = chords[(int)(x.u() * 3) % 3]; const double root = 220 * std::pow(2.0, (int)(x.u() * 5) / 12.0);
    for (int n = 0; n < N; n++) {
        const double t = n * dt, c = std::fmod(t, step) / step;
        double s = 0; for (int i = 0; i < 3; i++) { ph[i] += root * x.semis() * chord[i] * dt; s += saw(ph[i]) / 3; }
        const double gate = std::exp(-c * (3 + 10 * (1 - x.c.decay)));
        s = f.run(s, 300 + 4000 * gate * (0.3 + x.c.brightness), 1 + 4 * x.c.resonance, sr, 0) * gate;
        x.b.addPan(n, s, ((int)(t / step) % 2 ? 0.35 : -0.35) * x.c.width);
    }
}

}}} // namespace vv::sd::models
