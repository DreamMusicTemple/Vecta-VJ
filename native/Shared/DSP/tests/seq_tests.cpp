// Host-side tests for the three synths, the shared transport and the note sequencer (macOS or Linux):
//   c++ -std=c++17 -O2 -pthread -I.. seq_tests.cpp -o seq_tests && ./seq_tests
#include "../Spectra.cpp"
#include <chrono>
#include <cstdio>
#include <vector>
#include <thread>
#include <atomic>

static int failures = 0, checks = 0;
#define CHECK(c) do { ++checks; if (!(c)) { std::printf("FAIL %s:%d  %s\n", __FILE__, __LINE__, #c); ++failures; } } while (0)

static VSSynth *fresh() { VSSynth *s = vs_create(); vs_prepare(s, 48000, 4096); vs_set_tempo(s, 120.f, 0.0); return s; }
static void render(VSSynth *s, int frames, std::vector<float> *outL = nullptr, int block = 256) {
    std::vector<float> l(block), r(block);
    for (int i = 0; i < frames; i += block) {
        const int n = std::min(block, frames - i);
        vs_render(s, l.data(), r.data(), n);
        if (outL) outL->insert(outL->end(), l.begin(), l.begin() + n);
    }
}
static double rms(const std::vector<float> &x, size_t a, size_t b) { double e = 0; for (size_t i = a; i < b && i < x.size(); ++i) e += x[i] * x[i]; return std::sqrt(e / double(std::max<size_t>(1, b - a))); }
// note-on count telemetry of one synth, sampled every 16 frames: the frames where it went up
static std::vector<int> onsets(VSSynth *root, VSSynth *syn, int frames) {
    std::vector<int> t; float tel[VS_TEL_COUNT]; vs_get_telemetry(syn, tel, VS_TEL_COUNT); float c = tel[VS_TEL_NOTE_ONS];
    std::vector<float> l(16), r(16);
    for (int i = 0; i < frames; i += 16) { vs_render(root, l.data(), r.data(), 16); vs_get_telemetry(syn, tel, VS_TEL_COUNT); if (tel[VS_TEL_NOTE_ONS] != c) { c = tel[VS_TEL_NOTE_ONS]; t.push_back(i); } }
    return t;
}
static void publish(VSSynth *s, int pattern, int bars, std::vector<VSQNote> notes, const float *fx = nullptr, std::vector<int> chain = {}, int chainOn = 0, int sel = 0) {
    VSQBank *b = vsq_bank_new();
    vsq_bank_pattern(b, pattern, bars, notes.data(), int(notes.size()), fx);
    vsq_bank_chain(b, chain.data(), int(chain.size()), chainOn, sel);
    vsq_publish(s, b);
}
static VSQNote N(float start, float len, int note, int vel = 100) { VSQNote n{}; n.start = start; n.len = len; n.note = uint8_t(note); n.vel = uint8_t(vel); return n; }

static void test_children_and_midi() {
    VSSynth *s = fresh();
    VSSynth *k1 = vs_child(s, 1), *k2 = vs_child(s, 2);
    CHECK(k1 && k2 && k1 != k2 && !vs_child(s, 0) && !vs_child(s, 3) && !vs_child(k1, 1));
    CHECK(!vs_active(s));
    vs_set_enabled(k1, 1); CHECK(vs_active(s));
    // synth 2 listens on channel 2: a note on channel 2 sounds, the same note on channel 5 does not
    std::vector<float> a; vs_push_midi_input(s, 0x91, 60, 110); render(s, 9600, &a);
    CHECK(rms(a, 2400, 9600) > 1e-3);
    vs_push_midi_input(s, 0x81, 60, 0); render(s, 48000 * 2);
    std::vector<float> b; vs_push_midi_input(s, 0x94, 60, 110); render(s, 9600, &b);
    CHECK(rms(b, 2400, 9600) < 1e-5);
    CHECK(vs_wants_note(s, 0x91) && !vs_wants_note(s, 0x94));
    // its own queue: the on-screen keyboard of synth 3 (channel 3)
    vs_set_enabled(k2, 1); std::vector<float> c; vs_push_midi(k2, 0x92, 64, 110); render(s, 9600, &c);
    CHECK(rms(c, 2400, 9600) > 1e-3);
    // three synths at once stay inside ±1 and finite
    vs_set_enabled(s, 1);
    for (int n = 48; n < 72; n += 3) { vs_push_midi(s, 0x90, uint8_t(n), 127); vs_push_midi(k1, 0x91, uint8_t(n + 1), 127); vs_push_midi(k2, 0x92, uint8_t(n + 2), 127); }
    std::vector<float> d; render(s, 48000, &d);
    bool ok = true; for (float x : d) if (!std::isfinite(x) || std::fabs(x) > 1.0001f) ok = false;
    CHECK(ok);
    vs_destroy(s);
}

