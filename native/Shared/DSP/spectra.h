// Vektur Spectra — the built-in subtractive synthesiser (C++ engine, C interface).
//
// One engine serves the standalone app (an AVAudioSourceNode in the existing AVAudioEngine) and the AUv3
// plug-in (mixed into the host track by VDKernel, played from host MIDI on the render thread).
// The web build runs a line-for-line JavaScript port (web/spectra-dsp.js) in an AudioWorklet;
// tests/spectra_tests.cpp checks the two produce the same samples.
//
// Threading
//   [RT]  realtime-safe: no locks, no allocation, no system calls.
//   vs_set_param / vs_set_enabled: any thread (relaxed atomics).
//   vs_push_midi / vs_panic: ONE non-realtime producer thread (the main thread) → lock-free queue → render thread.
//   vs_push_midi_input: ONE other producer thread (the CoreMIDI input thread) → its own lock-free queue → render thread.
//   vs_midi_rt: only on the render thread (AUv3 host MIDI).
//   vs_prepare: not while vs_render can run (AU allocateRenderResources, or before the source node starts).
#ifndef VEKTUR_SPECTRA_H
#define VEKTUR_SPECTRA_H

#include <stdint.h>
#include "spectra_params.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct VSSynth VSSynth;

VSSynth *vs_create(void);
void vs_destroy(VSSynth *s);
void vs_prepare(VSSynth *s, double sample_rate, uint32_t max_frames);

void vs_set_param(VSSynth *s, int32_t id, float value);
float vs_get_param(const VSSynth *s, int32_t id);
void vs_set_enabled(VSSynth *s, int on);
int vs_enabled(const VSSynth *s);

/// MIDI from the main thread (on-screen keyboard, CoreMIDI after it was funnelled to the main thread).
void vs_push_midi(VSSynth *s, uint8_t status, uint8_t d1, uint8_t d2);
/// MIDI straight from the CoreMIDI input thread (standalone app): its own queue, so hardware notes reach the engine
/// at the next render callback without a hop through the main thread. Lock-free, never blocks.
void vs_push_midi_input(VSSynth *s, uint8_t status, uint8_t d1, uint8_t d2);
/// MIDI on the render thread (AUv3). [RT]
void vs_midi_rt(VSSynth *s, uint8_t status, uint8_t d1, uint8_t d2);
/// Does this status byte belong to the synth (note on / off on its channel, synth enabled)? Used by the
/// clip-trigger MIDI mapping so notes that play the synth do not also launch clips.
int vs_wants_note(const VSSynth *s, uint8_t status);
/// Stops every voice at once (queued from the main thread).
void vs_panic(VSSynth *s);
/// Tempo and the app's running beat count (for tempo-synced LFOs). Any thread, ~once per frame.
void vs_set_tempo(VSSynth *s, float bpm, double beat);
/// The app's audio analysis (0…1) as modulation sources: level, bass, mid, high, transient. Any thread, ~once per frame.
void vs_set_audio_features(VSSynth *s, float level, float bass, float mid, float high, float transient);

/// Renders `frames` stereo samples (overwrites). [RT]
void vs_render(VSSynth *s, float *left, float *right, uint32_t frames);

/// Live signals for the visuals (stage 3), 0…1 each, updated every 16 samples. Any thread.
enum { VS_TEL_AENV, VS_TEL_FENV, VS_TEL_MENV, VS_TEL_LFO1, VS_TEL_LFO2, VS_TEL_LFO3, VS_TEL_NOTE, VS_TEL_VEL, VS_TEL_GATE,
       VS_TEL_NOTE_ONS, VS_TEL_NOTE_OFFS, VS_TEL_CUTOFF, VS_TEL_RES, VS_TEL_MORPH, VS_TEL_LEVEL, VS_TEL_VOICES, VS_TEL_COUNT };
