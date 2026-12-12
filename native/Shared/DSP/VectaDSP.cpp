// Vektur VJ realtime DSP layer — implementation. See vecta_dsp.h.
#include "vecta_dsp.h"
#include "spectra.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <new>
#include <vector>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {

uint32_t nextPow2(uint32_t v) {
    uint32_t p = 1;
    while (p < v && p < (1u << 30)) p <<= 1;
    return p;
}

} // namespace

// ============================================================== ring
struct VDRing {
    std::vector<float> buf;
    uint32_t mask = 0;
    alignas(64) std::atomic<uint32_t> head{0}; // written by producer
    alignas(64) std::atomic<uint32_t> tail{0}; // written by consumer

    explicit VDRing(uint32_t cap) : buf(nextPow2(std::max<uint32_t>(cap, 64))), mask(uint32_t(buf.size()) - 1) {}

    uint32_t write(const float *src, uint32_t n) {
        const uint32_t h = head.load(std::memory_order_relaxed);
        const uint32_t t = tail.load(std::memory_order_acquire);
        const uint32_t cap = mask + 1;
        n = std::min(n, cap - (h - t));
        const uint32_t i = h & mask;
        const uint32_t first = std::min(n, cap - i);
        std::memcpy(&buf[i], src, first * sizeof(float));
        if (n > first) std::memcpy(&buf[0], src + first, (n - first) * sizeof(float));
        head.store(h + n, std::memory_order_release);
        return n;
    }

    uint32_t read(float *dst, uint32_t max) {
        const uint32_t t = tail.load(std::memory_order_relaxed);
        const uint32_t h = head.load(std::memory_order_acquire);
        const uint32_t cap = mask + 1;
        const uint32_t n = std::min(max, h - t);
        const uint32_t i = t & mask;
        const uint32_t first = std::min(n, cap - i);
        std::memcpy(dst, &buf[i], first * sizeof(float));
        if (n > first) std::memcpy(dst + first, &buf[0], (n - first) * sizeof(float));
        tail.store(t + n, std::memory_order_release);
        return n;
    }

    uint32_t available() const { return head.load(std::memory_order_acquire) - tail.load(std::memory_order_acquire); }
};

extern "C" VDRing *vd_ring_create(uint32_t capacity_frames) { return new (std::nothrow) VDRing(capacity_frames); }
extern "C" void vd_ring_destroy(VDRing *r) { delete r; }
extern "C" uint32_t vd_ring_write(VDRing *r, const float *src, uint32_t n) { return (r && src) ? r->write(src, n) : 0; }
extern "C" uint32_t vd_ring_read(VDRing *r, float *dst, uint32_t max) { return (r && dst) ? r->read(dst, max) : 0; }
extern "C" uint32_t vd_ring_available(const VDRing *r) { return r ? r->available() : 0; }

// ============================================================== kernel
struct VDKernel {
    static constexpr uint32_t kMaxChannels = 8;
    static constexpr uint32_t kMidiSlots = 1024;

    double sampleRate = 48000.0;
    uint32_t channels = 2;
    uint32_t maxFrames = 4096;
    std::vector<float> inStore;
    AudioBufferList *inList = nullptr;
    std::vector<float> mono;
    VDRing ring{1 << 16};
    // Recording inside the plug-in (● REC): what leaves the plug-in, interleaved stereo, for the video's soundtrack.
    VDRing rec{1 << 19};   // ~5 s of stereo at 48 kHz: the recorder drains it every 20 ms
    std::vector<float> recScratch;
    std::atomic<int> recording{0};
    // Look-ahead for recording: the host renders a block before it is heard. `recAnchor` = host time (mach ticks) at
    // which the first recorded sample is heard; `leadTicks` = how far ahead of now the host renders (smoothed).
    std::atomic<uint64_t> recAnchor{0};
    std::atomic<int64_t> leadTicks{0};

