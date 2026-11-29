// Builds the AUv3 render block in Objective-C++ so the audio thread only runs
// C/C++ code (no Swift runtime, no allocation, no locks).
#import <AudioToolbox/AudioToolbox.h>

NS_ASSUME_NONNULL_BEGIN

@interface VDRenderBlockFactory : NSObject
/// `kernel` is the `VDKernel *` owned by `PluginKernel` on the Swift side.
- (instancetype)initWithKernel:(void *)kernel NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
/// Set in allocateRenderResources (before rendering starts).
@property (nonatomic, copy, nullable) AUHostMusicalContextBlock musicalContext;
- (AUInternalRenderBlock)makeRenderBlock;
@end

NS_ASSUME_NONNULL_END
