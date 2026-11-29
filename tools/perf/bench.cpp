// Vektur VJ real-time audio benchmark (Spectra synth + Pulse drums, the same C++ that runs on iPad).
//   c++ -std=c++17 -O2 -pthread -I../../native/Shared/DSP bench.cpp -o bench && ./bench
// Renders stress scenarios in host-sized callbacks and reports, per callback: average and worst time, and the share
// of the real-time deadline (buffer length) they use. Each configuration runs several times; the median run is shown.
// Also counts heap allocations on the audio thread (exit status 1 if there are any). Arguments: seconds per run, runs.
// Wall-clock figures depend on the machine and its load; docs/PERFORMANCE.md also gives instruction counts (callgrind).
#include "../../native/Shared/DSP/Spectra.cpp"
#include <chrono>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include <atomic>
#include <new>

// Heap allocations made on the audio thread while it renders (must stay 0): every operator new / malloc is counted
// while `gInRender` is set. (glibc lets the executable interpose malloc; __libc_malloc is the real one.)
static thread_local bool gInRender = false;
static std::atomic<long> gRtAllocs{0};
extern "C" void *__libc_malloc(size_t); extern "C" void *__libc_calloc(size_t, size_t); extern "C" void *__libc_realloc(void *, size_t); extern "C" void __libc_free(void *);
extern "C" void *malloc(size_t n) { if (gInRender) gRtAllocs.fetch_add(1, std::memory_order_relaxed); return __libc_malloc(n); }
extern "C" void *calloc(size_t a, size_t b) { if (gInRender) gRtAllocs.fetch_add(1, std::memory_order_relaxed); return __libc_calloc(a, b); }
extern "C" void *realloc(void *p, size_t n) { if (gInRender) gRtAllocs.fetch_add(1, std::memory_order_relaxed); return __libc_realloc(p, n); }
extern "C" void free(void *p) { if (gInRender && p) gRtAllocs.fetch_add(1, std::memory_order_relaxed); __libc_free(p); }
void *operator new(size_t n) { void *p = malloc(n); if (!p) throw std::bad_alloc(); return p; }
void *operator new[](size_t n) { void *p = malloc(n); if (!p) throw std::bad_alloc(); return p; }
void operator delete(void *p) noexcept { free(p); }
void operator delete[](void *p) noexcept { free(p); }
void operator delete(void *p, size_t) noexcept { free(p); }
void operator delete[](void *p, size_t) noexcept { free(p); }

static int sid(const char *k) { for (int i = 0; i < VS_PARAM_COUNT; ++i) if (!std::strcmp(kVSParams[i].key, k)) return i; std::fprintf(stderr, "?%s\n", k); return 0; }
static int did(const char *k) { for (int i = 0; i < VDR_PARAM_COUNT; ++i) if (!std::strcmp(kVDRParams[i].key, k)) return i; std::fprintf(stderr, "?%s\n", k); return 0; }
static void sp(VSSynth *s, const char *k, float v) { vs_set_param(s, sid(k), v); }
static void dp(VSSynth *s, const char *k, float v) { vdr_set_param(s, did(k), v); }
static int choice(const char *k, const char *name) { (void)k; (void)name; return 0; }

