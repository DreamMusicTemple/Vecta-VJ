// Vektur Pulse — the built-in drum synth and step sequencer.
//
// Lives inside VSSynth (Spectra.cpp) so it shares everything the synth already has: the same render call (no second
// audio node or thread), the same lock-free MIDI queue, the same host / app tempo feed, the analyser feed and the
// plug-in's MIDI path. It costs nothing while switched off, and almost nothing while stopped and silent.
//
// Sixteen tracks (the 16 MPC pads), each a monophonic synthesised voice (eight models) or a sample with start / end,
// one shot / loop / ping-pong / hold, ADSR, fine tune, reverse and mute groups (native app). A performance section of
// seven effects (stutter, delay and reverb throws, bipolar filter, pitch, gate, bit crush) is played from three touch
// strips. Pad hits can go out as MIDI. With every new control at its default the output is unchanged (web parity).
// Formerly six tracks, each a monophonic synthesised voice (eight models). Per track: tune, decay, tone, snap, level, pan,
// a bipolar bend dial, bit crush + sample-rate reduction, delay and reverb sends, mute / solo. Master: swing, warmth
// (saturation on the whole kit), ping-pong delay synced to the tempo, Freeverb-style reverb, DC blocker + limiter.
// Sequencer: 8 patterns × 6 tracks × 16 steps; each step has velocity, pan, pitch and ratchet (1–4 hits); each track
// has its own length (1–16) and division (straight, triplet, dotted); patterns are 1, 2 or 4 bars and play looped
// or chained (up to 16 entries). Pads / MIDI notes play the tracks and, while recording, write quantised steps.
//
// The web build (web/drums-dsp.js) is a line-for-line port; tools/spectra_parity checks both against each other.
#pragma once
#include "drums_params.h"
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <algorithm>
#include <vector>

namespace vdr {

constexpr int kT = VDR_TRACKS, kS = VDR_STEPS, kP = VDR_PATTERNS, kC = VDR_CHAIN, kCR = 16;
constexpr int kLaneSteps = 64;   // perform lane: 1/16 steps over a pattern of up to 4 bars
constexpr double kPi = 3.14159265358979323846;
inline double clampd(double v, double a, double b) { return v < a ? a : (v > b ? b : v); }
inline double ftz(double x) { return std::fabs(x) < 1e-18 ? 0.0 : x; }   // keep tails out of denormals
inline uint32_t xs(uint32_t &s) { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; }

// Zavalishin TPT state-variable filter
struct Svf {
    double ic1 = 0.0, ic2 = 0.0, a1 = 0.0, a2 = 0.0, a3 = 0.0, k = 1.0;
    void set(double fc, double q, double sr) {
        const double g = std::tan(kPi * clampd(fc, 20.0, sr * 0.45) / sr);
        k = 1.0 / q; a1 = 1.0 / (1.0 + g * (g + k)); a2 = g * a1; a3 = g * a2;
    }
    void reset() { ic1 = ic2 = 0.0; }
    void run(double v0, double &lp, double &bp, double &hp) {
        const double v3 = v0 - ic2, v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3;
        ic1 = 2.0 * v1 - ic1; ic2 = 2.0 * v2 - ic2; lp = v2; bp = v1; hp = v0 - k * v1 - v2;
    }
};

// metallic square-wave cluster for hats (classic six-oscillator ratios, original tuning)
static const double kMetal[6] = {205.3, 304.4, 369.6, 522.7, 540.0, 800.0};

struct Voice {
    bool active = false;
    int model = 0;
    double t = 0.0, amp = 0.0, ampK = 1.0, pe = 0.0, peK = 1.0, ck = 0.0, ckK = 1.0, choke = 1.0;
    double ph[6] = {}, vel = 1.0, pan = 0.0, pitch = 0.0, ratio = 1.0, bph = 0.0;   // bph: bend-rate phase (restarts on each hit)
    double hold = 0.0, holdPh = 0.0, out = 0.0;
    double gl = 0.0, gr = 0.0;   // equal-power pan gains (track pan + step pan), cached at trigger / control rate
    double cq = 0.0, sdly = 0.0, srev = 0.0;   // per-step crush (quantiser, 0 = off) and delay / reverb sends added to the track's
    double spos = 0.0, slp = 0.0, slpA = 1.0;  // sample playback: position (source frames), tone low-pass state and coefficient
    double s0 = 0.0, s1 = 0.0, dir = 1.0, fine = 1.0;   // sample region (frames), direction, fine-tune ratio
    int smode = 0, estage = 1;                 // play mode (0 one shot, 1 loop, 2 ping-pong, 3 hold); envelope stage 0 A 1 D 2 S 3 R
    double env = 1.0, eA = 0.0, eD = 0.0, eS = 1.0, eR = 0.0;   // sample ADSR (per-sample increments)
    double gateBeat = -1.0;                    // sequencer hit on a looping / held sample: released at this beat
    Svf f1, f2;
};

/// A track's imported sample (WAV / FLAC), mono, at its own rate. Made and freed on the main thread; the audio thread
/// only swaps pointers (see Drums::setSample / takeSamples).
struct DrumSample { std::vector<float> d; double rate = 48000.0; };
constexpr int kStepF = 9;   // per step: on, velocity, pan, pitch, ratchet, crush, delay send, reverb send, probability

struct Drums {
    // ---- parameters (any thread) and sequence data (UI thread writes, audio thread reads)
    std::atomic<float> target[VDR_PARAM_COUNT];
    double sm[VDR_PARAM_COUNT] = {};
    std::atomic<float> step[kP][kT][kS][kStepF];     // on, velocity 0…1, pan −1…1, pitch −12…12 st, ratchet 1…4, crush 0…1, delay 0…1, reverb 0…1, probability 0…1
    // samples: main thread → `smpIn` (exchange) → audio thread makes it `smp` and hands the old one back in `smpOld`
    std::atomic<DrumSample *> smpIn[kT], smpOld[kT];
    DrumSample *smp[kT] = {};
    DrumSample clearMark;                            // sent through smpIn to remove a track's sample
    std::atomic<int> trkLen[kP][kT], trkDiv[kP][kT], patBars[kP];
    std::atomic<int> chain[kC], chainN{0}, chainOn{0}, want{0}, jumpReq{0}, playReq{-1}, recOn{0};
    std::atomic<int> enabledFlag{0};
    std::atomic<float> tempo{120.f}; std::atomic<double> hostBeat{0.0}; std::atomic<uint32_t> beatSerial{0};
    // ---- telemetry (audio → UI)
    std::atomic<float> tel[4 + 3 * kT];
    std::atomic<float> posTel{-1.f};                 // beat inside the playing pattern (-1 stopped): the perform lane's visual punch-ins follow it             // playing, pattern, chain position, level, then step / hits / env per track
    // pads from the screen (main thread → audio thread): track, velocity (0 = release)
    struct PadEv { std::atomic<int> trk; std::atomic<float> vel; };
    PadEv padQ[128]; std::atomic<uint32_t> padHead{0}, padTail{0};
    // MIDI out (audio thread → the app's MIDI output or the plug-in's host): status, data, frame in the block
    struct MOut { std::atomic<uint32_t> msg; std::atomic<uint32_t> frame; };
    MOut mout[512]; std::atomic<uint32_t> moHead{0}, moTail{0};
    int offLeft[kT] = {}; uint8_t offNote[kT] = {}, offCh[kT] = {};
    uint32_t curFrame = 0;
    // touch strips: value 0…1, touched, and which performance effects each one plays (bit per PerfFx)
    std::atomic<float> stripVal[3]; std::atomic<int> stripOn[3], stripMask[3];
    // perform lane: per pattern, each strip's value on each 1/16 step (0 = off). A touch on the strip wins.
    std::atomic<float> lane[kP][3][kLaneSteps];
    double laneNow[3] = {};
    // transport shared with the synth sequences: a start beat chosen by the engine that owns the drums (-1 = choose here)
    double forceStart = -1.0;
    std::atomic<float> spos[kT];                     // sample playhead 0…1 per track (-1 silent), published per block
    struct Rec { std::atomic<int> pat, trk, stp; std::atomic<float> vel; };
    Rec rec[64]; std::atomic<uint32_t> recHead{0}, recTail{0};