    // MIDI: SPSC queue of 3-byte messages
    std::array<uint8_t, kMidiSlots * 3> midi{};
    std::atomic<uint32_t> midiHead{0}, midiTail{0};

    std::atomic<double> hostBeat{0.0}, hostTempo{0.0};
    std::atomic<int> hostPlaying{0};
    std::atomic<uint32_t> hostSerial{0};
    uint32_t hostSerialRead = 0;

    std::atomic<float> peak{0.f};
    std::array<std::atomic<float>, VD_PARAM_COUNT> params;
    // Vektur Spectra: the built-in synth. Owned here so it is prepared inside the AU's own lifecycle (never while
    // rendering); mixed into the host track and into the analyzer feed, played from host MIDI on the render thread.
    VSSynth *synth = nullptr;
    std::vector<float> synL, synR;
    // Sample-accurate host MIDI: the synth is rendered in segments, up to each event's offset in the block, then the
    // event is applied — so a note lands on the sample the host scheduled it at, not at the start of the block.
    uint32_t synPos = 0, blockFrames = 0; bool synOn = false;
    std::atomic<uint32_t> paramSerial{0};

    VDKernel() {
        for (auto &p : params) p.store(0.f, std::memory_order_relaxed);
        params[VD_PARAM_CROSSFADER].store(0.5f);
        params[VD_PARAM_MASTER].store(1.f);
        params[VD_PARAM_SYNTH0].store(0.5f); params[VD_PARAM_SYNTH0 + 1].store(0.5f);   // XY pad centred
        params[VD_PARAM_SYNTH0 + 6].store(0.5f); params[VD_PARAM_SYNTH0 + 7].store(0.5f);   // morph pad centred
        params[VD_PARAM_WET].store(1.f);
        for (int i = 0; i < 8; ++i) params[VD_PARAM_LAYER0 + i].store(1.f);
        params[VD_PARAM_MASTER_SPEED].store(1.f);
        params[VD_PARAM_SATURATION].store(1.f);
        for (int i = 0; i < 8; ++i) { params[VD_PARAM_LAYER_SPEED0 + i].store(1.f); params[VD_PARAM_LAYER_FX0 + i].store(1.f); }
        synth = vs_create();
        prepare(48000.0, 2, 4096);
    }
    ~VDKernel() { std::free(inList); vs_destroy(synth); }

    void prepare(double sr, uint32_t ch, uint32_t mf) {
        sampleRate = sr > 0 ? sr : 48000.0;
        channels = std::clamp<uint32_t>(ch, 1, kMaxChannels);
        maxFrames = std::max<uint32_t>(mf, 64);
        inStore.assign(size_t(channels) * maxFrames, 0.f);
        mono.assign(maxFrames, 0.f);
        synL.assign(maxFrames, 0.f); synR.assign(maxFrames, 0.f);
        recScratch.assign(size_t(maxFrames) * 2, 0.f);
        vs_prepare(synth, sampleRate, maxFrames);
        std::free(inList);
        inList = static_cast<AudioBufferList *>(std::calloc(1, sizeof(AudioBufferList) + sizeof(AudioBuffer) * (kMaxChannels - 1)));
        inList->mNumberBuffers = channels;
    }

    AudioBufferList *inputList(uint32_t frames) {
        frames = std::min(frames, maxFrames);
        inList->mNumberBuffers = channels;
        for (uint32_t i = 0; i < channels; ++i) {
            AudioBuffer &b = inList->mBuffers[i];
            b.mNumberChannels = 1;
            b.mDataByteSize = frames * sizeof(float);
            b.mData = &inStore[size_t(i) * maxFrames];
        }
        return inList;
    }

