// Host-side tests for the Vektur Spectra engine (runs on macOS or Linux):
//   c++ -std=c++17 -O2 -pthread -I.. spectra_tests.cpp -o st && ./st
// The engine source is included directly so the tests can look inside voices (note stacks, envelope stages).
#include "../Spectra.cpp"

#include <chrono>
#include <complex>
#include <cstdio>
#include <thread>
#include <vector>

static int failures = 0, checks = 0;
#define CHECK(c) do { ++checks; if (!(c)) { std::printf("FAIL %s:%d  %s\n", __FILE__, __LINE__, #c); ++failures; } } while (0)

struct Buf { std::vector<float> l, r; };

static VSSynth *fresh(double sr = 48000.0) {
    VSSynth *s = vs_create();
    vs_prepare(s, sr, 4096);
    vs_set_enabled(s, 1);
    return s;
}
static void setp(VSSynth *s, const char *key, float v) {
    for (int i = 0; i < VS_PARAM_COUNT; ++i) if (std::strcmp(kVSParams[i].key, key) == 0) { vs_set_param(s, i, v); return; }
    std::printf("unknown param %s\n", key); ++failures;
}
static Buf run(VSSynth *s, int frames, int block = 256) {
    Buf b; b.l.resize(frames); b.r.resize(frames);
    for (int i = 0; i < frames; i += block) { const int n = std::min(block, frames - i); vs_render(s, &b.l[i], &b.r[i], n); }
    return b;
}
static void on(VSSynth *s, int n, int vel = 100, int ch = 0) { vs_midi_rt(s, uint8_t(0x90 | ch), uint8_t(n), uint8_t(vel)); }
static void off(VSSynth *s, int n, int ch = 0) { vs_midi_rt(s, uint8_t(0x80 | ch), uint8_t(n), 0); }
static bool finite(const Buf &b) { for (size_t i = 0; i < b.l.size(); ++i) if (!std::isfinite(b.l[i]) || !std::isfinite(b.r[i])) return false; return true; }
static float peak(const Buf &b) { float p = 0; for (size_t i = 0; i < b.l.size(); ++i) p = std::max(p, std::max(std::fabs(b.l[i]), std::fabs(b.r[i]))); return p; }
static double rms(const Buf &b, size_t from = 0) { double a = 0; size_t n = 0; for (size_t i = from; i < b.l.size(); ++i) { a += b.l[i] * b.l[i]; ++n; } return n ? std::sqrt(a / n) : 0; }
static double maxStep(const Buf &b, size_t from = 0, size_t to = 0) { if (!to) to = b.l.size(); double m = 0; for (size_t i = from + 1; i < to; ++i) m = std::max(m, double(std::fabs(b.l[i] - b.l[i - 1]))); return m; }
static double freqOf(const Buf &b, double sr, size_t from) {   // zero-crossing frequency estimate (rising edges, interpolated)
    double first = -1, last = -1; int n = 0;
    for (size_t i = from + 1; i < b.l.size(); ++i) if (b.l[i - 1] < 0 && b.l[i] >= 0) { const double t = (i - 1) + b.l[i - 1] / (b.l[i - 1] - b.l[i]); if (first < 0) first = t; last = t; ++n; }
    return n > 1 ? (n - 1) * sr / (last - first) : 0;
}

static void test_idle_and_disable() {
    VSSynth *s = fresh();
    Buf b = run(s, 4800);
    CHECK(peak(b) == 0.f);
    CHECK(vs_active_voices(s) == 0);
    on(s, 60); run(s, 4800); CHECK(vs_active_voices(s) == 1);
    vs_set_enabled(s, 0);
    b = run(s, 512);
    CHECK(peak(b) == 0.f && vs_active_voices(s) == 0);           // switching off silences and frees every voice
    vs_set_enabled(s, 1); b = run(s, 4800); CHECK(peak(b) == 0.f);  // and nothing comes back on its own
    vs_destroy(s);
}

static void test_tuning() {
    const double rates[] = {44100.0, 48000.0, 96000.0};
    for (double sr : rates) {
        VSSynth *s = fresh(sr);
        setp(s, "o1.wave", 4); setp(s, "o2.level", 0); setp(s, "flt.cutoff", 20000); setp(s, "flt.type", 0); setp(s, "flt.env", 0); setp(s, "flt.key", 0);
        on(s, 69); Buf b = run(s, int(sr));
        const double f = freqOf(b, sr, size_t(sr * 0.2));
        CHECK(std::fabs(f - 440.0) < 0.5);
        off(s, 69); setp(s, "o1.oct", 1); setp(s, "o1.semi", 0);
        run(s, int(sr * 0.5));
        on(s, 57); b = run(s, int(sr));                               // A3 one octave up = 440
        CHECK(std::fabs(freqOf(b, sr, size_t(sr * 0.2)) - 440.0) < 0.5);
        vs_destroy(s);
    }
    VSSynth *s = fresh();
    setp(s, "o1.wave", 4); setp(s, "o2.level", 0); setp(s, "flt.cutoff", 20000); setp(s, "flt.type", 0); setp(s, "flt.env", 0); setp(s, "flt.key", 0);
    setp(s, "o1.semi", 7); setp(s, "o1.fine", 50);
    on(s, 69); Buf b = run(s, 48000);
    CHECK(std::fabs(freqOf(b, 48000, 9600) - 440.0 * std::exp2(7.5 / 12.0)) < 1.0);
    vs_destroy(s);
}