    // ---- audio-thread state
    double sr = 48000.0, beat = 0.0; uint32_t beatSeen = 0;
    int crCount = 0;
    bool wasEnabled = false, running = false, waiting = false;
    double startAt = 0.0, patStart = 0.0;
    int cur = 0, chainPos = 0;
    long nextIdx[kT] = {}; double nextBeat[kT] = {}; long skipIdx[kT] = {};
    int ratLeft[kT] = {}; double ratNext[kT] = {}, ratDt[kT] = {}, ratVel[kT] = {}, ratPan[kT] = {}, ratPitch[kT] = {};
    double ratFx[kT][3] = {};                        // the step's crush / delay / reverb, repeated on its ratchets
    uint32_t prng = 0x9E3779B9u;                     // step probability (drawn only for steps below 100%)
    float hits[kT] = {};
    Voice v[kT];
    uint32_t rng = 0x1234567u;
    // master effects
    std::vector<double> store;
    double *dly[2] = {}, *rvC[2][8] = {}, *rvA[2][4] = {};
    int dlyLen = 0, dlyPos = 0, rvCL[2][8] = {}, rvAL[2][4] = {}, rvCP[2][8] = {}, rvAP[2][4] = {};
    double dlyT = 0.0, dlyLp[2] = {}, rvF[2][8] = {}, dcX[2] = {}, dcY[2] = {}, outEnv = 0.0;
    int quiet = 0;
    // control-rate caches (their inputs only change in control(): bit-identical to computing them per sample)
    bool cMute[kT] = {}, cSolo[kT] = {}, cAnySolo = false, cPP = true; int cBits[kT] = {}; double cBitsQ[kT] = {}, cRate[kT] = {};
    double cDlyGlide = 0.0, cLpA = 0.0, cDsec = 0.1, cBpm = 120.0; int cDiv = 0;
    long fxZero = 0;   // samples the effects have read only zeros with nothing sent: past a full buffer, they can be skipped

    Drums() {
        for (int i = 0; i < VDR_PARAM_COUNT; ++i) { target[i].store(kVDRParams[i].def, std::memory_order_relaxed); sm[i] = kVDRParams[i].def; }
        for (int p = 0; p < kP; ++p) {
            patBars[p].store(1, std::memory_order_relaxed);
            for (int t = 0; t < kT; ++t) {
                trkLen[p][t].store(kS, std::memory_order_relaxed); trkDiv[p][t].store(VDR_DEF_DIV, std::memory_order_relaxed);
                for (int s = 0; s < kS; ++s) { step[p][t][s][0].store(0.f); step[p][t][s][1].store(0.8f); step[p][t][s][2].store(0.f); step[p][t][s][3].store(0.f); step[p][t][s][4].store(1.f);
                    step[p][t][s][5].store(0.f); step[p][t][s][6].store(0.f); step[p][t][s][7].store(0.f); step[p][t][s][8].store(1.f); }
            }
        }
        for (auto &c : chain) c.store(0, std::memory_order_relaxed);
        for (auto &x : tel) x.store(0.f, std::memory_order_relaxed);
        for (auto &r : rec) { r.pat.store(0); r.trk.store(0); r.stp.store(0); r.vel.store(0.f); }
        for (int t = 0; t < kT; ++t) { smpIn[t].store(nullptr, std::memory_order_relaxed); smpOld[t].store(nullptr, std::memory_order_relaxed); }
        for (auto &q : padQ) { q.trk.store(0); q.vel.store(0.f); }
        for (auto &q : mout) { q.msg.store(0); q.frame.store(0); }
        for (int i = 0; i < 3; ++i) { stripVal[i].store(0.5f); stripOn[i].store(0); stripMask[i].store(0); }
        for (auto &pp : lane) for (auto &ss : pp) for (auto &x : ss) x.store(0.f, std::memory_order_relaxed);
        for (auto &x : spos) x.store(-1.f, std::memory_order_relaxed);
    }
    ~Drums() {
        for (int t = 0; t < kT; ++t) {
            DrumSample *a = smpIn[t].exchange(nullptr); if (a && a != &clearMark) delete a;
            DrumSample *b = smpOld[t].exchange(nullptr); if (b && b != &clearMark) delete b;
            if (smp[t]) delete smp[t];
        }
    }

    // ---------------------------------------------------------------- samples
    /// Main thread: give track t a sample (or nullptr to remove it). The audio thread picks it up at its next block.
    void setSample(int t, DrumSample *n) {
        if (t < 0 || t >= kT) { delete n; return; }
        collect();
        DrumSample *prev = smpIn[t].exchange(n ? n : &clearMark, std::memory_order_acq_rel);
        if (prev && prev != &clearMark) delete prev;   // never reached the audio thread
    }
    /// Main thread: frees samples the audio thread has finished with.
    void collect() {
        for (int t = 0; t < kT; ++t) { DrumSample *o = smpOld[t].exchange(nullptr, std::memory_order_acq_rel); if (o && o != &clearMark) delete o; }
    }
    /// Audio thread, start of a block: take new samples (only once the previous old one has been collected). [RT]
    void takeSamples() {
        for (int t = 0; t < kT; ++t) {
            if (smpOld[t].load(std::memory_order_acquire) != nullptr) continue;
            DrumSample *n = smpIn[t].exchange(nullptr, std::memory_order_acq_rel);
            if (!n) continue;
            DrumSample *old = smp[t];
            smp[t] = n == &clearMark ? nullptr : n;
            if (v[t].model == 8) v[t].active = false;   // a voice playing the old sample stops
            if (old) smpOld[t].store(old, std::memory_order_release);
        }
    }

