// Vektur Spectra — subtractive synthesiser engine. See spectra.h for the interface and threading rules.
//
// Signal flow per voice:
//   OSC 1 ×unison ─┐
//   OSC 2 ×unison ─┤ (hard sync, ring mod)          ┌─ noise (bypass route) ─┐
//   SUB ───────────┼─ mixer (pan, saturation) ─ drive ─ FILTER (stereo) ─ post saturation ─┴─ × AMP ENV ─→ sum
//   NOISE ─────────┘
// Output: Σ voices × synth level → DC blocker → soft limiter (never clips).
//
// Everything is double precision so the JavaScript port (web/spectra-dsp.js) produces the same samples.
// Control-rate work (pitch, glide, filter coefficients, parameter smoothing) runs every kCR samples;
// oscillators, envelopes and filters run per sample. The JS port must keep this exact order of operations.
#include "spectra.h"
#include "Drums.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>
#include <new>
#include <vector>

namespace {

constexpr int kMaxVoices = 16;
constexpr int kMaxUni = 7;
constexpr int kCR = 16;              // control-rate block (samples)
constexpr int kStealFade = 64;       // de-click ramp when a voice is stolen (samples)
constexpr int kQueue = 2048;         // main-thread → render-thread MIDI queue
constexpr double kPi = 3.14159265358979323846;
constexpr double kVoiceGain = 0.28;

inline double clampd(double x, double a, double b) { return x < a ? a : (x > b ? b : x); }
inline double fractd(double x) { return x - std::floor(x); }
// sin(2π·ph) for the oscillators: fold to a quarter cycle, then a Taylor polynomial to x^13 (error < 1e-9, far below
// 24-bit output). Plain arithmetic, so the web engine computes exactly the same values.
inline double fsin2pi(double ph) {
    double y = ph - 0.5; y -= std::floor(y + 0.5);            // y in [-0.5, 0.5): sin(2π·ph) = −sin(2π·y)
    if (y > 0.25) y = 0.5 - y; else if (y < -0.25) y = -0.5 - y;
    const double x = 2.0 * kPi * y, x2 = x * x;
    return -x * (1.0 + x2 * (-1.0 / 6.0 + x2 * (1.0 / 120.0 + x2 * (-1.0 / 5040.0 + x2 * (1.0 / 362880.0 + x2 * (-1.0 / 39916800.0 + x2 * (1.0 / 6227020800.0)))))));
}
inline double mtof(double n) { return 440.0 * std::exp2((n - 69.0) / 12.0); }
// tanh for the saturating stages (filters, drive, saturation, the output limiter): a Padé approximant (Lambert's continued
// fraction), monotonic, within 1e-4 of tanh, about 5× cheaper than the library call. Plain arithmetic, so the web
// engine computes exactly the same values.
inline double ftanh(double x) {
    if (x > 4.97) return 1.0;
    if (x < -4.97) return -1.0;
    const double x2 = x * x;
    return x * (135135.0 + x2 * (17325.0 + x2 * (378.0 + x2))) / (135135.0 + x2 * (62370.0 + x2 * (3150.0 + x2 * 28.0)));
}

// PolyBLEP residual (2-sample) for a unit-height discontinuity at phase 0.
inline double blep(double t, double dt) {
    if (t < dt) { t /= dt; return t + t - t * t - 1.0; }
    if (t > 1.0 - dt) { t = (t - 1.0) / dt; return t * t + t + t + 1.0; }
    return 0.0;
}

enum Wave { W_SAW = 0, W_SQUARE, W_PULSE, W_TRI, W_SINE, W_MORPH };

// Naive (non band-limited) value — used around hard-sync resets, where the generic correction is applied.
inline double naiveWave(int w, double ph, double pw, double morph) {
    switch (w) {
    case W_SAW: return 2.0 * ph - 1.0;
    case W_SQUARE: case W_PULSE: return ph < pw ? 1.0 : -1.0;
    case W_TRI: return 1.0 - 4.0 * std::fabs(ph - 0.5);
    case W_SINE: return fsin2pi(ph);
    default: {
        const double s = clampd(morph, 0.0, 1.0) * 4.0; int i = int(std::floor(s)); if (i > 3) i = 3; const double f = s - i;
        const double sn = fsin2pi(ph), tr = 1.0 - 4.0 * std::fabs(ph - 0.5), sw = 2.0 * ph - 1.0;
        if (i == 0) return sn + (tr - sn) * f;
        if (i == 1) return tr + (sw - tr) * f;
        const double sq = ph < 0.5 ? 1.0 : -1.0;
        if (i == 2) return sw + (sq - sw) * f;
        return ph < (0.5 - 0.4 * f) ? 1.0 : -1.0;
    }
    }
}

// Band-limited value (PolyBLEP on saw and pulse edges; triangle and sine are naturally soft).
inline double blWave(int w, double ph, double dt, double pw, double morph) {
    switch (w) {
    case W_SAW: return 2.0 * ph - 1.0 - blep(ph, dt);
    case W_SQUARE: case W_PULSE: return (ph < pw ? 1.0 : -1.0) + blep(ph, dt) - blep(fractd(ph - pw + 1.0), dt);
    case W_TRI: return 1.0 - 4.0 * std::fabs(ph - 0.5);
    case W_SINE: return fsin2pi(ph);
    default: {
        const double s = clampd(morph, 0.0, 1.0) * 4.0; int i = int(std::floor(s)); if (i > 3) i = 3; const double f = s - i;
        const double sw = 2.0 * ph - 1.0 - blep(ph, dt);
        if (i == 0) { const double sn = fsin2pi(ph), tr = 1.0 - 4.0 * std::fabs(ph - 0.5); return sn + (tr - sn) * f; }
        if (i == 1) { const double tr = 1.0 - 4.0 * std::fabs(ph - 0.5); return tr + (sw - tr) * f; }
        if (i == 2) { const double sq = (ph < 0.5 ? 1.0 : -1.0) + blep(ph, dt) - blep(fractd(ph + 0.5), dt); return sw + (sq - sw) * f; }
        const double w2 = 0.5 - 0.4 * f;
        return (ph < w2 ? 1.0 : -1.0) + blep(ph, dt) - blep(fractd(ph - w2 + 1.0), dt);
    }
    }
}

inline uint32_t xorshift(uint32_t &x) { x ^= x << 13; x ^= x >> 17; x ^= x << 5; return x; }
inline double rnd(uint32_t &x) { return double(xorshift(x)) / 4294967296.0 * 2.0 - 1.0; }

// ADSR with an adjustable curve (EarLevel-style RC targets: ratio ~100 ≈ linear, small ratio = exponential).
struct Env {
    int stage = 0;          // 0 idle, 1 attack, 2 decay, 3 sustain, 4 release
    double level = 0.0;
    double aCoef = 0, aBase = 0, dCoef = 0, dBase = 0, rCoef = 0, rBase = 0, sus = 0;
    bool loop = false;
    void setup(double a, double d, double s, double r, double curve, double sr) {
        const double ra = std::pow(10.0, 2.0 - 2.5 * curve), rd = std::pow(10.0, 2.0 - 5.5 * curve);
        aCoef = std::exp(-std::log((1.0 + ra) / ra) / (a * sr)); aBase = (1.0 + ra) * (1.0 - aCoef);
        dCoef = std::exp(-std::log((1.0 + rd) / rd) / (d * sr)); dBase = (s - rd) * (1.0 - dCoef);
        rCoef = std::exp(-std::log((1.0 + rd) / rd) / (r * sr)); rBase = -rd * (1.0 - rCoef);
        sus = s;
    }
    void gateOn(bool fromZero) { if (fromZero) level = 0.0; stage = 1; }
    void gateOff() { if (stage != 0) stage = 4; }
    double tick() {
        switch (stage) {
        case 1: level = aBase + level * aCoef; if (level >= 1.0) { level = 1.0; stage = 2; } break;
        case 2: level = dBase + level * dCoef; if (level <= sus) { level = sus; stage = loop ? 1 : 3; } break;
        case 3: level = sus; if (loop) stage = 1; break;
        case 4: level = rBase + level * rCoef; if (level <= 0.0) { level = 0.0; stage = 0; } break;
        default: break;
        }
        return level;
    }
};

struct Voice {
    bool active = false, gate = false, sustained = false;
    int note = 60; double vel = 1.0, velAmp = 1.0; uint32_t age = 0;
    double curNote = 60.0, tgtNote = 60.0;
    double ph1[kMaxUni] = {}, ph2[kMaxUni] = {}, o2z[kMaxUni] = {}, subPh = 0.0;
    uint32_t rng = 1, rng2 = 2;
    double pk[6] = {}, dHold[2] = {}, dPh = 0.0, mPh[6] = {}, nc[2] = {};
    double st[2][8] = {};            // filter states per channel
    double *comb[2] = {nullptr, nullptr}; int combPos = 0; double combDamp[2] = {};
    Env ae, fe, me;
    // control-rate values
    double inc1[kMaxUni] = {}, inc2[kMaxUni] = {}, subInc = 0.0, pw1 = .5, pw2 = .5, mo1 = .5, mo2 = .5;
    double fg[2] = {}, fkl[2] = {}, fk = 2.0, fa1[2] = {}, fa2[2] = {}, fa3[2] = {}, fcomb[2] = {}, noiseAdd = 0.0, panAdd = 0.0;
    double dInc = 0.0;
    int fade = 0; bool pending = false; int pNote = 60; double pVel = 1.0;
    // ---- modulation (stage 2): per-voice LFOs, per-note random, poly aftertouch, smoothed destination sums
    double lph[3] = {}, lout[3] = {}, lhold[3] = {}, lprev[3] = {}, ltgt[3] = {}, lchaos[3] = {.5, .5, .5}, lmul[3] = {1, 1, 1};
    double lt = 0.0, rndNote = 0.0, at = 0.0;
    uint32_t lrng = 3;
    double dm[VSM_DEST_COUNT] = {};
    // per-voice control-rate gains (levels and widths after modulation)
    double g1 = .8, g2 = .6, gSub = 0, gNoise = 0, gRing = 0, gAmp = 1, fDrv = 0, uSpread = .6;
    // equal-power pan gains per unison oscillator, cached at control rate (their inputs only change there)
    double pg1l[kMaxUni] = {}, pg1r[kMaxUni] = {}, pg2l[kMaxUni] = {}, pg2r[kMaxUni] = {};
    double cutHz = 1000.0;   // for the visual link only
    double gp[6] = {.8, .6, 0, 0, 0, 1};   // the gains at the previous control tick: ramped sample by sample (no stair-step clicks)
};

struct Event { uint8_t st, d1, d2; };

} // namespace

struct VSSynth {
    double sr = 48000.0;
    std::atomic<float> target[VS_PARAM_COUNT];
    double sm[VS_PARAM_COUNT] = {};
    double smCut = 11.0;
    std::atomic<int> enabledFlag{0};
    bool wasEnabled = false;

    Voice v[kMaxVoices];
    std::vector<double> combStore;
    int combLen = 0;
    uint32_t ageCounter = 1;
    int lastNote = -1;
    int held[32] = {}; int nHeld = 0;      // mono / legato note stack
    bool pedal = false;
    double bend = 0.0, wheel = 0.0, vibPh = 0.0, pwmPh = 0.0;
    // ---- modulation inputs (stage 2)
    double chanAT = 0.0, cc2 = 0.0, cc11 = 0.0, cc74 = 0.0;
    std::atomic<float> ext[5];           // audio level, bass, mid, high, transient (from the app's analyzer, ~60 Hz)
    double extSm[5] = {};
    std::atomic<float> tempo{120.f};
    std::atomic<double> hostBeat{0.0};
    std::atomic<uint32_t> beatSerial{0};
    uint32_t beatSeen = 0;
    double beat = 0.0, glPh[3] = {};
    // ---- visual link (stage 3): live signals for the visuals, written every control block, read by the app
    std::atomic<float> tel[VS_TEL_COUNT];
    uint32_t noteOns = 0, noteOffs = 0;
    double outEnv = 0.0, blockSq = 0.0;
    int crCount = 0;
    double dcX[2] = {}, dcY[2] = {};
    int silent = 1 << 30;

    // Two lock-free single-producer queues into the render thread: [0] the main thread (on-screen keys, pads, panel),
    // [1] the CoreMIDI input thread (hardware MIDI goes straight to the engine, without waiting for the main thread).
    std::atomic<uint32_t> qHead[2] = {}, qTail[2] = {};
    Event queue[2][kQueue];
    std::atomic<int> panicReq{0};
    // Note-offs that did not fit in a full queue are never lost (a lost note-off = a stuck note): one bit per note.
    std::atomic<uint32_t> offMask[4] = {};
    std::atomic<int> activeVoices{0};
    std::atomic<float> peak{0.f};
    // Vektur Pulse, the drum machine: rendered by this same call, fed by the same MIDI queue and tempo (Drums.h)
    vdr::Drums drums;

    // ---- stage 4: A/B/C/D sound morph. `mt` holds the targets the engine follows this control block: the plain
    // targets, or (morph pad on) a blend of the four stored sounds. Every parameter read outside the smoothing goes
    // through T(), so notes started between control blocks see the same sound.
    double mt[VS_PARAM_COUNT] = {};
    double subGl = 0.0, subGr = 0.0, ringGl = 0.0, ringGr = 0.0, smA = 0.0;   // per-tick pan gains; smoothing coefficient (per sample rate)
    bool mtMorph = false;
    std::atomic<float> snap[4][VS_PARAM_COUNT];
    std::atomic<int> snapOK[4];
    // ---- stage 4: arpeggiator (runs on the synth's beat clock, so it follows the app / host tempo)
    int arpN = 0, arpNote[32] = {}; double arpVel[32] = {};
    uint32_t arpDown[4] = {}; int arpDownN = 0;
    int arpPlay[128] = {}; int arpPlayN = 0;
    double arpK = 0.0, arpNext = 0.0, arpOff = -1.0; uint32_t arpPos = 0, arpRng = 0xA5A5F00Du; int arpRand = 0;
    bool arpStart = false, arpWas = false;
    int arpSeq[128] = {}; double arpSeqVel[128] = {};
    // ---- stage 4: effects (chorus → phaser → delay → reverb), after the voices, before the DC blocker / limiter
    std::vector<double> fxStore;
    double *choBuf[2] = {}, *dlyBuf[2] = {}, *rvComb[2][8] = {}, *rvAp[2][4] = {};
    int choLen = 0, choPos = 0, dlyLen = 0, dlyPos = 0, rvCombLen[2][8] = {}, rvApLen[2][4] = {}, rvCombPos[2][8] = {}, rvApPos[2][4] = {};
    double choPh = 0.0, choInc = 0.0, choMix = 0.0, choDepth = 0.0;
    double phaPh = 0.0, phaA[2] = {}, phaZ[2][4] = {}, phaLast[2] = {}, phaMix = 0.0, phaFb = 0.0;
    double dlyT = 0.0, dlyTgt = 0.0, dlyLp[2] = {}, dlyLpA = 0.5, dlyMix = 0.0, dlyFb = 0.0, dlyGlide = 0.0; bool dlyPP = true;
    double rvF[2][8] = {}, rvFb = 0.84, rvDamp = 0.2, rvMix = 0.0, rvW1 = 1.0, rvW2 = 0.0;
    bool fxActive = false; int fxQuiet = 0, fxHold = 0;

