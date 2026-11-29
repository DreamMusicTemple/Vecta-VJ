// Host-side tests for the realtime DSP layer (runs on macOS or Linux):
//   c++ -std=c++17 -O2 -I.. ../VectaDSP.cpp dsp_tests.cpp -o dsp_tests && ./dsp_tests
#include "vecta_dsp.h"
#include "spectra.h"

#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <thread>
#include <vector>

static int failures = 0;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL %s:%d  %s\n", __FILE__, __LINE__, #c); ++failures; } } while (0)

static void test_ring_spsc() {
    VDRing *r = vd_ring_create(1000); // rounds up to 1024
    const int total = 200000;
    std::thread producer([&] {
        float v = 0.f;
        int sent = 0;
        std::vector<float> blk(97);
        while (sent < total) {
            int n = std::min<int>(97, total - sent);
            for (int i = 0; i < n; ++i) blk[i] = v + i;
            int w = int(vd_ring_write(r, blk.data(), n));
            v += w; sent += w;
            if (w == 0) std::this_thread::yield();
        }
    });
    std::vector<float> out(128);
    float expect = 0.f; int got = 0; bool ordered = true;
    while (got < total) {
        int n = int(vd_ring_read(r, out.data(), 128));
        for (int i = 0; i < n; ++i) { if (out[i] != expect) ordered = false; expect += 1.f; }
        got += n;
        if (n == 0) std::this_thread::yield();
    }
    producer.join();
    CHECK(ordered);
    CHECK(vd_ring_available(r) == 0);
    vd_ring_destroy(r);
}

static void test_kernel_passthrough_and_downmix() {
    VDKernel *k = vd_kernel_create();
    vd_kernel_prepare(k, 44100, 2, 512);
    AudioBufferList *in = vd_kernel_input_list(k, 256);
    CHECK(in->mNumberBuffers == 2);
    float *l = (float *)in->mBuffers[0].mData, *r = (float *)in->mBuffers[1].mData;
    for (int i = 0; i < 256; ++i) { l[i] = 0.5f; r[i] = -0.25f; }

    // separate output buffers
    std::vector<float> o0(256), o1(256);
    struct { uint32_t n; AudioBuffer b[2]; } outStore = {2, {{1, 0, o0.data()}, {1, 0, o1.data()}}};
    AudioBufferList *out = reinterpret_cast<AudioBufferList *>(&outStore);
    vd_kernel_render(k, in, out, 256);
    CHECK(o0[10] == 0.5f && o1[10] == -0.25f);
    CHECK(out->mBuffers[0].mDataByteSize == 256 * 4);

    std::vector<float> mono(1024);
    uint32_t n = vd_kernel_read_audio(k, mono.data(), 1024);
    CHECK(n == 256);
    CHECK(std::fabs(mono[3] - 0.125f) < 1e-6);
    CHECK(std::fabs(vd_kernel_peak(k) - 0.125f) < 1e-6);
    CHECK(vd_kernel_peak(k) == 0.f);

    // in-place (null output pointers) + wet gain
    vd_kernel_set_param(k, VD_PARAM_WET, 0.5f);
    in = vd_kernel_input_list(k, 64);
    l = (float *)in->mBuffers[0].mData;
    for (int i = 0; i < 64; ++i) l[i] = 1.f;
    struct { uint32_t n; AudioBuffer b[2]; } inplace = {2, {{1, 0, nullptr}, {1, 0, nullptr}}};
    vd_kernel_render(k, in, reinterpret_cast<AudioBufferList *>(&inplace), 64);
    CHECK(inplace.b[0].mData == in->mBuffers[0].mData);
    CHECK(((float *)inplace.b[0].mData)[5] == 0.5f);
    vd_kernel_destroy(k);
}