static void test_waves_and_filters() {
    for (int w = 0; w < 6; ++w) for (int note : {36, 60, 96}) {
        VSSynth *s = fresh();
        setp(s, "o1.wave", w); setp(s, "o2.wave", (w + 2) % 6); setp(s, "uni.voices", 3); setp(s, "o2.sync", float(w % 2));
        on(s, note); Buf b = run(s, 24000);
        CHECK(finite(b) && peak(b) <= 1.0f && rms(b, 4800) > 0.01);
        vs_destroy(s);
    }
    for (int f = 0; f < 12; ++f) for (float res : {0.f, 0.7f, 1.f}) {
        VSSynth *s = fresh();
        setp(s, "flt.type", f); setp(s, "flt.res", res); setp(s, "flt.drive", 1); setp(s, "flt.sat", 1); setp(s, "mix.drive", 1);
        setp(s, "noise.level", 1); setp(s, "sub.level", 1); setp(s, "ring.level", 1);
        on(s, 40, 127); on(s, 52, 127); on(s, 64, 127); on(s, 76, 127);
        setp(s, "flt.cutoff", 20); Buf b1 = run(s, 4800);
        setp(s, "flt.cutoff", 20000); Buf b2 = run(s, 4800);               // sweep up through everything
        setp(s, "flt.cutoff", 300); Buf b3 = run(s, 9600);
        CHECK(finite(b1) && finite(b2) && finite(b3));
        CHECK(peak(b1) <= 1.0f && peak(b2) <= 1.0f && peak(b3) <= 1.0f);
        CHECK(rms(b3) > 1e-4);
        vs_destroy(s);
    }
}

static void test_self_oscillation() {   // ladder at full resonance rings on its own (no input) without running away
    VSSynth *s = fresh();
    setp(s, "flt.type", 9); setp(s, "flt.res", 1); setp(s, "flt.cutoff", 800); setp(s, "o1.level", 0); setp(s, "o2.level", 0); setp(s, "noise.level", 0.02f);
    on(s, 60); Buf b = run(s, 48000);
    CHECK(finite(b) && peak(b) <= 1.0f && rms(b, 24000) > 0.004);       // ~40× the noise it is fed
    setp(s, "flt.res", 0.5f); run(s, 24000); Buf q = run(s, 24000);
    CHECK(rms(q) < 0.001);                                             // and stops ringing when resonance comes down
    vs_destroy(s);
}

static double aliasRatioDb(bool bandLimited) {   // saw at 2093 Hz: power off the harmonic series vs on it
    const int N = 8192; const double sr = 48000, f0 = 2093.0;
    std::vector<double> x(N);
    double ph = 0, dt = f0 / sr;
    for (int i = 0; i < N; ++i) { x[i] = bandLimited ? blWave(W_SAW, ph, dt, .5, .5) : naiveWave(W_SAW, ph, .5, .5); ph += dt; if (ph >= 1) ph -= 1; }
    double on = 0, offp = 0;
    for (int k = 1; k < N / 2; ++k) {
        std::complex<double> acc = 0;
        const double hz = k * sr / N;
        for (int i = 0; i < N; ++i) { const double win = 0.5 - 0.5 * std::cos(2 * kPi * i / (N - 1)); acc += x[i] * win * std::polar(1.0, -2 * kPi * k * i / N); }
        const double p = std::norm(acc);
        const double h = hz / f0; const double d = std::fabs(h - std::round(h)) * f0;
        if (hz > 16000) continue;                              // audible band only
        (d < 3 * sr / N ? on : offp) += p;
    }
    return 10 * std::log10(offp / on);
}

static void test_aliasing() {
    const double naive = aliasRatioDb(false), bl = aliasRatioDb(true);
    std::printf("  saw 2093 Hz aliasing below 16 kHz: naive %.1f dB, band-limited %.1f dB\n", naive, bl);
    CHECK(bl < naive - 10.0);
    CHECK(bl < -30.0);
}

static void test_voices() {
    VSSynth *s = fresh();
    setp(s, "voice.count", 4); setp(s, "aenv.r", 0.05f);
    for (int n = 60; n < 70; ++n) on(s, n);                       // 10 notes into 4 voices
    run(s, 4800);
    CHECK(vs_active_voices(s) <= 4);
    for (int n = 60; n < 70; ++n) off(s, n);
    run(s, 48000);
    CHECK(vs_active_voices(s) == 0);                              // nothing left hanging
    for (int i = 0; i < 100; ++i) { on(s, 64); run(s, 64); }      // the same note hammered: one voice
    CHECK(vs_active_voices(s) == 1);
    off(s, 64); run(s, 48000); CHECK(vs_active_voices(s) == 0);
    for (int i = 0; i < 200; ++i) { on(s, 40 + (i * 7) % 40); run(s, 32); off(s, 40 + (i * 7) % 40); }
    run(s, 48000); CHECK(vs_active_voices(s) == 0);               // fast random trills never stick
    vs_destroy(s);
}

static void test_steal_is_click_free() {
    VSSynth *s = fresh();
    setp(s, "voice.count", 1); setp(s, "o1.wave", 4); setp(s, "o2.level", 0); setp(s, "flt.cutoff", 20000); setp(s, "flt.type", 0); setp(s, "aenv.a", 0.005f);
    on(s, 45); run(s, 9600);
    Buf ref = run(s, 4800);
    on(s, 47); Buf b = run(s, 4800);                              // steals the only voice
    CHECK(maxStep(b) < maxStep(ref) * 2.0 + 0.01);
    vs_destroy(s);
}