static void synthStress(VSSynth *s) {
    vs_set_enabled(s, 1);
    sp(s, "voice.count", 16); sp(s, "uni.voices", 7); sp(s, "uni.detune", .4f); sp(s, "uni.spread", 1);
    sp(s, "o1.wave", 0); sp(s, "o2.wave", 0); sp(s, "o2.sync", 1); sp(s, "ring.level", .3f); sp(s, "noise.level", .1f); sp(s, "sub.level", .4f);
    sp(s, "flt.type", 9); sp(s, "flt.res", .7f); sp(s, "flt.env", .6f); sp(s, "flt.drive", .5f);
    sp(s, "lfo1.amt", .6f); sp(s, "lfo1.rate", 5); sp(s, "lfo2.amt", .5f); sp(s, "lfo2.rate", 3); sp(s, "lfo3.amt", .5f); sp(s, "lfo3.rate", 7);
    sp(s, "menv.amt", .5f);
    for (const char *k : {"cho.mix", "pha.mix", "dly.mix", "rev.mix"}) sp(s, k, .5f);
    sp(s, "aenv.r", 2.0f);
}
static void drumStress(VSSynth *s) {
    vdr_set_enabled(s, 1);
    for (int t = 0; t < 6; ++t) {
        vdr_set_track(s, 0, t, 16, 8);   // 1/32 — every step on, ratchets on some
        for (int k = 0; k < 16; ++k) vdr_set_step(s, 0, t, k, 1, .5f + .03f * k, (k % 3 - 1) * .4f, float(k % 5 - 2), k % 4 == 3 ? 4 : 1);
        char key[16];
        std::snprintf(key, 16, "t%d.dly", t + 1); dp(s, key, .3f); std::snprintf(key, 16, "t%d.rev", t + 1); dp(s, key, .3f);
        std::snprintf(key, 16, "t%d.bits", t + 1); dp(s, key, t % 2 ? 8.f : 16.f); std::snprintf(key, 16, "t%d.rate", t + 1); dp(s, key, t % 3 ? 48000.f : 9000.f);
    }
    dp(s, "dr.swing", .3f); dp(s, "dr.warmth", .6f);
    vdr_play(s, 1);
}
static void drumDefault(VSSynth *s) {   // the factory groove with no sends: the everyday case
    vdr_set_enabled(s, 1);
    for (int k = 0; k < 16; k += 4) vdr_set_step(s, 0, 0, k, 1, .95f, 0, 0, 1);
    vdr_set_step(s, 0, 1, 4, 1, .85f, 0, 0, 1); vdr_set_step(s, 0, 1, 12, 1, .85f, 0, 0, 1);
    for (int k = 0; k < 16; k += 2) vdr_set_step(s, 0, 2, k, 1, .6f, 0, 0, 1);
    vdr_play(s, 1);
}

