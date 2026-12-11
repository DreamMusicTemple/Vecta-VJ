// Host-side tests for Vektur Pulse, the drum machine inside the Spectra object (macOS or Linux):
//   c++ -std=c++17 -O2 -pthread -I.. drums_tests.cpp -o dt2 && ./dt2
#include "../Spectra.cpp"
#include <chrono>
#include <thread>
#include <atomic>
#include <cstdio>
#include <string>
#include <vector>

static int failures = 0, checks = 0;
#define CHECK(c) do { ++checks; if (!(c)) { std::printf("FAIL %s:%d  %s\n", __FILE__, __LINE__, #c); ++failures; } } while (0)
struct Buf { std::vector<float> l, r; };
static int pid(const char *key) { for (int i = 0; i < VDR_PARAM_COUNT; ++i) if (std::strcmp(kVDRParams[i].key, key) == 0) return i; std::printf("unknown %s\n", key); ++failures; return 0; }
static void setp(VSSynth *s, const char *key, float v) { vdr_set_param(s, pid(key), v); }
static VSSynth *fresh(double sr = 48000.0) { VSSynth *s = vs_create(); vs_prepare(s, sr, 4096); vdr_set_enabled(s, 1); vs_set_tempo(s, 120.f, 0.0); return s; }
static Buf run(VSSynth *s, int frames, int block = 256) {
    Buf b; b.l.assign(frames, 0.f); b.r.assign(frames, 0.f);
    for (int i = 0; i < frames; i += block) { const int n = std::min(block, frames - i); vs_render(s, &b.l[i], &b.r[i], n); }
    return b;
}
static float peak(const Buf &b, size_t from = 0, size_t to = 0) { if (!to) to = b.l.size(); float p = 0; for (size_t i = from; i < to; ++i) p = std::max(p, std::max(std::fabs(b.l[i]), std::fabs(b.r[i]))); return p; }
static double energy(const Buf &b, size_t from, size_t to, int ch = 2) { double a = 0; for (size_t i = from; i < to && i < b.l.size(); ++i) { if (ch != 1) a += b.l[i] * b.l[i]; if (ch != 0) a += b.r[i] * b.r[i]; } return a; }
static bool finite(const Buf &b) { for (size_t i = 0; i < b.l.size(); ++i) if (!std::isfinite(b.l[i]) || !std::isfinite(b.r[i])) return false; return true; }
static void hit(VSSynth *s, int track, int vel = 110) { vs_midi_rt(s, 0x99, uint8_t(kVDRNotes[track]), uint8_t(vel)); }
static void clearAll(VSSynth *s) { for (int p = 0; p < 8; ++p) for (int t = 0; t < vdr::kT; ++t) { vdr_set_track(s, p, t, 16, VDR_DEF_DIV); for (int k = 0; k < 16; ++k) vdr_set_step(s, p, t, k, 0, .8f, 0, 0, 1); } }
// sample positions where a track's hit counter increased (render in 16-frame blocks for resolution)
static std::vector<int> hitTimes(VSSynth *s, int track, int frames) {
    std::vector<int> t; float tel[VDR_TEL_COUNT]; vdr_get_telemetry(s, tel, VDR_TEL_COUNT); float h = tel[4 + vdr::kT + track];
    std::vector<float> l(16), r(16);
    for (int i = 0; i < frames; i += 16) { std::fill(l.begin(), l.end(), 0.f); std::fill(r.begin(), r.end(), 0.f); vs_render(s, l.data(), r.data(), 16);
        vdr_get_telemetry(s, tel, VDR_TEL_COUNT); if (tel[4 + vdr::kT + track] != h) { h = tel[4 + vdr::kT + track]; t.push_back(i); } }
    return t;
}