static void test_mono_legato_drone_pedal() {
    VSSynth *s = fresh();
    setp(s, "voice.mode", 1);
    on(s, 60); run(s, 480); on(s, 64); run(s, 480);
    CHECK(s->v[0].note == 64 && vs_active_voices(s) == 1);
    off(s, 64); run(s, 480);
    CHECK(s->v[0].note == 60 && s->v[0].gate);                    // falls back to the held note
    off(s, 60); run(s, 48000); CHECK(vs_active_voices(s) == 0);
    setp(s, "voice.mode", 2); setp(s, "aenv.a", 0.5f);             // legato: no envelope restart on overlapping notes
    on(s, 60); run(s, 48000); const int stBefore = s->v[0].ae.stage; on(s, 67); run(s, 64);
    CHECK(stBefore >= 2 && s->v[0].ae.stage >= 2 && s->v[0].note == 67);
    off(s, 67); off(s, 60); run(s, 48000);
    setp(s, "voice.mode", 1); setp(s, "voice.prio", 1);             // low-note priority
    on(s, 60); on(s, 55); on(s, 70); run(s, 480); CHECK(s->v[0].note == 55);
    off(s, 55); off(s, 60); off(s, 70); run(s, 48000);
    setp(s, "voice.mode", 3); setp(s, "aenv.a", 0.005f);            // drone: notes hold until played again
    on(s, 48); off(s, 48); run(s, 48000); CHECK(vs_active_voices(s) == 1);
    on(s, 48); run(s, 48000); CHECK(vs_active_voices(s) == 0);
    setp(s, "voice.mode", 0);                                        // sustain pedal
    vs_midi_rt(s, 0xB0, 64, 127); on(s, 60); off(s, 60); run(s, 48000);
    CHECK(vs_active_voices(s) == 1);
    vs_midi_rt(s, 0xB0, 64, 0); run(s, 48000);
    CHECK(vs_active_voices(s) == 0);
    vs_destroy(s);
}

static void test_channel_filter_and_panic() {
    VSSynth *s = fresh();
    setp(s, "midi.ch", 3);                                         // channel 3 only
    on(s, 60, 100, 0); run(s, 480); CHECK(vs_active_voices(s) == 0);
    CHECK(vs_wants_note(s, 0x92) == 1 && vs_wants_note(s, 0x90) == 0 && vs_wants_note(s, 0xB2) == 0);
    on(s, 60, 100, 2); run(s, 480); CHECK(vs_active_voices(s) == 1);
    vs_panic(s); run(s, 64); CHECK(vs_active_voices(s) == 0);
    vs_destroy(s);
}

static void test_threaded_midi() {     // main thread pushes notes while the render thread runs: no crash, no stuck notes
    VSSynth *s = fresh();
    std::atomic<bool> stop{false};
    std::thread rt([&] { std::vector<float> l(128), r(128); while (!stop) vs_render(s, l.data(), r.data(), 128); });
    for (int i = 0; i < 20000; ++i) { const uint8_t n = uint8_t(36 + i % 48); vs_push_midi(s, 0x90, n, 90); vs_push_midi(s, 0x80, n, 0); if (i % 64 == 0) std::this_thread::yield(); }
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
    stop = true; rt.join();
    run(s, 96000);
    CHECK(vs_active_voices(s) == 0);
    vs_destroy(s);
}

// Two producers at once — the main thread (vs_push_midi) and the CoreMIDI input thread (vs_push_midi_input) — while the
// render thread runs: each queue stays single-producer, nothing crashes, no note is left hanging, and a note pushed on
// the input queue sounds at the next render call.
static void test_two_producer_midi() {
    VSSynth *s = fresh();
    std::atomic<bool> stop{false};
    std::thread rt([&] { std::vector<float> l(128), r(128); while (!stop) vs_render(s, l.data(), r.data(), 128); });
    std::thread in([&] { for (int i = 0; i < 20000; ++i) { const uint8_t n = uint8_t(84 + i % 24); vs_push_midi_input(s, 0x90, n, 90); vs_push_midi_input(s, 0x80, n, 0); if (i % 64 == 0) std::this_thread::yield(); } });
    for (int i = 0; i < 20000; ++i) { const uint8_t n = uint8_t(36 + i % 48); vs_push_midi(s, 0x90, n, 90); vs_push_midi(s, 0x80, n, 0); if (i % 64 == 0) std::this_thread::yield(); }
    in.join();
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
    stop = true; rt.join();
    run(s, 96000);
    CHECK(vs_active_voices(s) == 0);
    vs_push_midi_input(s, 0x90, 60, 100);
    run(s, 64);
    CHECK(vs_active_voices(s) == 1);
    vs_destroy(s);
}

static void test_param_jumps_and_dc() {
    VSSynth *s = fresh();
    setp(s, "o1.wave", 4); setp(s, "o2.level", 0); setp(s, "flt.type", 1); setp(s, "flt.cutoff", 200); setp(s, "flt.env", 0);
    on(s, 45); run(s, 24000);
    Buf ref = run(s, 4800);
    setp(s, "flt.cutoff", 20000); setp(s, "o1.level", 1); setp(s, "mix.level", 1);   // big instant jumps are smoothed
    Buf b = run(s, 4800);
    CHECK(maxStep(b) < 0.2);
    (void)ref;
    off(s, 45); run(s, 48000);
    setp(s, "o1.wave", 2); setp(s, "o1.pw", 0.1f); setp(s, "flt.cutoff", 20000);       // very asymmetric pulse: DC removed
    on(s, 48); run(s, 48000); Buf d = run(s, 48000);
    double mean = 0; for (float x : d.l) mean += x; mean /= d.l.size();
    CHECK(std::fabs(mean) < 0.005);
    vs_destroy(s);
}

static void test_glide() {
    VSSynth *s = fresh();
    setp(s, "voice.mode", 1); setp(s, "glide.time", 0.5f);
    on(s, 48); run(s, 9600); on(s, 60); run(s, 480);
    const double mid = s->v[0].curNote;
    CHECK(mid > 48.2 && mid < 59.8);                               // still on its way
    run(s, 96000); CHECK(std::fabs(s->v[0].curNote - 60.0) < 0.01);
    vs_destroy(s);
}