    // ---------------------------------------------------------------- synths 2 and 3, transport, note sequencer
    // Synth 1 (this object, the "root") owns two more complete synths. vs_render renders all three and mixes them,
    // so the app's audio node and the plug-in kernel need no change. The root also runs the master beat clock and the
    // transport (drums + every synth's sequence start and stop together, on the same beat).
    VSSynth *kid[2] = {nullptr, nullptr};
    VSSynth *root = nullptr;                       // set on synths 2 and 3
    std::vector<float> kidL, kidR;
    double mBeat = 0.0, blockBeat = 0.0; uint32_t mSeen = 0;
    std::atomic<int> tReq{-1};                     // transport request: 1 play, 0 stop (main thread → root)
    std::atomic<int> resvCh{0};                    // 1…16: a MIDI channel kept for the app (the perform channel); the synths and drums ignore its notes
    int tRun = 0; double tStart = 0.0; uint32_t tEpoch = 0;
    // the sequence: patterns of notes published by the main thread as a whole bank (an immutable copy, swapped in on
    // the audio thread; the old one is handed back through sqRetired and freed by vsq_collect on the main thread)
    VSQBank *sq = nullptr;
    std::atomic<VSQBank *> sqPending{nullptr}, sqRetired{nullptr};
    std::atomic<int> sqOn{0}, sqRec{0};
    uint32_t sqEpoch = 0; bool sqPlaying = false; int sqCur = 0, sqChainPos = 0, sqNext = 0;
    double sqPatStart = 0.0, sqLastPos = -1.0;
    struct SqOff { double at; int note; };
    SqOff sqOff[64]; int sqOffN = 0;
    // per-pattern effects: the FX parameters (chorus … reverb) a pattern brings while it plays; your own settings
    // (`user`) come back when a pattern without its own effects plays or the transport stops
    std::atomic<float> fxUser[VSQ_FX]; std::atomic<int> fxOvr[VSQ_FX];
    // recording: notes you play while the sequence runs, handed to the main thread as finished notes
    double recAt[128], recPS[128]; int recPat[128], recVel[128];
    struct SqRec { std::atomic<int> pat, note, vel; std::atomic<float> start, len; };
    SqRec sqRecQ[128]; std::atomic<uint32_t> sqRecHead{0}, sqRecTail{0};
    std::atomic<float> sqTel[4];                   // playing (1, 0.5 waiting), pattern, beat in the pattern, pattern length

    VSSynth() {
        for (int i = 0; i < VS_PARAM_COUNT; ++i) target[i].store(kVSParams[i].def, std::memory_order_relaxed);
        for (auto &e : ext) e.store(0.f, std::memory_order_relaxed);
        for (auto &t : tel) t.store(0.f, std::memory_order_relaxed);
        for (int k = 0; k < 4; ++k) { snapOK[k].store(0, std::memory_order_relaxed); for (int i = 0; i < VS_PARAM_COUNT; ++i) snap[k][i].store(kVSParams[i].def, std::memory_order_relaxed); }
        for (int i = 0; i < VS_PARAM_COUNT; ++i) mt[i] = kVSParams[i].def;
        uint32_t seed = 0x9E3779B9u;
        for (int i = 0; i < kMaxVoices; ++i) {
            Voice &w = v[i];
            w.rng = 0x1234567u + uint32_t(i) * 7919u; w.rng2 = 0x7654321u + uint32_t(i) * 104729u; w.lrng = 0x2468ACEu + uint32_t(i) * 15485863u;
            for (int u = 0; u < kMaxUni; ++u) { w.ph1[u] = double(xorshift(seed)) / 4294967296.0; w.ph2[u] = double(xorshift(seed)) / 4294967296.0; }
        }
        for (int k = 0; k < VSQ_FX; ++k) { fxUser[k].store(kVSParams[VS_CHO_MIX + k].def, std::memory_order_relaxed); fxOvr[k].store(0, std::memory_order_relaxed); }
        for (int i = 0; i < 128; ++i) { recAt[i] = -1.0; recPS[i] = 0.0; recPat[i] = 0; recVel[i] = 0; }
        for (auto &t : sqTel) t.store(0.f, std::memory_order_relaxed);
        prepare(48000.0, 4096);
    }
    ~VSSynth() {
        delete sq; delete sqPending.load(); delete sqRetired.load();
        delete kid[0]; delete kid[1];
    }

    double P(int id) const { return sm[id]; }
    // live target, or the morph pad's blend for the parameters it is blending right now
    double T(int id) const { return mtMorph && kVSParams[id].morph ? mt[id] : double(target[id].load(std::memory_order_relaxed)); }
    int Pi(int id) const { return int(std::lround(sm[id])); }

    void prepare(double rate, uint32_t maxFrames) {
        sr = rate > 1000.0 ? rate : 48000.0;
        if (kid[0]) { kidL.assign(std::max<uint32_t>(maxFrames, 256), 0.f); kidR.assign(kidL.size(), 0.f); }
        for (auto *k : kid) if (k) k->prepare(sr, maxFrames);
        drums.prepare(sr);
        combLen = int(std::ceil(sr / 15.0)) + 4;
        combStore.assign(size_t(kMaxVoices) * 2 * combLen, 0.0);
        for (int i = 0; i < kMaxVoices; ++i) { v[i].comb[0] = &combStore[size_t(i * 2) * combLen]; v[i].comb[1] = &combStore[size_t(i * 2 + 1) * combLen]; v[i].combPos = 0; }
        computeTargets();
        for (int i = 0; i < VS_PARAM_COUNT; ++i) sm[i] = mt[i]; rvDirty = true;
        smCut = std::log2(std::max(20.0, sm[VS_FLT_CUTOFF]));
        // effects buffers: chorus 50 ms, delay 2.05 s, Freeverb-style reverb (lengths scaled from 44.1 kHz)
        static const int kComb[8] = {1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617}, kAp[4] = {556, 441, 341, 225};
        choLen = int(std::ceil(sr * 0.05)) + 4; dlyLen = int(std::ceil(sr * 2.05)) + 4;
        size_t total = size_t(2 * choLen + 2 * dlyLen);
        for (int c = 0; c < 2; ++c) {
            for (int k = 0; k < 8; ++k) { rvCombLen[c][k] = std::max(8, int(std::lround((kComb[k] + c * 23) * sr / 44100.0))); total += size_t(rvCombLen[c][k]); }
            for (int k = 0; k < 4; ++k) { rvApLen[c][k] = std::max(8, int(std::lround((kAp[k] + c * 23) * sr / 44100.0))); total += size_t(rvApLen[c][k]); }
        }
        fxStore.assign(total, 0.0);
        double *q = fxStore.data();
        for (int c = 0; c < 2; ++c) { choBuf[c] = q; q += choLen; }
        for (int c = 0; c < 2; ++c) { dlyBuf[c] = q; q += dlyLen; }
        for (int c = 0; c < 2; ++c) {
            for (int k = 0; k < 8; ++k) { rvComb[c][k] = q; q += rvCombLen[c][k]; }
            for (int k = 0; k < 4; ++k) { rvAp[c][k] = q; q += rvApLen[c][k]; }
        }
        clearFx();
        dlyGlide = 1.0 - std::exp(-1.0 / (0.05 * sr));
        smA = 1.0 - std::exp(-double(kCR) / (0.012 * sr));
        crCount = 0;
        for (auto &w : v) { w.active = false; w.gate = false; w.ae.stage = w.fe.stage = w.me.stage = 0; w.ae.level = w.fe.level = w.me.level = 0; std::memset(w.st, 0, sizeof w.st); }
    }

    // ---------------------------------------------------------------- events
    bool channelOK(uint8_t status) const {
        const int ch = int(std::lround(target[VS_MIDI_CH].load(std::memory_order_relaxed)));
        return ch == 0 || (status & 0x0F) == ch - 1;
    }
    void midi(uint8_t st, uint8_t d1, uint8_t d2) {
        if (drums.takes(st)) { drums.midi(st, d1, d2); return; }       // the drum channel plays the drums
        if (!enabledFlag.load(std::memory_order_relaxed)) return;
        if (st >= 0xF0 || !channelOK(st)) return;
        const int type = st & 0xF0;
        if (type == 0x90 && d2 > 0) { keyOn(d1, d2 / 127.0); recNote(d1 & 127, d2, true); }
        else if (type == 0x80 || (type == 0x90 && d2 == 0)) { keyOff(d1); recNote(d1 & 127, 0, false); }
        else if (type == 0xD0) chanAT = d1 / 127.0;
        else if (type == 0xA0) { for (auto &w : v) if (w.active && w.note == d1) w.at = d2 / 127.0; }
        else if (type == 0xB0) {
            if (d1 == 1) wheel = d2 / 127.0;
            else if (d1 == 2) cc2 = d2 / 127.0;
            else if (d1 == 11) cc11 = d2 / 127.0;
            else if (d1 == 74) cc74 = d2 / 127.0;
            else if (d1 == 64) { const bool on = d2 >= 64; if (pedal && !on) pedalUp(); pedal = on; }
            else if (d1 == 120 || d1 == 123) allOff(d1 == 120);
        } else if (type == 0xE0) bend = (double((d2 << 7) | d1) - 8192.0) / 8192.0;
    }
    void drainQueue() {
        if (panicReq.exchange(0, std::memory_order_acq_rel)) allOff(true);
        // Order matters: take the overflow note-offs FIRST, then the queue snapshot — every note-on sent before one of
        // those note-offs is then inside the snapshot and is played before the note-off is applied.
        uint32_t offs[4];
        for (int i = 0; i < 4; ++i) offs[i] = offMask[i].exchange(0, std::memory_order_acq_rel);
        for (int q = 0; q < 2; ++q) {
            uint32_t t = qTail[q].load(std::memory_order_relaxed);
            const uint32_t h = qHead[q].load(std::memory_order_acquire);
            while (t != h) { const Event &e = queue[q][t % kQueue]; midi(e.st, e.d1, e.d2); ++t; }
            qTail[q].store(t, std::memory_order_release);
        }
        for (int i = 0; i < 4; ++i) { uint32_t m = offs[i]; while (m) { const int b = __builtin_ctz(m); m &= m - 1; keyOff(i * 32 + b); } }
    }
    void push(uint8_t a, uint8_t b, uint8_t c, int q = 0) {
        const uint32_t h = qHead[q].load(std::memory_order_relaxed);
        if (h - qTail[q].load(std::memory_order_acquire) >= kQueue) {          // full: never block; keep note-offs, drop the rest
            const int t = a & 0xF0;
            if ((t == 0x80 || (t == 0x90 && c == 0)) && channelOK(a)) offMask[(b & 127) >> 5].fetch_or(1u << (b & 31), std::memory_order_acq_rel);
            return;
        }
        queue[q][h % kQueue] = Event{a, b, c};
        qHead[q].store(h + 1, std::memory_order_release);
    }

    int mode() const { return int(std::lround(T(VS_VOICE_MODE))); }
    int voiceCount() const { return std::clamp(int(std::lround(T(VS_VOICE_COUNT))), 1, kMaxVoices); }
    double curveVel(double vel) const {
        const double c = T(VS_VEL_CURVE);
        return std::pow(clampd(vel, 0.0, 1.0), std::exp2(-c * 1.5));
    }
    bool fromZero() const { return std::lround(T(VS_ENV_RETRIG)) == 1; }

    void startVoice(Voice &w, int note, double vel, bool legatoGlide) {
        const bool wasActive = w.active;
        w.active = true; w.gate = true; w.sustained = false; w.note = note; w.vel = vel; w.age = ageCounter++;
        w.tgtNote = note;
        const double gt = T(VS_GLIDE_TIME);
        const bool always = std::lround(T(VS_GLIDE_MODE)) == 0;
        if (gt > 0.0005 && lastNote >= 0 && (always || legatoGlide)) w.curNote = lastNote; else w.curNote = note;
        if (std::lround(T(VS_OSC_RESET)) == 1) {
            const double p1 = T(VS_O1_PHASE), p2 = T(VS_O2_PHASE);
            for (int u = 0; u < kMaxUni; ++u) { const double off = u == 0 ? 0.0 : fractd(u * 0.6180339887); w.ph1[u] = fractd(p1 + off); w.ph2[u] = fractd(p2 + off); w.o2z[u] = 0.0; }
            w.subPh = T(VS_SUB_PHASE);
        }
        const bool z = fromZero() || !wasActive;
        w.ae.gateOn(z); w.fe.gateOn(z); w.me.gateOn(z);
        // LFOs: "on each note" restarts the cycle; "free running" joins the shared cycle where it is
        static const int kRetrig[3] = {VS_LFO1_RETRIG, VS_LFO2_RETRIG, VS_LFO3_RETRIG};
        for (int k = 0; k < 3; ++k) {
            const bool rt = std::lround(T(kRetrig[k])) == 1;
            if (rt || !wasActive) {
                w.lph[k] = rt ? 0.0 : glPh[k];
                w.lhold[k] = rnd(w.lrng); w.lprev[k] = w.lhold[k]; w.ltgt[k] = rnd(w.lrng); w.lchaos[k] = 0.5 + 0.3 * rnd(w.lrng); w.lmul[k] = 1.0;
            }
        }
        w.lt = 0.0; w.rndNote = rnd(w.lrng); w.at = 0.0;
        if (!wasActive) std::memset(w.dm, 0, sizeof w.dm);
        w.velAmp = vel;
        if (!wasActive) { std::memset(w.st, 0, sizeof w.st); w.combDamp[0] = w.combDamp[1] = 0.0; for (int c = 0; c < 2; ++c) std::fill(w.comb[c], w.comb[c] + combLen, 0.0); }
        lastNote = note;
        panCache(w);
    }
    // Pan gains depend on the smoothed pans, the unison count / spread and the voice's pan modulation — all of which
    // change only in controlTick (or when a voice starts) — so they are computed here instead of per sample.
    void panCache(Voice &w) {
        const int nU = std::clamp(Pi(VS_UNI_VOICES), 1, kMaxUni);
        for (int u = 0; u < nU; ++u) {
            const double pos = nU == 1 ? 0.0 : (double(u) / (nU - 1) * 2.0 - 1.0) * w.uSpread;
            panGains(P(VS_O1_PAN) + pos + w.panAdd, w.pg1l[u], w.pg1r[u]);
            panGains(P(VS_O2_PAN) - pos + w.panAdd, w.pg2l[u], w.pg2r[u]);
        }
    }
    void release(Voice &w) { w.gate = false; w.sustained = false; w.ae.gateOff(); w.fe.gateOff(); w.me.gateOff(); }

