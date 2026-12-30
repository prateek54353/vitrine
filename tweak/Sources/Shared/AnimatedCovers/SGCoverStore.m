#import "Settings/SGPageStyle.h"
#import <stdatomic.h>
#import "SGAnimatedCovers.h"
#import "Core/SGCore.h"
#import "SGCoverSchema.h"
#import "Shared/Player/PlayerState.h"
#import <sqlite3.h>

static NSURL *root;
static sqlite3 *db;
static dispatch_queue_t queue;
static NSDictionary *library;
@implementation SGAlbumCover
- (NSURL *)video {
    return [root URLByAppendingPathComponent:[self.asset stringByAppendingString:@".mp4"]];
}
- (NSURL *)preview {
    return [root URLByAppendingPathComponent:[self.asset stringByAppendingString:@".jpg"]];
}
@end
static BOOL valid(NSString *uri) {
    return [uri isKindOfClass:NSString.class] && uri.length == 36 && SGValidCoverAlbum(uri.UTF8String);
}
NSDictionary *SGCoverLibrary(void) { return library ?: @{}; }
NSURL *SGCoverForTrack(SPTPlayerTrack *track, BOOL lock) {
    if (!library.count || ![SGURIString(track.URI) hasPrefix:@"spotify:track:"])
        return nil;
    NSString *album = track.metadata[@"album_uri"];
    SGAlbumCover *c = [album isKindOfClass:NSString.class] ? library[album] : nil;
    return c.enabled && SGFlag(SGKeyCovers, YES) && SGFlag(lock ? SGKeyCoverLock : SGKeyCoverPlayer, YES) ? c.video
                                                                                                          : nil;
}
static void changed(void) { [NSNotificationCenter.defaultCenter postNotificationName:SGCoversChanged object:nil]; }
static void failed(void) {
    SGLog(@"covers: operation failed, SQLite %d", db ? sqlite3_errcode(db) : -1);
    dispatch_async(dispatch_get_main_queue(), ^{
        SGShowNotice(nil, SGL(@"Animated Covers"),
                     SGL(@"Could not save cover. Use a GIF, animated WebP, MP4 or MOV up to 15 seconds and 100 MB."));
    });
}
static long long bytes(NSURL *url) {
    NSString *path = url.path;
    if (!path.length) return 0;
    return [[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] fileSize];
}
static void discard(NSURL *file) {
    NSError *e = nil;
    if (![NSFileManager.defaultManager removeItemAtURL:file error:&e] && e.code != NSFileNoSuchFileError)
        SGLog(@"covers: cleanup %@", SGErrorCode(e));
}
static NSString *column(sqlite3_stmt *s, int i) {
    const unsigned char *p = sqlite3_column_text(s, i);
    return p ? [NSString stringWithUTF8String:(const char *)p] : nil;
}
static void reload(void) {
    sqlite3_stmt *s = NULL;
    if (!db || sqlite3_prepare_v2(
                   db, "SELECT album_id,asset_id,format,duration,aspect,enabled,title,artist FROM animated_covers", -1,
                   &s, NULL) != SQLITE_OK) {
        failed();
        return;
    }
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    NSMutableSet *keep = [NSMutableSet set];
    int rc;
    while ((rc = sqlite3_step(s)) == SQLITE_ROW) {
        SGAlbumCover *c = [SGAlbumCover new];
        c.album = column(s, 0);
        c.asset = column(s, 1);
        if (!valid(c.album) || ![[[NSUUID alloc] initWithUUIDString:c.asset ?: @""].UUIDString isEqual:c.asset])
            continue;
        c.format = column(s, 2);
        c.duration = sqlite3_column_double(s, 3);
        c.aspect = sqlite3_column_double(s, 4);
        c.enabled = sqlite3_column_int(s, 5) != 0;
        c.title = column(s, 6);
        c.artist = column(s, 7);
        [keep addObject:[c.asset stringByAppendingString:@".mp4"]];
        [keep addObject:[c.asset stringByAppendingString:@".jpg"]];
        long long video = bytes(c.video), still = bytes(c.preview);
        if (!video || !still)
            continue;
        c.bytes = video + still;
        all[c.album] = c;
    }
    sqlite3_finalize(s);
    if (rc != SQLITE_DONE) {
        failed();
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL notify = all.count || library.count;
        library = [all copy];
        if (notify)
            changed();
    });
    for (NSURL *file in [NSFileManager.defaultManager contentsOfDirectoryAtURL:root
                                                    includingPropertiesForKeys:nil
                                                                       options:0
                                                                         error:nil]) {
        NSString *name = file.lastPathComponent;
        if (!name.length) continue;
        if ([@[ @"mp4", @"jpg", @"source", @"mov", @"gif", @"webp" ] containsObject:name.pathExtension] &&
            ![keep containsObject:name])
            discard(file);
    }
}
static BOOL writeRow(const char *sql, SGAlbumCover *c) {
    sqlite3_stmt *s = NULL;
    if (!db || sqlite3_prepare_v2(db, sql, -1, &s, NULL) != SQLITE_OK)
        return NO;
    if (c) {
        sqlite3_bind_text(s, 1, c.album.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(s, 2, c.asset.UTF8String, -1, SQLITE_TRANSIENT);
        if (sqlite3_bind_parameter_count(s) > 2) {
            sqlite3_bind_text(s, 3, c.format.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(s, 4, c.duration);
            sqlite3_bind_double(s, 5, c.aspect);
            sqlite3_bind_text(s, 6, c.title.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 7, c.artist.UTF8String, -1, SQLITE_TRANSIENT);
        }
    }
    BOOL ok = sqlite3_step(s) == SQLITE_DONE;
    sqlite3_finalize(s);
    return ok;
}
void SGCoverEdit(SGAlbumCover *c, BOOL remove) {
    dispatch_async(queue, ^{
        if (!writeRow(!c ? "DELETE FROM animated_covers" : remove ? SGDeleteCoverSQL : SGToggleCoverSQL, c))
            failed();
        else
            reload();
    });
}
// The provider owns url only until its callback returns. Run on a worker and stage before returning.
void SGCoverImport(NSURL *url, NSString *album, NSProgress *progress) {
    if (progress.cancelled) {
        SGCoverFinish(NO);
        return;
    }
    NSString *path = url.path;
    NSDictionary *attributes = url.isFileURL && path.length
        ? [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] : nil;
    if (!valid(album) || ![attributes.fileType isEqual:NSFileTypeRegular] ||
        !attributes.fileSize || attributes.fileSize > 100000000) {
        SGCoverFinish(NO);
        return;
    }
    NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    NSError *error = nil;
    if (![NSFileManager.defaultManager copyItemAtURL:url toURL:tmp error:&error]) {
        SGLog(@"covers: copy %@", SGErrorCode(error));
        discard(tmp);
        SGCoverFinish(NO);
        return;
    }
    SGAlbumCover *c = [SGAlbumCover new];
    c.album = album;
    c.asset = NSUUID.UUID.UUIDString;
    c.format = url.pathExtension.uppercaseString;
    NSString *ext = [@[@"GIF", @"WEBP", @"MOV", @"MP4"] containsObject:c.format] ? c.format.lowercaseString : @"source";
    dispatch_async(dispatch_get_main_queue(), ^{
        SPTPlayerTrack *track = SGPlayerState().track;
        SGAlbumCover *old = library[album];
        BOOL same = [track.metadata[@"album_uri"] isEqual:album];
        id title = track.metadata[@"album_title"];
        c.title = same && [title isKindOfClass:NSString.class] ? title : old.title;
        c.artist = same ? track.artistName : old.artist;
        dispatch_async(queue, ^{
            NSURL *input = [root URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-input.%@", c.asset, ext]];
            BOOL ok = db && [NSFileManager.defaultManager moveItemAtURL:tmp toURL:input error:nil] &&
                      SGRenderCover(input, c, progress);
            discard(tmp);
            if (input)
                discard(input);
            if (ok && !progress.cancelled && writeRow(SGSaveCoverSQL, c)) {
                reload();
                progress.completedUnitCount = progress.totalUnitCount;
                SGCoverFinish(YES);
            } else {
                if (root) {
                    discard(c.video);
                    discard(c.preview);
                }
                SGCoverFinish(NO);
            }
        });
    });
}
static BOOL migrate(void) {
    sqlite3_stmt *statement = NULL;
    if (sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &statement, NULL) != SQLITE_OK)
        return NO;
    int version = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int(statement, 0) : -1;
    sqlite3_finalize(statement);
    if (version == 1)
        return YES;
    return version == 0 && sqlite3_exec(db, SGCreateCoverSchema, NULL, NULL, NULL) == SQLITE_OK;
}
void SGStartCovers(void) {
    queue = dispatch_queue_create("spotifyglass.covers",
                                  dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    dispatch_async(queue, ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        root = [[[fm URLsForDirectory:NSApplicationSupportDirectory
                            inDomains:NSUserDomainMask] firstObject] URLByAppendingPathComponent:@"AnimatedCovers"
                                                                                     isDirectory:YES];
        if (!root || ![fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil] ||
            sqlite3_open([root URLByAppendingPathComponent:@"library.sqlite"].fileSystemRepresentation, &db) !=
                SQLITE_OK ||
            !migrate()) {
            failed();
            if (db)
                sqlite3_close(db);
            db = NULL;
            return;
        }
        reload();
    });
    static _Atomic int seen;
    SGObservePrefs(^{
        int value = SGFlag(SGKeyCovers, YES) + 2 * SGFlag(SGKeyCoverPlayer, YES) + 4 * SGFlag(SGKeyCoverLock, YES);
        if (atomic_exchange(&seen, value) != value)
            dispatch_async(dispatch_get_main_queue(), ^{
                changed();
            });
    });
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification
                                                    object:nil
                                                     queue:nil
                                                usingBlock:^(NSNotification *note) {
                                                    dispatch_async(queue, ^{
                                                        if (db)
                                                            reload();
                                                    });
                                                }];
}