static void test_sequence_timing() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    // one bar at 120 BPM (2 s): notes on beats 0, 1, 2.5
    publish(s, 0, 1, {N(0, 0.5f, 60), N(1, 0.5f, 62), N(2.5f, 0.25f, 64)});
    render(s, 256);                        // the bank goes in
    vs_transport(s, 1);
    std::vector<int> t = onsets(s, s, 48000 * 4 - 256 - 64);
    // beats 0, 1, 2.5 in two loops: 0, 24000, 60000, 96000, 120000, 156000 (± one control block)
    const int want[6] = {0, 24000 - 256, 60000 - 256, 96000 - 256, 120000 - 256, 156000 - 256};   // the transport started 256 frames after beat 0: that note plays at once
    CHECK(t.size() == 6);
    for (size_t i = 0; i < t.size() && i < 6; ++i) CHECK(std::abs(t[i] - want[i]) <= 48);
    float st[4]; vsq_get_state(s, st, 4); CHECK(st[0] == 1.f && st[1] == 0.f && st[3] == 4.f);
    CHECK(vs_transport_running(s));
    vs_transport(s, 0); render(s, 9600);
    vsq_get_state(s, st, 4); CHECK(st[0] == 0.f);
    float tel[VS_TEL_COUNT]; vs_get_telemetry(s, tel, VS_TEL_COUNT); CHECK(tel[VS_TEL_NOTE_ONS] == tel[VS_TEL_NOTE_OFFS]);   // no note left hanging
    vs_destroy(s);
}

static void test_chain_and_select() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    VSQBank *b = vsq_bank_new();
    VSQNote p0[1] = {N(0, 0.2f, 60)}, p1[2] = {N(0, 0.2f, 70), N(2, 0.2f, 72)};
    vsq_bank_pattern(b, 0, 1, p0, 1, nullptr); vsq_bank_pattern(b, 1, 2, p1, 2, nullptr);
    const int ch[3] = {0, 1, 0}; vsq_bank_chain(b, ch, 3, 1, 0);
    vsq_publish(s, b); render(s, 256); vsq_collect(s);
    vs_transport(s, 1);
    // chain 0 (1 bar), 1 (2 bars), 0: notes at beats 0 | 4, 6 | 12 → frames 0, 96000, 120000, 288000
    std::vector<int> t = onsets(s, s, 288000 + 200);
    CHECK(t.size() == 4);
    const int want[4] = {0, 96000 - 256, 144000 - 256, 288000 - 256};
    for (size_t i = 0; i < t.size() && i < 4; ++i) CHECK(std::abs(t[i] - want[i]) <= 48);
    vs_transport(s, 0); render(s, 4800);
    vs_destroy(s);
}