    void noteOn(int note, double rawVel) {
        ++noteOns;
        const double vel = curveVel(rawVel);
        const int m = mode();
        if (m == 1 || m == 2) { monoOn(note, vel, m == 2); return; }
        const int n = voiceCount();
        if (m == 3) { for (int i = 0; i < n; ++i) if (v[i].active && v[i].gate && v[i].note == note) { release(v[i]); return; } }
        int pick = -1;
        for (int i = 0; i < n && pick < 0; ++i) if (v[i].active && v[i].note == note && !v[i].pending) pick = i;      // same note: retrigger
        if (pick >= 0) { startVoice(v[pick], note, vel, false); return; }
        for (int i = 0; i < n && pick < 0; ++i) if (!v[i].active && !v[i].pending) pick = i;
        if (pick >= 0) { startVoice(v[pick], note, vel, false); return; }
        // steal: the quietest released voice, else the oldest held one
        double best = 1e9;
        for (int i = 0; i < n; ++i) if (!v[i].gate && !v[i].pending && v[i].ae.level < best) { best = v[i].ae.level; pick = i; }
        if (pick < 0) { uint32_t oldest = 0xFFFFFFFFu; for (int i = 0; i < n; ++i) if (!v[i].pending && v[i].age < oldest) { oldest = v[i].age; pick = i; } }
        if (pick < 0) pick = 0;
        Voice &w = v[pick];
        w.pending = true; w.pNote = note; w.pVel = vel; w.fade = kStealFade; w.gate = false;
    }
    void noteOff(int note) {
        ++noteOffs;
        const int m = mode();
        if (m == 1 || m == 2) { monoOff(note); return; }
        if (m == 3) return;                                   // drone: notes hold until played again
        for (auto &w : v) {
            if (w.pending && w.pNote == note) { w.pending = false; w.fade = 0; w.active = false; continue; }
            if (w.active && w.gate && w.note == note) { if (pedal) w.sustained = true; else release(w); }
        }
    }
    int monoTarget() const {
        if (nHeld == 0) return -1;
        const int pr = int(std::lround(T(VS_VOICE_PRIO)));
        if (pr == 0) return held[nHeld - 1];
        int b = held[0];
        for (int i = 1; i < nHeld; ++i) b = pr == 1 ? std::min(b, held[i]) : std::max(b, held[i]);
        return b;
    }
    void monoOn(int note, double vel, bool legato) {
        for (int i = 0; i < nHeld; ++i) if (held[i] == note) { for (int j = i; j < nHeld - 1; ++j) held[j] = held[j + 1]; --nHeld; break; }
        if (nHeld < 32) held[nHeld++] = note;
        const int t = monoTarget();
        Voice &w = v[0];
        for (int i = 1; i < kMaxVoices; ++i) if (v[i].active) release(v[i]);
        if (w.active && w.gate) {
            w.tgtNote = t; w.note = t; w.vel = vel; lastNote = t;
            if (T(VS_GLIDE_TIME) <= 0.0005) w.curNote = t;
            if (!legato) { const bool z = fromZero(); w.ae.gateOn(z); w.fe.gateOn(z); w.me.gateOn(z); w.velAmp = vel; }
        } else {
            startVoice(w, t, vel, false);
        }
    }
    void monoOff(int note) {
        for (int i = 0; i < nHeld; ++i) if (held[i] == note) { for (int j = i; j < nHeld - 1; ++j) held[j] = held[j + 1]; --nHeld; break; }
        Voice &w = v[0];
        if (!w.active) return;
        const int t = monoTarget();
        if (t < 0) { if (pedal) w.sustained = true; else release(w); return; }
        if (t != w.note) { w.tgtNote = t; w.note = t; lastNote = t; if (T(VS_GLIDE_TIME) <= 0.0005) w.curNote = t; }
    }
    void pedalUp() {
        for (auto &w : v) if (w.sustained) release(w);
    }
    void allOff(bool hard) {
        nHeld = 0; pedal = false;
        arpN = 0; arpPlayN = 0; arpDownN = 0; arpOff = -1.0; arpStart = false; for (auto &d : arpDown) d = 0;
        if (hard) { clearFx(); dcX[0] = dcX[1] = dcY[0] = dcY[1] = 0.0; for (auto &w : drums.v) w.active = false; drums.clearFx(); }
        for (auto &w : v) {
            if (hard) { w.active = false; w.gate = false; w.pending = false; w.fade = 0; w.ae.stage = w.fe.stage = w.me.stage = 0; w.ae.level = w.fe.level = w.me.level = 0; }
            else if (w.active) release(w);
        }
    }

    // ---------------------------------------------------------------- keys → arpeggiator or voices (stage 4)
    bool arpOn() const { return std::lround(T(VS_ARP_ON)) == 1; }
    void keyOn(int note, double vel) { if (arpOn()) arpKeyOn(note, vel); else noteOn(note, vel); }
    void keyOff(int note) { if (arpOn()) arpKeyOff(note); else noteOff(note); }
    bool sounding(int note) const {
        for (const auto &w : v) if ((w.active && w.gate && w.note == note) || (w.pending && w.pNote == note)) return true;
        for (int i = 0; i < nHeld; ++i) if (held[i] == note) return true;
        return false;
    }
    void arpKeyOn(int note, double vel) {
        if (std::lround(T(VS_ARP_LATCH)) == 1 && arpDownN == 0) arpN = 0;     // latched: a fresh chord replaces the last one
        const uint32_t bit = 1u << (note & 31);
        if (!(arpDown[(note & 127) >> 5] & bit)) { arpDown[(note & 127) >> 5] |= bit; ++arpDownN; }
        for (int i = 0; i < arpN; ++i) if (arpNote[i] == note) { arpVel[i] = vel; return; }
        if (arpN < 32) { arpNote[arpN] = note; arpVel[arpN] = vel; ++arpN; if (arpN == 1) arpStart = true; }
    }
    void arpKeyOff(int note) {
        const uint32_t bit = 1u << (note & 31);
        if (arpDown[(note & 127) >> 5] & bit) { arpDown[(note & 127) >> 5] &= ~bit; --arpDownN; }
        if (std::lround(T(VS_ARP_LATCH)) != 1) {
            for (int i = 0; i < arpN; ++i) if (arpNote[i] == note) { for (int j = i; j < arpN - 1; ++j) { arpNote[j] = arpNote[j + 1]; arpVel[j] = arpVel[j + 1]; } --arpN; break; }
        }
        // a key pressed before the arpeggiator was switched on still lets go of its note
        bool mine = false;
        for (int i = 0; i < arpPlayN; ++i) if (arpPlay[i] == note) mine = true;
        if (!mine && sounding(note)) noteOff(note);
    }
    void arpReleaseAll() { for (int i = 0; i < arpPlayN; ++i) noteOff(arpPlay[i]); arpPlayN = 0; }
    double arpVelFor(double vel, uint32_t idx) const {
        const int m = int(std::lround(T(VS_ARP_VEL)));
        return m == 1 ? 100.0 / 127.0 : (m == 2 ? (idx % 4 == 0 ? 1.0 : 0.62) : vel);
    }
    void arpPlayNote(int n, double vel) { noteOn(n, vel); if (arpPlayN < 128) arpPlay[arpPlayN++] = n; }
    void arpStep(double divB) {
        arpReleaseAll();
        const int mode = int(std::lround(T(VS_ARP_MODE)));
        const int oct = std::clamp(int(std::lround(T(VS_ARP_OCT))), 1, 4), rep = std::clamp(int(std::lround(T(VS_ARP_REP))), 1, 4);
        int base[32]; double bv[32]; const int nb = arpN;
        for (int i = 0; i < nb; ++i) { base[i] = arpNote[i]; bv[i] = arpVel[i]; }
        if (mode != 4) for (int i = 1; i < nb; ++i) {                    // low → high (insertion sort keeps it stable)
            const int n = base[i]; const double vv = bv[i]; int j = i - 1;
            while (j >= 0 && base[j] > n) { base[j + 1] = base[j]; bv[j + 1] = bv[j]; --j; }
            base[j + 1] = n; bv[j + 1] = vv;
        }
        const uint32_t idx = arpPos / uint32_t(rep);
        if (mode == 6) {                                                 // chord: the whole chord, climbing an octave per step
            const int o = int(idx % uint32_t(oct));
            for (int i = 0; i < nb; ++i) { const int n = base[i] + 12 * o; if (n <= 127) arpPlayNote(n, arpVelFor(bv[i], idx)); }
        } else {
            int len = 0;
            for (int o = 0; o < oct; ++o) for (int i = 0; i < nb; ++i) { const int n = base[i] + 12 * o; if (n <= 127 && len < 128) { arpSeq[len] = n; arpSeqVel[len] = bv[i]; ++len; } }
            if (len > 0) {
                int pick;
                if (mode == 5) { if (arpPos % uint32_t(rep) == 0) arpRand = int(xorshift(arpRng) % uint32_t(len)); pick = arpRand % len; }
                else {
                    const int cyc = (mode == 2 || mode == 3) && len > 2 ? 2 * len - 2 : len;   // up / down bounce without repeating the ends
                    const int j = int(idx % uint32_t(cyc));
                    const int up = j < len ? j : 2 * len - 2 - j;
                    pick = mode == 1 ? len - 1 - j : (mode == 2 ? up : (mode == 3 ? len - 1 - up : j));
                }
                arpPlayNote(arpSeq[pick], arpVelFor(arpSeqVel[pick], idx));
            }
        }
        ++arpPos;
        const double g = T(VS_ARP_GATE);
        arpOff = g >= 0.999 ? -1.0 : beat + g * divB;                   // full gate: notes tie into the next step
    }
    void arpTick() {
        if (!arpOn()) { if (arpWas) { arpReleaseAll(); arpN = 0; arpOff = -1.0; } arpWas = false; return; }
        arpWas = true;
        if (std::lround(T(VS_ARP_LATCH)) != 1 && arpDownN == 0) arpN = 0;   // latch switched off with no keys down
        if (arpN == 0) { if (arpPlayN) arpReleaseAll(); arpOff = -1.0; return; }
        const double divB = kVSDivBeats[std::clamp(int(std::lround(T(VS_ARP_DIV))), 0, int(sizeof kVSDivBeats / sizeof kVSDivBeats[0]) - 1)];
        const double sw = T(VS_ARP_SWING);
        if (arpStart) {                                                  // first key: play now, then follow the grid
            arpStart = false; arpPos = 0;
            arpK = std::floor(beat / divB);
            arpStep(divB);
            arpK += 1.0; if (arpK * divB - beat < divB * 0.5) arpK += 1.0;   // never a squashed second step
            arpNext = arpK * divB + ((int64_t(arpK) & 1) ? sw * divB * 0.5 : 0.0);
        } else {
            if (std::fabs(beat - arpNext) > divB * 4.0) { arpK = std::floor(beat / divB) + 1.0; arpNext = arpK * divB + ((int64_t(arpK) & 1) ? sw * divB * 0.5 : 0.0); }   // tempo jump / relocate
            if (beat >= arpNext) {
                arpStep(divB);
                arpK += 1.0; arpNext = arpK * divB + ((int64_t(arpK) & 1) ? sw * divB * 0.5 : 0.0);
            }
        }
        if (arpOff >= 0.0 && beat >= arpOff) { arpReleaseAll(); arpOff = -1.0; }
    }

    // ---------------------------------------------------------------- A/B/C/D morph (stage 4)
    void computeTargets() {
        for (int i = 0; i < VS_PARAM_COUNT; ++i) mt[i] = target[i].load(std::memory_order_relaxed);
        mtMorph = false;
        if (std::lround(mt[VS_ABCD_ON]) != 1) return;
        const double x = clampd(mt[VS_ABCD_X], 0.0, 1.0), y = clampd(mt[VS_ABCD_Y], 0.0, 1.0);
        const double w[4] = {(1.0 - x) * y, x * y, (1.0 - x) * (1.0 - y), x * (1.0 - y)};   // A top-left, B top-right, C bottom-left, D bottom-right
        bool ok[4]; int best = 0;
        for (int k = 0; k < 4; ++k) { ok[k] = snapOK[k].load(std::memory_order_acquire) != 0; if (w[k] > w[best]) best = k; }
        if (!(ok[0] || ok[1] || ok[2] || ok[3])) return;
        mtMorph = true;
        for (int i = 0; i < VS_PARAM_COUNT; ++i) {
            if (!kVSParams[i].morph) continue;
            double c[4];
            for (int k = 0; k < 4; ++k) c[k] = ok[k] ? double(snap[k][i].load(std::memory_order_relaxed)) : mt[i];   // empty corner = the current sound
            mt[i] = kVSParams[i].smooth ? c[0] * w[0] + c[1] * w[1] + c[2] * w[2] + c[3] * w[3] : c[best];       // steps / choices: nearest corner
        }
    }

