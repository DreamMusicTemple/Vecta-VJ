// Vektur VJ Send ↔ Vektur VJ: each Send plug-in (an insert on another channel of the host) writes a mono copy of its
// channel into one of 8 shared rings; Vektur VJ (plug-in or app) reads them and analyses each ring with its own
// analyser, so a layer can follow that channel's sound.
//
// Header-only so the small Send extension does not link VectaVJKit. The rings live in a file in the App Group
// container, memory-mapped by every process (one writer per ring: the Send set to that number).
// Audio thread (writer): plain memory writes and atomic stores only — no allocation, locks or system calls.
#ifndef VJ_SENDS_H
#define VJ_SENDS_H

#include <stdint.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/stat.h>

#define VJ_SEND_COUNT 8
#define VJ_SEND_RING 16384u            /* samples per ring (power of two): ~340 ms at 48 kHz */
#define VJ_SEND_MAGIC 0x564A5344u      /* "VJSD" */
#define VJ_SEND_VERSION 2u             /* 2: + MIDI from each Send */
#define VJ_SEND_MIDI 256u              /* MIDI messages kept per Send (power of two) */

typedef struct {
    uint64_t write_pos;     /* total samples written (atomic; release after the samples) */
    uint64_t heartbeat_ns;  /* CLOCK_UPTIME_RAW time of the last write (atomic) */
    uint32_t instance;      /* id of the Send that wrote last (two Sends on one number show up as flicker) */
    float sample_rate;
    float peak;             /* recent peak 0…1, for meters */
    uint32_t pad;
    float ring[VJ_SEND_RING];
} VJSendSlot;

/* MIDI the host sends to a Send (where the host routes MIDI to effects): status | data1 << 8 | data2 << 16.
   One writer per ring (the Send with that number); Vektur VJ reads them once a frame (the perform channel, synths…). */
typedef struct {
    uint32_t write_pos;     /* messages written (atomic; release after the message) */
    uint32_t pad;
    uint32_t msg[VJ_SEND_MIDI];
} VJSendMidi;

typedef struct {
    uint32_t magic;
    uint32_t version;
    uint64_t reserved[7];
    VJSendSlot slot[VJ_SEND_COUNT];
    VJSendMidi midi[VJ_SEND_COUNT];
} VJSendShm;