    // ---------------------------------------------------------------- setup (never while rendering)
    void prepare(double rate) {
        sr = rate > 0 ? rate : 48000.0;
        static const int kComb[8] = {1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617}, kAp[4] = {556, 441, 341, 225};
        dlyLen = int(std::ceil(sr * 3.05)) + 4;
        size_t total = size_t(2 * dlyLen);
        for (int c = 0; c < 2; ++c) {
            for (int k = 0; k < 8; ++k) { rvCL[c][k] = std::max(8, int(std::lround((kComb[k] + c * 23) * sr / 44100.0))); total += size_t(rvCL[c][k]); }
            for (int k = 0; k < 4; ++k) { rvAL[c][k] = std::max(8, int(std::lround((kAp[k] + c * 23) * sr / 44100.0))); total += size_t(rvAL[c][k]); }
        }
        stuLen = int(sr * 4.0) + 8; total += size_t(4 * stuLen);   // stutter: a 4 s capture ring + the repeated slice, stereo
        psLen = 4096; total += size_t(2 * psLen);                   // pitch shifter delay lines
        store.assign(total, 0.0);
        double *q = store.data();
        for (int c = 0; c < 2; ++c) { dly[c] = q; q += dlyLen; }
        for (int c = 0; c < 2; ++c) {
            for (int k = 0; k < 8; ++k) { rvC[c][k] = q; q += rvCL[c][k]; }
            for (int k = 0; k < 4; ++k) { rvA[c][k] = q; q += rvAL[c][k]; }
        }
        for (int c = 0; c < 2; ++c) { stuRing[c] = q; q += stuLen; stuRep[c] = q; q += stuLen; }
        for (int c = 0; c < 2; ++c) { psBuf[c] = q; q += psLen; }
        clearFx();
        for (int i = 0; i < VDR_PARAM_COUNT; ++i) sm[i] = target[i].load(std::memory_order_relaxed);
        for (auto &w : v) w = Voice();
    }
    void clearFx() {
        std::fill(store.begin(), store.end(), 0.0);
        dlyPos = 0; dlyLp[0] = dlyLp[1] = 0.0; std::memset(rvF, 0, sizeof rvF); std::memset(rvCP, 0, sizeof rvCP); std::memset(rvAP, 0, sizeof rvAP);
        dcX[0] = dcX[1] = dcY[0] = dcY[1] = 0.0; quiet = 0;
        stuW = 0; stuOnPrev = false; stuRepN = 0; stuPos = 0; stuDiv = -1; psW = 0; psPh = 0.0; pfF[0].reset(); pfF[1].reset();
        gateEnv = 1.0; crHold[0] = crHold[1] = 0.0; crPh = 1.0; perfWas = false;
        fxZero = long(dlyLen) + 1;   // buffers are all zero now
    }

    double P(int id) const { return sm[id]; }
    int Pi(int id) const { return int(std::lround(sm[id])); }
    double T(int id) const { return double(target[id].load(std::memory_order_relaxed)); }
    int tp(int t, int k) const { return VDR_T1_MODEL + t * (VDR_T2_MODEL - VDR_T1_MODEL) + k; }   // track t's k-th parameter

    // ---------------------------------------------------------------- MIDI (from the synth's queue / host MIDI)
    bool takes(uint8_t status) const {
        if (!enabledFlag.load(std::memory_order_relaxed)) return false;
        const int t = status & 0xF0, ch = int(std::lround(target[VDR_DR_CH].load(std::memory_order_relaxed)));
        return (t == 0x80 || t == 0x90) && (ch == 0 || (status & 0x0F) == ch - 1);
    }
    bool chromatic() const { return std::lround(target[VDR_DR_MAP].load(std::memory_order_relaxed)) == 1; }
    int trackOf(int note) const {
        if (chromatic()) return note >= 36 && note < 36 + kT ? note - 36 : (note >= 36 ? (note - 36) % kT : -1);
        for (int t = 0; t < kT; ++t) if (kVDRNotes[t] == note) return t; return note >= 36 ? (note - 36) % kT : -1;
    }
    int noteFor(int t) const { return chromatic() ? 36 + t : kVDRNotes[t]; }
    void midi(uint8_t st, uint8_t d1, uint8_t d2) {
        const int type = st & 0xF0;
        if (type == 0x80 || (type == 0x90 && d2 == 0)) { const int t = trackOf(d1); if (t >= 0) release(t); return; }   // note-off: only looping / held samples listen
        if (type != 0x90) return;
        const int t = trackOf(d1); if (t < 0) return;
        const double vel = d2 / 127.0;
        trigger(t, vel, 0.0, 0.0, 0.0, 0.0, 0.0, true);
        if (recOn.load(std::memory_order_relaxed) && running) record(t, vel);
    }
    /// Main thread: a pad on the screen (vel 0 = released). Played at the start of the next block; goes out as MIDI.
    void pad(int t, float vel) {
        if (t < 0 || t >= kT) return;
        const uint32_t h = padHead.load(std::memory_order_relaxed);
        if (h - padTail.load(std::memory_order_acquire) >= 128) return;
        padQ[h % 128].trk.store(t, std::memory_order_relaxed); padQ[h % 128].vel.store(vel, std::memory_order_relaxed);
        padHead.store(h + 1, std::memory_order_release);
    }
    void takePads() {   // [RT]
        uint32_t tl = padTail.load(std::memory_order_relaxed);
        const uint32_t h = padHead.load(std::memory_order_acquire);
        while (tl != h) {
            const int t = padQ[tl % 128].trk.load(std::memory_order_relaxed); const double vel = padQ[tl % 128].vel.load(std::memory_order_relaxed);
            if (vel <= 0.0) { release(t); if (offLeft[t] > 0) offLeft[t] = 1; }
            else { trigger(t, vel, 0.0, 0.0, 0.0, 0.0, 0.0); if (recOn.load(std::memory_order_relaxed) && running) record(t, vel); }
            ++tl;
        }
        padTail.store(tl, std::memory_order_release);
    }
    /// Note-off / pad release: a looping or held sample goes to its release; one shots and drum models play on.
    void release(int t) {
        if (t < 0 || t >= kT) return;
        Voice &w = v[t];
        if (!w.active || w.model != 8 || w.smode == 0 || w.estage == 3) return;
        w.estage = 3; w.eR = w.env / std::max(1.0, T(tp(t, 21)) * sr); w.gateBeat = -1.0;
    }
    // ---- MIDI out (audio thread writes, the app / host drains)
    void moPush(uint8_t st, uint8_t d1, uint8_t d2) {
        const uint32_t h = moHead.load(std::memory_order_relaxed);
        if (h - moTail.load(std::memory_order_acquire) >= 512) return;
        mout[h % 512].msg.store(uint32_t(st) | (uint32_t(d1) << 8) | (uint32_t(d2) << 16), std::memory_order_relaxed);
        mout[h % 512].frame.store(curFrame, std::memory_order_relaxed);
        moHead.store(h + 1, std::memory_order_release);
    }
    bool moPop(uint32_t &msg, uint32_t &frame) {
        const uint32_t tl = moTail.load(std::memory_order_relaxed);
        if (tl == moHead.load(std::memory_order_acquire)) return false;
        msg = mout[tl % 512].msg.load(std::memory_order_relaxed); frame = mout[tl % 512].frame.load(std::memory_order_relaxed);
        moTail.store(tl + 1, std::memory_order_release);
        return true;
    }
    void moNote(int t, double vel) {
        if (std::lround(target[VDR_DR_MOUT].load(std::memory_order_relaxed)) != 1) return;
        const uint8_t ch = uint8_t(std::clamp(int(std::lround(target[VDR_DR_MOCH].load(std::memory_order_relaxed))), 1, 16) - 1);
        if (offLeft[t] > 0) { moPush(0x80 | offCh[t], offNote[t], 0); offLeft[t] = 0; }
        const uint8_t n = uint8_t(std::clamp(noteFor(t), 0, 127));
        moPush(0x90 | ch, n, uint8_t(std::clamp(int(std::lround(vel * 127.0)), 1, 127)));
        offNote[t] = n; offCh[t] = ch; offLeft[t] = std::max(1, int(0.08 * sr));   // note-off 80 ms later
    }
    void record(int t, double vel) {
        const double sb = kVDRDivBeats[std::clamp(trkDiv[cur][t].load(std::memory_order_relaxed), 0, VDR_DIVS - 1)];
        const int len = std::clamp(trkLen[cur][t].load(std::memory_order_relaxed), 1, kS);
        const double patLen = 4.0 * std::clamp(patBars[cur].load(std::memory_order_relaxed), 1, 4);
        long k = std::lround((beat - patStart) / sb);
        if (double(k) * sb >= patLen - 1e-9) k = 0;                      // nearest step is the next pattern's first
        const int s = int(k % len);
        step[cur][t][s][0].store(1.f, std::memory_order_relaxed); step[cur][t][s][1].store(float(vel), std::memory_order_relaxed);
        step[cur][t][s][2].store(0.f, std::memory_order_relaxed); step[cur][t][s][3].store(0.f, std::memory_order_relaxed);
        step[cur][t][s][4].store(1.f, std::memory_order_relaxed);
        for (int k = 5; k < 8; ++k) step[cur][t][s][k].store(0.f, std::memory_order_relaxed);
        step[cur][t][s][8].store(1.f, std::memory_order_relaxed);
        if (k >= nextIdx[t]) skipIdx[t] = k;                              // played just now: don't play it again a moment later
        const uint32_t h = recHead.load(std::memory_order_relaxed);
        if (h - recTail.load(std::memory_order_acquire) < 64) {
            Rec &r = rec[h % 64]; r.pat.store(cur, std::memory_order_relaxed); r.trk.store(t, std::memory_order_relaxed);
            r.stp.store(s, std::memory_order_relaxed); r.vel.store(float(vel), std::memory_order_relaxed);
            recHead.store(h + 1, std::memory_order_release);
        }
    }