static void test_idle_and_routing() {
    VSSynth *s = vs_create(); vs_prepare(s, 48000, 4096);
    Buf b = run(s, 4800); CHECK(peak(b) == 0.f && !vs_active(s));
    vdr_set_enabled(s, 1); CHECK(vs_active(s));
    b = run(s, 4800); CHECK(peak(b) == 0.f);                                  // on, stopped, nothing played: silent
    CHECK(vs_wants_note(s, 0x99) == 1 && vs_wants_note(s, 0x90) == 0);         // channel 10 → drums; synth off: channel 1 → not ours
    vs_set_enabled(s, 1); CHECK(vs_wants_note(s, 0x90) == 1);                 // synth on (omni) takes the rest
    hit(s, 0); b = run(s, 4800); CHECK(peak(b) > 0.1f && finite(b));          // drum channel plays the kick, not the synth
    CHECK(vs_active_voices(s) == 0);
    vs_set_enabled(s, 0); vdr_set_enabled(s, 0); b = run(s, 4800); CHECK(peak(b) == 0.f);
    vs_destroy(s);
}
static void test_models() {
    for (int m = 0; m < 8; ++m) {
        VSSynth *s = fresh(); setp(s, "t1.model", float(m)); setp(s, "t1.decay", .2f); run(s, 64);
        hit(s, 0, 127); Buf b = run(s, 48000);
        CHECK(finite(b) && peak(b) > 0.05f && peak(b) <= 1.0f);
        CHECK(peak(b, 36000) < 1e-3f);                                          // decays away
        CHECK(!s->drums.v[0].active);
        setp(s, "t1.decay", 3.f); setp(s, "t1.tune", 24.f); setp(s, "t1.bend", 12.f); setp(s, "t1.snap", 1.f); setp(s, "t1.tone", 1.f); run(s, 64);
        hit(s, 0, 127); b = run(s, 24000); CHECK(finite(b) && peak(b) <= 1.0f);
        setp(s, "t1.tune", -24.f); setp(s, "t1.bend", -12.f); setp(s, "t1.tone", 0.f); run(s, 64);
        hit(s, 0, 127); b = run(s, 24000); CHECK(finite(b) && peak(b) <= 1.0f);
        vs_destroy(s);
    }
}
static void test_timing_divisions_ratchet() {
    VSSynth *s = fresh(); clearAll(s);
    for (int k = 0; k < 16; k += 4) vdr_set_step(s, 0, 0, k, 1, .9f, 0, 0, 1);   // four on the floor
    vdr_play(s, 1);
    std::vector<int> t = hitTimes(s, 0, 48000 * 2 + 100);
    CHECK(t.size() == 5);                                                     // 120 BPM: a beat every 0.5 s (0 … 2 s inclusive)
    if (t.size() == 5) { CHECK(t[0] <= 16); for (int i = 1; i < 5; ++i) CHECK(std::abs(t[i] - t[i - 1] - 24000) <= 16); }
    vdr_play(s, 0); run(s, 9600);
    // track length 3 with every step on: hits every step; a 3-step track wraps after 3 (length is per track)
    clearAll(s); vdr_set_track(s, 0, 1, 3, VDR_DEF_DIV); vdr_set_step(s, 0, 1, 0, 1, 1, 0, 0, 1);
    vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    t = hitTimes(s, 1, 48000);                                                 // 0.75 s per 3 steps → hits at 0, .375, .75 s … in one bar? (1/16 = 6000 smp)
    CHECK(t.size() >= 3); if (t.size() >= 3) CHECK(std::abs(t[2] - t[1] - 18000) <= 16);
    vdr_play(s, 0); run(s, 9600);
    // triplets: 1/8T, every step on → 3 hits a beat
    clearAll(s); vdr_set_track(s, 0, 2, 16, 3); for (int k = 0; k < 16; ++k) vdr_set_step(s, 0, 2, k, 1, .7f, 0, 0, 1);
    vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    t = hitTimes(s, 2, 48000 + 100);
    CHECK(t.size() == 7); if (t.size() >= 3) CHECK(std::abs(t[2] - t[1] - 8000) <= 16);
    vdr_play(s, 0); run(s, 9600);
    // ratchet ×4 on one 1/16 step → 4 hits 1500 samples apart
    clearAll(s); vdr_set_step(s, 0, 0, 0, 1, 1, 0, 0, 4);
    vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    t = hitTimes(s, 0, 7000);
    CHECK(t.size() == 4); if (t.size() == 4) CHECK(std::abs(t[3] - t[0] - 4500) <= 32);
    vdr_play(s, 0); run(s, 9600);
    // swing: odd 1/16 steps start later
    clearAll(s); for (int k = 0; k < 4; ++k) vdr_set_step(s, 0, 2, k, 1, .7f, 0, 0, 1); setp(s, "dr.swing", .5f); run(s, 4800);
    vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    t = hitTimes(s, 2, 25000);
    CHECK(t.size() == 4); if (t.size() == 4) { CHECK(std::abs((t[2] - t[1]) - 4500) <= 32); CHECK(std::abs((t[3] - t[2]) - 7500) <= 32); }
    vdr_play(s, 0); setp(s, "dr.swing", 0); run(s, 9600);
    vs_destroy(s);
}
static void test_step_values_and_track_fx() {
    VSSynth *s = fresh(); clearAll(s);
    // per-step pitch and the bend dial move the voice's pitch ratio
    vdr_set_step(s, 0, 0, 0, 1, 1, 0, 7, 1); vdr_play(s, 1); run(s, 600);
    CHECK(std::fabs(s->drums.v[0].ratio - std::exp2(7 / 12.0)) < 1e-3);
    setp(s, "t1.bend", -5); run(s, 4800); CHECK(std::fabs(s->drums.v[0].ratio - std::exp2(2 / 12.0)) < 1e-3 || !s->drums.v[0].active);
    vdr_play(s, 0); setp(s, "t1.bend", 0); run(s, 48000);
    // bend rate: 0 Hz holds the bend; above, the pitch swings ± the bend at that rate, starting from no bend on each hit
    setp(s, "t1.bend", 12); setp(s, "t1.brate", 4); setp(s, "t1.decay", 3); run(s, 4800);
    hit(s, 0); run(s, 16); { const double r0 = s->drums.v[0].ratio; CHECK(std::fabs(r0 - 1.0) < 0.02); }
    { double lo = 9, hi = 0; for (int i = 0; i < 300; ++i) { run(s, 64); lo = std::min(lo, s->drums.v[0].ratio); hi = std::max(hi, s->drums.v[0].ratio); }
      CHECK(hi > 1.9 && lo < 0.53); }                                         // reaches about +12 and −12 semitones within 0.4 s
    setp(s, "t1.brate", 0); run(s, 4800); CHECK(std::fabs(s->drums.v[0].ratio - 2.0) < 1e-3 || !s->drums.v[0].active);
    setp(s, "t1.bend", 0); setp(s, "t1.decay", .55f); run(s, 96000 * 2);
    // per-step pan and velocity
    clearAll(s); vdr_set_step(s, 0, 1, 0, 1, 1, -1, 0, 1); vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    Buf b = run(s, 6000); CHECK(energy(b, 0, 6000, 0) > 20 * energy(b, 0, 6000, 1));
    vdr_play(s, 0); run(s, 48000);
    clearAll(s); vdr_set_step(s, 0, 0, 0, 1, 1, 0, 0, 1); vdr_set_step(s, 0, 0, 8, 1, .3f, 0, 0, 1); vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    b = run(s, 48000); CHECK(peak(b, 0, 20000) > 4 * peak(b, 24000, 44000));   // velocity 0.3 is much quieter
    vdr_play(s, 0); run(s, 48000);
    // bit crush: 2 bits → only a few output levels before the master section
    setp(s, "t2.bits", 2); setp(s, "dr.warmth", 0); setp(s, "t2.model", 4); run(s, 64); hit(s, 1, 127);
    { std::vector<float> ys; std::vector<float> l(1), r(1); for (int i = 0; i < 2000; ++i) { l[0] = r[0] = 0; vs_render(s, l.data(), r.data(), 1); ys.push_back(float(s->drums.v[1].out)); }
      bool grid = true; for (float y : ys) if (std::fabs(y * 2 - std::round(y * 2)) > 1e-6) { std::printf("  off-grid %g\n", y); break; } for (float y : ys) if (std::fabs(y) > 1.f || std::fabs(y * 2 - std::round(y * 2)) > 1e-6) grid = false; CHECK(grid); }   // multiples of 1/2 in −1…1
    setp(s, "t2.bits", 16); setp(s, "t2.rate", 1000); run(s, 4800); hit(s, 1, 127);
    { int changes = 0; double prev = 1e9; std::vector<float> l(1), r(1); for (int i = 0; i < 4800; ++i) { l[0] = r[0] = 0; vs_render(s, l.data(), r.data(), 1); if (s->drums.v[1].out != prev) { ++changes; prev = s->drums.v[1].out; } }
      CHECK(changes <= 110 && changes >= 80); }                                // 1 kHz for 0.1 s: ~100 held values
    setp(s, "t2.rate", 48000); run(s, 48000);
    // delay send: a synced echo (1/8. at 120 BPM = 0.375 s) on the right first (ping-pong), reverb tail
    setp(s, "t1.dly", 1); setp(s, "dr.dlydiv", 4); setp(s, "dr.dlyfb", 0.3f); setp(s, "t1.decay", .05f); run(s, 4800);
    hit(s, 0, 127); b = run(s, 48000);
    CHECK(energy(b, 17500, 19500) > 0.02 * energy(b, 0, 2000));
    setp(s, "t1.dly", 0); setp(s, "dr.dlyfb", 0); run(s, 96000);
    setp(s, "t1.rev", 1); hit(s, 0, 127); b = run(s, 48000); CHECK(energy(b, 12000, 24000) > 1e-4);
    setp(s, "t1.rev", 0); run(s, 48000 * 6);
    b = run(s, 4800); CHECK(peak(b) == 0.f);                                  // tails gone: the kit goes quiet again
    if (peak(b) != 0.f) std::printf("  tail peak %g quiet %d any %d\n", peak(b), s->drums.quiet, int(s->drums.v[0].active || s->drums.v[1].active || s->drums.v[2].active || s->drums.v[3].active || s->drums.v[4].active || s->drums.v[5].active));
    // mute / solo / choke
    setp(s, "t1.mute", 1); run(s, 64); hit(s, 0); b = run(s, 4800); CHECK(peak(b) < 1e-4f); setp(s, "t1.mute", 0); run(s, 48000);
    setp(s, "t2.solo", 1); run(s, 64); hit(s, 0); b = run(s, 4800); CHECK(peak(b) < 1e-4f); setp(s, "t2.solo", 0); run(s, 48000);
    setp(s, "t4.decay", 2); hit(s, 3); run(s, 2400); CHECK(s->drums.v[3].active); hit(s, 2); run(s, 4800); CHECK(!s->drums.v[3].active);   // closed hat cuts the open hat
    // warmth stays bounded at full drive; panic silences
    setp(s, "dr.warmth", 1); for (int t = 0; t < 6; ++t) hit(s, t, 127); b = run(s, 24000); CHECK(finite(b) && peak(b) <= 1.0f);
    for (int t = 0; t < 6; ++t) hit(s, t, 127); run(s, 256); vs_panic(s); b = run(s, 4800); CHECK(peak(b, 2400) < 1e-4f);
    vs_destroy(s);
}
static void test_patterns_chain_record() {
    VSSynth *s = fresh(); clearAll(s);
    vdr_set_step(s, 0, 0, 0, 1, 1, 0, 0, 1);   // pattern 1: kick on the one
    vdr_set_step(s, 1, 1, 0, 1, 1, 0, 0, 1);   // pattern 2: snare on the one
    // loop: pattern 1 only
    vdr_select(s, 0); vdr_play(s, 1);
    std::vector<int> k = hitTimes(s, 0, 96000 * 2 + 200);
    CHECK(k.size() == 3);                                                      // one bar = 2 s at 120 BPM: 0, 2, 4 s
    vdr_play(s, 0); run(s, 9600);
    // chain 1 → 2: kick bar, snare bar, kick bar …
    const int ch[2] = {0, 1}; vdr_set_chain(s, ch, 2, 1); vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);
    float tel[VDR_TEL_COUNT];
    std::vector<int> pats; for (int bar = 0; bar < 4; ++bar) { run(s, 96000); vdr_get_telemetry(s, tel, VDR_TEL_COUNT); pats.push_back(int(tel[1])); }
    CHECK(pats.size() == 4 && pats[0] == 1 && pats[1] == 0 && pats[2] == 1 && pats[3] == 0);
    vdr_play(s, 0); run(s, 9600); vdr_set_chain(s, ch, 2, 0);
    // selecting while playing waits for the end of the pattern
    vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_select(s, 0); vdr_play(s, 1); run(s, 48000);
    vdr_select(s, 1); run(s, 24000); vdr_get_telemetry(s, tel, VDR_TEL_COUNT); CHECK(int(tel[1]) == 0);
    run(s, 48000); vdr_get_telemetry(s, tel, VDR_TEL_COUNT); CHECK(int(tel[1]) == 1);
    vdr_play(s, 0); run(s, 9600);
    // two-bar pattern
    vdr_set_bars(s, 1, 2); vdr_set_track(s, 1, 1, 16, 2); vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_play(s, 1);   // 16 eighths = 2 bars
    k = hitTimes(s, 1, 96000 * 4 + 200); CHECK(k.size() == 3 && (k.size() < 3 || std::abs(k[2] - k[1] - 192000) <= 16));
    vdr_play(s, 0); run(s, 9600); vdr_set_bars(s, 1, 1);
    // recording: a pad hit just before step 5 writes step 5 (quantised), sounds once, and is reported to the UI
    clearAll(s); vdr_select(s, 0); vs_set_tempo(s, 120.f, 0.0); run(s, 64); vdr_set_record(s, 1); vdr_play(s, 1);
    run(s, 4 * 6000 - 1200);                                                  // 0.025 s early
    hit(s, 4, 100);
    std::vector<int> t = hitTimes(s, 4, 6000);
    CHECK(t.size() == 1);                                                      // no double trigger when the playhead reaches it
    int p, tr, st; float vel;
    CHECK(vdr_pop_record(s, &p, &tr, &st, &vel) == 1 && p == 0 && tr == 4 && st == 4 && std::fabs(vel - 100 / 127.f) < 1e-3);
    CHECK(vdr_pop_record(s, &p, &tr, &st, &vel) == 0);
    t = hitTimes(s, 4, 96000); CHECK(t.size() == 1);                           // and plays on the next pass
    vdr_set_record(s, 0); vdr_play(s, 0);
    vs_destroy(s);
}
static void test_cpu() {
    VSSynth *s = fresh(); clearAll(s);
    for (int t = 0; t < vdr::kT; ++t) { vdr_set_track(s, 0, t, 16, 8); setp(s, ("t" + std::to_string(t + 1) + ".dly").c_str(), .3f); setp(s, ("t" + std::to_string(t + 1) + ".rev").c_str(), .3f);
        for (int k = 0; k < 16; ++k) vdr_set_step(s, 0, t, k, 1, .8f, 0, 0, k % 4 == 3 ? 4 : 1); }
    vdr_play(s, 1);
    auto t0 = std::chrono::steady_clock::now(); Buf b = run(s, 48000 * 5);
    const double el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    std::printf("  busiest kit (16 tracks, every 1/32 step, ratchets, delay + reverb): %.1f%% of one core\n", 100 * el / 5);
    CHECK(finite(b) && peak(b) <= 1.0f);
    vdr_play(s, 0); run(s, 48000 * 6);
    t0 = std::chrono::steady_clock::now(); run(s, 48000 * 5);
    std::printf("  on, stopped, silent: %.2f%% of one core\n", 100 * std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count() / 5);
    vs_destroy(s);
}
// Per-step crush / delay / reverb and probability.
static void test_step_fx_probability() {
    // probability: 0 never plays, 1 always, 0.5 about half the time (deterministic generator)
    for (float pr : {0.f, 1.f, .5f}) {
        VSSynth *s = fresh(); clearAll(s);
        for (int k = 0; k < 16; ++k) { vdr_set_step(s, 0, 0, k, 1, .8f, 0, 0, 1); vdr_set_step_fx(s, 0, 0, k, 0, 0, 0, pr); }
        vdr_select(s, 0); vdr_play(s, 1);
        const auto h = hitTimes(s, 0, 48000 * 8);   // 4 bars at 120 = 64 steps
        if (pr == 0.f) CHECK(h.empty());
        else if (pr == 1.f) CHECK(h.size() >= 62 && h.size() <= 65);
        else CHECK(h.size() > 20 && h.size() < 44);
        vs_destroy(s);
    }
    // a skipped step also skips its ratchets
    { VSSynth *s = fresh(); clearAll(s); vdr_set_step(s, 0, 0, 0, 1, .8f, 0, 0, 4); vdr_set_step_fx(s, 0, 0, 0, 0, 0, 0, 0.f);
      vdr_select(s, 0); vdr_play(s, 1); CHECK(hitTimes(s, 0, 48000 * 2).empty()); vs_destroy(s); }
    // crush: a fully crushed step has few distinct levels; an uncrushed one has many
    auto levels = [](float crush) {
        VSSynth *s = fresh(); clearAll(s); setp(s, "t1.model", 5); setp(s, "dr.warmth", 0); setp(s, "dr.level", 1);
        vdr_set_step(s, 0, 0, 0, 1, 1.f, 0, 0, 1); vdr_set_step_fx(s, 0, 0, 0, crush, 0, 0, 1);
        vdr_select(s, 0); vdr_play(s, 1);
        float tel[VDR_TEL_COUNT]; int guard = 0; do { run(s, 16); vdr_get_telemetry(s, tel, VDR_TEL_COUNT); } while (tel[4 + 6] < 1 && ++guard < 20000);
        const double cq = s->drums.v[0].cq; std::vector<double> u;   // the voice's own output (before the master DC filter)
        for (int i = 0; i < 4800; ++i) { run(s, 1, 1); u.push_back(s->drums.v[0].out); }
        vs_destroy(s);
        std::sort(u.begin(), u.end()); return std::make_pair(cq, int(std::unique(u.begin(), u.end()) - u.begin()));
    };
    const auto c0 = levels(0.f), c1 = levels(1.f);
    CHECK(c0.first == 0.0 && c1.first == 2.0);   // crush 1 = 2 bits (quantiser 2)
    CHECK(c1.second < c0.second / 4);
    // sends: a step's delay send leaves echoes after the dry hit even with the track send at 0
    auto tail = [](float dly, float rev) {
        VSSynth *s = fresh(); clearAll(s); setp(s, "t1.decay", .05f); setp(s, "dr.dlydiv", 2); setp(s, "dr.dlyfb", .3f);
        vdr_set_step(s, 0, 0, 0, 1, 1.f, 0, 0, 1); vdr_set_step_fx(s, 0, 0, 0, 0, dly, rev, 1);
        vdr_set_track(s, 0, 0, 16, 0);   // quarter-note steps: one hit per beat … only step 1 is on, so one hit per 4 beats
        vdr_select(s, 0); vdr_play(s, 1);
        Buf b = run(s, 48000 * 2); vs_destroy(s);
        return energy(b, 48000 * 1 / 2 + 12000, 48000 * 2);   // well after the first hit's dry sound
    };
    const double dry = tail(0, 0), echo = tail(1, 0), verb = tail(0, 1);
    CHECK(echo > dry * 50 + 1e-6); CHECK(verb > dry * 50 + 1e-6);
}