static void test_midi_and_params() {
    VDKernel *k = vd_kernel_create();
    const uint8_t bytes[] = {0xB0, 7, 100, 0xF8, 0x91, 60, 127, 0xC2, 5, 0x80, 60};
    vd_kernel_midi(k, bytes, sizeof(bytes));
    uint8_t msgs[30];
    uint32_t n = vd_kernel_read_midi(k, msgs, 10);
    CHECK(n == 4);   // the MIDI clock tick (F8) is passed through for MIDI-clock sync
    CHECK(msgs[0] == 0xB0 && msgs[1] == 7 && msgs[2] == 100);
    CHECK(msgs[3] == 0xF8 && msgs[4] == 0 && msgs[5] == 0);
    CHECK(msgs[6] == 0x91 && msgs[7] == 60 && msgs[8] == 127);
    CHECK(msgs[9] == 0xC2 && msgs[10] == 5);
    CHECK(vd_kernel_read_midi(k, msgs, 10) == 0);
    const uint8_t clock[] = {0xFA, 0xF2, 0x10, 0x01, 0xF0, 0x7E, 0x01, 0xF7, 0xFC};
    vd_kernel_midi(k, clock, sizeof(clock));
    CHECK(vd_kernel_read_midi(k, msgs, 10) == 3);
    CHECK(msgs[0] == 0xFA && msgs[3] == 0xF2 && msgs[4] == 0x10 && msgs[5] == 0x01 && msgs[6] == 0xFC);
    vd_kernel_set_param(k, VD_PARAM_MACRO0 + 7, 0.75f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_MACRO0 + 7) == 0.75f);
    vd_kernel_set_param(k, VD_PARAM_MACRO0 + 15, 0.5f);           // macro 16
    CHECK(vd_kernel_get_param(k, VD_PARAM_MACRO0 + 15) == 0.5f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_MASTER_SPEED) == 1.f);  // defaults
    CHECK(vd_kernel_get_param(k, VD_PARAM_SATURATION) == 1.f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_HUE) == 0.f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_LAYER_SPEED0 + 7) == 1.f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_LAYER_FX0 + 3) == 1.f);
    CHECK(VD_PARAM_LAYER_FX0 + 7 < VD_PARAM_COUNT);

    CHECK(vd_kernel_get_param(k, VD_PARAM_CROSSFADER) == 0.5f);
    uint32_t s0 = vd_kernel_param_serial(k);
    vd_kernel_set_param(k, VD_PARAM_LAYER0 + 2, 0.25f);
    CHECK(vd_kernel_get_param(k, VD_PARAM_LAYER0 + 2) == 0.25f);
    CHECK(vd_kernel_param_serial(k) == s0 + 1);
    vd_kernel_set_param(k, 999, 1.f); // ignored

    double beat = 0, tempo = 0; int playing = 0;
    CHECK(vd_kernel_host_context(k, &beat, &tempo, &playing) == 0);
    vd_kernel_set_host_context(k, 16.5, 128.0, 1);
    CHECK(vd_kernel_host_context(k, &beat, &tempo, &playing) == 1);
    CHECK(beat == 16.5 && tempo == 128.0 && playing == 1);
    CHECK(vd_kernel_host_context(k, &beat, &tempo, &playing) == 0);
    vd_kernel_destroy(k);
}

static void test_bridge(const char *path) {
    std::remove(path);
    CHECK(vd_bridge_open(path, 0) == nullptr); // reader can't create
    VDBridge *w = vd_bridge_open(path, 1);
    VDBridge *r = vd_bridge_open(path, 0);
    CHECK(w && r);
    unsigned char payload[VD_BRIDGE_PAYLOAD_BYTES], back[VD_BRIDGE_PAYLOAD_BYTES];
    double ts = 0;
    CHECK(vd_bridge_read(r, back, sizeof back, &ts) == 0); // nothing written yet
    for (int i = 0; i < VD_BRIDGE_PAYLOAD_BYTES; ++i) payload[i] = (unsigned char)(i * 7);
    vd_bridge_write(w, payload, sizeof payload, 42.5);
    CHECK(vd_bridge_read(r, back, sizeof back, &ts) == 1);
    CHECK(ts == 42.5);
    bool same = true;
    for (int i = 0; i < VD_BRIDGE_PAYLOAD_BYTES; ++i) same &= payload[i] == back[i];
    CHECK(same);
    vd_bridge_close(w);
    vd_bridge_close(r);
    std::remove(path);
}