    // ---------------------------------------------------------------- voices
    void trigger(int t, double vel, double stepPan, double stepPitch, double crush, double sdly, double srev, bool fromMidi = false) {
        Voice &w = v[t];
        const int model = smp[t] ? 8 : std::clamp(int(std::lround(T(tp(t, 0)))), 0, 7);   // 8: the track's sample
        if (!fromMidi) moNote(t, vel);
        { const int g = int(std::lround(T(tp(t, 24))));   // mute group: a hit silences the others in its group
          if (g > 0) for (int o = 0; o < kT; ++o) if (o != t && v[o].active && int(std::lround(T(tp(o, 24)))) == g) v[o].choke = std::exp(-1.0 / (0.004 * sr)); }
        w.active = true; w.model = model; w.t = 0.0; w.choke = 1.0;
        w.vel = clampd(vel, 0.0, 1.0); w.pan = stepPan; w.pitch = stepPitch;
        { const int bits = 16 - int(std::lround(clampd(crush, 0.0, 1.0) * 14.0)); w.cq = bits < 16 ? std::exp2(double(bits - 1)) : 0.0; }
        w.sdly = sdly; w.srev = srev;
        w.spos = 0.0; w.slp = 0.0; w.gateBeat = -1.0;
        if (model == 8) {
            const double n = double(smp[t]->d.size());
            const double a = std::floor(clampd(T(tp(t, 15)), 0.0, 1.0) * n), b = std::min(n, std::max(a + 2.0, std::round(clampd(T(tp(t, 16)), 0.0, 1.0) * n)));
            w.s0 = a; w.s1 = b;
            w.smode = std::clamp(int(std::lround(T(tp(t, 17)))), 0, 3);
            w.dir = T(tp(t, 23)) > 0.5 ? -1.0 : 1.0;
            w.spos = w.dir > 0 ? a : b - 1.0;
            const double fc = T(tp(t, 22)); w.fine = fc == 0.0 ? 1.0 : std::exp2(fc / 1200.0);
            const double at = T(tp(t, 18)), dc = T(tp(t, 19)); w.eS = clampd(T(tp(t, 20)), 0.0, 1.0);
            w.eA = at > 0.0005 ? 1.0 / (at * sr) : 0.0; w.eD = dc > 0.0005 ? (1.0 - w.eS) / (dc * sr) : (1.0 - w.eS);
            w.env = w.eA > 0.0 ? 0.0 : 1.0; w.estage = w.eA > 0.0 ? 0 : 1;
        } else { w.env = 1.0; w.estage = 1; w.smode = 0; }
        const double dec = clampd(P(tp(t, 2)), 0.01, 3.0);
        w.amp = 1.0; w.ampK = model == 8 && dec >= 2.95 ? 1.0 : std::exp(std::log(0.001) / (dec * sr));   // a sample at full decay plays to its end
        if (model == 8 && w.smode != 0) w.ampK = 1.0;   // looping / held samples: the ADSR alone shapes them (the drum decay is for one shots)
        w.pe = 1.0; w.peK = std::exp(-1.0 / ((model == 5 ? 0.06 : 0.035) * sr));
        w.ck = 1.0; w.ckK = std::exp(-1.0 / (0.0025 * sr));
        for (double &p : w.ph) p = 0.0;
        w.bph = 0.0;
        w.f1.reset(); w.f2.reset(); w.holdPh = 1.0;
        hits[t] += 1.f;
        if (t == 2 && Pi(VDR_DR_CHOKE) == 1 && v[3].active) v[3].choke = std::exp(-1.0 / (0.004 * sr));   // closed hat cuts the open hat
        voiceCoefs(t);
    }
    void voiceCoefs(int t) {   // per control block: pitch (tune + step pitch + bend) and filters
        Voice &w = v[t];
        const double br = P(tp(t, 14)), bend = br > 0.001 ? P(tp(t, 7)) * std::sin(2.0 * kPi * w.bph) : P(tp(t, 7));   // bend rate 0 = fixed bend
        w.ratio = std::exp2((P(tp(t, 1)) + w.pitch + bend) / 12.0);
        { const double a = (clampd(P(tp(t, 6)) + w.pan, -1.0, 1.0) + 1.0) * kPi * 0.25; w.gl = std::cos(a); w.gr = std::sin(a); }
        const double tone = P(tp(t, 3));
        switch (w.model) {
            case 1: w.f1.set(900.0 + tone * 6000.0, 0.7, sr); break;                               // snare noise: high-pass
            case 2: case 3: w.f1.set((5500.0 + tone * 5000.0) * std::sqrt(w.ratio), 1.2, sr); w.f2.set(6000.0 + tone * 3000.0, 0.7, sr); break;
            case 4: w.f1.set((900.0 + tone * 1400.0) * std::sqrt(w.ratio), 2.6, sr); break;          // clap band-pass
            case 6: w.f1.set(3200.0 * w.ratio, 3.0, sr); break;
            case 7: w.f1.set((1800.0 + tone * 2400.0) * std::sqrt(w.ratio), 3.5, sr); break;
            case 8: w.slpA = tone >= 0.999 ? 1.0 : 1.0 - std::exp(-2.0 * kPi * std::min(120.0 * std::exp2(tone * 7.7), sr * 0.45) / sr); break;   // sample: tone = low-pass
            default: break;
        }
    }
    double noise() { return double(xs(rng)) / 2147483648.0 - 1.0; }
    double voiceTick(int t) {
        Voice &w = v[t];
        const double snap = P(tp(t, 4)), tone = P(tp(t, 3)), r = w.ratio, dt = 1.0 / sr;
        double y = 0.0, lp, bp, hp;
        switch (w.model) {
            case 0: {   // kick: sine with a pitch sweep and a click
                const double f = 46.0 * r * (1.0 + tone * 5.0 * w.pe);
                w.ph[0] += f * dt; if (w.ph[0] >= 1.0) w.ph[0] -= 1.0;
                y = std::sin(2.0 * kPi * w.ph[0]) * w.amp + snap * 0.6 * noise() * w.ck;
                break; }
            case 1: {   // snare: two tuned body tones + filtered noise
                for (int i = 0; i < 2; ++i) { w.ph[i] += (i ? 330.0 : 185.0) * r * dt; if (w.ph[i] >= 1.0) w.ph[i] -= 1.0; }
                const double body = (0.62 * std::sin(2.0 * kPi * w.ph[0]) + 0.38 * std::sin(2.0 * kPi * w.ph[1])) * w.amp * w.amp;
                w.f1.run(noise(), lp, bp, hp);
                y = body * (1.0 - 0.45 * snap) + hp * w.amp * (0.25 + snap) * 0.9;
                break; }
            case 2: case 3: {   // hats: metallic squares + noise, band-passed then high-passed
                double m = 0.0;
                for (int i = 0; i < 6; ++i) { w.ph[i] += kMetal[i] * r * dt; if (w.ph[i] >= 1.0) w.ph[i] -= 1.0; m += w.ph[i] < 0.5 ? 1.0 : -1.0; }
                const double x = m / 6.0 * (1.0 - 0.5 * snap) + noise() * (0.25 + 0.6 * snap);
                w.f1.run(x, lp, bp, hp); double l2, b2, h2; w.f2.run(bp, l2, b2, h2);
                y = h2 * w.amp * 1.6;
                break; }
            case 4: {   // clap: three quick bursts, then a band-passed tail
                w.f1.run(noise(), lp, bp, hp);
                double env = 0.0;
                if (w.t < 0.03) { const double ph = std::fmod(w.t, 0.0105); env = std::exp(-ph / 0.0028) * (0.7 + 0.3 * snap); }
                if (w.t >= 0.02) env = std::max(env, w.amp * 0.85);
                y = bp * env * 2.2;
                break; }
            case 5: {   // tom: sine with a gentle sweep
                const double f = 105.0 * r * (1.0 + tone * 1.6 * w.pe);
                w.ph[0] += f * dt; if (w.ph[0] >= 1.0) w.ph[0] -= 1.0;
                y = std::sin(2.0 * kPi * w.ph[0]) * w.amp + snap * 0.35 * noise() * w.ck;
                break; }
            case 6: {   // rim: short high sine + band-passed click
                w.ph[0] += 1700.0 * r * dt; if (w.ph[0] >= 1.0) w.ph[0] -= 1.0;
                w.f1.run(noise(), lp, bp, hp);
                y = std::sin(2.0 * kPi * w.ph[0]) * w.amp * w.amp * (0.4 + 0.6 * tone) + bp * w.ck * (0.4 + snap) * 1.5;
                break; }
            case 8: {   // the track's sample (its start…end region, either way round), pitched by tune / fine / step pitch / bend,
                        // through the tone low-pass and the sample ADSR; one shot, loop, ping-pong or hold
                const DrumSample *sp = smp[t];
                const int n = sp ? int(sp->d.size()) : 0;
                const double hi = std::min(w.s1, double(n)) - 1.0, lo = w.s0;
                if (n < 2 || hi <= lo || (w.dir > 0 ? w.spos >= hi : w.spos < lo)) {   // past the end it is heading for
                    if (n < 2 || hi <= lo || w.smode == 0 || w.smode == 3) { w.active = false; w.out = 0.0; return 0.0; }
                    if (w.smode == 1) w.spos = w.dir > 0 ? lo + std::fmod(w.spos - lo, hi - lo) : hi - std::fmod(hi - w.spos, hi - lo);
                    else { w.dir = -w.dir; w.spos = w.spos >= hi ? 2.0 * hi - w.spos : 2.0 * lo - w.spos; w.spos = clampd(w.spos, lo, hi - 1e-9); }
                }
                const int i = int(w.spos); const double fr = w.spos - double(i);
                const double x = double(sp->d[size_t(i)]) + (double(sp->d[size_t(i) + 1]) - double(sp->d[size_t(i)])) * fr;
                w.spos += w.dir * (sp->rate / sr * r * w.fine);
                w.slp += (x - w.slp) * w.slpA;
                switch (w.estage) {
                    case 0: w.env += w.eA; if (w.env >= 1.0) { w.env = 1.0; w.estage = 1; } break;
                    case 1: if (w.env > w.eS) { w.env -= w.eD; if (w.env <= w.eS) { w.env = w.eS; w.estage = 2; } } else w.estage = 2; break;
                    case 3: w.env -= w.eR; if (w.env <= 0.0) { w.active = false; w.out = 0.0; return 0.0; } break;
                    default: break;
                }
                y = w.env == 1.0 ? w.slp * w.amp : w.slp * w.amp * w.env;
                break; }
            default: {  // bell: two detuned squares through a resonant band-pass
                for (int i = 0; i < 2; ++i) { w.ph[i] += (i ? 845.0 : 587.0) * r * dt; if (w.ph[i] >= 1.0) w.ph[i] -= 1.0; }
                const double x = (w.ph[0] < 0.5 ? 0.5 : -0.5) + (w.ph[1] < 0.5 ? 0.5 : -0.5) + snap * 0.3 * noise() * w.ck;
                w.f1.run(x, lp, bp, hp);
                y = bp * w.amp * 1.4;
                break; }
        }
        w.t += dt; w.amp *= w.ampK; w.pe *= w.peK; w.ck *= w.ckK;
        if (w.choke < 1.0) { w.amp *= w.choke; }
        if (w.amp < 1e-5 && w.t > 0.04) { w.active = false; w.out = 0.0; return 0.0; }
        // bit crush + sample-rate reduction
        const double rate = cRate[t];
        // the dial's top (48 kHz) is "off" at any engine rate — at 88.2 / 96 kHz it must not hold every sample twice
        if (rate < 47999.0 && rate < sr * 0.999) { w.holdPh += rate / sr; if (w.holdPh >= 1.0) { w.holdPh -= 1.0; w.hold = y; } y = w.hold; }
        if (cBits[t] < 16) { const double q = cBitsQ[t]; y = std::round(clampd(y, -1.0, 1.0) * q) / q; }
        if (w.cq > 0.0) { const double q = w.cq; y = std::round(clampd(y, -1.0, 1.0) * q) / q; }   // the step's own crush
        w.out = y;
        return y;
    }