static void test_transport_with_drums_and_children() {
    VSSynth *s = fresh();
    VSSynth *k1 = vs_child(s, 1);
    vs_set_enabled(k1, 1); vsq_set_on(k1, 1); vdr_set_enabled(s, 1);
    for (int p = 0; p < 8; ++p) for (int t = 0; t < vdr::kT; ++t) for (int k = 0; k < 16; ++k) vdr_set_step(s, p, t, k, 0, .8f, 0, 0, 1);
    vdr_set_step(s, 0, 0, 0, 1, 1, 0, 0, 1);   // kick on step 1
    publish(k1, 0, 1, {N(0, 0.3f, 48)});
    render(s, 3000);                           // an eighth of a beat in: both must wait for the same next beat
    vs_transport(s, 1);
    // first drum hit and first synth-2 note: same frame (± a control block)
    float tel[VDR_TEL_COUNT]; vdr_get_telemetry(s, tel, VDR_TEL_COUNT); float h = tel[4 + vdr::kT];
    float st[VS_TEL_COUNT]; vs_get_telemetry(k1, st, VS_TEL_COUNT); float c = st[VS_TEL_NOTE_ONS];
    int drumAt = -1, synAt = -1; std::vector<float> l(16), r(16);
    for (int i = 0; i < 48000 && (drumAt < 0 || synAt < 0); i += 16) {
        vs_render(s, l.data(), r.data(), 16);
        vdr_get_telemetry(s, tel, VDR_TEL_COUNT); if (drumAt < 0 && tel[4 + vdr::kT] != h) drumAt = i;
        vs_get_telemetry(k1, st, VS_TEL_COUNT); if (synAt < 0 && st[VS_TEL_NOTE_ONS] != c) synAt = i;
    }
    CHECK(drumAt > 0 && synAt > 0 && std::abs(drumAt - synAt) <= 32);
    CHECK(std::abs(drumAt - (24000 - 3000)) <= 48);       // the next beat
    // a synth switched on mid-song joins in time: its notes (beats 0 and 2 of a one-bar pattern, the song started on
    // beat 1) land on odd beats, not when it was switched on
    long frame = 3000 + long(std::max(drumAt, synAt)) + 16;
    VSSynth *k2 = vs_child(s, 2); vsq_set_on(k2, 1); publish(k2, 0, 1, {N(0, 0.3f, 50), N(2, 0.3f, 52)});
    render(s, 48000 + 12000); frame += 48000 + 12000;
    vs_set_enabled(k2, 1);
    std::vector<int> t = onsets(s, k2, 96000);
    CHECK(t.size() >= 2);
    for (int x : t) { const double b = double(frame + x) / 24000.0; CHECK(std::fabs(b - std::round(b)) < 0.003 && (long(std::lround(b)) & 1) == 1); }
    vs_transport(s, 0); render(s, 4800);
    vdr_get_telemetry(s, tel, VDR_TEL_COUNT); CHECK(tel[0] == 0.f);
    vs_destroy(s);
}

static void test_eight_bars() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    publish(s, 0, 8, {N(0, 0.2f, 60), N(30, 0.2f, 62)});   // an 8-bar pattern: notes on beat 1 and beat 31
    render(s, 256); vs_transport(s, 1);
    std::vector<int> t = onsets(s, s, 24000 * 31);
    CHECK(t.size() == 2);
    if (t.size() == 2) CHECK(std::abs(t[1] - (30 * 24000 - 256)) <= 48);
    float st[4]; vsq_get_state(s, st, 4); CHECK(st[3] == 32.f);
    vs_transport(s, 0); render(s, 4800); vs_destroy(s);
}

static void test_record() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    publish(s, 0, 1, {});
    render(s, 256); vs_transport(s, 1); render(s, 256);
    vsq_set_record(s, 1);
    render(s, 12000);                                   // half a beat in
    vs_push_midi(s, 0x90, 67, 90); render(s, 24000);    // held for one beat
    vs_push_midi(s, 0x80, 67, 0); render(s, 256);
    int p = -1, n = -1, v = -1; float st = -1, ln = -1;
    CHECK(vsq_pop_record(s, &p, &st, &ln, &n, &v) == 1);
    CHECK(p == 0 && n == 67 && v == 90);
    CHECK(std::fabs(st - 0.5f) < 0.03f && std::fabs(ln - 1.0f) < 0.03f);
    CHECK(vsq_pop_record(s, &p, &st, &ln, &n, &v) == 0);
    // not recording: nothing is captured
    vsq_set_record(s, 0); vs_push_midi(s, 0x90, 69, 90); render(s, 4800); vs_push_midi(s, 0x80, 69, 0); render(s, 256);
    CHECK(vsq_pop_record(s, &p, &st, &ln, &n, &v) == 0);
    vs_transport(s, 0); render(s, 4800);
    vs_destroy(s);
}