    // ---------------------------------------------------------------- effects (stage 4)
    void clearFx() {
        std::fill(fxStore.begin(), fxStore.end(), 0.0);
        choPos = dlyPos = 0; std::memset(phaZ, 0, sizeof phaZ); phaLast[0] = phaLast[1] = 0.0; dlyLp[0] = dlyLp[1] = 0.0;
        std::memset(rvF, 0, sizeof rvF); std::memset(rvCombPos, 0, sizeof rvCombPos); std::memset(rvApPos, 0, sizeof rvApPos);
        dlyT = dlyTgt; fxQuiet = 0;
    }
    void fxControl(double bpm, double dtCR) {
        choMix = P(VS_CHO_MIX); choInc = P(VS_CHO_RATE) / sr; choDepth = P(VS_CHO_DEPTH);
        phaMix = P(VS_PHA_MIX); phaFb = P(VS_PHA_FB);
        phaPh = fractd(phaPh + P(VS_PHA_RATE) * dtCR);
        for (int c = 0; c < 2; ++c) {
            const double l = 0.5 - 0.5 * std::cos(2.0 * kPi * (phaPh + c * 0.25));
            const double f = 160.0 * std::exp2(l * P(VS_PHA_DEPTH) * 4.5);       // 160 Hz … ~3.6 kHz
            const double t = std::tan(kPi * std::min(f, sr * 0.45) / sr);
            phaA[c] = (t - 1.0) / (t + 1.0);
        }
        dlyMix = P(VS_DLY_MIX); dlyFb = P(VS_DLY_FB); dlyPP = Pi(VS_DLY_PP) == 1;
        const double divB = kVSDivBeats[std::clamp(Pi(VS_DLY_DIV), 0, int(sizeof kVSDivBeats / sizeof kVSDivBeats[0]) - 1)];
        const double secs = Pi(VS_DLY_SYNC) == 1 ? divB * 60.0 / bpm : P(VS_DLY_TIME);
        dlyTgt = clampd(secs, 0.005, 2.0) * sr;
        dlyLpA = 1.0 - std::exp(-2.0 * kPi * std::min(700.0 * std::exp2(P(VS_DLY_TONE) * 4.6), sr * 0.45) / sr);
        rvMix = P(VS_REV_MIX); rvFb = 0.7 + P(VS_REV_SIZE) * 0.28; rvDamp = P(VS_REV_DAMP) * 0.4;
        const double wd = P(VS_REV_WIDTH); rvW1 = wd * 0.5 + 0.5; rvW2 = (1.0 - wd) * 0.5;
        fxActive = choMix > 1e-4 || phaMix > 1e-4 || dlyMix > 1e-4 || rvMix > 1e-4;
        fxHold = int(sr * (0.1 + (dlyMix > 1e-4 ? dlyTgt / sr : 0.0)));
    }
    void effects(double &l, double &r) {
        if (choMix > 1e-4) {
            choBuf[0][choPos] = l; choBuf[1][choPos] = r;
            choPh += choInc; if (choPh >= 1.0) choPh -= 1.0;
            double o[2];
            for (int c = 0; c < 2; ++c) {
                const double d = (0.012 + choDepth * 0.006 * (0.5 + 0.5 * std::sin(2.0 * kPi * (choPh + c * 0.25)))) * sr;
                double rp = double(choPos) - d; if (rp < 0.0) rp += choLen;
                const int i0 = int(rp); const double fr = rp - i0; const int i1 = (i0 + 1) % choLen;
                o[c] = choBuf[c][i0] + (choBuf[c][i1] - choBuf[c][i0]) * fr;
            }
            choPos = (choPos + 1) % choLen;
            l += choMix * 0.5 * (o[0] - l); r += choMix * 0.5 * (o[1] - r);
        }
        if (phaMix > 1e-4) {
            for (int c = 0; c < 2; ++c) {
                const double in = c == 0 ? l : r;
                double x = in + phaLast[c] * phaFb;
                const double a = phaA[c];
                for (int s = 0; s < 4; ++s) { const double y = a * x + phaZ[c][s]; phaZ[c][s] = x - a * y; x = y; }
                phaLast[c] = x;
                const double o = in + phaMix * 0.5 * (x - in);
                if (c == 0) l = o; else r = o;
            }
        }
        if (dlyMix > 1e-4) {
            dlyT += (dlyTgt - dlyT) * dlyGlide;
            double rp = double(dlyPos) - dlyT; if (rp < 0.0) rp += dlyLen;
            const int i0 = int(rp); const double fr = rp - i0; const int i1 = (i0 + 1) % dlyLen;
            for (int c = 0; c < 2; ++c) { const double d = dlyBuf[c][i0] + (dlyBuf[c][i1] - dlyBuf[c][i0]) * fr; dlyLp[c] += (d - dlyLp[c]) * dlyLpA; }
            if (dlyPP) { dlyBuf[0][dlyPos] = (l + r) * 0.5 + dlyLp[1] * dlyFb; dlyBuf[1][dlyPos] = dlyLp[0] * dlyFb; }
            else { dlyBuf[0][dlyPos] = l + dlyLp[0] * dlyFb; dlyBuf[1][dlyPos] = r + dlyLp[1] * dlyFb; }
            dlyPos = (dlyPos + 1) % dlyLen;
            l += dlyMix * dlyLp[0]; r += dlyMix * dlyLp[1];
        }
        if (rvMix > 1e-4) {
            const double in = (l + r) * 0.5 * 0.015;
            double o[2];
            for (int c = 0; c < 2; ++c) {
                double acc = 0.0;
                for (int k = 0; k < 8; ++k) {
                    double *b = rvComb[c][k]; int &p = rvCombPos[c][k];
                    const double y = b[p];
                    rvF[c][k] = y * (1.0 - rvDamp) + rvF[c][k] * rvDamp;
                    b[p] = in + rvF[c][k] * rvFb;
                    if (++p >= rvCombLen[c][k]) p = 0;
                    acc += y;
                }
                for (int k = 0; k < 4; ++k) {
                    double *b = rvAp[c][k]; int &p = rvApPos[c][k];
                    const double bo = b[p];
                    b[p] = acc + bo * 0.5;
                    acc = bo - acc;
                    if (++p >= rvApLen[c][k]) p = 0;
                }
                o[c] = acc * 3.0;
            }
            l += rvMix * (o[0] * rvW1 + o[1] * rvW2); r += rvMix * (o[1] * rvW1 + o[0] * rvW2);
        }
    }

    // ---------------------------------------------------------------- control rate
    void controlTick() {
        rvDirty = true;
        computeTargets();
        const double a = smA;
        for (int i = 0; i < VS_PARAM_COUNT; ++i) {
            const double t = mt[i];
            if (kVSParams[i].smooth) sm[i] += (t - sm[i]) * a; else sm[i] = t;
        }
        panGains(P(VS_SUB_PAN), subGl, subGr); panGains(P(VS_RING_PAN), ringGl, ringGr);
        smCut += (std::log2(clampd(mt[VS_FLT_CUTOFF], 20.0, 20000.0)) - smCut) * a;

        const double dtCR = double(kCR) / sr;
        for (int i = 0; i < 5; ++i) extSm[i] += (double(ext[i].load(std::memory_order_relaxed)) - extSm[i]) * a;
        // beat clock: runs at the set tempo; nudged towards the app's beat whenever it sends one (jumps if far off)
        const double bpm = clampd(double(tempo.load(std::memory_order_relaxed)), 20.0, 400.0);
        beat += bpm / 60.0 * dtCR;
        { const uint32_t ser = beatSerial.load(std::memory_order_acquire);
          if (ser != beatSeen) { beatSeen = ser; const double d = hostBeat.load(std::memory_order_relaxed) - beat; if (std::fabs(d) > 0.25) beat += d; else beat += d * 0.1; } }
        seqTick(dtCR * bpm / 60.0);
        arpTick();
        fxControl(bpm, dtCR);
        static const int kRate[3] = {VS_LFO1_RATE, VS_LFO2_RATE, VS_LFO3_RATE}, kSync[3] = {VS_LFO1_SYNC, VS_LFO2_SYNC, VS_LFO3_SYNC}, kDiv[3] = {VS_LFO1_DIV, VS_LFO2_DIV, VS_LFO3_DIV};
        double lfoRate[3]; bool lfoSync[3];
        for (int k = 0; k < 3; ++k) {
            lfoSync[k] = Pi(kSync[k]) == 1;
            const double divB = kVSDivBeats[std::clamp(Pi(kDiv[k]), 0, int(sizeof kVSDivBeats / sizeof kVSDivBeats[0]) - 1)];
            lfoRate[k] = lfoSync[k] ? bpm / 60.0 / divB : P(kRate[k]);
            glPh[k] = lfoSync[k] ? fractd(beat / divB) : fractd(glPh[k] + lfoRate[k] * dtCR);
        }
        vibPh = fractd(vibPh + 5.5 * dtCR);
        pwmPh = fractd(pwmPh + P(VS_PWM_RATE) * dtCR);
        const double vib = std::sin(2.0 * kPi * vibPh) * wheel * P(VS_WHEEL_VIB) * 0.6;
        const double pwmL = 1.0 - 4.0 * std::fabs(pwmPh - 0.5);
        const double bendSt = bend * Pi(VS_BEND_RANGE);
        const int nU = std::clamp(Pi(VS_UNI_VOICES), 1, kMaxUni);
        const int menvDest = Pi(VS_MENV_DEST); const double menvAmt = P(VS_MENV_AMT);
        const int ftype = Pi(VS_FLT_TYPE);
        const bool os = Pi(VS_FLT_OS) == 1 && (ftype == 9 || ftype == 11);
        const double srF = os ? sr * 2.0 : sr;
        const double res = P(VS_FLT_RES);
        const double gt = P(VS_GLIDE_TIME);
        const double glideA = gt > 0.0005 ? 1.0 - std::exp(-double(kCR) / (gt * 0.4 * sr)) : 1.0;
        const int n = voiceCount();
        int act = 0;

        for (int vi = 0; vi < kMaxVoices; ++vi) {
            Voice &w = v[vi];
            if (vi >= n && w.gate) release(w);
            if (!w.active && !w.pending) continue;
            ++act;
            w.ae.loop = false; w.fe.loop = false; w.me.loop = Pi(VS_MENV_LOOP) == 1;
            w.ae.setup(P(VS_AENV_A), P(VS_AENV_D), P(VS_AENV_S), P(VS_AENV_R), P(VS_AENV_CURVE), sr);
            w.fe.setup(P(VS_FENV_A), P(VS_FENV_D), P(VS_FENV_S), P(VS_FENV_R), P(VS_FENV_CURVE), sr);
            w.me.setup(P(VS_MENV_A), P(VS_MENV_D), P(VS_MENV_S), P(VS_MENV_R), P(VS_MENV_CURVE), sr);
            w.curNote += (w.tgtNote - w.curNote) * glideA;
            modulate(w, lfoRate, lfoSync, dtCR);
            const double *dm = w.dm;
            const double me = w.me.level * menvAmt;
            double pitch = w.curNote + bendSt + vib + dm[VSM_D_PITCH] * 24.0 + dm[VSM_D_FINE_TUNE];
            if (menvDest == 1) pitch += me * 24.0;
            const double p1 = pitch + Pi(VS_O1_OCT) * 12 + Pi(VS_O1_SEMI) + P(VS_O1_FINE) / 100.0 + dm[VSM_D_OSC_1_PITCH] * 24.0;
            double p2 = pitch + Pi(VS_O2_OCT) * 12 + Pi(VS_O2_SEMI) + P(VS_O2_FINE) / 100.0 + dm[VSM_D_OSC_2_PITCH] * 24.0 + dm[VSM_D_SYNC_SWEEP] * 36.0;
            if (menvDest == 2) p2 += me * 24.0;
            if (menvDest == 9) p2 += me * 36.0;
            const double detV = clampd(P(VS_UNI_DETUNE) + dm[VSM_D_UNISON_DETUNE], 0.0, 1.0) * 0.5;
            for (int u = 0; u < nU; ++u) {
                const double off = nU == 1 ? 0.0 : (double(u) / (nU - 1) * 2.0 - 1.0) * detV;
                w.inc1[u] = std::min(mtof(p1 + off) / sr, 0.45);
                w.inc2[u] = std::min(mtof(p2 - off * 0.7) / sr, 0.45);
            }
            w.subInc = w.inc1[0] / (Pi(VS_SUB_OCT) == 1 ? 4.0 : 2.0);
            if (nU > 1) w.subInc = std::min(mtof(p1) / sr, 0.45) / (Pi(VS_SUB_OCT) == 1 ? 4.0 : 2.0);
            const double pwMod = (menvDest == 7 ? me * 0.45 : 0.0) + dm[VSM_D_PULSE_WIDTH] * 0.45;
            w.pw1 = clampd(P(VS_O1_PW) + P(VS_O1_PWM) * 0.45 * pwmL + pwMod, 0.02, 0.98);
            w.pw2 = clampd(P(VS_O2_PW) + P(VS_O2_PWM) * 0.45 * pwmL + pwMod, 0.02, 0.98);
            w.mo1 = clampd(P(VS_O1_MORPH) + (menvDest == 5 ? me : 0.0) + dm[VSM_D_MORPH_1] + dm[VSM_D_MORPH__BOTH_], 0.0, 1.0);
            w.mo2 = clampd(P(VS_O2_MORPH) + (menvDest == 6 ? me : 0.0) + dm[VSM_D_MORPH_2] + dm[VSM_D_MORPH__BOTH_], 0.0, 1.0);
            w.noiseAdd = menvDest == 8 ? me : 0.0;
            w.panAdd = (menvDest == 10 ? me : 0.0) + dm[VSM_D_PAN];
            w.gp[0] = w.g1; w.gp[1] = w.g2; w.gp[2] = w.gSub; w.gp[3] = w.gNoise; w.gp[4] = w.gRing; w.gp[5] = w.gAmp;
            { const double mix = dm[VSM_D_OSC_MIX];   // + leans to Osc 2, − to Osc 1
              w.g1 = clampd(P(VS_O1_LEVEL) + dm[VSM_D_OSC_1_LEVEL], 0.0, 1.0) * clampd(1.0 - mix, 0.0, 1.0);
              w.g2 = clampd(P(VS_O2_LEVEL) + dm[VSM_D_OSC_2_LEVEL], 0.0, 1.0) * clampd(1.0 + mix, 0.0, 1.0); }
            w.gSub = clampd(P(VS_SUB_LEVEL) + dm[VSM_D_SUB_LEVEL], 0.0, 1.0);
            w.gNoise = clampd(P(VS_NOISE_LEVEL) + dm[VSM_D_NOISE_LEVEL], 0.0, 1.0);
            w.gRing = clampd(P(VS_RING_LEVEL) + dm[VSM_D_RING_MOD], 0.0, 1.0);
            w.gAmp = clampd(1.0 + dm[VSM_D_AMP_LEVEL], 0.0, 2.0);
            w.fDrv = clampd(P(VS_FLT_DRIVE) + dm[VSM_D_FILTER_DRIVE], 0.0, 1.0);
            w.uSpread = clampd(P(VS_UNI_SPREAD) + dm[VSM_D_STEREO_WIDTH], 0.0, 1.0);
            panCache(w);
            w.dInc = clampd(mtof(w.curNote) * 8.0, 200.0, sr * 0.5) / sr;

            // filter cutoff (log2 Hz): base + key tracking + filter envelope + velocity + mod envelope
            double lc = smCut + P(VS_FLT_KEY) * (w.curNote - 60.0) / 12.0 + w.fe.level * P(VS_FLT_ENV) * 8.0
                      + P(VS_FLT_VEL) * (w.vel - 1.0) * 4.0 + (menvDest == 3 ? me * 8.0 : 0.0) + dm[VSM_D_CUTOFF] * 8.0;
            const double r = clampd(res + (menvDest == 4 ? me : 0.0) + dm[VSM_D_RESONANCE], 0.0, 1.0);
            const double sp = clampd(P(VS_FLT_SPREAD) + dm[VSM_D_FILTER_STEREO], 0.0, 1.0) * 0.5;
            w.cutHz = std::exp2(clampd(lc, 4.0, std::log2(sr * 0.45)));
            for (int c = 0; c < 2; ++c) {
                const double fc = std::exp2(clampd(lc + (c == 0 ? -sp : sp), 4.0, std::log2(sr * 0.45)));
                if (ftype == 8) {
                    w.fcomb[c] = clampd(sr / fc, 2.0, double(combLen - 3));
                } else if (ftype == 9 || ftype == 11) {
                    // acid: the bass-cut in its feedback loop lifts the resonant peak ~1.75× above the pole frequency — scale it back
                    w.fg[c] = std::min(1.0 - std::exp(-2.0 * kPi * fc * (ftype == 11 ? 0.57 : 1.0) / srF), 0.99);
                    // Feedback that just self-oscillates at full resonance. The loop's one-sample delay raises the gain
                    // needed as the cutoff rises (fitted: ladder 4/(1-g)^1.13, acid 8/(1-g)^1.6); ×1.06 so it rings from ~94%.
                    w.fkl[c] = ftype == 9 ? r * 1.06 * 4.0 / std::pow(1.0 - w.fg[c], 1.13) : r * 1.08 * 8.0 / std::pow(1.0 - w.fg[c], 1.6);
                } else {
                    const double g = std::tan(kPi * std::min(fc, sr * 0.45) / sr);
                    w.fg[c] = g;
                }
            }
            w.fk = r;
        }
        activeVoices.store(act, std::memory_order_relaxed);
        publishTelemetry(act);
    }
    // The newest sounding voice speaks for the synth (its LFOs, note, cutoff); envelopes take the loudest.
    void publishTelemetry(int act) {
        const Voice *nv = nullptr; double aMax = 0, fMax = 0, mMax = 0; bool gate = false;
        for (const auto &w : v) {
            if (!w.active) continue;
            if (!nv || w.age > nv->age) nv = &w;
            aMax = std::max(aMax, w.ae.level); fMax = std::max(fMax, w.fe.level); mMax = std::max(mMax, w.me.level); gate = gate || w.gate;
        }
        // output level: RMS of the last block, smoothed (~50 ms release)
        const double rmsB = std::sqrt(blockSq / kCR); blockSq = 0.0;
        outEnv += (rmsB - outEnv) * (rmsB > outEnv ? 0.5 : 0.006);
        static const int kPol[3] = {VS_LFO1_POL, VS_LFO2_POL, VS_LFO3_POL};
        float t[VS_TEL_COUNT] = {};
        t[VS_TEL_AENV] = float(aMax); t[VS_TEL_FENV] = float(fMax); t[VS_TEL_MENV] = float(mMax);
        for (int k = 0; k < 3; ++k) t[VS_TEL_LFO1 + k] = nv ? float(Pi(kPol[k]) == 1 ? nv->lout[k] : nv->lout[k] * 0.5 + 0.5) : 0.f;
        if (nv) {
            t[VS_TEL_NOTE] = float(clampd((nv->curNote - 24.0) / 72.0, 0.0, 1.0));
            t[VS_TEL_VEL] = float(nv->vel);
            t[VS_TEL_CUTOFF] = float(clampd((std::log2(std::max(20.0, nv->cutHz)) - 4.321928) / (14.287712 - 4.321928), 0.0, 1.0));
            t[VS_TEL_RES] = float(nv->fk);
            t[VS_TEL_MORPH] = float(nv->mo1);
        }
        t[VS_TEL_GATE] = gate ? 1.f : 0.f;
        t[VS_TEL_NOTE_ONS] = float(noteOns & 0xFFFFFF); t[VS_TEL_NOTE_OFFS] = float(noteOffs & 0xFFFFFF);
        t[VS_TEL_LEVEL] = float(clampd(outEnv * 3.0, 0.0, 1.0));
        t[VS_TEL_VOICES] = float(act) / float(kMaxVoices);
        for (int i = 0; i < VS_TEL_COUNT; ++i) tel[i].store(t[i], std::memory_order_relaxed);
    }