    // ---------------------------------------------------------------- sequencer
    double stepBeats(int t) const { return kVDRDivBeats[std::clamp(trkDiv[cur][t].load(std::memory_order_relaxed), 0, VDR_DIVS - 1)]; }
    double stepTime(int t, long k) const { const double sb = stepBeats(t); return patStart + double(k) * sb + ((k & 1) ? P(VDR_DR_SWING) * sb * 0.5 : 0.0); }
    void resetTracks() { for (int t = 0; t < kT; ++t) { nextIdx[t] = 0; nextBeat[t] = stepTime(t, 0); skipIdx[t] = -1; ratLeft[t] = 0; } }
    int chainIndexOf(int p) const { const int n = chainN.load(std::memory_order_relaxed); for (int i = 0; i < n; ++i) if (chain[i].load(std::memory_order_relaxed) == p) return i; return 0; }
    void nextPattern() {
        const int n = chainN.load(std::memory_order_relaxed);
        if (jumpReq.exchange(0, std::memory_order_acq_rel)) { cur = std::clamp(want.load(std::memory_order_relaxed), 0, kP - 1); chainPos = chainIndexOf(cur); return; }
        if (chainOn.load(std::memory_order_relaxed) && n > 0) { chainPos = (chainPos + 1) % n; cur = std::clamp(chain[chainPos].load(std::memory_order_relaxed), 0, kP - 1); }
    }
    void fire(int t, long k) {
        const int len = std::clamp(trkLen[cur][t].load(std::memory_order_relaxed), 1, kS);
        const int s = int(k % len);
        if (k == skipIdx[t]) { skipIdx[t] = -1; return; }
        if (step[cur][t][s][0].load(std::memory_order_relaxed) < 0.5f) return;
        const double vel = step[cur][t][s][1].load(std::memory_order_relaxed), pan = step[cur][t][s][2].load(std::memory_order_relaxed);
        const double pitch = step[cur][t][s][3].load(std::memory_order_relaxed);
        const int rat = std::clamp(int(std::lround(step[cur][t][s][4].load(std::memory_order_relaxed))), 1, 4);
        const double prob = step[cur][t][s][8].load(std::memory_order_relaxed);
        if (prob < 0.999 && double(xs(prng)) / 4294967296.0 >= prob) { ratLeft[t] = 0; return; }   // probability: this time it doesn't play
        const double cr = step[cur][t][s][5].load(std::memory_order_relaxed), sd = step[cur][t][s][6].load(std::memory_order_relaxed), sv = step[cur][t][s][7].load(std::memory_order_relaxed);
        trigger(t, vel, pan, pitch, cr, sd, sv);
        if (v[t].model == 8 && v[t].smode != 0) v[t].gateBeat = beat + stepBeats(t) / rat;   // a looping / held sample sounds for its step
        if (rat > 1) { ratLeft[t] = rat - 1; ratDt[t] = stepBeats(t) / rat; ratNext[t] = beat + ratDt[t]; ratVel[t] = vel; ratPan[t] = pan; ratPitch[t] = pitch; ratFx[t][0] = cr; ratFx[t][1] = sd; ratFx[t][2] = sv; }
        else ratLeft[t] = 0;
    }
    void sequence() {
        const int req = playReq.exchange(-1, std::memory_order_acq_rel);
        if (req == 1 && !running && !waiting) {
            waiting = true;
            const double fl = std::floor(beat);
            startAt = forceStart >= 0.0 ? forceStart : (beat - fl < 0.05 ? fl : fl + 1.0);   // start on the beat (or right now, if just past it)
            forceStart = -1.0;
            if (chainOn.load(std::memory_order_relaxed) && chainN.load(std::memory_order_relaxed) > 0) { chainPos = 0; cur = std::clamp(chain[0].load(std::memory_order_relaxed), 0, kP - 1); }
            else cur = std::clamp(want.load(std::memory_order_relaxed), 0, kP - 1);
            jumpReq.store(0, std::memory_order_relaxed);
        } else if (req == 0) { running = waiting = false; for (int t = 0; t < kT; ++t) { ratLeft[t] = 0; if (v[t].gateBeat >= 0.0) release(t); } }
        if (!running && !waiting) { cur = std::clamp(want.load(std::memory_order_relaxed), 0, kP - 1); laneNow[0] = laneNow[1] = laneNow[2] = 0.0; return; }
        if (waiting) { if (beat < startAt) return; waiting = false; running = true; patStart = startAt; resetTracks(); }
        double patLen = 4.0 * std::clamp(patBars[cur].load(std::memory_order_relaxed), 1, 4);
        if (beat < patStart - 0.5 || beat > patStart + patLen + 4.0) { patStart = std::floor(beat); resetTracks(); }   // host relocated
        if (beat >= patStart + patLen) { patStart += patLen; nextPattern(); resetTracks(); patLen = 4.0 * std::clamp(patBars[cur].load(std::memory_order_relaxed), 1, 4); }
        { const int li = std::clamp(int((beat - patStart) * 4.0), 0, std::min(kLaneSteps, int(patLen * 4.0)) - 1);   // the perform lane's 1/16 step
          for (int i = 0; i < 3; ++i) laneNow[i] = lane[cur][i][li].load(std::memory_order_relaxed); }
        for (int t = 0; t < kT; ++t) {
            int guard = 0;
            while (beat >= nextBeat[t] && nextBeat[t] < patStart + patLen && guard++ < 8) { fire(t, nextIdx[t]); ++nextIdx[t]; nextBeat[t] = stepTime(t, nextIdx[t]); }
            if (ratLeft[t] > 0 && beat >= ratNext[t]) { trigger(t, ratVel[t] * 0.85, ratPan[t], ratPitch[t], ratFx[t][0], ratFx[t][1], ratFx[t][2]); if (v[t].model == 8 && v[t].smode != 0) v[t].gateBeat = beat + ratDt[t]; --ratLeft[t]; ratNext[t] += ratDt[t]; }
            if (v[t].gateBeat >= 0.0 && beat >= v[t].gateBeat) release(t);
        }
    }