static void test_cpu() {
    VSSynth *s = fresh();
    setp(s, "uni.voices", 7); setp(s, "voice.count", 16); setp(s, "flt.type", 9); setp(s, "flt.os", 1); setp(s, "sub.level", .5f); setp(s, "noise.level", .3f);
    setp(s, "aenv.r", 10);
    for (int n = 0; n < 16; ++n) on(s, 40 + n * 3);
    const int secs = 5;
    auto t0 = std::chrono::steady_clock::now();
    Buf b = run(s, 48000 * secs);
    const double el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    std::printf("  worst case (16 voices × 7 unison × 2 osc, ladder 2×): %.1f%% of one core here (%.2f s for %d s of audio)\n", 100 * el / secs, el, secs);
    CHECK(finite(b) && peak(b) <= 1.0f);
    VSSynth *q = fresh();
    for (int n = 0; n < 8; ++n) on(q, 48 + n * 4);
    t0 = std::chrono::steady_clock::now(); run(q, 48000 * secs);
    std::printf("  typical (8 voices, defaults): %.1f%% of one core\n", 100 * std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count() / secs);
    for (const char *k : {"cho.mix", "pha.mix", "dly.mix", "rev.mix"}) setp(q, k, 0.5f);
    t0 = std::chrono::steady_clock::now(); run(q, 48000 * secs);
    std::printf("  typical + all four effects: %.1f%% of one core\n", 100 * std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count() / secs);
    vs_destroy(q); vs_destroy(s);
}