    void render(const AudioBufferList *in, AudioBufferList *out, uint32_t frames) {
        frames = std::min(frames, maxFrames);
        if (!in || in->mNumberBuffers == 0) { blockFrames = 0; return; }
        const float wet = params[VD_PARAM_WET].load(std::memory_order_relaxed);
        const uint32_t nIn = in->mNumberBuffers;

        // the synth first, so the analyzer hears it with the track: whatever the MIDI events left of the block
        if (blockFrames != frames) beginBlock(frames);   // (no begin call: a caller that does not split the block)
        const bool syn = synOn;   // the synth or the drum machine (Vektur Pulse) is on
        renderSynthTo(frames);
        blockFrames = 0;

        // mono downmix + peak for the analyzer
        float pk = peak.load(std::memory_order_relaxed);
        const float scale = 1.f / float(nIn);
        for (uint32_t f = 0; f < frames; ++f) {
            float s = 0.f;
            for (uint32_t c = 0; c < nIn; ++c) {
                const float *src = static_cast<const float *>(in->mBuffers[c].mData);
                if (src) s += src[f];
            }
            s *= scale;
            if (syn) s += 0.5f * (synL[f] + synR[f]);
            mono[f] = s;
            pk = std::max(pk, std::fabs(s));
        }
        peak.store(pk, std::memory_order_relaxed);
        ring.write(mono.data(), frames);

        // passthrough (the plug-in never changes the sound unless Wet < 1)
        if (!out) return;
        for (uint32_t c = 0; c < out->mNumberBuffers; ++c) {
            AudioBuffer &ob = out->mBuffers[c];
            const AudioBuffer &ib = in->mBuffers[std::min(c, nIn - 1)];
            if (!ob.mData) ob.mData = ib.mData; // in-place processing
            float *dst = static_cast<float *>(ob.mData);
            const float *src = static_cast<const float *>(ib.mData);
            if (dst && src) {
                if (dst != src) {
                    for (uint32_t f = 0; f < frames; ++f) dst[f] = src[f] * wet;
                } else if (wet != 1.f) {
                    for (uint32_t f = 0; f < frames; ++f) dst[f] *= wet;
                }
                if (syn) {   // add the synth: left / right on the first two channels, the mono sum on any others
                    const uint32_t nOut = out->mNumberBuffers;
                    if (nOut == 1) for (uint32_t f = 0; f < frames; ++f) dst[f] += 0.5f * (synL[f] + synR[f]);
                    else if (c == 0) for (uint32_t f = 0; f < frames; ++f) dst[f] += synL[f];
                    else if (c == 1) for (uint32_t f = 0; f < frames; ++f) dst[f] += synR[f];
                    else for (uint32_t f = 0; f < frames; ++f) dst[f] += 0.5f * (synL[f] + synR[f]);
                }
            }
            ob.mDataByteSize = frames * sizeof(float);
        }
        if (recording.load(std::memory_order_relaxed) && out->mNumberBuffers > 0 && recScratch.size() >= size_t(frames) * 2) {
            const float *l = static_cast<const float *>(out->mBuffers[0].mData);
            const float *r = out->mNumberBuffers > 1 ? static_cast<const float *>(out->mBuffers[1].mData) : l;
            if (l && r) {
                for (uint32_t f = 0; f < frames; ++f) { recScratch[2 * f] = l[f]; recScratch[2 * f + 1] = r[f]; }
                rec.write(recScratch.data(), frames * 2);
            }
        }
    }

    /// Start of a render block: the synth has rendered none of it yet. [RT]
    void beginBlock(uint32_t frames) {
        blockFrames = std::min(frames, maxFrames); synPos = 0;
        synOn = synth && vs_active(synth);
    }
    /// Render the synth (and drums) from where it stopped up to `to` frames into the block. [RT]
    void renderSynthTo(uint32_t to) {
        to = std::min(to, blockFrames);
        if (synOn && to > synPos) vs_render(synth, synL.data() + synPos, synR.data() + synPos, to - synPos);
        if (to > synPos) synPos = to;
    }
    /// Host MIDI at `offset` frames into the current block (clamped to it). [RT]
    void midiAt(const uint8_t *bytes, uint32_t len, int64_t offset) {
        const uint32_t at = offset <= 0 ? 0u : uint32_t(std::min<int64_t>(offset, int64_t(blockFrames)));
        renderSynthTo(at);
        midiBytes(bytes, len);
    }