// Imported samples: playback, pitch, removal, swapping while playing, and that the old buffers are freed.
static void test_samples() {
    VSSynth *s = fresh(); clearAll(s);
    std::vector<float> d(24000); for (size_t i = 0; i < d.size(); ++i) d[i] = float(0.8 * std::sin(2.0 * kPi * 440.0 * double(i) / 48000.0));
    CHECK(vdr_set_sample(s, 1, d.data(), int(d.size()), 48000.0) == 1);
    setp(s, "t2.decay", 3.f); setp(s, "t2.tone", 1.f); setp(s, "dr.warmth", 0); setp(s, "t2.level", 1); setp(s, "t2.pan", 0);
    auto lasts = [&](int maxFrames) { int n = 0; while (s->drums.v[1].active && n < maxFrames) { run(s, 16, 16); n += 16; } return n; };
    run(s, 256); hit(s, 1, 127); Buf b = run(s, 12000);
    CHECK(s->drums.smp[1] != nullptr && finite(b));
    CHECK(peak(b) > 0.2f);                     // plays the sample …
    int len = 12000 + lasts(48000); CHECK(len >= 23900 && len <= 24100);   // … to its end (half a second), then stops
    // pitch: +12 st plays it in half the time
    setp(s, "t2.tune", 12.f); run(s, 9600); hit(s, 1, 127);
    len = lasts(48000); CHECK(len >= 11900 && len <= 12100);
    // a shorter decay fades it
    setp(s, "t2.tune", 0.f); setp(s, "t2.decay", .05f); run(s, 9600); hit(s, 1, 127);
    len = lasts(48000); CHECK(len < 6000);    // faded out long before the end
    // swap while playing (no crash, old buffer handed back and freed), then remove
    setp(s, "t2.decay", 3.f); run(s, 256); hit(s, 1, 127); run(s, 512);
    std::vector<float> d2(4800, 0.5f);
    for (int i = 0; i < 50; ++i) { vdr_set_sample(s, 1, d2.data(), int(d2.size()), 22050.0); run(s, 64); vdr_collect(s); }
    CHECK(s->drums.smp[1] != nullptr && s->drums.smp[1]->rate == 22050.0);
    vdr_set_sample(s, 1, nullptr, 0, 0); run(s, 64); vdr_collect(s);
    CHECK(s->drums.smp[1] == nullptr);
    hit(s, 1, 127); b = run(s, 4800); CHECK(peak(b) > 0.05f && s->drums.v[1].model == 1);   // back to the snare model
    // a long file is capped at 30 s
    std::vector<float> big(48000 * 40, 0.1f); vdr_set_sample(s, 2, big.data(), int(big.size()), 48000.0); run(s, 64);
    CHECK(s->drums.smp[2] && s->drums.smp[2]->d.size() == size_t(48000 * 30));
    vs_destroy(s);   // frees what is left (ASan run checks for leaks)
}