// ================================================================ stage 2: modulation
static double lfoFreq(VSSynth *s, int k, double secs) {   // count rising zero crossings of a voice's LFO output
    int crosses = 0; double prev = s->v[0].lout[k], first = -1, last = 0; std::vector<float> l(16), r(16);
    const int ticks = int(secs * 48000 / 16);
    for (int i = 0; i < ticks; ++i) { vs_render(s, l.data(), r.data(), 16); const double c = s->v[0].lout[k];
        if (prev < 0 && c >= 0) { const double t = i * 16 / 48000.0; if (first < 0) first = t; last = t; ++crosses; } prev = c; }
    return crosses > 1 ? (crosses - 1) / (last - first) : 0;
}
static void test_lfo_rates_and_sync() {
    VSSynth *s = fresh();
    setp(s, "lfo1.rate", 2.0f); on(s, 60); run(s, 4800);
    CHECK(std::fabs(lfoFreq(s, 0, 4.0) - 2.0) < 0.05);
    setp(s, "lfo1.sync", 1); setp(s, "lfo1.div", 6);              // 1/4 at 120 bpm = 2 Hz
    vs_set_tempo(s, 120, 0.0); run(s, 4800);
    CHECK(std::fabs(lfoFreq(s, 0, 4.0) - 2.0) < 0.05);
    vs_set_tempo(s, 150, 0.0); run(s, 4800);                         // follows the tempo: 2.5 Hz
    CHECK(std::fabs(lfoFreq(s, 0, 4.0) - 2.5) < 0.06);
    setp(s, "lfo1.div", 2);                                          // 1 bar at 150 bpm = 0.625 Hz
    CHECK(std::fabs(lfoFreq(s, 0, 8.0) - 0.625) < 0.03);
    // beat lock: a sine synced to 1/4 peaks a quarter of the way through each beat
    setp(s, "lfo1.div", 6); vs_set_tempo(s, 120, 1000.25); run(s, 64);
    CHECK(s->v[0].lout[0] > 0.97);
    vs_destroy(s);
}
static void test_lfo_retrig_phase_fade_shapes() {
    VSSynth *s = fresh();
    setp(s, "lfo1.retrig", 1); setp(s, "lfo1.phase", 0.25f); setp(s, "lfo1.rate", 0.1f); run(s, 4800);   // let the phase setting settle
    on(s, 60); run(s, 16);
    CHECK(s->v[0].lout[0] > 0.99);                                   // restarted at phase 0.25 = sine peak
    off(s, 60); run(s, 48000);
    setp(s, "lfo1.fade", 1.0f); setp(s, "lfo1.rate", 5.0f); setp(s, "lfo1.wave", 4);   // square, faded in over 1 s
    on(s, 60); run(s, 4800);
    CHECK(std::fabs(s->v[0].lout[0]) < 0.12);
    run(s, 48000);
    CHECK(std::fabs(std::fabs(s->v[0].lout[0]) - 1.0) < 1e-9);
    off(s, 60); run(s, 48000);
    setp(s, "lfo1.fade", 0); setp(s, "lfo1.rate", 7.0f);
    for (int wv = 0; wv < 10; ++wv) for (int pol = 0; pol < 2; ++pol) {
        setp(s, "lfo1.wave", wv); setp(s, "lfo1.pol", pol); on(s, 60);
        double mn = 9, mx = -9; std::vector<float> l(16), r(16); std::vector<double> seen;
        for (int i = 0; i < 9000; ++i) { vs_render(s, l.data(), r.data(), 16); const double x = s->v[0].lout[0]; mn = std::min(mn, x); mx = std::max(mx, x); if (i % 300 == 0) seen.push_back(x); }
        CHECK(std::isfinite(mn) && std::isfinite(mx));
        CHECK(pol == 0 ? (mn >= -1.0001 && mx <= 1.0001) : (mn >= -0.0001 && mx <= 1.0001));
        CHECK(mx - mn > 0.3);                                         // it moves (random shapes included)
        off(s, 60); run(s, 48000);
    }
    vs_destroy(s);
}
static void test_curves() {
    CHECK(std::fabs(VSSynth::curveOf(0, .5) - .5) < 1e-12 && std::fabs(VSSynth::curveOf(1, .5) - .25) < 1e-12);
    CHECK(std::fabs(VSSynth::curveOf(2, .25) - .5) < 1e-12 && std::fabs(VSSynth::curveOf(3, .5) - .5) < 1e-12);
    CHECK(std::fabs(VSSynth::curveOf(1, -.5) + .25) < 1e-12 && std::fabs(VSSynth::curveOf(3, 1.0) - 1.0) < 1e-12);
}
static void test_routes() {
    VSSynth *s = fresh();
    on(s, 60); run(s, 4800);
    for (int d = 0; d < VSM_DEST_COUNT; ++d) CHECK(std::fabs(s->v[0].dm[d]) < 1e-9);   // defaults: no modulation at all
    setp(s, "xy.x", 1); run(s, 4800);
    CHECK(std::fabs(s->v[0].dm[VSM_D_CUTOFF] - 0.5) < 1e-3);         // X right = +amount; centre = nothing
    setp(s, "xy.x", .5f); setp(s, "mac3.val", 1); run(s, 4800);
    CHECK(std::fabs(s->v[0].dm[VSM_D_CUTOFF] - 0.35) < 1e-3 && std::fabs(s->v[0].dm[VSM_D_FILTER_DRIVE] - 0.7) < 1e-3 && std::fabs(s->v[0].dm[VSM_D_RESONANCE] - 0.3) < 1e-3);
    setp(s, "mac3.val", 0); setp(s, "mm1.src", VSM_S_BASS); setp(s, "mm1.dst", VSM_D_PAN); setp(s, "mm1.amt", -.8f);
    vs_set_audio_features(s, .2f, 1.f, 0, 0, 0); run(s, 9600);
    CHECK(std::fabs(s->v[0].dm[VSM_D_PAN] + 0.8) < 2e-3);           // the app's bass analysis as a source
    setp(s, "mm2.src", VSM_S_AFTERTOUCH); setp(s, "mm2.dst", VSM_D_SUB_LEVEL); setp(s, "mm2.amt", 1); setp(s, "mm2.curve", 1);
    vs_midi_rt(s, 0xD0, 64, 0); run(s, 4800);
    CHECK(std::fabs(s->v[0].dm[VSM_D_SUB_LEVEL] - (64 / 127.0) * (64 / 127.0)) < 2e-3);   // channel pressure, exponential curve
    vs_midi_rt(s, 0xA0, 60, 127); run(s, 4800);
    CHECK(std::fabs(s->v[0].dm[VSM_D_SUB_LEVEL] - 1.0) < 2e-3);      // poly aftertouch on the held note wins
    setp(s, "mm3.src", VSM_S_MACRO_4); setp(s, "mm3.dst", VSM_D_LFO_1_RATE); setp(s, "mm3.amt", 1); setp(s, "mac4.val", 1); setp(s, "lfo1.rate", 1);
    run(s, 4800);
    CHECK(std::fabs(lfoFreq(s, 0, 3.0) - 1.0 * std::exp2(3.0 * 1.0)) < 0.5);   // Movement macro + slot: LFO 1 rate ×8 (clamped at +1 → ×8)
    vs_destroy(s);
}
static void test_velocity_route_audible() {
    double lev[2];
    for (int i = 0; i < 2; ++i) {
        VSSynth *s = fresh(); setp(s, "aenv.vel", 0); setp(s, "mm1.src", VSM_S_VELOCITY); setp(s, "mm1.dst", VSM_D_AMP_LEVEL); setp(s, "mm1.amt", -1);
        on(s, 57, i ? 127 : 20); run(s, 9600); lev[i] = rms(run(s, 9600)); vs_destroy(s);
    }
    CHECK(lev[1] < lev[0] * 0.2);                                    // velocity → amp (negative): hard notes nearly silent
}
static void test_mod_click_free_and_stress() {
    VSSynth *s = fresh();
    setp(s, "o1.wave", 4); setp(s, "o2.level", 0); setp(s, "flt.cutoff", 20000); setp(s, "flt.type", 0);
    setp(s, "lfo1.wave", 4); setp(s, "lfo1.rate", 8); setp(s, "lfo1.dst", VSM_D_AMP_LEVEL); setp(s, "lfo1.amt", -0.9f);   // hard tremolo
    on(s, 45); run(s, 9600); Buf b = run(s, 48000);
    double base; { VSSynth *q = fresh(); setp(q, "o1.wave", 4); setp(q, "o2.level", 0); setp(q, "flt.cutoff", 20000); setp(q, "flt.type", 0); on(q, 45); run(q, 9600); base = maxStep(run(q, 48000)); vs_destroy(q); }
    std::printf("  square tremolo: max step %.4f vs plain tone %.4f\n", maxStep(b), base);
    CHECK(maxStep(b) < base * 1.6 + 0.005);                          // square tremolo edges are rounded (~1 ms), no clicks
    vs_destroy(s);
    uint32_t seed = 12345;
    for (int trial = 0; trial < 12; ++trial) {
        VSSynth *t = fresh();
        for (int i = 1; i <= 8; ++i) {
            char k[16];
            std::snprintf(k, sizeof k, "mm%d.src", i); setp(t, k, float(1 + xorshift(seed) % (VSM_SOURCE_COUNT - 1)));
            std::snprintf(k, sizeof k, "mm%d.dst", i); setp(t, k, float(1 + xorshift(seed) % (VSM_DEST_COUNT - 1)));
            std::snprintf(k, sizeof k, "mm%d.amt", i); setp(t, k, (xorshift(seed) % 2) ? 1.f : -1.f);
            std::snprintf(k, sizeof k, "mm%d.curve", i); setp(t, k, float(xorshift(seed) % 4));
        }
        for (int k = 1; k <= 3; ++k) { char key[16]; std::snprintf(key, sizeof key, "lfo%d.wave", k); setp(t, key, float(xorshift(seed) % 10)); std::snprintf(key, sizeof key, "lfo%d.rate", k); setp(t, key, 40); }
        setp(t, "mac1.val", 1); setp(t, "mac2.val", 1); setp(t, "mac3.val", 1); setp(t, "mac4.val", 1); setp(t, "xy.x", 1); setp(t, "xy.y", 0);
        setp(t, "flt.type", float(trial % 12)); setp(t, "flt.res", 1); setp(t, "uni.voices", 7);
        vs_set_audio_features(t, 1, 1, 1, 1, 1); vs_midi_rt(t, 0xD0, 127, 0); vs_midi_rt(t, 0xB0, 1, 127); vs_midi_rt(t, 0xE0, 127, 127);
        for (int n = 0; n < 8; ++n) on(t, 30 + n * 9, 127);
        Buf x = run(t, 48000);
        CHECK(finite(x) && peak(x) <= 1.0f);
        for (int n = 0; n < 8; ++n) off(t, 30 + n * 9);
        run(t, 48000 * 4); CHECK(vs_active_voices(t) == 0);
        vs_destroy(t);
    }
}

