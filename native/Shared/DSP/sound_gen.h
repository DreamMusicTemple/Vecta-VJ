/* Vektur Vortex's GENERATE sound designer for the MPC pads: a description, a sound type and a few controls render
   a stereo sample offline (never on the audio thread). Rule-based and deterministic: the same seed gives the same
   sound. Implemented in SoundGen.cpp over DSP/vortex/sound_designer.hpp. */
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct VSGAudio VSGAudio;
/* controls[k] (missing ones take their defaults): 0 brightness, 1 complexity, 2 noise, 3 transient, 4 texture,
   5 density, 6 evolution, 7 resonance (all 0…1, 0.5), 8 pitch semitones (−24…24, 0), 9 pitch movement (−1…1, 0),
   10 width (0.5), 11 distance (0.3), 16 intensity (0.5), 17 decay (0.5), 18 modulation (0.5), 19 variation (0.5),
   20 layers (0…8, 2), 21 reverb (−1 auto, 0…1), 22 reverse (0/1). kind: −1 = from the description. cancel: optional. */
VSGAudio *vsg_render(const char *prompt, const double *controls, int n_controls, int kind, double seconds, uint32_t seed,
                     int sample_rate, const volatile int *cancel, char *info, int info_cap);
int vsg_frames(const VSGAudio *a);
int vsg_rate(const VSGAudio *a);
const float *vsg_left(const VSGAudio *a);
const float *vsg_right(const VSGAudio *a);
void vsg_free(VSGAudio *a);
int vsg_kind_count(void);
const char *vsg_kind_name(int kind);
int vsg_kind_category(int kind);            /* 0 Original, 1 Water & foley, 2 Impacts, 3 Vehicles, 4 Animals, 5 Voices, 6 Sci-fi, 7 Synth */
const char *vsg_category_name(int category);
#ifdef __cplusplus
}
#endif