// Samples handed over while the audio thread renders and plays them (run under ThreadSanitizer in CI).
static void test_sample_threads() {
    VSSynth *s = fresh(); clearAll(s);
    for (int k = 0; k < 16; ++k) vdr_set_step(s, 0, 1, k, 1, .9f, 0, 0, 2);
    setp(s, "t2.decay", 3.f); vdr_select(s, 0); vdr_play(s, 1);
    std::atomic<bool> stop{false};
    std::thread rt([&] { std::vector<float> l(128), r(128); while (!stop) vs_render(s, l.data(), r.data(), 128); });
    std::vector<float> a(9600, .3f), b(2400, -.4f);
    for (int i = 0; i < 400; ++i) { vdr_set_sample(s, 1, i % 3 == 2 ? nullptr : (i % 2 ? a.data() : b.data()), i % 2 ? 9600 : 2400, i % 2 ? 44100.0 : 22050.0); vdr_collect(s); if (i % 16 == 0) std::this_thread::yield(); }
    std::this_thread::sleep_for(std::chrono::milliseconds(30));
    stop = true; rt.join();
    vdr_collect(s); CHECK(true);
    vs_destroy(s);
}

// Rate at its top (48 kHz, the default) is off at any engine rate: at 96 kHz the voice must not be held in pairs.
static void test_rate_off_at_96k() {
    for (double sr : {44100.0, 48000.0, 88200.0, 96000.0}) {
        VSSynth *s = vs_create(); vs_prepare(s, sr, 512); vdr_set_enabled(s, 1); clearAll(s);
        setp(s, "t2.decay", 1.f); run(s, 4800); hit(s, 1, 127);
        int same = 0, n = 0; double prev = 1e9;
        for (int i = 0; i < 4000; ++i) { run(s, 1, 1); const double o = s->drums.v[1].out; if (i > 10) { same += o == prev; ++n; } prev = o; }
        CHECK(same < n / 20);                                   // not sample-and-held
        setp(s, "t2.rate", 8000.f); run(s, 9600); hit(s, 1, 127); same = 0; n = 0; prev = 1e9;
        for (int i = 0; i < 4000; ++i) { run(s, 1, 1); const double o = s->drums.v[1].out; if (i > 10) { same += o == prev; ++n; } prev = o; }
        CHECK(same > n / 2);                                    // a low rate still holds
        vs_destroy(s);
    }
}

