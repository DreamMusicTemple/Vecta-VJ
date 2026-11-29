#import "VDRenderBlockFactory.h"
#include "vecta_dsp.h"

@implementation VDRenderBlockFactory {
    VDKernel *_kernel;
}

- (instancetype)initWithKernel:(void *)kernel {
    if ((self = [super init])) { _kernel = static_cast<VDKernel *>(kernel); }
    return self;
}

- (AUInternalRenderBlock)makeRenderBlock {
    VDKernel *kernel = _kernel;
    __unsafe_unretained VDRenderBlockFactory *weakSelf = self; // the audio unit keeps the factory alive
    return ^AUAudioUnitStatus(AudioUnitRenderActionFlags *actionFlags, const AudioTimeStamp *timestamp,
                              AUAudioFrameCount frameCount, NSInteger outputBusNumber, AudioBufferList *outputData,
                              const AURenderEvent *realtimeEventListHead, AURenderPullInputBlock pullInputBlock) {
        if (!pullInputBlock) return kAudioUnitErr_NoConnection;
        if (frameCount > vd_kernel_max_frames(kernel)) return kAudioUnitErr_TooManyFramesToProcess;

        AudioBufferList *input = vd_kernel_input_list(kernel, frameCount);
        AudioUnitRenderActionFlags pullFlags = 0;
        const AUAudioUnitStatus err = pullInputBlock(&pullFlags, timestamp, frameCount, 0, input);
        if (err != noErr) return err;

        // Host tempo and beat position first ("Host" tempo sync), so the drum sequencer runs on this block's beat
        AUHostMusicalContextBlock ctx = weakSelf->_musicalContext;
        if (ctx) {
            double tempo = 0, beat = 0, tsNum = 0, downbeat = 0;
            NSInteger tsDen = 0, toNext = 0;
            if (ctx(&tempo, &tsNum, &tsDen, &beat, &toNext, &downbeat)) vd_kernel_set_host_context(kernel, beat, tempo, 1);
        }

        // MIDI from the host and sample-accurate parameter automation. Each MIDI event is applied at its own frame:
        // the kernel renders the synth / drums up to the event's offset, then applies it (the list is time-ordered).
        vd_kernel_begin_block(kernel, frameCount);
        const bool haveTime = timestamp && (timestamp->mFlags & kAudioTimeStampSampleTimeValid);
        const AUEventSampleTime blockStart = haveTime ? (AUEventSampleTime)timestamp->mSampleTime : 0;
        for (const AURenderEvent *ev = realtimeEventListHead; ev != nullptr; ev = ev->head.next) {
            switch (ev->head.eventType) {
                case AURenderEventMIDI: {
                    // AUEventSampleTimeImmediate (and anything before the block) lands on the first frame
                    const AUEventSampleTime t = ev->MIDI.eventSampleTime;
                    const int64_t offset = (!haveTime || t < blockStart) ? 0 : (int64_t)(t - blockStart);
                    vd_kernel_midi_at(kernel, ev->MIDI.data, ev->MIDI.length, offset);
                    break;
                }
                case AURenderEventParameter:
                case AURenderEventParameterRamp:
                    vd_kernel_set_param(kernel, (uint32_t)ev->parameter.parameterAddress, ev->parameter.value);
                    break;
                default:
                    break;
            }
        }

        // Pass the audio through unchanged and copy a mono mix into the analysis ring
        vd_kernel_render(kernel, input, outputData, frameCount);
        return noErr;
    };
}

@end
