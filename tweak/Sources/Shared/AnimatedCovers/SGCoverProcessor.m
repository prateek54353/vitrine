#import "SGAnimatedCovers.h"
#import "Core/SGCore.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>

static const int fps = 30, edge = 1080, limit = 15;

static double delay(CGImageSourceRef src, size_t i) {
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, i, NULL));
    NSDictionary *d = props[(__bridge NSString *)kCGImagePropertyGIFDictionary]
                          ?: props[(__bridge NSString *)kCGImagePropertyWebPDictionary];
    double t = [(d[@"UnclampedDelayTime"] ?: d[@"DelayTime"]) doubleValue];
    return t > 0 ? t : 0.1;
}

static CGImageRef frame(CGImageSourceRef src, size_t index, AVAssetImageGenerator *gen,
                        CMTime time) CF_RETURNS_RETAINED {
    if (src)
        return CGImageSourceCreateThumbnailAtIndex(
            src, index, (__bridge CFDictionaryRef) @{
                (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
                (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize : @(edge),
                (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform : @YES
            });
    return [gen copyCGImageAtTime:time actualTime:NULL error:nil];
}

static BOOL encode(CGImageSourceRef src, AVAssetImageGenerator *gen, SGAlbumCover *cover, NSProgress *progress) {
    CGImageRef first = frame(src, 0, gen, kCMTimeZero);
    if (!first)
        return NO;
    size_t w = CGImageGetWidth(first) & ~(size_t)1, h = CGImageGetHeight(first) & ~(size_t)1;
    CGImageRelease(first);
    if (!w || !h)
        return NO;
    cover.aspect = (double)w / h;
    AVAssetWriter *writer = [[AVAssetWriter alloc] initWithURL:cover.video fileType:AVFileTypeMPEG4 error:nil];
    NSDictionary *settings = @{AVVideoCodecKey : AVVideoCodecTypeH264, AVVideoWidthKey : @(w), AVVideoHeightKey : @(h)};
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                                   outputSettings:settings];
    AVAssetWriterInputPixelBufferAdaptor *adapter = [AVAssetWriterInputPixelBufferAdaptor
        assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
                                   sourcePixelBufferAttributes:@{
                                       (id)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA),
                                       (id)kCVPixelBufferWidthKey : @(w),
                                       (id)kCVPixelBufferHeightKey : @(h)
                                   }];
    if (![writer canAddInput:input])
        return NO;
    [writer addInput:input];
    if (![writer startWriting])
        return NO;
    [writer startSessionAtSourceTime:kCMTimeZero];
    size_t index = 0;
    double end = src ? delay(src, 0) : 0;
    int count = (int)ceil(cover.duration * fps);
    progress.totalUnitCount = count + 1;
    BOOL ok = YES;
    for (int i = 0; i < count && ok; i++)
        @autoreleasepool {
            for (int tries = 0; !input.readyForMoreMediaData && writer.status == AVAssetWriterStatusWriting &&
                                !progress.cancelled && tries < 1000;
                 tries++)
                [NSThread sleepForTimeInterval:0.005];
            CVPixelBufferPoolRef pool = adapter.pixelBufferPool;
            if (progress.cancelled || !input.readyForMoreMediaData || !pool) {
                ok = NO;
                break;
            }
            if (src)
                while (end <= i / (double)fps && index + 1 < CGImageSourceGetCount(src))
                    end += delay(src, ++index);
            CMTime time = CMTimeMake(i, fps);
            CGImageRef image = frame(src, index, gen, time);
            CVPixelBufferRef buffer = NULL;
            if (!image ||
                CVPixelBufferPoolCreatePixelBuffer(NULL, pool, &buffer) != kCVReturnSuccess) {
                if (image)
                    CGImageRelease(image);
                ok = NO;
                break;
            }
            ok = CVPixelBufferLockBaseAddress(buffer, 0) == kCVReturnSuccess;
            if (ok) {
                CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(
                    CVPixelBufferGetBaseAddress(buffer), w, h, 8, CVPixelBufferGetBytesPerRow(buffer), rgb,
                    kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
                CGColorSpaceRelease(rgb);
                ok = ctx != NULL;
                if (ctx) {
                    CGRect rect = CGRectMake(0, 0, w, h);
                    CGContextFillRect(ctx, rect);
                    CGContextDrawImage(ctx, rect, image);
                    CGContextRelease(ctx);
                }
                CVPixelBufferUnlockBaseAddress(buffer, 0);
            }
            CGImageRelease(image);
            if (ok)
                ok = [adapter appendPixelBuffer:buffer withPresentationTime:time];
            CVPixelBufferRelease(buffer);
            progress.completedUnitCount = i + 1;
        }
    if (!ok) {
        [writer cancelWriting];
        return NO;
    }
    [writer endSessionAtSourceTime:CMTimeMake(count, fps)];
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    if (writer.status != AVAssetWriterStatusCompleted) {
        SGLog(@"cover encoder: %@", SGErrorCode(writer.error));
        return NO;
    }
    AVAssetImageGenerator *poster =
        [AVAssetImageGenerator assetImageGeneratorWithAsset:[AVURLAsset URLAssetWithURL:cover.video options:nil]];
    poster.requestedTimeToleranceAfter = kCMTimeZero;
    CGImageRef still = frame(NULL, 0, poster, kCMTimeZero);
    if (!still)
        return NO;
    NSData *jpeg = UIImageJPEGRepresentation([UIImage imageWithCGImage:still], 0.92);
    CGImageRelease(still);
    return [jpeg writeToURL:cover.preview atomically:YES];
}

BOOL SGRenderCover(NSURL *url, SGAlbumCover *cover, NSProgress *progress) {
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    AVAssetImageGenerator *gen = nil;
    if (src) {
        size_t n = CGImageSourceGetCount(src);
        NSString *type = (__bridge NSString *)CGImageSourceGetType(src);
        if (n < 2 || n > 1500 || (![type isEqual:@"com.compuserve.gif"] && ![type isEqual:@"org.webmproject.webp"]) ||
            CGImageSourceGetStatus(src) != kCGImageStatusComplete) {
            CFRelease(src);
            return NO;
        }
        cover.format = [type hasSuffix:@"gif"] ? @"GIF" : @"WebP";
        for (size_t i = 0; i < n; i++)
            cover.duration += delay(src, i);
    } else {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        if (![asset tracksWithMediaType:AVMediaTypeVideo].count || asset.hasProtectedContent)
            return NO;
        cover.duration = CMTimeGetSeconds(asset.duration);
        gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        gen.appliesPreferredTrackTransform = YES;
        gen.maximumSize = CGSizeMake(edge, edge);
        gen.requestedTimeToleranceBefore = CMTimeMake(1, fps);
        gen.requestedTimeToleranceAfter = CMTimeMake(1, fps);
    }
    BOOL ok = cover.duration > 0 && cover.duration <= limit + 0.001 && !progress.cancelled &&
              encode(src, gen, cover, progress);
    if (src)
        CFRelease(src);
    return ok;
}