// MPC: sample play modes, ADSR release, reverse, mute groups, pad queue + recording, MIDI out, touch strips
static double rms(const Buf &b) { return std::sqrt(energy(b, 0, b.l.size()) / std::max<size_t>(1, 2 * b.l.size())); }
static void test_mpc() {
    VSSynth *s = fresh();
    std::vector<float> smp(24000); for (int i = 0; i < 24000; ++i) smp[i] = float(std::sin(i * 0.05) * 0.8);
    vdr_set_sample(s, 7, smp.data(), int(smp.size()), 48000); run(s, 256);
    setp(s, "t8.sstart", .2f); setp(s, "t8.send", .4f);            // a 0.1 s region
    double held[4];
    for (int m = 0; m < 4; ++m) {
        setp(s, "t8.smode", float(m)); setp(s, "t8.srel", .3f);
        vdr_pad(s, 7, .9f); Buf a = run(s, 48000); vdr_pad(s, 7, 0); Buf b = run(s, 24000); Buf c = run(s, 48000);
        CHECK(finite(a) && finite(b) && finite(c)); held[m] = rms(a);
        CHECK(peak(c) < 1e-4f);                                     // everything has ended a second after release
        if (m == 1 || m == 2) CHECK(rms(b) > 0.01);                 // loop / ping-pong: still sounding, in release
    }
    CHECK(held[1] > held[0] * 3 && held[2] > held[0] * 3);          // looping keeps sounding while held; a one shot ends after 0.1 s
    setp(s, "t8.smode", 0); setp(s, "t8.srev", 1); vdr_pad(s, 7, .9f); Buf r = run(s, 9600); CHECK(peak(r) > .05f && finite(r));
    // mute group: pad 9 cuts pad 8
    vdr_set_sample(s, 8, smp.data(), int(smp.size()), 48000); run(s, 256);
    setp(s, "t8.srev", 0); setp(s, "t8.smode", 1); setp(s, "t8.choke", 2); setp(s, "t9.choke", 2); setp(s, "t9.smode", 0);
    vdr_pad(s, 7, 1); run(s, 4800); vdr_pad(s, 8, 1); run(s, 4800); CHECK(!s->drums.v[7].active);
    // pads record while REC is on and the pattern plays
    clearAll(s); vdr_set_record(s, 1); vdr_play(s, 1); run(s, 48000);
    vdr_pad(s, 12, 1); run(s, 4800); int p, t, st; float v; int n = 0; while (vdr_pop_record(s, &p, &t, &st, &v)) { CHECK(t == 12); ++n; }
    CHECK(n == 1); vdr_set_record(s, 0); vdr_play(s, 0); run(s, 4800);
    // MIDI out: off by default, then a note-on and its note-off on the chosen channel; MIDI in is not echoed
    uint32_t msg, fr; vdr_pad(s, 0, 1); run(s, 9600); CHECK(!vdr_pop_midi_out(s, &msg, &fr));
    setp(s, "dr.mout", 1); setp(s, "dr.moch", 3); vdr_pad(s, 0, .8f); run(s, 9600);
    CHECK(vdr_pop_midi_out(s, &msg, &fr) && msg == (0x92u | (36u << 8) | (102u << 16)));
    CHECK(vdr_pop_midi_out(s, &msg, &fr) && (msg & 0xFF) == 0x82 && ((msg >> 8) & 0xFF) == 36);
    hit(s, 0); run(s, 9600); CHECK(!vdr_pop_midi_out(s, &msg, &fr));
    setp(s, "dr.map", 1); setp(s, "dr.mout", 0); vs_midi_rt(s, 0x99, 36 + 15, 100); run(s, 256); CHECK(s->drums.v[15].active);
    // touch strips: each effect changes the sound while touched and lets go cleanly
    for (int b = 0; b < 7; ++b) {
        vdr_set_strip_fx(s, 0, 1 << b);
        vdr_set_strip(s, 0, .15f, 1); vdr_pad(s, 0, 1); Buf x = run(s, 24000);
        vdr_set_strip(s, 0, .85f, 1); vdr_pad(s, 1, 1); Buf y = run(s, 24000);
        vdr_set_strip(s, 0, .5f, 0); Buf z = run(s, 48000 * 3);
        CHECK(finite(x) && finite(y) && finite(z) && peak(x) <= 1.f && peak(y) <= 1.f);
    }
    vdr_set_strip_fx(s, 0, 0);
    vs_destroy(s);
}

int main() {
    test_rate_off_at_96k(); test_mpc();
    test_step_fx_probability(); test_samples(); test_sample_threads();
    test_idle_and_routing(); test_models(); test_timing_divisions_ratchet(); test_step_values_and_track_fx(); test_patterns_chain_record(); test_cpu();
    std::printf("%s — %d checks, %d failures\n", failures ? "FAILED" : "all Pulse tests passed", checks, failures);
    return failures ? 1 : 0;
}