    // ---------------------------------------------------------------- modulation (control rate, per voice)
    static double lfoWave(int wave, double p, const Voice &w, int k) {
        switch (wave) {
        case 0: return std::sin(2.0 * kPi * p);
        case 1: return p < 0.25 ? 4.0 * p : (p < 0.75 ? 2.0 - 4.0 * p : 4.0 * p - 4.0);
        case 2: return 2.0 * p - 1.0;
        case 3: return 1.0 - 2.0 * p;
        case 4: return p < 0.5 ? 1.0 : -1.0;
        case 5: return p < 0.25 ? 1.0 : -1.0;
        case 6: case 8: return w.lhold[k];
        case 7: { const double f = fractd(w.lph[k]); const double sm = f * f * (3.0 - 2.0 * f); return w.lprev[k] + (w.ltgt[k] - w.lprev[k]) * sm; }
        default: { const double f = fractd(w.lph[k]); const double sm = f * f * (3.0 - 2.0 * f); return (w.lprev[k] + (w.lchaos[k] * 2.0 - 1.0 - w.lprev[k]) * sm); }
        }
    }
    static double curveOf(int c, double x) {
        const double a = std::fabs(x), sg = x < 0 ? -1.0 : 1.0;
        switch (c) { case 1: return x * a; case 2: return sg * std::sqrt(a); case 3: return sg * a * a * (3.0 - 2.0 * a); default: return x; }
    }
    void modulate(Voice &w, const double *lfoRate, const bool *lfoSync, double dtCR) {
        static const int kWave[3] = {VS_LFO1_WAVE, VS_LFO2_WAVE, VS_LFO3_WAVE}, kPhase[3] = {VS_LFO1_PHASE, VS_LFO2_PHASE, VS_LFO3_PHASE},
            kFade[3] = {VS_LFO1_FADE, VS_LFO2_FADE, VS_LFO3_FADE}, kRetrig[3] = {VS_LFO1_RETRIG, VS_LFO2_RETRIG, VS_LFO3_RETRIG},
            kPol[3] = {VS_LFO1_POL, VS_LFO2_POL, VS_LFO3_POL}, kDst[3] = {VS_LFO1_DST, VS_LFO2_DST, VS_LFO3_DST}, kAmt[3] = {VS_LFO1_AMT, VS_LFO2_AMT, VS_LFO3_AMT};
        static const int kRateDest[3] = {VSM_D_LFO_1_RATE, VSM_D_LFO_2_RATE, VSM_D_LFO_3_RATE};
        // 1 · LFOs. Free running + tempo sync: locked to the shared beat. Otherwise each voice runs its own cycle (rate modulation applies).
        for (int k = 0; k < 3; ++k) {
            const int wave = Pi(kWave[k]);
            const bool locked = lfoSync[k] && Pi(kRetrig[k]) == 0;
            const double before = w.lph[k];
            if (locked) { const double g = glPh[k]; w.lph[k] = std::floor(before) + g + (g < fractd(before) - 0.5 ? 1.0 : 0.0); }
            else w.lph[k] += lfoRate[k] * std::exp2(clampd(w.dm[kRateDest[k]], -1.0, 1.0) * 3.0) * w.lmul[k] * dtCR;
            if (std::floor(w.lph[k]) != std::floor(before)) {     // a new cycle: new random values
                w.lhold[k] = rnd(w.lrng);
                w.lprev[k] = wave == 9 ? w.lprev[k] + (w.lchaos[k] * 2.0 - 1.0 - w.lprev[k]) : w.ltgt[k];
                w.ltgt[k] = rnd(w.lrng);
                w.lchaos[k] = 3.95 * w.lchaos[k] * (1.0 - w.lchaos[k]); if (!(w.lchaos[k] > 0.001 && w.lchaos[k] < 0.999)) w.lchaos[k] = 0.37;
                w.lmul[k] = wave == 8 ? 0.4 + 1.2 * (rnd(w.lrng) * 0.5 + 0.5) : 1.0;
                if (w.lph[k] > 1e6) w.lph[k] = fractd(w.lph[k]);
            }
            double val = lfoWave(wave, fractd(w.lph[k] + P(kPhase[k])), w, k);
            const double fade = P(kFade[k]);
            if (fade > 0.0005) val *= std::min(1.0, w.lt / fade);
            w.lout[k] = Pi(kPol[k]) == 1 ? val * 0.5 + 0.5 : val;
        }
        w.lt += dtCR;
        // 2 · sources
        double src[VSM_SOURCE_COUNT];
        src[VSM_S_OFF] = 0.0; src[VSM_S_LFO_1] = w.lout[0]; src[VSM_S_LFO_2] = w.lout[1]; src[VSM_S_LFO_3] = w.lout[2];
        src[VSM_S_AMP_ENV] = w.ae.level; src[VSM_S_FILTER_ENV] = w.fe.level; src[VSM_S_MOD_ENV] = w.me.level;
        src[VSM_S_VELOCITY] = w.vel; src[VSM_S_NOTE] = (w.curNote - 60.0) / 60.0; src[VSM_S_AFTERTOUCH] = std::max(chanAT, w.at);
        src[VSM_S_MOD_WHEEL] = wheel; src[VSM_S_PITCH_BEND] = bend;
        src[VSM_S_MACRO_1] = P(VS_MAC1_VAL); src[VSM_S_MACRO_2] = P(VS_MAC2_VAL); src[VSM_S_MACRO_3] = P(VS_MAC3_VAL); src[VSM_S_MACRO_4] = P(VS_MAC4_VAL);
        src[VSM_S_XY_X] = P(VS_XY_X); src[VSM_S_XY_Y] = P(VS_XY_Y); src[VSM_S_RANDOM_PER_NOTE] = w.rndNote;
        src[VSM_S_CC_2_BREATH] = cc2; src[VSM_S_CC_11_EXPRESSION] = cc11; src[VSM_S_CC_74] = cc74;
        src[VSM_S_AUDIO_LEVEL] = extSm[0]; src[VSM_S_BASS] = extSm[1]; src[VSM_S_MID] = extSm[2]; src[VSM_S_HIGH] = extSm[3]; src[VSM_S_TRANSIENT] = extSm[4];
        // 3 · routes → destination sums
        double tg[VSM_DEST_COUNT] = {};
        auto route = [&](int d, double amt, double v) { if (d > 0 && d < VSM_DEST_COUNT) tg[d] += amt * v; };
        for (int k = 0; k < 3; ++k) route(Pi(kDst[k]), P(kAmt[k]), w.lout[k]);
        for (int i = 0; i < 8; ++i) {
            const int sI = Pi(VS_MM1_SRC + i * 4), dI = Pi(VS_MM1_DST + i * 4);
            if (sI > 0 && sI < VSM_SOURCE_COUNT && dI > 0) route(dI, P(VS_MM1_AMT + i * 4), curveOf(Pi(VS_MM1_CURVE + i * 4), src[sI]));
        }
        route(Pi(VS_XY_XDST), P(VS_XY_XAMT), P(VS_XY_X) * 2.0 - 1.0);    // the pad's centre is "no change"
        route(Pi(VS_XY_YDST), P(VS_XY_YAMT), P(VS_XY_Y) * 2.0 - 1.0);
        for (int m = 0; m < 4; ++m) {
            const double mv = P(VS_MAC1_VAL + m * 7);
            if (mv > 0.0) for (int j = 0; j < 3; ++j) route(Pi(VS_MAC1_D1 + m * 7 + j * 2), P(VS_MAC1_A1 + m * 7 + j * 2), mv);
        }
        // 4 · ~1 ms smoothing so stepped shapes and jumps never click
        for (int d = 0; d < VSM_DEST_COUNT; ++d) w.dm[d] += (tg[d] - w.dm[d]) * 0.35;
    }

    // One TPT state-variable filter stage. Returns lp/bp/hp through refs.
    static inline void svf(double x, double &ic1, double &ic2, double g, double k, double &lp, double &bp, double &hp) {
        const double a1 = 1.0 / (1.0 + g * (g + k)), a2 = g * a1, a3 = g * a2;
        const double v3 = x - ic2, v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3;
        ic1 = 2.0 * v1 - ic1; ic2 = 2.0 * v2 - ic2;
        lp = v2; bp = v1; hp = x - k * v1 - v2;
    }