    void pushMidi(uint8_t a, uint8_t b, uint8_t c) {
        const uint32_t h = midiHead.load(std::memory_order_relaxed);
        if (h - midiTail.load(std::memory_order_acquire) >= kMidiSlots) return; // full: drop
        const uint32_t i = (h % kMidiSlots) * 3;
        midi[i] = a; midi[i + 1] = b; midi[i + 2] = c;
        midiHead.store(h + 1, std::memory_order_release);
    }

    void midiBytes(const uint8_t *bytes, uint32_t len) {
        uint32_t i = 0;
        while (i < len) {
            const uint8_t st = bytes[i];
            if (st >= 0xF8) { if (st == 0xF8 || st == 0xFA || st == 0xFB || st == 0xFC) pushMidi(st, 0, 0); ++i; continue; } // clock / transport
            if (st == 0xF2) { if (i + 3 > len) break; pushMidi(st, bytes[i + 1], bytes[i + 2]); i += 3; continue; }   // song position
            if (st < 0x80 || st >= 0xF0) { ++i; continue; } // skip running status / other system messages
            const uint8_t type = st & 0xF0;
            const uint32_t need = (type == 0xC0 || type == 0xD0) ? 2 : 3;
            if (i + need > len) break;
            const uint8_t d1 = bytes[i + 1], d2 = need == 3 ? bytes[i + 2] : 0;
            if (synth && vs_wants_note(synth, st)) { vs_midi_rt(synth, st, d1, d2); i += need; continue; }   // plays the synth, not clips
            if (synth && (type == 0xE0 || (type == 0xB0 && (d1 == 1 || d1 == 64 || d1 == 120 || d1 == 123)))) vs_midi_rt(synth, st, d1, d2);
            pushMidi(st, d1, d2);
            i += need;
        }
    }

    uint32_t readMidi(uint8_t *dst, uint32_t maxMsgs) {
        const uint32_t t = midiTail.load(std::memory_order_relaxed);
        const uint32_t h = midiHead.load(std::memory_order_acquire);
        const uint32_t n = std::min(maxMsgs, h - t);
        for (uint32_t k = 0; k < n; ++k) {
            const uint32_t i = ((t + k) % kMidiSlots) * 3;
            std::memcpy(dst + k * 3, &midi[i], 3);
        }
        midiTail.store(t + n, std::memory_order_release);
        return n;
    }
};

extern "C" VDKernel *vd_kernel_create(void) { return new (std::nothrow) VDKernel(); }
extern "C" void vd_kernel_destroy(VDKernel *k) { delete k; }
extern "C" void vd_kernel_prepare(VDKernel *k, double sr, uint32_t ch, uint32_t mf) { if (k) k->prepare(sr, ch, mf); }
extern "C" double vd_kernel_sample_rate(const VDKernel *k) { return k ? k->sampleRate : 48000.0; }
extern "C" uint32_t vd_kernel_max_frames(const VDKernel *k) { return k ? k->maxFrames : 0; }
extern "C" AudioBufferList *vd_kernel_input_list(VDKernel *k, uint32_t frames) { return k ? k->inputList(frames) : nullptr; }
extern "C" void vd_kernel_render(VDKernel *k, const AudioBufferList *in, AudioBufferList *out, uint32_t frames) { if (k) k->render(in, out, frames); }
extern "C" void vd_kernel_midi(VDKernel *k, const uint8_t *bytes, uint32_t len) { if (k && bytes) k->midiBytes(bytes, len); }
extern "C" void vd_kernel_begin_block(VDKernel *k, uint32_t frames) { if (k) k->beginBlock(frames); }
extern "C" void vd_kernel_midi_at(VDKernel *k, const uint8_t *bytes, uint32_t len, int64_t offset) { if (k && bytes) k->midiAt(bytes, len, offset); }