struct Result { double avgUs, worstUs, p99Us, loadAvg, loadWorst; };
static Result runOnce(int mode, int block, double secs) {
    VSSynth *s = vs_create(); vs_prepare(s, 48000, 4096); vs_set_tempo(s, 128.f, 0.0);
    if (mode & 1) synthStress(s);
    if (mode & 2) drumStress(s);
    if (mode & 4) drumDefault(s);
    std::vector<float> L(block), R(block);
    const int nBlocks = int(secs * 48000 / block);
    std::vector<double> t(nBlocks);
    // a chord (16 notes) held, then MIDI traffic: a note every ~10 ms, bend and mod wheel moves, pad hits
    if (mode & 1) for (int n = 0; n < 16; ++n) vs_push_midi(s, 0x90, uint8_t(36 + n * 3), 100);
    uint32_t rng = 1; int note = 40;
    for (int b = 0; b < nBlocks; ++b) {
        const double tm = double(b) * block / 48000.0;
        if (mode & 8) {
            if (b % std::max(1, 480 / block) == 0) { vs_push_midi(s, 0x80, uint8_t(note), 0); note = 40 + int((rng = rng * 1664525u + 1013904223u) >> 28); vs_push_midi(s, 0x90, uint8_t(note), 90); }
            if (b % std::max(1, 960 / block) == 0) { vs_push_midi(s, 0xE0, 0, uint8_t(64 + int(20 * std::sin(tm * 3)))); vs_push_midi(s, 0xB0, 1, uint8_t(64 + int(60 * std::sin(tm)))); }
            if (b % std::max(1, 1440 / block) == 0) vs_push_midi(s, 0x99, uint8_t(kVDRNotes[b % 6]), 110);
            if (b % std::max(1, 48000 / block) == 0) vs_set_tempo(s, 120.f + float(b % 40), tm * 2.0);
        }
        const auto t0 = std::chrono::steady_clock::now();
        gInRender = true;
        vs_render(s, L.data(), R.data(), uint32_t(block));
        gInRender = false;
        t[b] = std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t0).count();
    }
    vs_destroy(s);
    const size_t skip = size_t(nBlocks / 20);   // ignore the warm-up
    std::vector<double> u(t.begin() + skip, t.end());
    double sum = 0; for (double x : u) sum += x;
    std::sort(u.begin(), u.end());
    const double dl = block * 1000.0 / 48.0;   // deadline, µs (48 kHz)
    Result r; r.avgUs = sum / u.size(); r.worstUs = u.back(); r.p99Us = u[size_t(u.size() * 0.99)]; r.loadAvg = r.avgUs / dl * 100; r.loadWorst = r.worstUs / dl * 100;
    return r;
}
static Result median(int mode, int block, double secs, int runs) {
    std::vector<Result> rs; for (int i = 0; i < runs; ++i) rs.push_back(runOnce(mode, block, secs));
    std::sort(rs.begin(), rs.end(), [](const Result &a, const Result &b) { return a.avgUs < b.avgUs; });
    return rs[rs.size() / 2];
}
// note-on cost: one callback that receives 16 simultaneous note-ons vs the callbacks around it
static void noteOnCost() {
    VSSynth *s = vs_create(); vs_prepare(s, 48000, 4096); synthStress(s); vs_set_tempo(s, 128.f, 0.0);
    std::vector<float> L(128), R(128); double quiet = 0, burst = 0; int first = -1;
    for (int rep = 0; rep < 50; ++rep) {
        for (int i = 0; i < 20; ++i) vs_render(s, L.data(), R.data(), 128);
        auto t0 = std::chrono::steady_clock::now(); vs_render(s, L.data(), R.data(), 128); quiet += std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t0).count();
        for (int n = 0; n < 16; ++n) vs_push_midi(s, 0x90, uint8_t(30 + n * 4 + rep % 3), 110);
        t0 = std::chrono::steady_clock::now(); vs_render(s, L.data(), R.data(), 128); burst += std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t0).count();
        if (rep == 0) { for (int i = 0; i < 128; ++i) if (L[i] != 0.f && first < 0) first = i; }
        for (int n = 0; n < 16; ++n) vs_push_midi(s, 0x80, uint8_t(30 + n * 4 + rep % 3), 0);
    }
    std::printf("note-on burst: callback with 16 note-ons %.1f µs vs %.1f µs without (+%.1f µs); first sound at sample %d of the callback after the push\n",
                burst / 50, quiet / 50, (burst - quiet) / 50, first);
    vs_destroy(s);
}
int main(int argc, char **argv) {
    const double secs = argc > 1 ? std::atof(argv[1]) : 4.0; const int runs = argc > 2 ? std::atoi(argv[2]) : 3;
    struct T { const char *name; int mode; } tests[] = {
        {"A synth: 16 voices x7 unison, ladder, 3 LFOs, all FX", 1}, {"B drums: 6 tracks every 1/32, ratchets, sends, crush", 2},
        {"B' drums: factory groove, no sends", 4}, {"C combined A+B + MIDI traffic", 1 | 2 | 8}};
    std::printf("%-58s %5s %9s %9s %9s %8s %9s\n", "test (48 kHz)", "frames", "avg µs", "p99 µs", "worst µs", "avg load", "worst load");
    for (auto &t : tests) for (int block : {64, 128, 256}) {
        Result r = median(t.mode, block, secs, runs);
        std::printf("%-58s %5d %9.1f %9.1f %9.1f %7.1f%% %8.1f%%\n", t.name, block, r.avgUs, r.p99Us, r.worstUs, r.loadAvg, r.loadWorst);
    }
    noteOnCost();
    std::printf("heap allocations / frees on the audio thread during every render above: %ld\n", gRtAllocs.load());
    return gRtAllocs.load() == 0 ? 0 : 1;
}