// ================================================================ stage 3: live signals for the visuals
static void test_telemetry() {
    VSSynth *s = fresh(); float t[VS_TEL_COUNT];
    setp(s, "aenv.a", 0.05f); setp(s, "flt.cutoff", 1000); setp(s, "flt.env", 0); setp(s, "flt.key", 0); setp(s, "flt.vel", 0);
    run(s, 4800); vs_get_telemetry(s, t, VS_TEL_COUNT);
    CHECK(t[VS_TEL_GATE] == 0 && t[VS_TEL_AENV] == 0 && t[VS_TEL_LEVEL] == 0 && t[VS_TEL_NOTE_ONS] == 0);
    on(s, 60, 127); run(s, 24000); vs_get_telemetry(s, t, VS_TEL_COUNT);
    CHECK(t[VS_TEL_GATE] == 1 && t[VS_TEL_AENV] > 0.75 && t[VS_TEL_LEVEL] > 0.05 && t[VS_TEL_NOTE_ONS] == 1);
    CHECK(std::fabs(t[VS_TEL_NOTE] - (60 - 24) / 72.0) < 1e-3 && t[VS_TEL_VEL] > 0.99 && std::fabs(t[VS_TEL_VOICES] - 1 / 16.0) < 1e-6);
    CHECK(std::fabs(t[VS_TEL_CUTOFF] - (std::log2(1000.0) - 4.321928) / (14.287712 - 4.321928)) < 0.01);   // 1 kHz on a log 20 Hz–20 kHz scale
    CHECK(t[VS_TEL_LFO1] >= 0 && t[VS_TEL_LFO1] <= 1);
    off(s, 60); run(s, 96000); vs_get_telemetry(s, t, VS_TEL_COUNT);
    CHECK(t[VS_TEL_GATE] == 0 && t[VS_TEL_AENV] == 0 && t[VS_TEL_LEVEL] < 0.01 && t[VS_TEL_NOTE_OFFS] == 1 && t[VS_TEL_VOICES] == 0);
    vs_destroy(s);
}

// ---------------------------------------------------------------- stage 4
static int gatedNote(VSSynth *s) {          // newest gated voice's note, or -1
    int n = -1; uint32_t age = 0;
    for (const auto &w : s->v) if (w.active && w.gate && w.age >= age) { age = w.age; n = w.note; }
    return n;
}
static std::vector<int> arpSeq(VSSynth *s, int frames) {   // the notes the arpeggiator starts, in order
    std::vector<int> seq; uint32_t ons = s->noteOns;
    for (int i = 0; i < frames; i += 64) {
        run(s, 64);
        if (s->noteOns != ons) { ons = s->noteOns; seq.push_back(gatedNote(s)); }
    }
    return seq;
}
static void test_arpeggiator() {
    VSSynth *s = fresh(); vs_set_tempo(s, 120, 0.0);
    setp(s, "arp.on", 1); setp(s, "aenv.r", 0.01f);                 // 1/16 at 120 BPM = 6000 samples a step
    on(s, 60); on(s, 64); on(s, 67);
    std::vector<int> q = arpSeq(s, 6000 * 6 + 100);
    CHECK(q.size() >= 6 && q[0] == 60 && q[1] == 64 && q[2] == 67 && q[3] == 60 && q[4] == 64 && q[5] == 67);
    off(s, 60); off(s, 64); off(s, 67); run(s, 9600);
    CHECK(gatedNote(s) == -1 && vs_active_voices(s) == 0);          // keys up: the pattern stops, nothing hangs
    setp(s, "arp.mode", 1); on(s, 60); on(s, 64); on(s, 67); q = arpSeq(s, 6000 * 3 + 100);
    CHECK(q.size() >= 3 && q[0] == 67 && q[1] == 64 && q[2] == 60);
    off(s, 60); off(s, 64); off(s, 67); run(s, 9600);
    setp(s, "arp.mode", 2); on(s, 60); on(s, 64); on(s, 67); q = arpSeq(s, 6000 * 6 + 100);
    CHECK(q.size() >= 6 && q[0] == 60 && q[1] == 64 && q[2] == 67 && q[3] == 64 && q[4] == 60 && q[5] == 64);   // bounce, no repeated ends
    off(s, 60); off(s, 64); off(s, 67); run(s, 9600);
    setp(s, "arp.mode", 0); setp(s, "arp.oct", 2); on(s, 60); on(s, 64); q = arpSeq(s, 6000 * 4 + 100);
    CHECK(q.size() >= 4 && q[0] == 60 && q[1] == 64 && q[2] == 72 && q[3] == 76);
    off(s, 60); off(s, 64); run(s, 9600); setp(s, "arp.oct", 1);
    setp(s, "arp.mode", 4); on(s, 67); on(s, 60); on(s, 64); q = arpSeq(s, 6000 * 3 + 100);
    CHECK(q.size() >= 3 && q[0] == 67 && q[1] == 60 && q[2] == 64);  // as played
    off(s, 67); off(s, 60); off(s, 64); run(s, 9600); setp(s, "arp.mode", 0);
    setp(s, "arp.rep", 2); on(s, 60); on(s, 64); q = arpSeq(s, 6000 * 4 + 100);
    CHECK(q.size() >= 4 && q[0] == 60 && q[1] == 60 && q[2] == 64 && q[3] == 64);
    off(s, 60); off(s, 64); run(s, 9600); setp(s, "arp.rep", 1);
    // chord mode: all held notes together
    setp(s, "arp.mode", 6); on(s, 60); on(s, 64); on(s, 67); run(s, 600);
    { int g = 0; for (const auto &w : s->v) if (w.active && w.gate) ++g; CHECK(g == 3); }
    off(s, 60); off(s, 64); off(s, 67); run(s, 9600); setp(s, "arp.mode", 0);
    // gate: 50 % of the step sounding, then silence until the next step
    on(s, 60); run(s, 12000);
    { int g = 0, n = 0; for (int i = 0; i < 24000; i += 64) { run(s, 64); ++n; if (gatedNote(s) == 60) ++g; } CHECK(std::fabs(double(g) / n - 0.5) < 0.05); }
    // timing: 16 steps in 2 s at 120 BPM (1/16)
    { const uint32_t a = s->noteOns; run(s, 96000); CHECK(s->noteOns - a >= 15 && s->noteOns - a <= 17); }
    off(s, 60); run(s, 9600);
    // latch: the pattern keeps going after the keys are let go; a new chord replaces it
    setp(s, "arp.latch", 1); on(s, 60); on(s, 67); off(s, 60); off(s, 67); q = arpSeq(s, 6000 * 4 + 100);
    CHECK(q.size() >= 4 && q[0] == 60 && q[1] == 67 && q[2] == 60);
    on(s, 50); off(s, 50); q = arpSeq(s, 6000 * 2 + 100);
    CHECK(q.size() >= 2 && q[0] == 50 && q[1] == 50);
    setp(s, "arp.latch", 0); run(s, 9600); CHECK(gatedNote(s) == -1);   // un-latching with no keys down stops it
    // switching the arpeggiator off mid-pattern releases its notes; a key held from before still lets go
    on(s, 60); run(s, 600); setp(s, "arp.on", 0); run(s, 64); CHECK(gatedNote(s) == -1); off(s, 60);
    on(s, 62); run(s, 64); setp(s, "arp.on", 1); run(s, 64); off(s, 62); run(s, 9600);
    CHECK(gatedNote(s) == -1 && vs_active_voices(s) == 0);
    // swing: odd steps start later
    setp(s, "arp.swing", 0.5f); vs_set_tempo(s, 120, 0.0); run(s, 64);
    { on(s, 60); std::vector<int> t; uint32_t ons = s->noteOns; for (int i = 0; i < 6000 * 5; i += 16) { run(s, 16, 16); if (s->noteOns != ons) { ons = s->noteOns; t.push_back(i); } }
      off(s, 60);
      CHECK(t.size() >= 4);
      if (t.size() >= 4) { const int d1 = t[2] - t[1], d2 = t[3] - t[2]; CHECK(d1 != d2 && std::abs((d1 + d2) - 12000) < 100); } }
    setp(s, "arp.swing", 0); run(s, 9600);
    // mono mode + arpeggiator
    setp(s, "voice.mode", 1); on(s, 48); on(s, 55); q = arpSeq(s, 6000 * 3 + 100);
    CHECK(q.size() >= 2 && q[0] == 48 && q[1] == 55 && vs_active_voices(s) <= 1);
    off(s, 48); off(s, 55); run(s, 9600); CHECK(vs_active_voices(s) == 0);
    vs_destroy(s);
}