extern "C" void vd_kernel_set_host_context(VDKernel *k, double beat, double tempo, int playing) {
    if (!k) return;
    k->hostBeat.store(beat, std::memory_order_relaxed);
    k->hostTempo.store(tempo, std::memory_order_relaxed);
    k->hostPlaying.store(playing, std::memory_order_relaxed);
    k->hostSerial.fetch_add(1, std::memory_order_release);
}

extern "C" uint32_t vd_kernel_read_audio(VDKernel *k, float *dst, uint32_t max) { return k ? k->ring.read(dst, max) : 0; }
extern "C" void vd_kernel_rec_enable(VDKernel *k, int on) {
    if (!k) return;
    if (on) { k->rec.tail.store(k->rec.head.load(std::memory_order_acquire), std::memory_order_release); }   // consumer side: start empty
    k->recAnchor.store(0, std::memory_order_release);
    k->recording.store(on ? 1 : 0, std::memory_order_release);
}
extern "C" void vd_kernel_note_time(VDKernel *k, uint64_t block_host_time, uint64_t now) {
    if (!k || block_host_time == 0) return;
    const int64_t lead = int64_t(block_host_time) - int64_t(now);
    const int64_t old = k->leadTicks.load(std::memory_order_relaxed);
    k->leadTicks.store(old == 0 ? lead : old + (lead - old) / 16, std::memory_order_relaxed);   // smoothed: hosts' timestamps jitter a little
    if (k->recording.load(std::memory_order_acquire) && k->recAnchor.load(std::memory_order_relaxed) == 0)
        k->recAnchor.store(block_host_time, std::memory_order_release);
}
extern "C" uint64_t vd_kernel_rec_anchor(VDKernel *k) { return k ? k->recAnchor.load(std::memory_order_acquire) : 0; }
extern "C" int64_t vd_kernel_lead_ticks(VDKernel *k) { return k ? k->leadTicks.load(std::memory_order_relaxed) : 0; }
extern "C" uint32_t vd_kernel_rec_read(VDKernel *k, float *dst, uint32_t max_floats) { return k ? k->rec.read(dst, max_floats & ~1u) : 0; }
extern "C" uint32_t vd_kernel_read_midi(VDKernel *k, uint8_t *dst, uint32_t max) { return (k && dst) ? k->readMidi(dst, max) : 0; }

extern "C" int vd_kernel_host_context(VDKernel *k, double *beat, double *tempo, int *playing) {
    if (!k) return 0;
    const uint32_t s = k->hostSerial.load(std::memory_order_acquire);
    if (s == k->hostSerialRead) return 0;
    k->hostSerialRead = s;
    if (beat) *beat = k->hostBeat.load(std::memory_order_relaxed);
    if (tempo) *tempo = k->hostTempo.load(std::memory_order_relaxed);
    if (playing) *playing = k->hostPlaying.load(std::memory_order_relaxed);
    return 1;
}

extern "C" VSSynth *vd_kernel_synth(VDKernel *k) { return k ? k->synth : nullptr; }
extern "C" float vd_kernel_peak(VDKernel *k) { return k ? k->peak.exchange(0.f, std::memory_order_relaxed) : 0.f; }

extern "C" void vd_kernel_set_param(VDKernel *k, uint32_t address, float value) {
    if (!k || address >= VD_PARAM_COUNT) return;
    k->params[address].store(value, std::memory_order_relaxed);
    k->paramSerial.fetch_add(1, std::memory_order_release);
    // synth performance controls go straight to the synth, so host automation plays even with the window closed
    if (address >= VD_PARAM_SYNTH0 && address < VD_PARAM_SYNTH0 + 8 && k->synth) {
        static const int32_t ids[8] = {VS_XY_X, VS_XY_Y, VS_MAC1_VAL, VS_MAC2_VAL, VS_MAC3_VAL, VS_MAC4_VAL, VS_ABCD_X, VS_ABCD_Y};
        vs_set_param(k->synth, ids[address - VD_PARAM_SYNTH0], value);
    }
}
extern "C" float vd_kernel_get_param(const VDKernel *k, uint32_t address) {
    return (k && address < VD_PARAM_COUNT) ? k->params[address].load(std::memory_order_relaxed) : 0.f;
}
extern "C" uint32_t vd_kernel_param_serial(const VDKernel *k) { return k ? k->paramSerial.load(std::memory_order_acquire) : 0; }