    double filter(Voice &w, int c, double x, int type, double sat, bool os, double semMorph) {
        double *s = w.st[c];
        const double r = w.fk, g = w.fg[c];
        double lp, bp, hp, y = 0.0;
        const double kq = 2.0 - 1.96 * r;    // resonant stage damping (2 = none, 0.04 = near self-oscillation)
        switch (type) {
        case 0: svf(x, s[0], s[1], g, kq, lp, bp, hp); y = lp; break;
        case 1: svf(x, s[0], s[1], g, 1.8478, lp, bp, hp); svf(lp, s[2], s[3], g, 0.7654 * (1.0 - r) + 0.03 * r, lp, bp, hp); y = lp; break;
        case 2: svf(x, s[0], s[1], g, 1.9319, lp, bp, hp); svf(lp, s[2], s[3], g, 1.4142, lp, bp, hp); svf(lp, s[4], s[5], g, 0.5176 * (1.0 - r) + 0.03 * r, lp, bp, hp); y = lp; break;
        case 3: svf(x, s[0], s[1], g, kq, lp, bp, hp); y = hp; break;
        case 4: svf(x, s[0], s[1], g, 1.8478, lp, bp, hp); svf(hp, s[2], s[3], g, 0.7654 * (1.0 - r) + 0.03 * r, lp, bp, hp); y = hp; break;
        case 5: svf(x, s[0], s[1], g, kq, lp, bp, hp); y = bp * kq; break;
        case 6: { const double k2 = std::max(0.08, 1.4 - 1.3 * r); svf(x, s[0], s[1], g, k2, lp, bp, hp); const double b1 = bp * k2; svf(b1, s[2], s[3], g, k2, lp, bp, hp); y = bp * k2 * 1.2; break; }
        case 7: svf(x, s[0], s[1], g, std::max(0.1, 2.0 - 1.9 * r), lp, bp, hp); y = x - std::max(0.1, 2.0 - 1.9 * r) * bp; break;
        case 8: {   // comb: tuned feedback delay with a damped loop
            double *buf = w.comb[c];
            const double d = w.fcomb[c];
            double rp = double(w.combPos) - d; while (rp < 0) rp += combLen;
            const int i0 = int(rp); const double fr = rp - i0; const int i1 = (i0 + 1) % combLen;
            const double del = buf[i0] + (buf[i1] - buf[i0]) * fr;
            w.combDamp[c] += (del - w.combDamp[c]) * 0.7;
            const double fb = r * 0.985;
            const double out = x + fb * w.combDamp[c];
            buf[w.combPos] = ftanh(out);
            y = out * (1.0 - fb * 0.5);
            break;
        }
        case 9: case 11: {  // ladder (4-pole) / acid (3-pole, bass-cut feedback, hotter) — tanh in the loop
            const double k = w.fkl[c];
            const double comp = 1.0 + k * (type == 9 ? 0.5 : 0.6);   // passband make-up in proportion to the feedback
            const double drive = 1.0 + sat * 1.5;
            const int steps = os ? 2 : 1;
            double acc = 0.0;
            for (int i = 0; i < steps; ++i) {
                if (type == 9) {
                    const double u = ftanh((x * comp - k * s[3]) * drive) / drive;
                    s[0] += g * (u - s[0]); s[1] += g * (s[0] - s[1]); s[2] += g * (s[1] - s[2]); s[3] += g * (s[2] - s[3]);
                    acc += s[3];
                } else {
                    s[6] += (s[2] - s[6]) * 0.012;                     // feedback high-pass (bass loss, the 'acid' squelch)
                    const double u = ftanh((x * comp - k * (s[2] - s[6])) * drive) / drive;
                    s[0] += g * (u - s[0]); s[1] += g * 0.92 * (ftanh(s[0]) - s[1]); s[2] += g * (s[1] - s[2]);
                    acc += s[2] * 1.25;
                }
            }
            y = acc / steps;
            break;
        }
        case 10: {  // SEM-style: 12 dB SVF, continuous LP → notch → HP, soft-limited resonance
            svf(x, s[0], s[1], g, kq, lp, bp, hp);
            s[0] = s[0] / (1.0 + sat * 0.15 * s[0] * s[0]);
            y = lp * (1.0 - semMorph) + hp * semMorph;
            break;
        }
        default: y = x;
        }
        if (!(std::fabs(y) < 60.0)) { std::memset(w.st[c], 0, sizeof w.st[c]); w.combDamp[c] = 0.0; y = 0.0; }   // never blow up
        return y;
    }

    // ---------------------------------------------------------------- render
    // ---------------------------------------------------------------- master clock + transport (root, per block)
    void masterBlock(uint32_t frames) {
        const double bpm = clampd(double(tempo.load(std::memory_order_relaxed)), 20.0, 400.0);
        { const uint32_t ser = beatSerial.load(std::memory_order_acquire);
          if (ser != mSeen) { mSeen = ser; const double d = hostBeat.load(std::memory_order_relaxed) - mBeat; if (std::fabs(d) > 0.25) mBeat += d; else mBeat += d * 0.1; } }
        blockBeat = mBeat;
        mBeat += bpm / 60.0 * double(frames) / sr;
        const int req = tReq.exchange(-1, std::memory_order_acq_rel);
        if (req == 1 && !tRun) {
            const double fl = std::floor(blockBeat);
            tStart = blockBeat - fl < 0.05 ? fl : fl + 1.0;                 // start on the beat (or right now, if just past it)
            tRun = 1; ++tEpoch;
            drums.forceStart = tStart; drums.playReq.store(1, std::memory_order_release);
        } else if (req == 0) { tRun = 0; drums.forceStart = -1.0; drums.playReq.store(0, std::memory_order_release); }
        // every clock in the engine reads this block's beat: synths 1–3 (sequences, arpeggiators, synced LFOs) and the drums
        syncClock(this);
        for (auto *k : kid) if (k) syncClock(k);
        drums.beat = blockBeat; drums.beatSeen = drums.beatSerial.load(std::memory_order_acquire);
    }
    void syncClock(VSSynth *x) { x->beat = blockBeat; x->beatSeen = x->beatSerial.load(std::memory_order_acquire); }

    void render(float *L, float *R, uint32_t frames) {
        if (!root) masterBlock(frames);
        renderSelf(L, R, frames);
        if (root || !kid[0]) return;
        // synths 2 and 3 (they always render: a switched-off synth only empties its queues)
        bool any = false;
        const uint32_t cap = uint32_t(kidL.size());
        for (auto *k : kid) {
            if (!k) continue;
            const bool on = k->enabledFlag.load(std::memory_order_relaxed) || k->wasEnabled;
            for (uint32_t d = 0; d < frames; d += cap) {
                const uint32_t n = std::min(cap, frames - d);
                k->renderSelf(kidL.data(), kidR.data(), n);
                if (on) { for (uint32_t f = 0; f < n; ++f) { L[d + f] += kidL[f]; R[d + f] += kidR[f]; } any = true; }
            }
        }
        if (any) {   // three synths and the drums together: a soft ceiling so the sum can't clip
            float pk = peak.load(std::memory_order_relaxed);
            for (uint32_t f = 0; f < frames; ++f) {
                float *c[2] = {&L[f], &R[f]};
                for (float *x : c) { const float a = std::fabs(*x); if (a > 0.9f) *x = (*x < 0 ? -1.f : 1.f) * (0.9f + 0.1f * std::tanh((a - 0.9f) / 0.1f)); pk = std::max(pk, std::fabs(*x)); }
            }
            peak.store(pk, std::memory_order_relaxed);
        }
    }

    // ---------------------------------------------------------------- the note sequencer [RT]
    int sqPatBars(int p) const { return sq ? std::clamp(sq->bars[p], 1, 4) : 1; }
    double sqLen() const { return 4.0 * sqPatBars(sqCur); }
    int sqFirstAfter(double pos) const {   // index of the first note of the current pattern that starts after `pos`
        if (!sq) return 0;
        const int n = sq->n[sqCur]; int i = 0;
        while (i < n && double(sq->notes[sqCur][i].start) <= pos) ++i;
        return i;
    }
    void sqApplyFx(int p) {
        const bool has = sq && p >= 0 && sq->hasFx[p];
        for (int k = 0; k < VSQ_FX; ++k) {
            const VSParamInfo &pi = kVSParams[VS_CHO_MIX + k];
            if (has) { fxOvr[k].store(1, std::memory_order_relaxed); target[VS_CHO_MIX + k].store(std::clamp(sq->fx[p][k], pi.min, pi.max), std::memory_order_relaxed); }
            else if (fxOvr[k].load(std::memory_order_relaxed)) { fxOvr[k].store(0, std::memory_order_relaxed); target[VS_CHO_MIX + k].store(fxUser[k].load(std::memory_order_relaxed), std::memory_order_relaxed); }
        }
    }
    void sqReleaseAll() { for (int i = 0; i < sqOffN; ++i) keyOff(sqOff[i].note); sqOffN = 0; }
    void sqAdvance() {
        if (!sq) return;
        if (sq->chainOn && sq->chainN > 0) { sqChainPos = (sqChainPos + 1) % sq->chainN; sqCur = std::clamp(sq->chain[sqChainPos], 0, VSQ_PATTERNS - 1); }
        else sqCur = std::clamp(sq->sel, 0, VSQ_PATTERNS - 1);
    }
    void sqStart(const VSSynth *R) {
        sqEpoch = R->tEpoch; sqPlaying = true; sqReleaseAll();
        sqChainPos = 0;
        sqCur = std::clamp(sq->chainOn && sq->chainN > 0 ? sq->chain[0] : sq->sel, 0, VSQ_PATTERNS - 1);
        sqPatStart = R->tStart;
        int g = 0;
        while (beat >= sqPatStart + sqLen() && g++ < 4096) { sqPatStart += sqLen(); sqAdvance(); }   // joining a song already playing
        const double pos = beat - sqPatStart;
        sqNext = beat - R->tStart < 0.05 ? 0 : sqFirstAfter(pos);
        sqLastPos = pos;
        sqApplyFx(sqCur);
    }
    void sqStop() { sqReleaseAll(); sqPlaying = false; sqApplyFx(-1); for (auto &a : recAt) a = -1.0; }
    void sqNoteOn(const VSQNote &e) {
        if (sqOffN == 64) { keyOff(sqOff[0].note); sqOff[0] = sqOff[--sqOffN]; }   // full: the oldest note ends now
        keyOn(e.note & 127, std::max(1, int(e.vel)) / 127.0);
        sqOff[sqOffN++] = SqOff{sqPatStart + double(e.start) + std::max(0.01, double(e.len)), e.note & 127};
    }
    void seqTick(double tickBeats) {
        if (!sqRetired.load(std::memory_order_acquire)) {
            if (VSQBank *nb = sqPending.exchange(nullptr, std::memory_order_acq_rel)) {
                if (sq) sqRetired.store(sq, std::memory_order_release);
                sq = nb;
                sqCur = std::clamp(sqCur, 0, VSQ_PATTERNS - 1);
                if (sqPlaying) { sqNext = sqFirstAfter(sqLastPos); sqApplyFx(sqCur); }
            }
        }
        const VSSynth *R = root ? root : this;
        const bool run = R->tRun && sqOn.load(std::memory_order_relaxed) && sq;
        if (!run) {
            if (sqPlaying) sqStop();
            sqTel[0].store(0.f, std::memory_order_relaxed); sqTel[2].store(-1.f, std::memory_order_relaxed);
            return;
        }
        if (beat < R->tStart) { sqTel[0].store(0.5f, std::memory_order_relaxed); return; }   // waiting for the first beat
        if (!sqPlaying || sqEpoch != R->tEpoch || beat < sqPatStart - 0.5) sqStart(R);
        int g = 0;
        while (beat >= sqPatStart + sqLen() && g++ < 4096) {
            const bool jump = beat >= sqPatStart + 2.0 * sqLen();
            sqPatStart += sqLen(); sqAdvance(); sqApplyFx(sqCur);
            sqNext = jump ? sqFirstAfter(beat - sqPatStart) : 0;   // a jump (this synth was off) skips the notes it missed
        }
        const double pos = beat - sqPatStart;
        const VSQNote *N = sq->notes[sqCur];
        const int n = sq->n[sqCur];
        while (sqNext < n && double(N[sqNext].start) <= pos) {
            if (double(N[sqNext].start) > pos - std::max(tickBeats * 4.0, 0.06) - 1e-9) sqNoteOn(N[sqNext]);   // (a note far in the past is skipped, not played late; one just past — a start "on the beat" a moment late — still plays)
            ++sqNext;
        }
        sqLastPos = pos;
        for (int i = 0; i < sqOffN;) { if (beat >= sqOff[i].at) { keyOff(sqOff[i].note); sqOff[i] = sqOff[--sqOffN]; } else ++i; }
        sqTel[0].store(1.f, std::memory_order_relaxed); sqTel[1].store(float(sqCur), std::memory_order_relaxed);
        sqTel[2].store(float(pos), std::memory_order_relaxed); sqTel[3].store(float(sqLen()), std::memory_order_relaxed);
    }
    void recNote(int note, int vel, bool on) {
        if (!sqRec.load(std::memory_order_relaxed) || !sqPlaying) return;
        if (on) { recAt[note] = beat; recPS[note] = sqPatStart; recPat[note] = sqCur; recVel[note] = vel; return; }
        if (recAt[note] < 0.0) return;
        const uint32_t h = sqRecHead.load(std::memory_order_relaxed);
        if (h - sqRecTail.load(std::memory_order_acquire) < 128) {
            SqRec &q = sqRecQ[h % 128];
            q.pat.store(recPat[note], std::memory_order_relaxed); q.note.store(note, std::memory_order_relaxed); q.vel.store(recVel[note], std::memory_order_relaxed);
            q.start.store(float(recAt[note] - recPS[note]), std::memory_order_relaxed); q.len.store(float(std::max(0.01, beat - recAt[note])), std::memory_order_relaxed);
            sqRecHead.store(h + 1, std::memory_order_release);
        }
        recAt[note] = -1.0;
    }

    void renderSelf(float *L, float *R, uint32_t frames) {
        const bool en = enabledFlag.load(std::memory_order_relaxed) != 0;
        if (en != wasEnabled) { if (!en) { allOff(true); dcX[0] = dcX[1] = dcY[0] = dcY[1] = 0.0; silent = 1 << 30; } wasEnabled = en; }
        drainQueue();
        if (!en) { std::fill(L, L + frames, 0.f); std::fill(R, R + frames, 0.f); activeVoices.store(0, std::memory_order_relaxed);
            if (drums.enabledFlag.load(std::memory_order_relaxed)) { drums.render(L, R, frames); float pk = peak.load(std::memory_order_relaxed); for (uint32_t f = 0; f < frames; ++f) pk = std::max(pk, std::max(std::fabs(L[f]), std::fabs(R[f]))); peak.store(pk, std::memory_order_relaxed); }
            else drums.render(L, R, frames);   // (handles switching off)
            return; }
        float pk = peak.load(std::memory_order_relaxed);
        for (uint32_t f = 0; f < frames; ++f) {
            if (crCount == 0) controlTick();
            crCount = (crCount + 1) % kCR;
            bool any = false;
            for (const auto &w : v) if (w.active || w.pending) { any = true; break; }
            if (!any) {
                if (silent > int(sr * 0.25) && (!fxActive || fxQuiet > fxHold)) { L[f] = 0.f; R[f] = 0.f; continue; }
                ++silent;
            } else silent = 0;
            double sl = 0.0, sr2 = 0.0;
            renderVoices(sl, sr2);
            double out[2] = {sl * P(VS_MIX_LEVEL), sr2 * P(VS_MIX_LEVEL)};
            if (fxActive) {
                effects(out[0], out[1]);
                if (std::fabs(out[0]) < 1e-5 && std::fabs(out[1]) < 1e-5) ++fxQuiet; else fxQuiet = 0;   // effect tails ring on after the notes
            }
            for (int c = 0; c < 2; ++c) {
                const double y = out[c] - dcX[c] + 0.9995 * dcY[c]; dcX[c] = out[c]; dcY[c] = y;   // DC blocker
                const double a = std::fabs(y);
                out[c] = a <= 0.8 ? y : (y < 0 ? -1.0 : 1.0) * (0.8 + 0.2 * ftanh((a - 0.8) / 0.2));   // soft limiter
            }
            L[f] = float(out[0]); R[f] = float(out[1]);
            blockSq += 0.5 * (out[0] * out[0] + out[1] * out[1]);
            pk = std::max(pk, float(std::max(std::fabs(out[0]), std::fabs(out[1]))));
        }
        drums.render(L, R, frames);
        if (drums.enabledFlag.load(std::memory_order_relaxed)) for (uint32_t f = 0; f < frames; ++f) pk = std::max(pk, std::max(std::fabs(L[f]), std::fabs(R[f])));
        peak.store(pk, std::memory_order_relaxed);
    }