    // ---------------------------------------------------------------- render (adds into L / R)
    void control() {
        const double a = 1.0 - std::exp(-double(kCR) / (0.01 * sr));
        for (int i = 0; i < VDR_PARAM_COUNT; ++i) { const double t = target[i].load(std::memory_order_relaxed); if (kVDRParams[i].smooth) sm[i] += (t - sm[i]) * a; else sm[i] = t; }
        cAnySolo = false;
        for (int t = 0; t < kT; ++t) {
            cMute[t] = Pi(tp(t, 12)) == 1; cSolo[t] = Pi(tp(t, 13)) == 1; cAnySolo = cAnySolo || cSolo[t];
            cBits[t] = Pi(tp(t, 8)); cBitsQ[t] = std::exp2(double(cBits[t] - 1)); cRate[t] = P(tp(t, 9));
        }
        cPP = Pi(VDR_DR_DLYPP) == 1; cDiv = std::clamp(Pi(VDR_DR_DLYDIV), 0, VDR_DIVS - 1);
        cDsec = clampd(kVDRDivBeats[cDiv] * 60.0 / cBpm, 0.01, 3.0);
        cDlyGlide = 1.0 - std::exp(-1.0 / (0.05 * sr));
        cLpA = 1.0 - std::exp(-2.0 * kPi * std::min(800.0 * std::exp2(P(VDR_DR_DLYTONE) * 4.3), sr * 0.45) / sr);
        for (int t = 0; t < kT; ++t) if (v[t].active) { v[t].bph += P(tp(t, 14)) * double(kCR) / sr; if (v[t].bph >= 1.0) v[t].bph -= 1.0; voiceCoefs(t); }
        perfControl();
    }