/// note-ons / note-offs are running counts (the app turns increases into pulses).
void vs_get_telemetry(const VSSynth *s, float *out, int n);
/// A/B/C/D morph pad (stage 4): store a full parameter set (VS_PARAM_COUNT values, by id) in corner 0–3 (A, B, C, D);
/// values = NULL or n = 0 empties the corner (it then follows the current sound). Not realtime — call from the UI thread.
void vs_set_snapshot(VSSynth *s, int slot, const float *values, int n);

// ---------------------------------------------------------------- Vektur Pulse: the drum machine inside the synth object
// Rendered by vs_render (added to the synth's output), played by MIDI notes on its channel (default 10: notes 36, 38,
// 42, 46, 39, 45 → tracks 1–6) through vs_push_midi / vs_midi_rt, clocked by vs_set_tempo. Parameters: drums_params.h.
#include "drums_params.h"
#define VDR_TEL_COUNT (4 + 3 * VDR_TRACKS)   /* playing (0, 0.5 waiting, 1), pattern, chain position, level; step, hits, envelope per track */
int vs_active(const VSSynth *s);             /* synth or drums on: the host should render */
void vdr_set_enabled(VSSynth *s, int on);
int vdr_enabled(const VSSynth *s);
void vdr_set_param(VSSynth *s, int32_t id, float value);
float vdr_get_param(const VSSynth *s, int32_t id);
void vdr_set_step(VSSynth *s, int pattern, int track, int step, int on, float velocity, float pan, float pitch, int ratchet);
void vdr_set_track(VSSynth *s, int pattern, int track, int length, int division);
/// A step's own effects: crush 0…1 (0 off, 1 = 2 bits), delay and reverb sends 0…1 added to the track's, and the
/// probability 0…1 that it plays each time round (1 = always). Main thread.
void vdr_set_step_fx(VSSynth *s, int pattern, int track, int step, float crush, float delay, float reverb, float probability);
/// Gives a track an imported sample (mono float frames at `rate`; at most VDR_SAMPLE_MAX_SECONDS), or removes it
/// (mono = NULL). The track then plays the sample instead of its drum model. Main thread; lock-free hand-over.
#define VDR_SAMPLE_MAX_SECONDS 30
int vdr_set_sample(VSSynth *s, int track, const float *mono, int frames, double rate);
/// Main thread, now and then (once per frame): frees samples the audio thread has let go of.
void vdr_collect(VSSynth *s);
void vdr_set_bars(VSSynth *s, int pattern, int bars);
void vdr_set_chain(VSSynth *s, const int *patterns, int n, int on);
void vdr_select(VSSynth *s, int pattern);   /* stopped: now; playing: at the end of the current pattern */
void vdr_play(VSSynth *s, int play);         /* play starts on the next beat */
void vdr_set_record(VSSynth *s, int on);
void vdr_get_telemetry(const VSSynth *s, float *out, int n);
int vdr_pop_record(VSSynth *s, int *pattern, int *track, int *step, float *velocity);   /* steps written by recording */
/* MPC pads on the screen: velocity 0…1 plays track `track` (recorded while REC is on, and sent as MIDI out);
   0 releases it (looping and held samples go to their release). */
void vdr_pad(VSSynth *s, int track, float velocity);
/* touch strips 0…2: value 0…1, touched, and the performance effects each plays (bit mask: 1 stutter, 2 delay throw,
   4 reverb throw, 8 filter, 16 pitch, 32 gate, 64 bit crush). */
void vdr_set_strip(VSSynth *s, int strip, float value, int touched);
void vdr_set_strip_fx(VSSynth *s, int strip, int mask);
/* MIDI out of pad and sequencer hits (when "MIDI out" is on): status | data1 << 8 | data2 << 16, and the frame in
   the block it was played in. Drained by the app's MIDI output or the plug-in's render block. */
