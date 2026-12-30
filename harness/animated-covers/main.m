#import "Shared/AnimatedCovers/SGAnimatedCovers.h"
#import <AVFoundation/AVFoundation.h>
#import <assert.h>

// Isolate encoding from the Spotify storage and UI.
@implementation SGAlbumCover
- (NSURL *)video { return [NSURL fileURLWithPath:[self.asset stringByAppendingString:@".mp4"]]; }
- (NSURL *)preview { return [NSURL fileURLWithPath:[self.asset stringByAppendingString:@".jpg"]]; }
@end

int main(void) {
    @autoreleasepool {
        for (NSString *name in @[@"sample.gif", @"sample.webp", @"sample.mov", @"sample.mp4", @"main.m"]) {
            NSURL *input = [NSURL fileURLWithPath:name];
            SGAlbumCover *cover = [SGAlbumCover new];
            cover.asset = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
            NSProgress *progress = [NSProgress progressWithTotalUnitCount:1];
            BOOL ok = SGRenderCover(input, cover, progress);
            if ([name isEqual:@"main.m"]) {
                assert(!ok);
                continue;
            }
            assert(ok && fabs(cover.duration - 1) < 0.15);
            UIImage *poster = [UIImage imageWithContentsOfFile:cover.preview.path];
            assert(poster.size.width == 96 && poster.size.height == 64);
            AVURLAsset *asset = [AVURLAsset assetWithURL:cover.video];
            assert([asset tracksWithMediaType:AVMediaTypeVideo].count == 1);
            assert(![asset tracksWithMediaType:AVMediaTypeAudio].count);
            assert([NSFileManager.defaultManager removeItemAtURL:cover.video error:nil]);
            assert([NSFileManager.defaultManager removeItemAtURL:cover.preview error:nil]);
            [progress cancel];
            assert(!SGRenderCover(input, cover, progress));
            assert(![NSFileManager.defaultManager fileExistsAtPath:cover.video.path]);
        }
    }
    return 0;
}
