// Vektur VJ realtime DSP layer (C++ implementation, C interface).
//
//  • VDRing    — lock-free single-producer/single-consumer float ring (audio thread → render thread)
//  • VDKernel  — the AUv3 render kernel: audio passthrough, mono downmix into a ring,
//                MIDI capture, host tempo capture, host-automatable parameters
//  • VDBridge  — cross-process shared memory (App Group file) carrying analysis features
//                from the plug-in to the standalone app
//
// Functions marked [RT] are realtime-safe: no locks, no allocation, no system calls.
#ifndef VECTA_DSP_H
#define VECTA_DSP_H

#include <stdint.h>
#include <stddef.h>

#if __has_include(<CoreAudioTypes/CoreAudioTypes.h>)
#include <CoreAudioTypes/CoreAudioTypes.h>
#else
// Minimal stand-in so the DSP layer can be unit-tested off Apple platforms.
typedef struct AudioBuffer { uint32_t mNumberChannels; uint32_t mDataByteSize; void *mData; } AudioBuffer;
typedef struct AudioBufferList { uint32_t mNumberBuffers; AudioBuffer mBuffers[1]; } AudioBufferList;
#endif

#ifdef __cplusplus
extern "C" {
#endif

// ---------------------------------------------------------------- ring
typedef struct VDRing VDRing;
VDRing *vd_ring_create(uint32_t capacity_frames);
void vd_ring_destroy(VDRing *r);
uint32_t vd_ring_write(VDRing *r, const float *src, uint32_t n);        // [RT] producer
uint32_t vd_ring_read(VDRing *r, float *dst, uint32_t max);             // consumer
uint32_t vd_ring_available(const VDRing *r);

// ---------------------------------------------------------------- kernel
enum {
    VD_PARAM_CROSSFADER = 0,
    VD_PARAM_MASTER = 1,
    VD_PARAM_SCENE = 2,      // 0 = none, 1..32 trigger that scene when changed
    VD_PARAM_BLACKOUT = 3,
    VD_PARAM_STROBE = 4,
    VD_PARAM_WET = 5,        // audio passthrough level (1 = unity)
    VD_PARAM_MASTER_SPEED = 6, // 0..4, 1 = normal
    VD_PARAM_HUE = 7,        // 0..1 hue shift of the output
    VD_PARAM_SATURATION = 8, // 0..2, 1 = normal
    VD_PARAM_LAYER0 = 16,    // 16..23: layer opacities
    VD_PARAM_LAYER_SPEED0 = 24, // 24..31: layer speeds (0..4)
    VD_PARAM_MACRO0 = 32,    // 32..47: macro sliders 1-16 (each drives any parameter in the set)
    VD_PARAM_LAYER_FX0 = 48, // 48..55: layer effects on / off
    VD_PARAM_SYNTH0 = 56,    // 56..63: Vektur Spectra XY X, XY Y, Macro 1-4, Morph pad X, Y (forwarded straight to the synth)
    VD_PARAM_COUNT = 64
};

typedef struct VDKernel VDKernel;
VDKernel *vd_kernel_create(void);
void vd_kernel_destroy(VDKernel *k);
void vd_kernel_prepare(VDKernel *k, double sample_rate, uint32_t channels, uint32_t max_frames);
double vd_kernel_sample_rate(const VDKernel *k);
uint32_t vd_kernel_max_frames(const VDKernel *k);

AudioBufferList *vd_kernel_input_list(VDKernel *k, uint32_t frames);    // [RT] buffers for pullInputBlock
void vd_kernel_render(VDKernel *k, const AudioBufferList *in, AudioBufferList *out, uint32_t frames); // [RT]
void vd_kernel_midi(VDKernel *k, const uint8_t *bytes, uint32_t len);   // [RT]
/// Sample-accurate host MIDI: call vd_kernel_begin_block once per render block (before any event), then
/// vd_kernel_midi_at for each MIDI event with its offset into the block (eventSampleTime − timestamp.mSampleTime);
/// the synth renders up to that frame before the event is applied. vd_kernel_render finishes the block. [RT]
void vd_kernel_begin_block(VDKernel *k, uint32_t frames);
void vd_kernel_midi_at(VDKernel *k, const uint8_t *bytes, uint32_t len, int64_t offset);
void vd_kernel_set_host_context(VDKernel *k, double beat, double tempo, int playing); // [RT]

uint32_t vd_kernel_read_audio(VDKernel *k, float *dst, uint32_t max);
/// Recording inside the plug-in: while enabled, each block's output is queued as interleaved stereo floats.
void vd_kernel_rec_enable(VDKernel *k, int on);
/// [RT] Each render block: the block's host time (mHostTime: when it is heard) and now (mach_absolute_time). Keeps
/// how far ahead the host renders, and while recording the host time of the first recorded sample.
void vd_kernel_note_time(VDKernel *k, uint64_t block_host_time, uint64_t now);
uint64_t vd_kernel_rec_anchor(VDKernel *k);   /* 0 until the first recorded block */
int64_t vd_kernel_lead_ticks(VDKernel *k);
/// Drains up to max_floats queued floats (an even number: L, R pairs). Returns the number copied.
uint32_t vd_kernel_rec_read(VDKernel *k, float *dst, uint32_t max_floats);
/// Copies up to max_messages 3-byte MIDI messages into dst (3 bytes each). Returns message count.
/// Channel messages plus MIDI clock: real-time F8/FA/FB/FC arrive as (status, 0, 0), song position F2 with its two data bytes.
uint32_t vd_kernel_read_midi(VDKernel *k, uint8_t *dst, uint32_t max_messages);
/// Returns 1 when the host has supplied a musical context since the last call.
int vd_kernel_host_context(VDKernel *k, double *beat, double *tempo, int *playing);
float vd_kernel_peak(VDKernel *k);
/// The kernel's built-in synth (Vektur Spectra, see spectra.h). Owned by the kernel; valid while it lives.
struct VSSynth *vd_kernel_synth(VDKernel *k);                                       // input peak since last call

void vd_kernel_set_param(VDKernel *k, uint32_t address, float value);   // [RT]
float vd_kernel_get_param(const VDKernel *k, uint32_t address);         // [RT]
/// Increments whenever any parameter is set from the host side.
uint32_t vd_kernel_param_serial(const VDKernel *k);

// ---------------------------------------------------------------- bridge
#define VD_BRIDGE_PAYLOAD_BYTES 1332   /* sizeof(VCFeatures) */
typedef struct VDBridge VDBridge;
/// Opens (and creates, if writer) a shared-memory file. Returns NULL on failure.
VDBridge *vd_bridge_open(const char *path, int writer);
void vd_bridge_close(VDBridge *b);
void vd_bridge_write(VDBridge *b, const void *payload, uint32_t bytes, double timestamp);
/// Returns 1 and fills payload/timestamp when a consistent snapshot was read.
int vd_bridge_read(VDBridge *b, void *payload, uint32_t bytes, double *timestamp);

#ifdef __cplusplus
}
#endif
#endif