static std::vector<float> fullSet(std::initializer_list<std::pair<const char *, float>> over) {
    std::vector<float> v(VS_PARAM_COUNT);
    for (int i = 0; i < VS_PARAM_COUNT; ++i) v[i] = kVSParams[i].def;
    for (auto &o : over) for (int i = 0; i < VS_PARAM_COUNT; ++i) if (std::strcmp(kVSParams[i].key, o.first) == 0) v[i] = o.second;
    return v;
}
static void test_morph_pad() {
    VSSynth *s = fresh();
    auto A = fullSet({{"flt.cutoff", 200}, {"flt.type", 1}, {"voice.mode", 1}}), B = fullSet({{"flt.cutoff", 8000}, {"flt.type", 9}});
    vs_set_snapshot(s, 0, A.data(), VS_PARAM_COUNT); vs_set_snapshot(s, 1, B.data(), VS_PARAM_COUNT);
    setp(s, "flt.cutoff", 1000);
    run(s, 64); CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - 1000) < 1e-3);          // pad off: the plain sound
    setp(s, "abcd.on", 1); setp(s, "abcd.y", 1); setp(s, "abcd.x", 0); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - 200) < 1e-3 && std::lround(s->mt[VS_FLT_TYPE]) == 1);
    setp(s, "abcd.x", 1); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - 8000) < 1e-2 && std::lround(s->mt[VS_FLT_TYPE]) == 9);
    setp(s, "abcd.x", 0.25f); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - (200 * 0.75 + 8000 * 0.25)) < 1e-2 && std::lround(s->mt[VS_FLT_TYPE]) == 1);   // choices: nearest corner
    CHECK(std::lround(s->mt[VS_VOICE_MODE]) == 0);                                   // performance settings are never morphed
    setp(s, "abcd.y", 0); setp(s, "abcd.x", 0.5f); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - 1000) < 1e-3);                            // empty C / D corners follow the current sound
    setp(s, "abcd.y", 0.5f); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - (0.25 * 200 + 0.25 * 8000 + 0.5 * 1000)) < 1e-2);
    vs_set_snapshot(s, 0, nullptr, 0); vs_set_snapshot(s, 1, nullptr, 0); run(s, 64);
    CHECK(std::fabs(s->mt[VS_FLT_CUTOFF] - 1000) < 1e-3 && !s->mtMorph);             // all empty: pad does nothing
    // sweeping the pad while a note plays: smooth (cutoff and levels glide), finite, no clicks beyond the tone itself
    vs_set_snapshot(s, 0, A.data(), VS_PARAM_COUNT); vs_set_snapshot(s, 1, B.data(), VS_PARAM_COUNT);
    setp(s, "flt.type", 1); A[VS_FLT_TYPE] = 1; B[VS_FLT_TYPE] = 1; vs_set_snapshot(s, 0, A.data(), VS_PARAM_COUNT); vs_set_snapshot(s, 1, B.data(), VS_PARAM_COUNT);
    setp(s, "abcd.y", 1); on(s, 48); run(s, 4800);
    Buf b; b.l.reserve(48000); b.r.reserve(48000);
    for (int i = 0; i < 100; ++i) { setp(s, "abcd.x", float(i % 2 ? 1 : 0)); Buf c = run(s, 480); b.l.insert(b.l.end(), c.l.begin(), c.l.end()); b.r.insert(b.r.end(), c.r.begin(), c.r.end()); }
    CHECK(finite(b) && peak(b) < 1.0f);
    off(s, 48); run(s, 48000);
    vs_destroy(s);
}

