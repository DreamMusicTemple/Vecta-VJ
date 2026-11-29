// Vektur VJ core — C interface to the Rust audio-analysis library (libvecta_core.a).
// Used by Swift (via the bridging module map) and by the C++ realtime kernel.
#ifndef VECTA_CORE_H
#define VECTA_CORE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define VC_SPEC_BANDS 64
#define VC_WAVE_POINTS 256

/// Per-frame analysis result. Layout matches the Rust `#[repr(C)] Features`.
typedef struct VCFeatures {
    float low, mid, high, level;   // band energies and RMS level, 0..1 (enveloped)
    float beat;                    // tempo-clock pulse, 1 on each beat, decays
    float lfo;                     // one sine cycle per bar, 0..1
    float onset;                   // audio onset pulse, 1 on each detected hit, decays
    float bpm;                     // current tempo
    float phase;                   // beat position (fractional beats)
    uint32_t beat_count;
    float spectrum[VC_SPEC_BANDS]; // log-spaced 30 Hz – 16 kHz, 0..1
    float waveform[VC_WAVE_POINTS];// most recent ~1024 samples, decimated, 0..1 (0.5 = silence)
    float pitch_hz;                // tracked pitch (YIN), Hz; holds the last note
    float pitch_conf;              // confidence of the last estimate, 0..1
    float pitch_n;                 // pitch on a log scale 55 Hz – 1760 Hz, 0..1
} VCFeatures;

typedef struct VCAnalyzer VCAnalyzer;

typedef enum { VC_SYNC_INTERNAL = 0, VC_SYNC_AUDIO = 1, VC_SYNC_HOST = 2 } VCSyncMode;
typedef enum { VC_MOD_NONE = 0, VC_MOD_LOW, VC_MOD_MID, VC_MOD_HIGH, VC_MOD_LEVEL, VC_MOD_BEAT, VC_MOD_LFO } VCModSource;

VCAnalyzer *vc_analyzer_new(float sample_rate);
void vc_analyzer_free(VCAnalyzer *a);
void vc_analyzer_set_sample_rate(VCAnalyzer *a, float sample_rate);
/// Feed mono samples. Not realtime-safe to call from the audio thread; drain the C++ ring instead.
void vc_analyzer_push(VCAnalyzer *a, const float *samples, uint32_t n);
/// Advance by dt seconds (one video frame) and write the features.
void vc_analyzer_process(VCAnalyzer *a, float dt, VCFeatures *out);
void vc_analyzer_set_bpm(VCAnalyzer *a, float bpm);
void vc_analyzer_set_sync(VCAnalyzer *a, int32_t mode);
void vc_analyzer_set_host_beat(VCAnalyzer *a, double beat_position, double tempo);
void vc_analyzer_tap(VCAnalyzer *a, double time_seconds);
void vc_analyzer_set_gain(VCAnalyzer *a, float gain);
void vc_analyzer_set_sensitivity(VCAnalyzer *a, float sens);

/// base + amount * source * (max - min), clamped to [min, max].
float vc_mod_apply(const VCFeatures *f, float base, float min, float max, float amount, int32_t source);
/// Tempo of a whole track. bpm, first-beat offset in seconds, confidence (>1.5 = confident).
typedef struct VCTempoResult { float bpm; float offset; float confidence; } VCTempoResult;
/// Analyse a complete mono track. Takes ~50 ms per minute of audio; call off the main thread.
VCTempoResult vc_detect_tempo(const float *samples, uint64_t n, float sample_rate);
/// Energy envelope for song-section detection: 3 floats (bass, all, treble) per 100 ms frame. Returns frames written.
uint32_t vc_energy_envelope(const float *samples, uint64_t n, float sample_rate, float *out, uint32_t max_frames);
/// First bar of each song section (bar 0 = first downbeat). count 0 = automatic. Returns how many were written.
uint32_t vc_detect_sections(const float *env, uint32_t frames, float hop, float bpm, float offset, uint32_t count, uint32_t *out, uint32_t max_out);

/// GLSL ES 3.00 fragment shader → Metal source (Vektur VJ's own translator). repeat_csv: sampler names that wrap.
/// Returns a malloc'd string: the translation followed by "//@@VJ-LAYOUT" uniform lines, or "ERROR:<message>".
/// Free it with vc_string_free.
char *vc_glsl_to_msl(const char *glsl, const char *repeat_csv);
void vc_string_free(char *s);

uint32_t vc_core_version(void);

#ifdef __cplusplus
}
#endif
#endif
