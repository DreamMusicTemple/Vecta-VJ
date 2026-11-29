// Renders events.txt through the C++ engine → out_cpp.f32 (interleaved stereo float32).
#include "../../native/Shared/DSP/Spectra.cpp"
#include <cstdio>
#include <string>
#include <vector>
int main(int argc, char **argv) {
    FILE *f = std::fopen(argc > 1 ? argv[1] : "events.txt", "r"); if (!f) return 1;
    VSSynth *s = vs_create(); vs_prepare(s, 48000, 4096); vs_set_enabled(s, 1);
    std::vector<float> out, L(4096), R(4096); long pos = 0; char kind[8]; long fr;
    auto renderTo = [&](long target) { while (pos < target) { const int n = int(std::min<long>(128 - pos % 128, target - pos)); vs_render(s, L.data(), R.data(), n); for (int i = 0; i < n; ++i) { out.push_back(L[i]); out.push_back(R[i]); } pos += n; } };
    while (std::fscanf(f, "%7s", kind) == 1) {
        if (std::string(kind) == "END") { std::fscanf(f, "%ld", &fr); renderTo(fr); break; }
        fr = std::atol(kind); char k[4]; std::fscanf(f, "%3s", k); renderTo(fr);
        if (k[0] == 'P') { int id; double v; std::fscanf(f, "%d %lf", &id, &v); vs_set_param(s, id, float(v)); }
        else if (k[0] == 'C') { double bpm, beat; std::fscanf(f, "%lf %lf", &bpm, &beat); vs_set_tempo(s, float(bpm), beat); }
        else if (k[0] == 'S') { int slot, n; std::fscanf(f, "%d %d", &slot, &n); std::vector<float> vals(n); for (int i = 0; i < n; ++i) { double x; std::fscanf(f, "%lf", &x); vals[i] = float(x); } vs_set_snapshot(s, slot, n ? vals.data() : nullptr, n); }
        else if (k[0] == 'D') { char op[4]; std::fscanf(f, "%3s", op);   // Vektur Pulse
            if (op[0] == 'p') { int id; double v; std::fscanf(f, "%d %lf", &id, &v); vdr_set_param(s, id, float(v)); }
            else if (op[0] == 's') { int pt, tr, st, on, rat; double vel, pan, pitch; std::fscanf(f, "%d %d %d %d %lf %lf %lf %d", &pt, &tr, &st, &on, &vel, &pan, &pitch, &rat); vdr_set_step(s, pt, tr, st, on, float(vel), float(pan), float(pitch), rat); }
            else if (op[0] == 'k') { int pt, tr, ln, dv; std::fscanf(f, "%d %d %d %d", &pt, &tr, &ln, &dv); vdr_set_track(s, pt, tr, ln, dv); }
            else if (op[0] == 'b') { int pt, b; std::fscanf(f, "%d %d", &pt, &b); vdr_set_bars(s, pt, b); }
            else if (op[0] == 'c') { int on, n; std::fscanf(f, "%d %d", &on, &n); std::vector<int> c(n); for (int i = 0; i < n; ++i) std::fscanf(f, "%d", &c[i]); vdr_set_chain(s, c.data(), n, on); }
            else if (op[0] == 'y') { int pt; std::fscanf(f, "%d", &pt); vdr_select(s, pt); }
            else if (op[0] == 'z') { int on; std::fscanf(f, "%d", &on); vdr_play(s, on); }
            else if (op[0] == 'r') { int on; std::fscanf(f, "%d", &on); vdr_set_record(s, on); }
            else if (op[0] == 'e') { int on; std::fscanf(f, "%d", &on); vdr_set_enabled(s, on); }
            else if (op[0] == 'f') { int pt, tr, st; double cr, dl, rv, pr; std::fscanf(f, "%d %d %d %lf %lf %lf %lf", &pt, &tr, &st, &cr, &dl, &rv, &pr); vdr_set_step_fx(s, pt, tr, st, float(cr), float(dl), float(rv), float(pr)); }
            else if (op[0] == 'w') { int tr, n; double hz, dec, rate; std::fscanf(f, "%d %d %lf %lf %lf", &tr, &n, &hz, &dec, &rate);   // a generated test sample
                std::vector<float> d(size_t(n > 0 ? n : 0)); for (int i = 0; i < n; ++i) d[size_t(i)] = float(std::sin(2.0 * 3.141592653589793 * hz * i / rate) * std::exp(-i / (dec * rate)) * (1.0 - double(i) / n));
                vdr_set_sample(s, tr, n > 0 ? d.data() : nullptr, n, rate); } }
        else if (k[0] == 'E') { double e[5]; std::fscanf(f, "%lf %lf %lf %lf %lf", &e[0], &e[1], &e[2], &e[3], &e[4]); vs_set_audio_features(s, float(e[0]), float(e[1]), float(e[2]), float(e[3]), float(e[4])); }
        else { int a, b, c; std::fscanf(f, "%d %d %d", &a, &b, &c); vs_midi_rt(s, uint8_t(a), uint8_t(b), uint8_t(c)); }
    }
    FILE *o = std::fopen("out_cpp.f32", "wb"); std::fwrite(out.data(), 4, out.size(), o); std::fclose(o);
    std::printf("C++: %zu frames\n", out.size() / 2);
}
