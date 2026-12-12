#import "VJSendRender.h"
#include "vj_sends.h"
#include <atomic>
#include <stdlib.h>
#include <time.h>

static NSString *const kGroup = @"group.com.dreammusictemple.vekturvj.shared";
static const uint32_t kMaxChannels = 8;

@implementation VJSendRender {
    VJSendShm *_shm;
    std::atomic<int> _index;          // 0…7
    std::atomic<float> _peak;
    std::atomic<int> _shared;         // set by the render thread when another Send's id shows up in our slot
    uint32_t _instance;
    float _sampleRate;
    AUAudioFrameCount _maxFrames;
    uint32_t _channels;
    float *_mono;
    float *_scratch[kMaxChannels];
}

- (instancetype)init {
    if ((self = [super init])) {
        _index.store(0); _peak.store(0); _shared.store(0);
        _instance = arc4random() | 1u;
        _sampleRate = 48000;
        NSURL *dir = [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier:kGroup];
        if (dir) _shm = vj_sends_open([[dir URLByAppendingPathComponent:@"vj-sends.shm"] fileSystemRepresentation]);
        for (uint32_t c = 0; c < kMaxChannels; c++) _scratch[c] = nullptr;
    }
    return self;
}

- (void)dealloc {
    [self deallocate];
    if (_shm) vj_sends_close(_shm);
}

- (int)sendNumber { return _index.load(std::memory_order_relaxed) + 1; }
- (void)setSendNumber:(int)n { _index.store(n < 1 ? 0 : (n > VJ_SEND_COUNT ? VJ_SEND_COUNT - 1 : n - 1), std::memory_order_relaxed); }
- (float)peak { return _peak.load(std::memory_order_relaxed); }
- (BOOL)connected { return _shm != nullptr; }
- (BOOL)sharedWithAnother { return _shared.load(std::memory_order_relaxed) > 0; }

- (int)firstFreeNumber {
    if (!_shm) return 1;
    const uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    for (int i = 0; i < VJ_SEND_COUNT; i++) {
        const uint64_t hb = vj_send_heartbeat(_shm, i);
        if (hb == 0 || now < hb || now - hb > 500000000ull) return i + 1;
    }
    return 1;
}

- (BOOL)allocateWithMaxFrames:(AUAudioFrameCount)maxFrames channels:(uint32_t)channels sampleRate:(double)sampleRate {
    [self deallocate];
    _maxFrames = maxFrames;
    _channels = channels > kMaxChannels ? kMaxChannels : channels;
    _sampleRate = (float)sampleRate;
    _mono = (float *)calloc(maxFrames, sizeof(float));
    for (uint32_t c = 0; c < _channels; c++) _scratch[c] = (float *)calloc(maxFrames, sizeof(float));
    return _mono != nullptr;
}

- (void)deallocate {
    free(_mono); _mono = nullptr;
    for (uint32_t c = 0; c < kMaxChannels; c++) { free(_scratch[c]); _scratch[c] = nullptr; }
}

- (AUInternalRenderBlock)makeRenderBlock {
    __unsafe_unretained VJSendRender *s = self;   // the audio unit keeps this object alive
    return ^AUAudioUnitStatus(AudioUnitRenderActionFlags *actionFlags, const AudioTimeStamp *timestamp,
                              AUAudioFrameCount frameCount, NSInteger outputBusNumber, AudioBufferList *outputData,
                              const AURenderEvent *realtimeEventListHead, AURenderPullInputBlock pullInputBlock) {
        if (!pullInputBlock) return kAudioUnitErr_NoConnection;
        if (frameCount > s->_maxFrames || !s->_mono) return kAudioUnitErr_TooManyFramesToProcess;
        // pass-through in place: the host's input lands straight in the output buffers
        for (UInt32 b = 0; b < outputData->mNumberBuffers; b++) {
            if (outputData->mBuffers[b].mData == nullptr && b < kMaxChannels && s->_scratch[b]) outputData->mBuffers[b].mData = s->_scratch[b];
            outputData->mBuffers[b].mDataByteSize = frameCount * sizeof(float);
        }
        AudioUnitRenderActionFlags pullFlags = 0;
        const AUAudioUnitStatus err = pullInputBlock(&pullFlags, timestamp, frameCount, 0, outputData);
        if (err != noErr) return err;
        if (!s->_shm) return noErr;
        // mono copy for Vektur VJ
        const UInt32 nb = outputData->mNumberBuffers;
        float *mono = s->_mono;
        const float g = nb > 0 ? 1.f / (float)nb : 0.f;
        for (AUAudioFrameCount i = 0; i < frameCount; i++) mono[i] = 0.f;
        for (UInt32 b = 0; b < nb; b++) {
            const float *src = (const float *)outputData->mBuffers[b].mData;
            if (!src) continue;
            for (AUAudioFrameCount i = 0; i < frameCount; i++) mono[i] += src[i] * g;
        }
        const int idx = s->_index.load(std::memory_order_relaxed);
        // MIDI the host routes to this Send goes on to Vektur VJ (perform channel: punch-ins and touch strips; synths)
        for (const AURenderEvent *ev = realtimeEventListHead; ev != nullptr; ev = ev->head.next) {
            if (ev->head.eventType != AURenderEventMIDI || ev->MIDI.length < 1) continue;
            const uint8_t st = ev->MIDI.data[0];
            if (st >= 0xF0) continue;
            vj_send_midi(s->_shm, idx, st, ev->MIDI.length > 1 ? ev->MIDI.data[1] : 0, ev->MIDI.length > 2 ? ev->MIDI.data[2] : 0);
        }
        const uint32_t before = s->_shm->slot[idx].instance;
        vj_send_write(s->_shm, idx, mono, frameCount, s->_sampleRate, clock_gettime_nsec_np(CLOCK_UPTIME_RAW), s->_instance);
        // another Send wrote this slot since our last block → two Sends share the number
        const int sh = s->_shared.load(std::memory_order_relaxed);
        s->_shared.store(before != 0 && before != s->_instance ? 48 : (sh > 0 ? sh - 1 : 0), std::memory_order_relaxed);
        s->_peak.store(s->_shm->slot[idx].peak, std::memory_order_relaxed);
        return noErr;
    };
}

@end