static void test_pattern_fx() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    vs_set_param(s, VS_REV_MIX, 0.1f);
    float fx[VSQ_FX]; for (int k = 0; k < VSQ_FX; ++k) fx[k] = kVSParams[VS_CHO_MIX + k].def;
    fx[VS_REV_MIX - VS_CHO_MIX] = 0.9f;
    VSQBank *b = vsq_bank_new();
    VSQNote n0 = N(0, 0.5f, 60);
    vsq_bank_pattern(b, 0, 1, &n0, 1, fx); vsq_bank_pattern(b, 1, 1, &n0, 1, nullptr);
    const int ch[2] = {0, 1}; vsq_bank_chain(b, ch, 2, 1, 0);
    vsq_publish(s, b); render(s, 256);
    CHECK(std::fabs(vs_get_param(s, VS_REV_MIX) - 0.1f) < 1e-6);
    vs_transport(s, 1); render(s, 4800);
    CHECK(std::fabs(vs_get_param(s, VS_REV_MIX) - 0.9f) < 1e-6);     // pattern 1 brings its reverb
    vs_set_param(s, VS_REV_MIX, 0.3f);                                 // your change waits while the pattern holds its own
    CHECK(std::fabs(vs_get_param(s, VS_REV_MIX) - 0.9f) < 1e-6);
    render(s, 96000);                                                  // into pattern 2 (no effects of its own)
    CHECK(std::fabs(vs_get_param(s, VS_REV_MIX) - 0.3f) < 1e-6);
    vs_transport(s, 0); render(s, 4800);
    CHECK(std::fabs(vs_get_param(s, VS_REV_MIX) - 0.3f) < 1e-6);
    vs_destroy(s);
}

static void test_edit_while_playing_and_collect() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vsq_set_on(s, 1);
    publish(s, 0, 1, {N(0, 0.2f, 60)});
    render(s, 256); vs_transport(s, 1);
    // 200 republishes while playing (a busy editor): no leak, no crash, the latest bank wins
    for (int i = 0; i < 200; ++i) { publish(s, 0, 1, {N(0, 0.2f, 60), N(float(i % 4), 0.2f, 62)}); render(s, 128); vsq_collect(s); }
    publish(s, 0, 1, {N(1, 0.2f, 72)}); render(s, 256); vsq_collect(s);
    std::vector<int> t = onsets(s, s, 96000);
    CHECK(t.size() == 1);                               // one bar: the latest bank's single note, once
    vs_transport(s, 0); render(s, 4800);
    float tel[VS_TEL_COUNT]; vs_get_telemetry(s, tel, VS_TEL_COUNT); CHECK(tel[VS_TEL_NOTE_ONS] == tel[VS_TEL_NOTE_OFFS]);
    vs_destroy(s);
}