int vdr_pop_midi_out(VSSynth *s, uint32_t *message, uint32_t *frame);
/* playback position of each track's sample, 0…1 of the whole sample (-1 while silent), for the waveform display */
void vdr_get_sample_positions(const VSSynth *s, float *out, int n);
int vs_active_voices(const VSSynth *s);
/// Output peak since the last call.
float vs_peak(VSSynth *s);

/* perform lane: per drum pattern, each touch strip's value on each 1/16 step (0 = off, else 0.01…1). It plays the
   strip's effects (as if touched at that value) while the drums play; a real touch on the strip wins. Main thread. */
#define VDR_LANE_STEPS 64
void vdr_set_lane(VSSynth *s, int pattern, int strip, const float *values, int n);
/* beat inside the playing drum pattern (-1 stopped), for the perform lane's visual punch-ins */
float vdr_position(const VSSynth *s);

// ---------------------------------------------------------------- synths 2 and 3, transport, note sequencer
/* Synth 1 is the engine vs_create returns; synths 2 and 3 live inside it and vs_render mixes all three (and the
   drums). vs_child(s, 1 or 2) gives synths 2 and 3 to the same calls as synth 1 (parameters, MIDI, telemetry, the
   sequence) — do not vs_destroy, vs_prepare or vs_render a child. MIDI input pushed to synth 1 (vs_push_midi_input,
   vs_midi_rt) reaches all three; each plays the notes on its own MIDI channel. */
VSSynth *vs_child(VSSynth *s, int index);
/* The transport, shared by the drums and every synth's sequence: play starts on the next beat (all together), stop
   stops them all. Call on synth 1. Main thread. */
void vs_transport(VSSynth *s, int play);
/* A MIDI channel (1…16, 0 = none) the app keeps for itself (the perform channel: punch-ins and touch strips):
   vs_wants_note says no to its notes, so they reach the app's own handler. */
void vs_reserve_channel(VSSynth *s, int ch);
int vs_transport_running(const VSSynth *s);

#define VSQ_PATTERNS 8
#define VSQ_NOTES 256
#define VSQ_CHAIN 16
#define VSQ_FX (VS_REV_WIDTH - VS_CHO_MIX + 1)   /* per-pattern effects: the chorus … reverb parameters */
typedef struct { float start, len; uint8_t note, vel, pad0, pad1; } VSQNote;   /* start and length in beats from the pattern start */
typedef struct {
    int bars[VSQ_PATTERNS];                  /* 1, 2 or 4 */
    int n[VSQ_PATTERNS];
    VSQNote notes[VSQ_PATTERNS][VSQ_NOTES];   /* sorted by start */
    int hasFx[VSQ_PATTERNS];
    float fx[VSQ_PATTERNS][VSQ_FX];
    int chain[VSQ_CHAIN], chainN, chainOn, sel;
} VSQBank;
/* A synth's sequence. Build a bank (main thread), fill it, publish it: the audio thread swaps it in at its next
   control tick (no allocation or lock there). vsq_collect (main thread, once a frame) frees banks it let go of. */
VSQBank *vsq_bank_new(void);
void vsq_bank_pattern(VSQBank *b, int pattern, int bars, const VSQNote *notes, int n, const float *fx /* VSQ_FX values or NULL */);
void vsq_bank_chain(VSQBank *b, const int *chain, int n, int on, int selected);
void vsq_publish(VSSynth *s, VSQBank *b);   /* takes ownership */
void vsq_collect(VSSynth *s);
void vsq_set_on(VSSynth *s, int on);         /* this synth's sequence plays with the transport */
void vsq_set_record(VSSynth *s, int on);     /* notes played (screen, MIDI) while it runs are recorded */
int vsq_pop_record(VSSynth *s, int *pattern, float *start, float *len, int *note, int *velocity);
void vsq_get_state(const VSSynth *s, float *out, int n);   /* playing (1, 0.5 waiting), pattern, beat in pattern, pattern beats */

#ifdef __cplusplus
}
#endif
#endif
