// Vektur VJ Send: the render block, in Objective-C++ so the audio thread only runs C (no Swift runtime, no
// allocation, no locks). Audio passes through untouched; a mono copy goes into the shared ring of the chosen Send
// number (../Shared/DSP/vj_sends.h), where Vektur VJ picks it up.
#import <AudioToolbox/AudioToolbox.h>

NS_ASSUME_NONNULL_BEGIN

@interface VJSendRender : NSObject
/// Send number 1…8 (any thread).
@property (nonatomic) int sendNumber;
/// Recent peak of this Send's audio, 0…1 (for the meter).
@property (nonatomic, readonly) float peak;
/// True when the shared rings could be opened (the App Group is set up).
@property (nonatomic, readonly) BOOL connected;
/// True when another Send is also writing to this number.
@property (nonatomic, readonly) BOOL sharedWithAnother;
/// The lowest Send number that no Send is using right now (for a new instance), 1 if all are in use.
- (int)firstFreeNumber;
- (BOOL)allocateWithMaxFrames:(AUAudioFrameCount)maxFrames channels:(AVAudioChannelCount)channels sampleRate:(double)sampleRate;
- (void)deallocate;
- (AUInternalRenderBlock)makeRenderBlock;
@end

NS_ASSUME_NONNULL_END