    // ---------------------------------------------------------------- performance effects (touch strips)
    // Bits of a strip's mask: which effects it plays. The strip's value 0…1 sets each one (filter and pitch are bipolar:
    // the middle of the strip is "no change"). Untouched strips play nothing, so the drums sound exactly as without them.
    enum PerfFx { PF_STUTTER = 1, PF_DELAY = 2, PF_REVERB = 4, PF_FILTER = 8, PF_PITCH = 16, PF_GATE = 32, PF_CRUSH = 64 };
    bool perfOn = false, perfWas = false, perfArmed = false;
    double pStu = -1, pThrowD = 0, pThrowR = 0, pFilt = 0, pPitch = 0, pGate = -1, pCrush = 0;   // -1 / 0 = off
    double *stuRing[2] = {}, *stuRep[2] = {}; int stuLen = 0, stuW = 0, stuRepN = 0, stuPos = 0, stuDiv = -1; bool stuOnPrev = false, stuRec = false;
    double *psBuf[2] = {}; int psLen = 0, psW = 0; double psPh = 0.0;
    Svf pfF[2]; int pfMode = 0;
    double gateEnv = 1.0, crHold[2] = {}, crPh = 1.0, crRate = 48000.0, crQ = 0.0;
    void perfControl() {
        double a[7] = {-1, 0, 0, -1, -1, -1, 0}; bool any = false; int armed = 0;
        for (int i = 0; i < 3; ++i) {
            const int mk = stripMask[i].load(std::memory_order_relaxed); armed |= mk;
            const bool touched = stripOn[i].load(std::memory_order_relaxed) != 0;
            if (!mk || (!touched && laneNow[i] <= 0.0)) continue;
            const double x = clampd(touched ? double(stripVal[i].load(std::memory_order_relaxed)) : laneNow[i], 0.0, 1.0);
            for (int b = 0; b < 7; ++b) if (mk & (1 << b)) { a[b] = b == 1 || b == 2 || b == 6 ? std::max(a[b], x) : x; any = true; }
        }
        perfWas = perfOn; perfOn = any; perfArmed = armed != 0;   // armed: a strip has effects, so stutter and pitch keep their history
        pStu = a[0]; pThrowD = a[1]; pThrowR = a[2]; pGate = a[5]; pCrush = a[6];
        pFilt = a[3] < 0 ? 0.0 : a[3] * 2.0 - 1.0; pPitch = a[4] < 0 ? 0.0 : (a[4] * 2.0 - 1.0) * 12.0;
        if (std::fabs(pFilt) > 0.03) {
            const double fc = pFilt < 0 ? 18000.0 * std::exp2(pFilt * 7.8) : 25.0 * std::exp2(pFilt * 8.6);
            pfF[0].set(fc, 1.1, sr); pfF[1].set(fc, 1.1, sr); pfMode = pFilt < 0 ? 1 : 2;
        } else pfMode = 0;
        crRate = pCrush > 0.01 ? 48000.0 * std::exp2(-pCrush * 4.6) : 48000.0; crQ = pCrush > 0.01 ? std::exp2(15.0 - pCrush * 12.0) : 0.0;
    }
    void perf(double &l, double &r) {   // [RT] one sample of the drum bus through the performance chain
        // stutter: keep the last 4 s; while held, repeat the slice that just played (1 beat … 1/8 beat, from the strip)
        stuRing[0][stuW] = l; stuRing[1][stuW] = r;
        if (pStu >= 0.0) {
            static const double kDiv[4] = {1.0, 0.5, 0.25, 0.125};
            const int d = std::clamp(int(pStu * 4.0), 0, 3);
            if (!stuOnPrev || d != stuDiv) { stuDiv = d; stuRepN = std::clamp(int(kDiv[d] * 60.0 / cBpm * sr), 64, stuLen - 2); stuPos = 0; stuRec = true; }
            if (stuRec) {   // beat repeat: the slice from the touch onwards plays through once while it is recorded…
                stuRep[0][stuPos] = l; stuRep[1][stuPos] = r;
                if (++stuPos >= stuRepN) { stuPos = 0; stuRec = false; }
            } else {        // …then repeats until the strip is let go (short fades at the loop point)
                const int fade = std::min(64, stuRepN / 4);
                const double g = stuPos < fade ? double(stuPos) / fade : (stuPos > stuRepN - fade ? double(stuRepN - stuPos) / fade : 1.0);
                l = stuRep[0][stuPos] * g; r = stuRep[1][stuPos] * g;
                if (++stuPos >= stuRepN) stuPos = 0;
            }
            stuOnPrev = true;
        } else stuOnPrev = false;
        if (++stuW >= stuLen) stuW = 0;
        // filter: left half low-pass, right half high-pass
        if (pfMode) { double lp, bp, hp; pfF[0].run(l, lp, bp, hp); l = pfMode == 1 ? lp : hp; pfF[1].run(r, lp, bp, hp); r = pfMode == 1 ? lp : hp; }
        // pitch: two crossfaded taps sweeping a short delay line (±12 semitones)
        psBuf[0][psW] = l; psBuf[1][psW] = r;
        if (std::fabs(pPitch) > 0.05) {
            const double ratio = std::exp2(pPitch / 12.0), win = 2048.0;
            psPh += (1.0 - ratio) / win; psPh -= std::floor(psPh);
            double o[2] = {0, 0};
            for (int k = 0; k < 2; ++k) {
                const double ph = std::fmod(psPh + k * 0.5, 1.0), dl = ph * win + 2.0, g = std::sin(kPi * ph);
                double rp = double(psW) - dl; while (rp < 0) rp += psLen;
                const int i0 = int(rp) % psLen, i1 = (i0 + 1) % psLen; const double fr = rp - std::floor(rp);
                for (int c = 0; c < 2; ++c) o[c] += (psBuf[c][i0] + (psBuf[c][i1] - psBuf[c][i0]) * fr) * g;
            }
            l = o[0]; r = o[1];
        }
        if (++psW >= psLen) psW = 0;
        // bit crush + rate
        if (crQ > 0.0) {
            crPh += crRate / sr; if (crPh >= 1.0) { crPh -= 1.0; crHold[0] = std::round(clampd(l, -1, 1) * crQ) / crQ; crHold[1] = std::round(clampd(r, -1, 1) * crQ) / crQ; }
            l = crHold[0]; r = crHold[1];
        }
        // gate: on / off in time (1/4 … 1/32), 2 ms edges
        double gt = 1.0;
        if (pGate >= 0.0) { static const double kG[4] = {0.5, 0.25, 0.125, 0.0625}; const double per = kG[std::clamp(int(pGate * 4.0), 0, 3)]; gt = std::fmod(beat, per) < per * 0.5 ? 1.0 : 0.0; }
        gateEnv += (gt - gateEnv) * (1.0 - std::exp(-1.0 / (0.002 * sr)));
        l *= gateEnv; r *= gateEnv;
    }
    void publish(bool live) {
        tel[0].store(running ? 1.f : (waiting ? 0.5f : 0.f), std::memory_order_relaxed);
        tel[1].store(float(cur), std::memory_order_relaxed); tel[2].store(float(chainPos), std::memory_order_relaxed);
        posTel.store(running ? float(beat - patStart) : -1.f, std::memory_order_relaxed);
        tel[3].store(float(clampd(outEnv * 3.0, 0.0, 1.0)), std::memory_order_relaxed);
        for (int t = 0; t < kT; ++t) {
            const int len = std::clamp(trkLen[cur][t].load(std::memory_order_relaxed), 1, kS);
            tel[4 + t].store(live && running && nextIdx[t] > 0 ? float((nextIdx[t] - 1) % len) : -1.f, std::memory_order_relaxed);
            tel[4 + kT + t].store(hits[t], std::memory_order_relaxed);
            tel[4 + 2 * kT + t].store(v[t].active ? float(clampd(v[t].amp * v[t].vel, 0.0, 1.0)) : 0.f, std::memory_order_relaxed);
            spos[t].store(v[t].active && v[t].model == 8 && smp[t] && !smp[t]->d.empty() ? float(v[t].spos / double(smp[t]->d.size())) : -1.f, std::memory_order_relaxed);
        }
    }
    void render(float *L, float *R, uint32_t frames) {
        takeSamples();
        curFrame = 0;
        const bool en = enabledFlag.load(std::memory_order_relaxed) != 0;
        if (en != wasEnabled) { if (!en) { for (auto &w : v) w.active = false; running = waiting = false; clearFx(); publish(false); } wasEnabled = en; }
        if (!en) return;
        { const uint32_t ser = beatSerial.load(std::memory_order_acquire);   // follow the app / host clock (same lock as the synth)
          if (ser != beatSeen) { beatSeen = ser; const double d = hostBeat.load(std::memory_order_relaxed) - beat; if (std::fabs(d) > 0.25) beat += d; else beat += d * 0.1; } }
        const double bpm = clampd(double(tempo.load(std::memory_order_relaxed)), 20.0, 400.0), dB = bpm / 60.0 / sr;
        cBpm = bpm; cDsec = clampd(kVDRDivBeats[cDiv] * 60.0 / cBpm, 0.01, 3.0);   // tempo is read per block, the division per control tick
        takePads();
        for (uint32_t f = 0; f < frames; ++f) {
            curFrame = f;
            if (crCount == 0) control();
            crCount = (crCount + 1) % kCR;
            sequence();
            beat += dB;
            for (int t = 0; t < kT; ++t) if (offLeft[t] > 0 && --offLeft[t] == 0) moPush(0x80 | offCh[t], offNote[t], 0);
            bool any = false; for (const auto &w : v) if (w.active) { any = true; break; }
            if (!any && !perfOn && quiet > int(dlyT) + int(sr * 0.5)) continue;     // nothing playing and the tails are gone (an echo can't still be on its way)
            const bool solo = cAnySolo;
            double l = 0.0, r = 0.0, sl = 0.0, sr2 = 0.0, rl = 0.0, rr = 0.0;
            for (int t = 0; t < kT; ++t) {
                if (!v[t].active) continue;
                double y = voiceTick(t);
                if (cMute[t] || (solo && !cSolo[t])) continue;
                y *= P(tp(t, 5)) * v[t].vel * v[t].vel;
                const double yl = y * v[t].gl, yr = y * v[t].gr;
                l += yl; r += yr;
                const double ds = std::min(1.0, P(tp(t, 10)) + v[t].sdly), rs = std::min(1.0, P(tp(t, 11)) + v[t].srev);   // track send + the step's
                sl += yl * ds; sr2 += yr * ds; rl += yl * rs; rr += yr * rs;
            }
            if (perfOn) { sl += l * pThrowD; sr2 += r * pThrowD; rl += l * pThrowR; rr += r * pThrowR; }   // touch-strip throws into the delay / reverb
            if (fxZero > long(dlyLen) && sl == 0.0 && sr2 == 0.0 && rl == 0.0 && rr == 0.0) { dlyT += (cDsec * sr - dlyT) * cDlyGlide; if (dlyT < 1.0) dlyT = cDsec * sr; }   // effects hold only zeros: skip them (the delay-time glide still moves)
            else fx(l, r, sl, sr2, rl, rr, bpm);
            if (perfOn || perfWas || perfArmed) perf(l, r);
            const double w = P(VDR_DR_WARMTH), lv = P(VDR_DR_LEVEL);
            double out[2] = {l, r};
            for (int c = 0; c < 2; ++c) {
                double x = out[c];
                if (w > 0.0) { const double d = 1.0 + 5.0 * w, b = 0.12 * w; x += w * ((std::tanh(d * x + b) - std::tanh(b)) / std::sqrt(d) - x); }   // warmth
                x *= lv;
                const double y = ftz(x - dcX[c] + 0.9995 * dcY[c]); dcX[c] = x; dcY[c] = y;
                const double av = std::fabs(y);
                out[c] = av <= 0.8 ? y : (y < 0 ? -1.0 : 1.0) * (0.8 + 0.2 * std::tanh((av - 0.8) / 0.2));
            }
            const double e = std::max(std::fabs(out[0]), std::fabs(out[1]));
            outEnv = e > outEnv ? e : outEnv * 0.9997;
            if (e < 1e-5) ++quiet; else quiet = 0;
            L[f] += float(out[0]); R[f] += float(out[1]);
        }
        publish(true);
    }
    void fx(double &l, double &r, double sl, double sr2, double rl, double rr, double bpm) {
        (void)bpm;
        // delay: synced to the tempo, ping-pong optional, tone in the feedback path
        const double dsec = cDsec;
        dlyT += (dsec * sr - dlyT) * cDlyGlide;
        if (dlyT < 1.0) dlyT = dsec * sr;
        double rp = double(dlyPos) - dlyT; if (rp < 0.0) rp += dlyLen;
        const int i0 = int(rp); const double fr = rp - i0; const int i1 = (i0 + 1) % dlyLen;
        const double lpA = cLpA, fb = P(VDR_DR_DLYFB);
        for (int c = 0; c < 2; ++c) { const double d = dly[c][i0] + (dly[c][i1] - dly[c][i0]) * fr; dlyLp[c] = ftz(dlyLp[c] + (d - dlyLp[c]) * lpA); }
        if (cPP) { dly[0][dlyPos] = (sl + sr2) * 0.5 + dlyLp[1] * fb; dly[1][dlyPos] = dlyLp[0] * fb; }
        else { dly[0][dlyPos] = sl + dlyLp[0] * fb; dly[1][dlyPos] = sr2 + dlyLp[1] * fb; }
        bool nz = dly[0][dlyPos] != 0.0 || dly[1][dlyPos] != 0.0 || dlyLp[0] != 0.0 || dlyLp[1] != 0.0;   // anything non-zero read or written this sample
        dlyPos = (dlyPos + 1) % dlyLen;
        l += dlyLp[0]; r += dlyLp[1];
        // reverb (Freeverb topology)
        const double in = (rl + rr) * 0.5 * 0.015, rfb = 0.7 + P(VDR_DR_REVSIZE) * 0.28, damp = P(VDR_DR_REVDAMP) * 0.4;
        double o[2];
        for (int c = 0; c < 2; ++c) {
            double acc = 0.0;
            for (int k = 0; k < 8; ++k) {
                double *b = rvC[c][k]; int &p = rvCP[c][k];
                const double y = b[p];
                rvF[c][k] = ftz(y * (1.0 - damp) + rvF[c][k] * damp);
                b[p] = in + rvF[c][k] * rfb;
                nz = nz || y != 0.0 || b[p] != 0.0;
                if (++p >= rvCL[c][k]) p = 0;
                acc += y;
            }
            for (int k = 0; k < 4; ++k) {
                double *b = rvA[c][k]; int &p = rvAP[c][k];
                const double bo = b[p];
                b[p] = ftz(acc + bo * 0.5);
                nz = nz || bo != 0.0 || b[p] != 0.0;
                acc = bo - acc;
                if (++p >= rvAL[c][k]) p = 0;
            }
            o[c] = acc * 3.0;
        }
        l += o[0]; r += o[1];
        // zero-run bookkeeping for the skip in render(): after more than one full delay buffer (the longest line) of
        // samples that read and wrote only zeros, every line holds zeros, so running fx() would add exactly nothing
        // (the lines are position-independent while all-zero, so not advancing them changes nothing either).
        if (!nz) for (int c = 0; c < 2 && !nz; ++c) for (int k = 0; k < 8; ++k) if (rvF[c][k] != 0.0) { nz = true; break; }
        fxZero = nz ? 0 : fxZero + 1;
    }
};

}  // namespace vdr
