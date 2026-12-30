#import <UIKit/UIKit.h>
#define SGKeyCovers @"spotifyglass.covers.enabled"
#define SGKeyCoverPlayer @"spotifyglass.covers.player"
#define SGKeyCoverLock @"spotifyglass.covers.lock"
#define SGCoversChanged @"SGCoversChanged"
@class SPTPlayerTrack;
@interface SGAlbumCover : NSObject
@property(copy) NSString *album, *asset, *format, *title, *artist;
@property BOOL enabled;
@property double duration, aspect;
@property long long bytes;
@property(readonly) NSURL *video, *preview;
@end
BOOL SGRenderCover(NSURL *input, SGAlbumCover *cover, NSProgress *progress);
NSDictionary<NSString *, SGAlbumCover *> *SGCoverLibrary(void);
NSURL *SGCoverForTrack(SPTPlayerTrack *track, BOOL lock);
void SGCoverImport(NSURL *url, NSString *album, NSProgress *progress);
void SGCoverEdit(SGAlbumCover *cover, BOOL remove);
void SGChooseCover(NSString *album);
void SGCoverMenu(UITableView *table, UIViewController *menu, NSString *album);
void SGCoverHost(UIView *host, BOOL compact);
UIViewController *SGAnimatedCoversPage(void);
void SGStartCovers(void);
void SGCoverFinish(BOOL success);