static double energy(const Buf &b, size_t from, size_t to, bool right = false) { double a = 0; for (size_t i = from; i < to && i < b.l.size(); ++i) { const double x = right ? b.r[i] : b.l[i]; a += x * x; } return a; }
static void test_effects() {
    auto pluck = [](VSSynth *s) { setp(s, "aenv.a", 0.001f); setp(s, "aenv.d", 0.03f); setp(s, "aenv.s", 0); setp(s, "aenv.r", 0.02f); };
    // delay: an echo 0.25 s later; ping-pong puts the first echo left, the second right
    { VSSynth *s = fresh(); pluck(s); setp(s, "dly.sync", 0); setp(s, "dly.time", 0.25f); setp(s, "dly.fb", 0.5f); setp(s, "dly.pp", 0);
      run(s, 4800); on(s, 60); run(s, 64); off(s, 60);
      Buf dry = run(s, 48000); CHECK(energy(dry, 11000, 14000) < 1e-9);       // mix 0: no echo
      setp(s, "dly.mix", 0.8f); run(s, 9600); on(s, 60); run(s, 64); off(s, 60);
      Buf wet = run(s, 48000);
      CHECK(energy(wet, 11500, 13500) > 0.05 * energy(wet, 0, 2000));
      setp(s, "dly.pp", 1); run(s, 96000); on(s, 60); run(s, 64); off(s, 60);
      Buf pp = run(s, 36000);
      CHECK(energy(pp, 11500, 13500) > 4 * energy(pp, 11500, 13500, true));     // first echo: left
      CHECK(energy(pp, 23500, 25500, true) > 4 * energy(pp, 23500, 25500));     // second: right
      vs_destroy(s); }
    // reverb: a tail after the note, rendered past the usual 0.25 s silence cut-off, which then ends cleanly
    { VSSynth *s = fresh(); pluck(s); setp(s, "rev.mix", 0.8f); setp(s, "rev.size", 0.8f);
      run(s, 4800); on(s, 60); run(s, 64); off(s, 60);
      Buf b = run(s, 48000);
      CHECK(rms(b, 24000) > 1e-4);
      Buf later = run(s, 48000 * 12);
      size_t lastNZ = 0; for (size_t i = 0; i < later.l.size(); ++i) if (later.l[i] != 0.f || later.r[i] != 0.f) lastNZ = i;
      CHECK(lastNZ < later.l.size() - 48000);                                   // the tail finished and the engine went idle
      vs_destroy(s); }
    // chorus and phaser colour the sound; every effect at full stays finite and inside the limiter
    { VSSynth *s = fresh(); on(s, 48); on(s, 55); Buf a = run(s, 24000);
      setp(s, "cho.mix", 1); setp(s, "pha.mix", 1); Buf b = run(s, 24000);
      double diff = 0; for (size_t i = 12000; i < 24000; ++i) diff += std::fabs(a.l[i] - b.l[i]);
      CHECK(diff > 1.0);
      for (const char *k : {"cho.mix", "cho.depth", "pha.mix", "pha.depth", "dly.mix", "rev.mix", "rev.size"}) setp(s, k, 1);
      setp(s, "pha.fb", 0.9f); setp(s, "dly.fb", 0.92f); setp(s, "dly.sync", 0); setp(s, "dly.time", 0.02f); setp(s, "mix.drive", 1);
      Buf c = run(s, 48000 * 5);
      CHECK(finite(c) && peak(c) <= 1.0f && rms(c, 48000) > 0.01);
      off(s, 48); off(s, 55); vs_panic(s); Buf d = run(s, 4800);                // panic stops the tails too
      CHECK(rms(d, 2400) < 1e-6);
      vs_destroy(s); }
    // tempo-synced delay follows the tempo: 1/4 at 120 BPM = 0.5 s
    { VSSynth *s = fresh(); pluck(s); vs_set_tempo(s, 120, 0.0); setp(s, "dly.sync", 1); setp(s, "dly.div", 6); setp(s, "dly.mix", 1); setp(s, "dly.fb", 0); setp(s, "dly.pp", 0);
      run(s, 9600); on(s, 60); run(s, 64); off(s, 60);
      Buf b = run(s, 36000);
      CHECK(energy(b, 23500, 25500) > 10 * energy(b, 12000, 22000));
      vs_destroy(s); }
}

int main() {
    test_arpeggiator();
    test_morph_pad();
    test_effects();
    test_telemetry();
    test_lfo_rates_and_sync();
    test_lfo_retrig_phase_fade_shapes();
    test_curves();
    test_routes();
    test_velocity_route_audible();
    test_mod_click_free_and_stress();
    test_idle_and_disable();
    test_tuning();
    test_waves_and_filters();
    test_self_oscillation();
    test_aliasing();
    test_voices();
    test_steal_is_click_free();
    test_mono_legato_drone_pedal();
    test_channel_filter_and_panic();
    test_threaded_midi();
    test_two_producer_midi();
    test_param_jumps_and_dc();
    test_glide();
    test_cpu();
    std::printf("%s — %d checks, %d failures\n", failures ? "FAILED" : "all Spectra tests passed", checks, failures);
    return failures ? 1 : 0;
}