/** Maps the shared rings (creating the file if needed). NULL when the App Group is unavailable. */
static inline VJSendShm *vj_sends_open(const char *path) {
    if (!path) return NULL;
    int fd = open(path, O_RDWR | O_CREAT, 0644);
    if (fd < 0) return NULL;
    struct stat st;
    if (fstat(fd, &st) != 0) { close(fd); return NULL; }
    if (st.st_size < (off_t)sizeof(VJSendShm) && ftruncate(fd, (off_t)sizeof(VJSendShm)) != 0) { close(fd); return NULL; }
    void *mem = mmap(NULL, sizeof(VJSendShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    close(fd);   /* the mapping stays valid */
    if (mem == MAP_FAILED) return NULL;
    VJSendShm *s = (VJSendShm *)mem;
    if (s->magic != VJ_SEND_MAGIC || s->version != VJ_SEND_VERSION) {
        memset(s, 0, sizeof(VJSendShm));
        __atomic_store_n(&s->version, VJ_SEND_VERSION, __ATOMIC_RELAXED);
        __atomic_store_n(&s->magic, VJ_SEND_MAGIC, __ATOMIC_RELEASE);
    }
    return s;
}

static inline void vj_sends_close(VJSendShm *s) { if (s) munmap(s, sizeof(VJSendShm)); }

/** Audio thread (the Send): appends `n` mono samples to ring `index` (0…7). */
static inline void vj_send_write(VJSendShm *s, int index, const float *mono, uint32_t n, float sample_rate,
                                 uint64_t now_ns, uint32_t instance) {
    if (!s || index < 0 || index >= VJ_SEND_COUNT || !mono) return;
    VJSendSlot *sl = &s->slot[index];
    uint64_t w = __atomic_load_n(&sl->write_pos, __ATOMIC_RELAXED);
    float pk = sl->peak * 0.9f;
    for (uint32_t i = 0; i < n; i++) {
        float v = mono[i];
        sl->ring[(w + i) & (VJ_SEND_RING - 1)] = v;
        float a = v < 0 ? -v : v;
        if (a > pk) pk = a;
    }
    sl->peak = pk > 1.f ? 1.f : pk;
    sl->sample_rate = sample_rate;
    sl->instance = instance;
    __atomic_store_n(&sl->write_pos, w + n, __ATOMIC_RELEASE);
    __atomic_store_n(&sl->heartbeat_ns, now_ns, __ATOMIC_RELEASE);
}

/** Audio thread (the Send): one MIDI message from the host. */
static inline void vj_send_midi(VJSendShm *s, int index, uint8_t status, uint8_t d1, uint8_t d2) {
    if (!s || index < 0 || index >= VJ_SEND_COUNT) return;
    VJSendMidi *m = &s->midi[index];
    uint32_t w = __atomic_load_n(&m->write_pos, __ATOMIC_RELAXED);
    m->msg[w & (VJ_SEND_MIDI - 1)] = (uint32_t)status | ((uint32_t)d1 << 8) | ((uint32_t)d2 << 16);
    __atomic_store_n(&m->write_pos, w + 1, __ATOMIC_RELEASE);
}
/** Reader: MIDI messages of Send `index` since *read_pos (at most `max`); returns how many. Behind by more than the
 *  ring: the oldest are skipped. */
static inline uint32_t vj_send_midi_read(VJSendShm *s, int index, uint32_t *read_pos, uint32_t *out, uint32_t max) {
    if (!s || index < 0 || index >= VJ_SEND_COUNT || !read_pos || !out) return 0;
    VJSendMidi *m = &s->midi[index];
    const uint32_t w = __atomic_load_n(&m->write_pos, __ATOMIC_ACQUIRE);
    uint32_t r = *read_pos;
    if (w - r > VJ_SEND_MIDI) r = w - VJ_SEND_MIDI;
    uint32_t n = 0;
    while (r != w && n < max) { out[n++] = m->msg[r & (VJ_SEND_MIDI - 1)]; ++r; }
    *read_pos = r;
    return n;
}
static inline uint32_t vj_send_midi_position(VJSendShm *s, int index) {
    return (s && index >= 0 && index < VJ_SEND_COUNT) ? __atomic_load_n(&s->midi[index].write_pos, __ATOMIC_ACQUIRE) : 0;
}

/** Reader: copies new samples of ring `index` since *read_pos (at most `max`) into `out`; returns how many.
 *  A reader that fell behind skips to the newest half ring. */
static inline uint32_t vj_send_read(VJSendShm *s, int index, uint64_t *read_pos, float *out, uint32_t max) {
    if (!s || index < 0 || index >= VJ_SEND_COUNT || !read_pos || !out) return 0;
    VJSendSlot *sl = &s->slot[index];
    uint64_t w = __atomic_load_n(&sl->write_pos, __ATOMIC_ACQUIRE);
    uint64_t r = *read_pos;
    if (r > w || w - r > VJ_SEND_RING / 2) r = w > VJ_SEND_RING / 2 ? w - VJ_SEND_RING / 2 : 0;
    uint64_t avail = w - r;
    uint32_t n = avail > max ? max : (uint32_t)avail;
    for (uint32_t i = 0; i < n; i++) out[i] = sl->ring[(r + i) & (VJ_SEND_RING - 1)];
    *read_pos = r + n;
    return n;
}

static inline uint64_t vj_send_heartbeat(const VJSendShm *s, int index) {
    if (!s || index < 0 || index >= VJ_SEND_COUNT) return 0;
    return __atomic_load_n(&s->slot[index].heartbeat_ns, __ATOMIC_ACQUIRE);
}
static inline float vj_send_sample_rate(const VJSendShm *s, int index) {
    return (s && index >= 0 && index < VJ_SEND_COUNT) ? s->slot[index].sample_rate : 0.f;
}
static inline float vj_send_peak(const VJSendShm *s, int index) {
    return (s && index >= 0 && index < VJ_SEND_COUNT) ? s->slot[index].peak : 0.f;
}

#endif