// The AUv3 kernel's built-in synth: host MIDI plays it on the render thread, its notes never reach the clip-trigger
// queue, its sound is added to the track and to the analyzer feed, and with the synth off the track is untouched.
static void test_kernel_synth() {
    VDKernel *k = vd_kernel_create();
    vd_kernel_prepare(k, 48000, 2, 512);
    VSSynth *s = vd_kernel_synth(k);
    CHECK(s != nullptr);
    std::vector<float> L(512, 0.25f), R(512, -0.25f), oL(512), oR(512);
    struct { uint32_t n; AudioBuffer b[2]; } inl{2, {{1, 512 * 4, L.data()}, {1, 512 * 4, R.data()}}};
    struct { uint32_t n; AudioBuffer b[2]; } outl{2, {{1, 512 * 4, oL.data()}, {1, 512 * 4, oR.data()}}};
    auto render = [&] { vd_kernel_render(k, reinterpret_cast<AudioBufferList *>(&inl), reinterpret_cast<AudioBufferList *>(&outl), 512); };
    const uint8_t on[3] = {0x90, 60, 100}, off[3] = {0x80, 60, 0}, cc[3] = {0xB0, 20, 64};
    vd_kernel_midi(k, on, 3); render();                                   // synth off: the note goes to the clip-trigger queue
    bool same = true; for (int i = 0; i < 512; ++i) same &= oL[i] == 0.25f && oR[i] == -0.25f;
    CHECK(same);
    uint8_t q[96]; CHECK(vd_kernel_read_midi(k, q, 32) == 1);
    vs_set_enabled(s, 1);
    vd_kernel_midi(k, on, 3); vd_kernel_midi(k, cc, 3);
    for (int b = 0; b < 20; ++b) render();
    CHECK(vd_kernel_read_midi(k, q, 32) == 1 && q[0] == 0xB0);           // only the CC is queued for the app; the note played the synth
    double diff = 0; for (int i = 0; i < 512; ++i) diff = std::max(diff, double(std::fabs(oL[i] - 0.25f)));
    CHECK(diff > 0.01);                                                   // the synth is in the output
    CHECK(vs_active_voices(s) == 1);
    std::vector<float> a(8192); const uint32_t got = vd_kernel_read_audio(k, a.data(), 8192);
    double dev = 0; for (uint32_t i = got > 512 ? got - 512 : 0; i < got; ++i) dev = std::max(dev, double(std::fabs(a[i])));
    CHECK(got > 0 && dev > 0.01);                                         // and in the analyzer feed (input L+R cancels to 0)
    vd_kernel_midi(k, off, 3); for (int b = 0; b < 200; ++b) render();
    CHECK(vs_active_voices(s) == 0);
    CHECK(vd_kernel_get_param(k, VD_PARAM_SYNTH0) == 0.5f);
    vd_kernel_set_param(k, VD_PARAM_SYNTH0, 0.9f); vd_kernel_set_param(k, VD_PARAM_SYNTH0 + 4, 0.7f);   // host automation: XY X, Macro 3
    CHECK(vs_get_param(s, VS_XY_X) == 0.9f && vs_get_param(s, VS_MAC3_VAL) == 0.7f);
    vd_kernel_destroy(k);
}

// Sample-accurate host MIDI: a note scheduled 300 frames into a 512-frame block is silent before frame 300 and sounds
// from there; the same note through the old block-start path sounds from frame 0. A whole block with no events renders
// exactly as before (one vs_render call).
static void test_kernel_sample_accurate_midi() {
    auto run = [](int64_t offset, bool split, std::vector<float> &outL) {
        VDKernel *k = vd_kernel_create();
        vd_kernel_prepare(k, 48000, 2, 512);
        VSSynth *s = vd_kernel_synth(k);
        vs_set_enabled(s, 1);
        vs_set_param(s, VS_AENV_A, 0.0f);   // instant attack so the first sample after the note is non-zero
        std::vector<float> L(512, 0.f), R(512, 0.f), oL(512), oR(512);
        struct { uint32_t n; AudioBuffer b[2]; } inl{2, {{1, 512 * 4, L.data()}, {1, 512 * 4, R.data()}}};
        struct { uint32_t n; AudioBuffer b[2]; } outl{2, {{1, 512 * 4, oL.data()}, {1, 512 * 4, oR.data()}}};
        auto render = [&] { vd_kernel_render(k, reinterpret_cast<AudioBufferList *>(&inl), reinterpret_cast<AudioBufferList *>(&outl), 512); };
        for (int b = 0; b < 4; ++b) render();   // parameters settle
        const uint8_t on[3] = {0x90, 60, 127};
        if (split) { vd_kernel_begin_block(k, 512); vd_kernel_midi_at(k, on, 3, offset); }
        else vd_kernel_midi(k, on, 3);
        render();
        outL = oL;
        vd_kernel_destroy(k);
    };
    std::vector<float> a, b, c;
    run(300, true, a); run(0, false, b); run(0, true, c);
    double before = 0, after = 0;
    for (int i = 0; i < 300; ++i) before = std::max(before, double(std::fabs(a[i])));
    for (int i = 300; i < 512; ++i) after = std::max(after, double(std::fabs(a[i])));
    CHECK(before == 0.0);                       // nothing before the event's frame
    CHECK(after > 1e-4);                        // the note sounds from its frame
    int first = -1; for (int i = 0; i < 512; ++i) if (a[i] != 0.f) { first = i; break; }
    CHECK(first >= 300 && first < 300 + 16);   // within the engine's 16-sample control block (0.33 ms at 48 kHz)
    bool same = true; for (int i = 0; i < 512; ++i) same &= b[i] == c[i];
    CHECK(same);                                // offset 0 through the new path = the old path, sample for sample
    double early = 0; for (int i = 0; i < 300; ++i) early = std::max(early, double(std::fabs(b[i])));
    CHECK(early > 1e-4);                        // (the old path played it from the block start)
}

int main() {
    test_kernel_sample_accurate_midi();
    test_kernel_synth();
    test_ring_spsc();
    test_kernel_passthrough_and_downmix();
    test_midi_and_params();
    test_bridge("/tmp/vectavj_bridge_test.shm");
    std::printf(failures ? "%d FAILURE(S)\n" : "all DSP tests passed\n", failures);
    return failures ? 1 : 0;
}