    static inline void panGains(double p, double &l, double &r) { const double a = (clampd(p, -1.0, 1.0) + 1.0) * kPi * 0.25; l = std::cos(a); r = std::sin(a); }

    // Per-block constants of renderVoices: their inputs (the smoothed parameters) only change in controlTick(), so they
    // are worked out once per control block instead of every sample (bit-identical).
    bool rvDirty = true;
    struct RvConst { int w1, w2, nU, subW, nType, ftype; bool sync, nBypass, os; double norm, col, width, colA, mixDrive, sat, semM, aVel; } rc{};
    void rvConsts() {
        rc.w1 = Pi(VS_O1_WAVE); rc.w2 = Pi(VS_O2_WAVE);
        rc.sync = Pi(VS_O2_SYNC) == 1;
        rc.nU = std::clamp(Pi(VS_UNI_VOICES), 1, kMaxUni);
        rc.norm = 1.0 / std::sqrt(double(rc.nU));
        rc.subW = Pi(VS_SUB_WAVE); rc.nType = Pi(VS_NOISE_TYPE);
        rc.nBypass = Pi(VS_NOISE_ROUTE) == 1;
        rc.col = P(VS_NOISE_COLOR); rc.width = P(VS_NOISE_WIDTH);
        rc.colA = rc.col < 0 ? std::exp(-2.0 * kPi * 20000.0 * std::exp2(rc.col * 7.0) / sr) : std::exp(-2.0 * kPi * 20.0 * std::exp2(rc.col * 8.0) / sr);
        rc.mixDrive = P(VS_MIX_DRIVE); rc.sat = P(VS_FLT_SAT);
        rc.ftype = Pi(VS_FLT_TYPE);
        rc.os = Pi(VS_FLT_OS) == 1;
        rc.semM = P(VS_FLT_MORPH);
        rc.aVel = P(VS_AENV_VEL);
        rvDirty = false;
    }
    void renderVoices(double &outL, double &outR) {
        const double rampT = double(crCount == 0 ? kCR : crCount) / kCR;   // position inside the control block (1/16 … 1)
        if (rvDirty) rvConsts();
        const int w1 = rc.w1, w2 = rc.w2;
        const bool sync = rc.sync;
        const int nU = rc.nU;
        const double norm = rc.norm;

        const int subW = rc.subW, nType = rc.nType;
        const bool nBypass = rc.nBypass;
        const double col = rc.col, width = rc.width;
        const double colA = rc.colA;
        const double mixDrive = rc.mixDrive, sat = rc.sat;
        const int ftype = rc.ftype;
        const bool os = rc.os;
        const double semM = rc.semM;
        const double aVel = rc.aVel;
        for (auto &w : v) {
            if (!w.active && !w.pending) continue;
            double fadeG = 1.0;
            if (w.pending) {
                if (w.fade > 0) { fadeG = double(w.fade) / kStealFade; --w.fade; }
                if (w.fade <= 0 || !w.active) { w.pending = false; w.active = false; startVoice(w, w.pNote, w.pVel, false); fadeG = 1.0; }
            }
            const double ae = w.ae.tick(); w.fe.tick(); w.me.tick();
            const double l1 = (w.gp[0] + (w.g1 - w.gp[0]) * rampT) * 0.5 * norm, l2 = (w.gp[1] + (w.g2 - w.gp[1]) * rampT) * 0.5 * norm;
            const double subL = (w.gp[2] + (w.gSub - w.gp[2]) * rampT) * 0.5, ringL = (w.gp[4] + (w.gRing - w.gp[4]) * rampT) * 0.5;
            const double nL = (w.gp[3] + (w.gNoise - w.gp[3]) * rampT) * 0.4, fDrive = w.fDrv, gAmp = w.gp[5] + (w.gAmp - w.gp[5]) * rampT;
            double xl = 0.0, xr = 0.0;
            double first1 = 0.0, first2 = 0.0;
            for (int u = 0; u < nU; ++u) {
                const double gl1 = w.pg1l[u], gr1 = w.pg1r[u], gl2 = w.pg2l[u], gr2 = w.pg2r[u];   // cached in panCache()
                const double dt1 = w.inc1[u], dt2 = w.inc2[u];
                const double a1 = blWave(w1, w.ph1[u], dt1, w1 == W_SQUARE ? clampd(0.5 + (w.pw1 - P(VS_O1_PW)), 0.02, 0.98) : w.pw1, w.mo1);
                w.ph1[u] += dt1;
                bool wrapped = false;
                if (w.ph1[u] >= 1.0) { w.ph1[u] -= 1.0; wrapped = true; }
                const double pw2 = w2 == W_SQUARE ? clampd(0.5 + (w.pw2 - P(VS_O2_PW)), 0.02, 0.98) : w.pw2;
                double cur;
                if (sync && wrapped) {
                    const double frac = w.ph1[u] / dt1;                         // samples since the master wrapped (0…1)
                    double pb = w.ph2[u] + dt2 * (1.0 - frac); pb -= std::floor(pb);
                    const double h = naiveWave(w2, 0.0, pw2, w.mo2) - naiveWave(w2, pb, pw2, w.mo2);
                    w.ph2[u] = frac * dt2;
                    cur = naiveWave(w2, w.ph2[u], pw2, w.mo2);
                    w.o2z[u] += h * 0.5 * frac * frac;                          // BLEP before the reset (previous sample)
                    cur -= h * 0.5 * (1.0 - frac) * (1.0 - frac);               // BLEP after the reset
                    w.ph2[u] += dt2; if (w.ph2[u] >= 1.0) w.ph2[u] -= 1.0;
                } else {
                    cur = blWave(w2, w.ph2[u], dt2, pw2, w.mo2);
                    w.ph2[u] += dt2; if (w.ph2[u] >= 1.0) w.ph2[u] -= 1.0;
                }
                const double a2 = w.o2z[u]; w.o2z[u] = cur;                     // osc 2 runs one sample late (room for the sync BLEP)
                if (u == 0) { first1 = a1; first2 = a2; }
                xl += a1 * l1 * gl1 + a2 * l2 * gl2;
                xr += a1 * l1 * gr1 + a2 * l2 * gr2;
            }
            if (subL > 0.0) {
                double s;
                if (subW == 0) s = fsin2pi(w.subPh);
                else if (subW == 1) s = 1.0 - 4.0 * std::fabs(w.subPh - 0.5);
                else s = (w.subPh < 0.5 ? 1.0 : -1.0) + blep(w.subPh, w.subInc) - blep(fractd(w.subPh + 0.5), w.subInc);
                w.subPh += w.subInc; if (w.subPh >= 1.0) w.subPh -= 1.0;
                xl += s * subL * subGl; xr += s * subL * subGr;
            }
            if (ringL > 0.0) { const double rm = first1 * first2 * ringL; xl += rm * ringGl; xr += rm * ringGr; }
            double nl = 0.0, nr = 0.0;
            const double nLev = clampd(nL + w.noiseAdd * 0.4, 0.0, 0.8);
            if (nLev > 0.0) {
                double n1, n2;
                if (nType == 0) { n1 = rnd(w.rng); n2 = rnd(w.rng2); }
                else if (nType == 1) {
                    const double a = rnd(w.rng), b = rnd(w.rng2);
                    w.pk[0] = 0.99765 * w.pk[0] + a * 0.0990460; w.pk[1] = 0.96300 * w.pk[1] + a * 0.2965164; w.pk[2] = 0.57000 * w.pk[2] + a * 1.0526913;
                    w.pk[3] = 0.99765 * w.pk[3] + b * 0.0990460; w.pk[4] = 0.96300 * w.pk[4] + b * 0.2965164; w.pk[5] = 0.57000 * w.pk[5] + b * 1.0526913;
                    n1 = (w.pk[0] + w.pk[1] + w.pk[2] + a * 0.1848) * 0.22; n2 = (w.pk[3] + w.pk[4] + w.pk[5] + b * 0.1848) * 0.22;
                } else if (nType == 2) {
                    w.dPh += w.dInc;
                    if (w.dPh >= 1.0) { w.dPh -= 1.0; w.dHold[0] = double(xorshift(w.rng) & 15u) / 7.5 - 1.0; w.dHold[1] = double(xorshift(w.rng2) & 15u) / 7.5 - 1.0; }
                    n1 = w.dHold[0]; n2 = w.dHold[1];
                } else {
                    static const double mf[6] = {369.6, 547.9, 665.3, 940.9, 972.0, 1440.0};
                    double m = 0.0;
                    for (int i = 0; i < 6; ++i) { w.mPh[i] += mf[i] / sr; if (w.mPh[i] >= 1.0) w.mPh[i] -= 1.0; m += w.mPh[i] < 0.5 ? 1.0 : -1.0; }
                    n1 = n2 = m / 6.0;
                }
                n2 = n1 + (n2 - n1) * width;
                if (col < -0.001) { w.nc[0] = n1 + (w.nc[0] - n1) * colA; w.nc[1] = n2 + (w.nc[1] - n2) * colA; n1 = w.nc[0]; n2 = w.nc[1]; }
                else if (col > 0.001) { w.nc[0] = n1 + (w.nc[0] - n1) * colA; w.nc[1] = n2 + (w.nc[1] - n2) * colA; n1 -= w.nc[0]; n2 -= w.nc[1]; }
                nl = n1 * nLev; nr = n2 * nLev;
                if (!nBypass) { xl += nl; xr += nr; nl = nr = 0.0; }
            }
            if (mixDrive > 0.0) { const double g = 1.0 + mixDrive * 5.0, nrm = 1.0 / (1.0 + mixDrive * 1.2); xl = ftanh(xl * g) * nrm; xr = ftanh(xr * g) * nrm; }
            if (fDrive > 0.0) { const double g = 1.0 + fDrive * 7.0, nrm = 1.0 / (1.0 + fDrive * 1.6); xl = ftanh(xl * g) * nrm; xr = ftanh(xr * g) * nrm; }
            double yl = filter(w, 0, xl, ftype, sat, os, semM);
            double yr = filter(w, 1, xr, ftype, sat, os, semM);
            if (ftype == 8) w.combPos = (w.combPos + 1) % combLen;      // both channels wrote this sample: advance the comb line
            if (sat > 0.0 && ftype != 9 && ftype != 11) { yl += sat * (ftanh(yl * 1.6) / 1.6 - yl); yr += sat * (ftanh(yr * 1.6) / 1.6 - yr); }
            yl += nl; yr += nr;
            const double amp = ae * (1.0 - aVel * (1.0 - w.velAmp)) * kVoiceGain * fadeG * gAmp;
            outL += yl * amp; outR += yr * amp;
            if (w.ae.stage == 0 && !w.pending) { w.active = false; w.gate = false; }
        }
    }
};