static void test_lane() {
    VSSynth *s = fresh(); vdr_set_enabled(s, 1);
    for (int t = 0; t < vdr::kT; ++t) for (int k = 0; k < 16; ++k) vdr_set_step(s, 0, t, k, 1, .9f, 0, 0, 1);   // a busy pattern
    vdr_set_strip_fx(s, 0, 32);                                         // strip 1 = gate
    std::vector<float> lane(VDR_LANE_STEPS, 0.f); for (int i = 8; i < 16; ++i) lane[i] = 1.f;   // gate on for beats 2–3
    vdr_set_lane(s, 0, 0, lane.data(), VDR_LANE_STEPS);
    render(s, 256); vs_transport(s, 1);
    std::vector<float> a; render(s, 48000 * 2, &a);
    // the gate (1/16 at value 1) chops beats 2–3: many near-silent stretches there, none in beats 0–1
    double lo = 1e9, lo0 = 1e9; for (size_t i = 48000; i + 240 < 72000; i += 240) lo = std::min(lo, rms(a, i, i + 240)); for (size_t i = 0; i + 240 < 24000; i += 240) lo0 = std::min(lo0, rms(a, i, i + 240));
    CHECK(lo < lo0 * 0.05);      // the gate's off halves are > 26 dB down …
    CHECK(lo0 > 0.02);            // … and before the lane's steps nothing is gated
    CHECK(vdr_position(s) >= 0.f);
    vs_transport(s, 0); render(s, 4800); CHECK(vdr_position(s) < 0.f);
    vs_destroy(s);
}

// the main thread edits (publishes banks, collects, sets effects, plays keys) while the audio thread renders
static void test_threads() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vs_set_enabled(vs_child(s, 1), 1); vsq_set_on(s, 1); vsq_set_on(vs_child(s, 1), 1);
    vsq_set_record(s, 1);
    std::atomic<bool> stop{false};
    std::thread audio([&] { std::vector<float> l(256), r(256); while (!stop.load()) vs_render(s, l.data(), r.data(), 256); });
    vs_transport(s, 1);
    for (int i = 0; i < 400; ++i) {
        publish(i & 1 ? vs_child(s, 1) : s, i % 8, 1 + (i % 3), {N(float(i % 4), 0.3f, 50 + i % 20), N(float((i + 2) % 4), 0.2f, 60)});
        vs_set_param(s, VS_DLY_MIX, float(i % 10) / 10.f);
        vs_push_midi(s, 0x90, uint8_t(60 + i % 12), 100); vs_push_midi(s, 0x80, uint8_t(60 + i % 12), 0);
        int p, n, v; float st, ln; while (vsq_pop_record(s, &p, &st, &ln, &n, &v)) {}
        vsq_collect(s); vsq_collect(vs_child(s, 1));
        if (i % 100 == 50) vs_transport(s, 0); else if (i % 100 == 60) vs_transport(s, 1);
        std::this_thread::sleep_for(std::chrono::microseconds(200));
    }
    stop.store(true); audio.join();
    vsq_collect(s); vsq_collect(vs_child(s, 1));
    CHECK(true);
    vs_destroy(s);
}

static void test_cpu() {
    VSSynth *s = fresh(); vs_set_enabled(s, 1); vs_set_enabled(vs_child(s, 1), 1); vs_set_enabled(vs_child(s, 2), 1);
    for (int i = 0; i < 3; ++i) {
        VSSynth *x = i == 0 ? s : vs_child(s, i);
        vsq_set_on(x, 1);
        std::vector<VSQNote> v; for (int k = 0; k < 64; ++k) v.push_back(N(k * 0.25f, 0.2f, 48 + (k * 7 + i * 5) % 24, 100));
        publish(x, 0, 4, v);
    }
    vdr_set_enabled(s, 1);
    render(s, 256); vs_transport(s, 1);
    const auto t0 = std::chrono::steady_clock::now();
    render(s, 48000 * 5);
    const double secs = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    std::printf("  three synths, every 1/16 a note each, plus the drums: %.1f%% of one core\n", secs / 5.0 * 100.0);
    CHECK(secs < 5.0);
    vs_destroy(s);
}

int main() {
    test_children_and_midi();
    test_sequence_timing();
    test_chain_and_select();
    test_transport_with_drums_and_children();
    test_eight_bars();
    test_record();
    test_pattern_fx();
    test_edit_while_playing_and_collect();
    test_lane();
    test_threads();
    test_cpu();
    if (failures) { std::printf("%d of %d checks FAILED\n", failures, checks); return 1; }
    std::printf("all sequencer tests passed — %d checks, 0 failures\n", checks);
    return 0;
}
