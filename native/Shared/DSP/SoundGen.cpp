// Vektur Vortex's GENERATE (procedural sound designer) for Vektur VJ's MPC pads. See sound_gen.h.
#include "sound_gen.h"
#include "vortex/sound_designer.hpp"
#include <algorithm>
#include <cstdio>
#include <string>

struct VSGAudio { int sr = 48000; std::vector<float> L, R; };

extern "C" VSGAudio *vsg_render(const char *prompt, const double *k, int nk, int kind, double seconds, uint32_t seed, int sr,
                                const volatile int *cancel, char *info, int cap) {
    vv::sd::Controls c; c.duration = std::clamp(seconds, 0.1, 12.0); c.seed = seed; c.sampleRate = sr > 8000 ? sr : 48000;
    c.forceKind = kind; c.cancel = cancel;
    auto cl = [](double v, double lo, double hi) { return std::max(lo, std::min(hi, v)); };
    auto at = [&](int i, double def) { return k && i < nk ? k[i] : def; };
    double *dst[8] = {&c.brightness, &c.complexity, &c.noise, &c.transient, &c.texture, &c.density, &c.evolution, &c.resonance};
    for (int i = 0; i < 8; ++i) *dst[i] = cl(at(i, 0.5), 0, 1);
    c.pitchSemis = cl(at(8, 0), -24, 24); c.pitchMove = cl(at(9, 0), -1, 1); c.width = cl(at(10, 0.5), 0, 1); c.distance = cl(at(11, 0.3), 0, 1);
    c.direction = cl(at(12, 0), -1, 1); c.speed = cl(at(13, 0.5), 0, 1); c.doppler = cl(at(14, 0.5), 0, 1); c.timing = cl(at(15, 0.5), 0, 1);
    c.intensity = cl(at(16, 0.5), 0, 1); c.decay = cl(at(17, 0.5), 0, 1); c.modulation = cl(at(18, 0.5), 0, 1); c.variation = cl(at(19, 0.5), 0, 1);
    c.layers = cl(at(20, 2), 0, 8); c.wet = at(21, -1) < 0 ? -1 : cl(at(21, -1), 0, 1); c.reverse = at(22, 0) > 0.5;
    vv::sd::Result r = vv::sd::render(prompt ? prompt : "", c);
    if (r.L.empty() || (cancel && *cancel)) return nullptr;
    if (info && cap > 0) {
        std::string j = vv::sd::kindName(r.recipe.kind);
        if (r.recipe.second >= 0) { j += " + "; j += vv::sd::kindName(r.recipe.second); }
        std::snprintf(info, size_t(cap), "%s", j.c_str());
    }
    auto *a = new VSGAudio; a->sr = r.sampleRate; a->L = std::move(r.L); a->R = r.R.empty() ? a->L : std::move(r.R);
    return a;
}
extern "C" int vsg_frames(const VSGAudio *a) { return a ? int(a->L.size()) : 0; }
extern "C" int vsg_rate(const VSGAudio *a) { return a ? a->sr : 0; }
extern "C" const float *vsg_left(const VSGAudio *a) { return a ? a->L.data() : nullptr; }
extern "C" const float *vsg_right(const VSGAudio *a) { return a ? a->R.data() : nullptr; }
extern "C" void vsg_free(VSGAudio *a) { delete a; }
extern "C" int vsg_kind_count(void) { return vv::sd::K_COUNT; }
extern "C" const char *vsg_kind_name(int k) { return vv::sd::kindName(k); }
extern "C" int vsg_kind_category(int k) { return vv::sd::kindCategory(k); }
extern "C" const char *vsg_category_name(int c) { return vv::sd::categoryName(c); }
