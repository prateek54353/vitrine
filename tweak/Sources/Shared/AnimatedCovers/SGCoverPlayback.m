#import "SGAnimatedCovers.h"
#import "Shared/Player/PlayerState.h"
#import <AVFoundation/AVFoundation.h>

// One muted loop, with a layer for each of the two visible surfaces.
@interface SGLoopSurface : UIView
@end
@implementation SGLoopSurface
+ (Class)layerClass {
    return AVPlayerLayer.class;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [(AVPlayerLayer *)self.layer setHidden:!self.window];
}
@end
@interface SGAlbumLoop : NSObject <SGPlayerStateObserver>
@property(strong) AVQueuePlayer *player;
@property(strong) AVPlayerLooper *looper;
@property(strong) NSURL *file;
@property(strong) NSArray<SGLoopSurface *> *views;
@end
static SGAlbumLoop *loop;
@implementation SGAlbumLoop
- (void)refresh {
    SPTPlayerState *state = SGPlayerState();
    NSURL *url = SGCoverForTrack(state.track, NO);
    if (UIAccessibilityIsReduceMotionEnabled() ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive)
        url = nil;
    if (![url isEqual:self.file] && (url || self.file)) {
        [self.player pause];
        [self.looper disableLooping];
        self.looper = nil;
        self.player = nil;
        self.file = url;
        if (url) {
            self.player = [AVQueuePlayer new];
            self.player.muted = YES;
            self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player
                                                    templateItem:[AVPlayerItem playerItemWithURL:url]];
        }
        for (UIView *view in self.views) {
            AVPlayerLayer *layer = (AVPlayerLayer *)view.layer;
            layer.player = self.player;
            view.alpha = url ? 1 : 0;
        }
    }
    if (state.isPlaying && !state.isPaused)
        [self.player play];
    else
        [self.player pause];
}
- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self refresh];
}
@end
void SGCoverHost(UIView *host, BOOL compact) {
    if (!host)
        return;
    if (@available(iOS 26.0, *)) {
        if (!loop) {
            loop = [SGAlbumLoop new];
            loop.views = @[ [SGLoopSurface new], [SGLoopSurface new] ];
            for (UIView *view in loop.views) {
                view.userInteractionEnabled = NO;
                view.alpha = 0;
                view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                [(AVPlayerLayer *)view.layer setVideoGravity:AVLayerVideoGravityResizeAspectFill];
                view.clipsToBounds = YES;
            }
            SGAddPlayerStateObserver(loop);
            for (NSString *name in @[
                     SGCoversChanged, UIApplicationDidBecomeActiveNotification,
                     UIApplicationDidEnterBackgroundNotification, UIAccessibilityReduceMotionStatusDidChangeNotification
                 ]) {
                [NSNotificationCenter.defaultCenter addObserverForName:name
                                                                object:nil
                                                                 queue:nil
                                                            usingBlock:^(NSNotification *note) {
                                                                dispatch_async(dispatch_get_main_queue(), ^{
                                                                    [loop refresh];
                                                                });
                                                            }];
            }
            [loop refresh];
        }
        UIView *view = loop.views[compact ? 1 : 0];
        if (view.superview != host) {
            view.frame = host.bounds;
            [host addSubview:view];
        }
        view.layer.cornerRadius = host.layer.cornerRadius;
    }
}