extern "C" {
VSSynth *vs_create(void) {
    VSSynth *s = new (std::nothrow) VSSynth();
    if (!s) return nullptr;
    for (int i = 0; i < 2; ++i) {
        s->kid[i] = new (std::nothrow) VSSynth();
        if (!s->kid[i]) continue;
        s->kid[i]->root = s;
        s->kid[i]->target[VS_MIDI_CH].store(float(i + 2), std::memory_order_relaxed);   // synths 2 and 3 listen on channels 2 and 3
    }
    s->prepare(48000.0, 4096);
    return s;
}
VSSynth *vs_child(VSSynth *s, int i) { return s && !s->root && (i == 1 || i == 2) ? s->kid[i - 1] : nullptr; }
void vs_reserve_channel(VSSynth *s, int ch) { if (s && !s->root) s->resvCh.store(ch >= 1 && ch <= 16 ? ch : 0, std::memory_order_relaxed); }
void vs_transport(VSSynth *s, int play) { if (s && !s->root) s->tReq.store(play ? 1 : 0, std::memory_order_release); }
int vs_transport_running(const VSSynth *s) { return s && !s->root ? s->tRun : 0; }
VSQBank *vsq_bank_new(void) {
    VSQBank *b = new (std::nothrow) VSQBank();
    if (!b) return nullptr;
    std::memset(b, 0, sizeof(VSQBank));
    for (int p = 0; p < VSQ_PATTERNS; ++p) b->bars[p] = 1;
    return b;
}
void vsq_bank_pattern(VSQBank *b, int p, int bars, const VSQNote *notes, int n, const float *fx) {
    if (!b || p < 0 || p >= VSQ_PATTERNS) return;
    b->bars[p] = bars >= 4 ? 4 : (bars >= 2 ? 2 : 1);
    const double len = 4.0 * b->bars[p];
    int k = 0;
    for (int i = 0; i < n && notes && k < VSQ_NOTES; ++i) {
        VSQNote e = notes[i];
        if (!(e.start >= 0.f) || double(e.start) >= len || e.note > 127) continue;
        e.len = std::clamp(e.len, 0.01f, 64.f); e.vel = std::clamp<uint8_t>(e.vel, 1, 127);
        b->notes[p][k++] = e;
    }
    std::stable_sort(b->notes[p], b->notes[p] + k, [](const VSQNote &x, const VSQNote &y) { return x.start < y.start; });
    b->n[p] = k;
    b->hasFx[p] = fx ? 1 : 0;
    for (int i = 0; i < VSQ_FX; ++i) b->fx[p][i] = fx ? fx[i] : 0.f;
}
void vsq_bank_chain(VSQBank *b, const int *chain, int n, int on, int sel) {
    if (!b) return;
    n = std::clamp(n, 0, VSQ_CHAIN);
    for (int i = 0; i < n; ++i) b->chain[i] = std::clamp(chain ? chain[i] : 0, 0, VSQ_PATTERNS - 1);
    b->chainN = n; b->chainOn = on ? 1 : 0; b->sel = std::clamp(sel, 0, VSQ_PATTERNS - 1);
}
void vsq_publish(VSSynth *s, VSQBank *b) {
    if (!s) { delete b; return; }
    delete s->sqPending.exchange(b, std::memory_order_acq_rel);   // never taken by the audio thread: ours to free
}
void vsq_collect(VSSynth *s) { if (s) delete s->sqRetired.exchange(nullptr, std::memory_order_acq_rel); }
void vsq_set_on(VSSynth *s, int on) { if (s) s->sqOn.store(on ? 1 : 0, std::memory_order_relaxed); }
void vsq_set_record(VSSynth *s, int on) { if (s) s->sqRec.store(on ? 1 : 0, std::memory_order_relaxed); }
int vsq_pop_record(VSSynth *s, int *p, float *start, float *len, int *note, int *vel) {
    if (!s) return 0;
    const uint32_t t = s->sqRecTail.load(std::memory_order_relaxed);
    if (t == s->sqRecHead.load(std::memory_order_acquire)) return 0;
    const auto &q = s->sqRecQ[t % 128];
    if (p) *p = q.pat.load(std::memory_order_relaxed); if (start) *start = q.start.load(std::memory_order_relaxed);
    if (len) *len = q.len.load(std::memory_order_relaxed); if (note) *note = q.note.load(std::memory_order_relaxed);
    if (vel) *vel = q.vel.load(std::memory_order_relaxed);
    s->sqRecTail.store(t + 1, std::memory_order_release);
    return 1;
}
void vsq_get_state(const VSSynth *s, float *out, int n) {
    if (!s || !out) return;
    for (int i = 0; i < n && i < 4; ++i) out[i] = s->sqTel[i].load(std::memory_order_relaxed);
}
void vdr_set_lane(VSSynth *s, int p, int strip, const float *values, int n) {
    if (!s || p < 0 || p >= VDR_PATTERNS || strip < 0 || strip > 2) return;
    for (int i = 0; i < VDR_LANE_STEPS; ++i) s->drums.lane[p][strip][i].store(values && i < n ? std::clamp(values[i], 0.f, 1.f) : 0.f, std::memory_order_relaxed);
}
float vdr_position(const VSSynth *s) { return s ? s->drums.posTel.load(std::memory_order_relaxed) : -1.f; }
void vs_destroy(VSSynth *s) { delete s; }
void vs_prepare(VSSynth *s, double sr, uint32_t mf) { if (s) s->prepare(sr, mf); }
void vs_set_param(VSSynth *s, int32_t id, float value) {
    if (!s || id < 0 || id >= VS_PARAM_COUNT) return;
    const VSParamInfo &p = kVSParams[id];
    const float v = std::clamp(value, p.min, p.max);
    if (id >= VS_CHO_MIX && id <= VS_REV_WIDTH) {   // effects: a playing pattern may hold its own; yours return after it
        s->fxUser[id - VS_CHO_MIX].store(v, std::memory_order_relaxed);
        if (s->fxOvr[id - VS_CHO_MIX].load(std::memory_order_relaxed)) return;
    }
    s->target[id].store(v, std::memory_order_relaxed);
}
float vs_get_param(const VSSynth *s, int32_t id) { return (s && id >= 0 && id < VS_PARAM_COUNT) ? s->target[id].load(std::memory_order_relaxed) : 0.f; }
void vs_set_enabled(VSSynth *s, int on) { if (s) s->enabledFlag.store(on ? 1 : 0, std::memory_order_relaxed); }
int vs_enabled(const VSSynth *s) { return s ? s->enabledFlag.load(std::memory_order_relaxed) : 0; }
void vs_push_midi(VSSynth *s, uint8_t a, uint8_t b, uint8_t c) { if (s) s->push(a, b, c, 0); }
void vs_push_midi_input(VSSynth *s, uint8_t a, uint8_t b, uint8_t c) {
    if (!s) return;
    s->push(a, b, c, 1);
    for (auto *k : s->kid) if (k && k->enabledFlag.load(std::memory_order_relaxed) && k->channelOK(a)) k->push(a, b, c, 1);
}
void vs_midi_rt(VSSynth *s, uint8_t a, uint8_t b, uint8_t c) {
    if (!s) return;
    if (s->enabledFlag.load(std::memory_order_relaxed) || s->drums.takes(a)) s->midi(a, b, c);
    if (!s->drums.takes(a)) for (auto *k : s->kid) if (k && k->enabledFlag.load(std::memory_order_relaxed)) k->midi(a, b, c);
}
int vs_wants_note(const VSSynth *s, uint8_t status) {
    if (!s) return 0;
    if (int(status & 0x0F) + 1 == s->resvCh.load(std::memory_order_relaxed)) return 0;
    if (s->drums.takes(status)) return 1;
    const int t = status & 0xF0;
    if (t != 0x80 && t != 0x90) return 0;
    if (s->enabledFlag.load(std::memory_order_relaxed) && s->channelOK(status)) return 1;
    for (const auto *k : s->kid) if (k && k->enabledFlag.load(std::memory_order_relaxed) && k->channelOK(status)) return 1;
    return 0;
}
void vs_set_tempo(VSSynth *s, float bpm, double beat) {
    if (!s) return;
    s->tempo.store(bpm, std::memory_order_relaxed); s->hostBeat.store(beat, std::memory_order_relaxed);
    s->beatSerial.fetch_add(1, std::memory_order_release);
    s->drums.tempo.store(bpm, std::memory_order_relaxed); s->drums.hostBeat.store(beat, std::memory_order_relaxed);
    s->drums.beatSerial.fetch_add(1, std::memory_order_release);
    for (auto *k : s->kid) if (k) { k->tempo.store(bpm, std::memory_order_relaxed); k->hostBeat.store(beat, std::memory_order_relaxed); k->beatSerial.fetch_add(1, std::memory_order_release); }
}
void vs_set_audio_features(VSSynth *s, float level, float bass, float mid, float high, float transient) {
    if (!s) return;
    const float f[5] = {level, bass, mid, high, transient};
    for (int i = 0; i < 5; ++i) s->ext[i].store(std::clamp(f[i], 0.f, 1.f), std::memory_order_relaxed);
    for (auto *k : s->kid) if (k) for (int i = 0; i < 5; ++i) k->ext[i].store(std::clamp(f[i], 0.f, 1.f), std::memory_order_relaxed);
}
void vs_set_snapshot(VSSynth *s, int slot, const float *values, int n) {
    if (!s || slot < 0 || slot > 3) return;
    if (!values || n <= 0) { s->snapOK[slot].store(0, std::memory_order_release); return; }
    for (int i = 0; i < VS_PARAM_COUNT; ++i) {
        const VSParamInfo &p = kVSParams[i];
        s->snap[slot][i].store(i < n ? std::clamp(values[i], p.min, p.max) : p.def, std::memory_order_relaxed);
    }
    s->snapOK[slot].store(1, std::memory_order_release);
}
void vs_panic(VSSynth *s) { if (s) s->panicReq.store(1, std::memory_order_release); }
void vs_render(VSSynth *s, float *l, float *r, uint32_t n) { if (s && l && r) s->render(l, r, n); }
void vs_get_telemetry(const VSSynth *s, float *out, int n) {
    if (!s || !out) return;
    for (int i = 0; i < n && i < VS_TEL_COUNT; ++i) out[i] = s->tel[i].load(std::memory_order_relaxed);
}
int vs_active_voices(const VSSynth *s) { return s ? s->activeVoices.load(std::memory_order_relaxed) : 0; }
float vs_peak(VSSynth *s) { return s ? s->peak.exchange(0.f, std::memory_order_relaxed) : 0.f; }

// ---------------------------------------------------------------- Vektur Pulse (drums) — see Drums.h
int vs_active(const VSSynth *s) {
    if (!s) return 0;
    if (s->enabledFlag.load(std::memory_order_relaxed) || s->drums.enabledFlag.load(std::memory_order_relaxed)) return 1;
    for (const auto *k : s->kid) if (k && k->enabledFlag.load(std::memory_order_relaxed)) return 1;
    return 0;
}
void vdr_set_enabled(VSSynth *s, int on) { if (s) s->drums.enabledFlag.store(on ? 1 : 0, std::memory_order_relaxed); }
int vdr_enabled(const VSSynth *s) { return s ? s->drums.enabledFlag.load(std::memory_order_relaxed) : 0; }
void vdr_set_param(VSSynth *s, int32_t id, float value) {
    if (!s || id < 0 || id >= VDR_PARAM_COUNT) return;
    s->drums.target[id].store(std::clamp(value, kVDRParams[id].min, kVDRParams[id].max), std::memory_order_relaxed);
}
float vdr_get_param(const VSSynth *s, int32_t id) { return (s && id >= 0 && id < VDR_PARAM_COUNT) ? s->drums.target[id].load(std::memory_order_relaxed) : 0.f; }
void vdr_set_step(VSSynth *s, int p, int t, int st, int on, float vel, float pan, float pitch, int ratchet) {
    if (!s || p < 0 || p >= VDR_PATTERNS || t < 0 || t >= VDR_TRACKS || st < 0 || st >= VDR_STEPS) return;
    auto &x = s->drums.step[p][t][st];
    x[1].store(std::clamp(vel, 0.f, 1.f), std::memory_order_relaxed); x[2].store(std::clamp(pan, -1.f, 1.f), std::memory_order_relaxed);
    x[3].store(std::clamp(pitch, -12.f, 12.f), std::memory_order_relaxed); x[4].store(float(std::clamp(ratchet, 1, 4)), std::memory_order_relaxed);
    x[0].store(on ? 1.f : 0.f, std::memory_order_release);
}
void vdr_set_step_fx(VSSynth *s, int p, int t, int st, float crush, float dly, float rev, float prob) {
    if (!s || p < 0 || p >= VDR_PATTERNS || t < 0 || t >= VDR_TRACKS || st < 0 || st >= VDR_STEPS) return;
    auto &x = s->drums.step[p][t][st];
    x[5].store(std::clamp(crush, 0.f, 1.f), std::memory_order_relaxed); x[6].store(std::clamp(dly, 0.f, 1.f), std::memory_order_relaxed);
    x[7].store(std::clamp(rev, 0.f, 1.f), std::memory_order_relaxed); x[8].store(std::clamp(prob, 0.f, 1.f), std::memory_order_relaxed);
}
int vdr_set_sample(VSSynth *s, int t, const float *mono, int frames, double rate) {
    if (!s || t < 0 || t >= VDR_TRACKS) return 0;
    if (!mono || frames < 2 || rate < 1000.0) { s->drums.setSample(t, nullptr); return 1; }
    frames = std::min(frames, int(rate * VDR_SAMPLE_MAX_SECONDS));
    auto *n = new vdr::DrumSample(); n->d.assign(mono, mono + frames); n->rate = rate;
    s->drums.setSample(t, n);
    return 1;
}
void vdr_collect(VSSynth *s) { if (s) s->drums.collect(); }
void vdr_set_track(VSSynth *s, int p, int t, int length, int div) {
    if (!s || p < 0 || p >= VDR_PATTERNS || t < 0 || t >= VDR_TRACKS) return;
    s->drums.trkLen[p][t].store(std::clamp(length, 1, VDR_STEPS), std::memory_order_relaxed);
    s->drums.trkDiv[p][t].store(std::clamp(div, 0, VDR_DIVS - 1), std::memory_order_relaxed);
}
void vdr_set_bars(VSSynth *s, int p, int bars) { if (s && p >= 0 && p < VDR_PATTERNS) s->drums.patBars[p].store(bars >= 4 ? 4 : (bars >= 2 ? 2 : 1), std::memory_order_relaxed); }
void vdr_set_chain(VSSynth *s, const int *pats, int n, int on) {
    if (!s) return;
    n = std::clamp(n, 0, VDR_CHAIN);
    for (int i = 0; i < n; ++i) s->drums.chain[i].store(std::clamp(pats[i], 0, VDR_PATTERNS - 1), std::memory_order_relaxed);
    s->drums.chainN.store(n, std::memory_order_relaxed); s->drums.chainOn.store(on ? 1 : 0, std::memory_order_release);
}
void vdr_select(VSSynth *s, int p) { if (!s) return; s->drums.want.store(std::clamp(p, 0, VDR_PATTERNS - 1), std::memory_order_relaxed); s->drums.jumpReq.store(1, std::memory_order_release); }
void vdr_play(VSSynth *s, int play) { if (s) s->drums.playReq.store(play ? 1 : 0, std::memory_order_release); }
void vdr_set_record(VSSynth *s, int on) { if (s) s->drums.recOn.store(on ? 1 : 0, std::memory_order_relaxed); }
void vdr_get_telemetry(const VSSynth *s, float *out, int n) {
    if (!s || !out) return;
    for (int i = 0; i < n && i < VDR_TEL_COUNT; ++i) out[i] = s->drums.tel[i].load(std::memory_order_relaxed);
}
void vdr_pad(VSSynth *s, int track, float velocity) { if (s) s->drums.pad(track, velocity); }
void vdr_set_strip(VSSynth *s, int strip, float value, int touched) {
    if (!s || strip < 0 || strip > 2) return;
    s->drums.stripVal[strip].store(value, std::memory_order_relaxed); s->drums.stripOn[strip].store(touched ? 1 : 0, std::memory_order_relaxed);
}
void vdr_set_strip_fx(VSSynth *s, int strip, int mask) { if (s && strip >= 0 && strip <= 2) s->drums.stripMask[strip].store(mask & 127, std::memory_order_relaxed); }
int vdr_pop_midi_out(VSSynth *s, uint32_t *message, uint32_t *frame) {
    if (!s) return 0;
    uint32_t m = 0, f = 0;
    if (!s->drums.moPop(m, f)) return 0;
    if (message) *message = m; if (frame) *frame = f;
    return 1;
}
void vdr_get_sample_positions(const VSSynth *s, float *out, int n) {
    if (!s || !out) return;
    for (int t = 0; t < n && t < vdr::kT; ++t) out[t] = s->drums.spos[t].load(std::memory_order_relaxed);
}
int vdr_pop_record(VSSynth *s, int *p, int *t, int *st, float *vel) {
    if (!s) return 0;
    auto &d = s->drums;
    const uint32_t tl = d.recTail.load(std::memory_order_relaxed);
    if (tl == d.recHead.load(std::memory_order_acquire)) return 0;
    const auto &r = d.rec[tl % 64];
    if (p) { *p = r.pat.load(std::memory_order_relaxed); }
    if (t) { *t = r.trk.load(std::memory_order_relaxed); }
    if (st) { *st = r.stp.load(std::memory_order_relaxed); }
    if (vel) { *vel = r.vel.load(std::memory_order_relaxed); }
    d.recTail.store(tl + 1, std::memory_order_release);
    return 1;
}
}