// ============================================================== bridge
namespace {
constexpr uint32_t kBridgeMagic = 0x564A4231; // 'VJB1'
struct BridgeShm {
    uint32_t magic;
    std::atomic<uint32_t> seq;
    double timestamp;
    uint8_t payload[VD_BRIDGE_PAYLOAD_BYTES];
};
static_assert(std::atomic<uint32_t>::is_always_lock_free, "needs lock-free atomics for shared memory");
} // namespace

struct VDBridge {
    int fd = -1;
    BridgeShm *shm = nullptr;
};

extern "C" VDBridge *vd_bridge_open(const char *path, int writer) {
    if (!path) return nullptr;
    const int fd = ::open(path, writer ? (O_RDWR | O_CREAT) : O_RDWR, 0644);
    if (fd < 0) return nullptr;
    if (writer) {
        struct stat st {};
        if (::fstat(fd, &st) != 0 || st.st_size < off_t(sizeof(BridgeShm))) {
            if (::ftruncate(fd, sizeof(BridgeShm)) != 0) { ::close(fd); return nullptr; }
        }
    } else {
        struct stat st {};
        if (::fstat(fd, &st) != 0 || st.st_size < off_t(sizeof(BridgeShm))) { ::close(fd); return nullptr; }
    }
    void *mem = ::mmap(nullptr, sizeof(BridgeShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (mem == MAP_FAILED) { ::close(fd); return nullptr; }
    auto *b = new (std::nothrow) VDBridge();
    if (!b) { ::munmap(mem, sizeof(BridgeShm)); ::close(fd); return nullptr; }
    b->fd = fd;
    b->shm = static_cast<BridgeShm *>(mem);
    if (writer && b->shm->magic != kBridgeMagic) {
        b->shm->seq.store(0, std::memory_order_relaxed);
        b->shm->magic = kBridgeMagic;
    }
    return b;
}

extern "C" void vd_bridge_close(VDBridge *b) {
    if (!b) return;
    if (b->shm) ::munmap(b->shm, sizeof(BridgeShm));
    if (b->fd >= 0) ::close(b->fd);
    delete b;
}

extern "C" void vd_bridge_write(VDBridge *b, const void *payload, uint32_t bytes, double timestamp) {
    if (!b || !b->shm || !payload) return;
    BridgeShm *s = b->shm;
    s->seq.fetch_add(1, std::memory_order_acq_rel); // odd: writing
    std::atomic_thread_fence(std::memory_order_release);
    std::memcpy(s->payload, payload, std::min<uint32_t>(bytes, VD_BRIDGE_PAYLOAD_BYTES));
    s->timestamp = timestamp;
    std::atomic_thread_fence(std::memory_order_release);
    s->seq.fetch_add(1, std::memory_order_release); // even: done
}

extern "C" int vd_bridge_read(VDBridge *b, void *payload, uint32_t bytes, double *timestamp) {
    if (!b || !b->shm || !payload || b->shm->magic != kBridgeMagic) return 0;
    BridgeShm *s = b->shm;
    for (int attempt = 0; attempt < 4; ++attempt) {
        const uint32_t s1 = s->seq.load(std::memory_order_acquire);
        if (s1 & 1u) continue;
        std::memcpy(payload, s->payload, std::min<uint32_t>(bytes, VD_BRIDGE_PAYLOAD_BYTES));
        const double ts = s->timestamp;
        std::atomic_thread_fence(std::memory_order_acquire);
        if (s->seq.load(std::memory_order_relaxed) == s1) {
            if (timestamp) *timestamp = ts;
            return s1 > 0;
        }
    }
    return 0;
}
