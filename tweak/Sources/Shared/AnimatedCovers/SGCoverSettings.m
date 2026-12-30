#import "SGAnimatedCovers.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import <AVKit/AVKit.h>

static NSCache *thumbs;
static NSString *sizeText(long long count) {
    return [NSByteCountFormatter stringFromByteCount:count countStyle:NSByteCountFormatterCountStyleFile];
}

@interface SGCoverLibraryPage : SGPage
@property(copy) NSArray<SGAlbumCover *> *covers;
@end
@implementation SGCoverLibraryPage
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SGL(@"Manage Custom Covers");
    if (!thumbs) {
        thumbs = [NSCache new];
        thumbs.countLimit = 32;
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload:) name:SGCoversChanged object:nil];
    [self reload:nil];
}
- (void)reload:(NSNotification *)note {
    self.covers =
        [SGCoverLibrary().allValues sortedArrayUsingComparator:^NSComparisonResult(SGAlbumCover *a, SGAlbumCover *b) {
            return [(a.title ?: a.album) localizedStandardCompare:b.title ?: b.album];
        }];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return self.covers.count;
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"cover"]
                                ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                          reuseIdentifier:@"cover"];
    SGAlbumCover *c = self.covers[path.row];
    cell.textLabel.text = c.title ?: c.album;
    cell.detailTextLabel.text =
        [NSString stringWithFormat:@"%@%@ · %@ · %@", c.artist.length ? [c.artist stringByAppendingString:@" · "] : @"",
                                   c.format, sizeText(c.bytes), c.enabled ? SGL(@"On") : SGL(@"Off")];
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.accessibilityIdentifier = c.asset;
    cell.imageView.image = [thumbs objectForKey:c.asset] ?: [UIImage systemImageNamed:@"photo"];
    if (![thumbs objectForKey:c.asset]) {
        __weak UITableViewCell *weakCell = cell;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            NSString *path = c.preview.path;
            if (!path.length) return;
            UIImage *thumb =
                [[UIImage imageWithContentsOfFile:path] imageByPreparingThumbnailOfSize:CGSizeMake(52, 52)];
            if (!thumb)
                return;
            [thumbs setObject:thumb forKey:c.asset];
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([weakCell.accessibilityIdentifier isEqual:c.asset]) {
                    weakCell.imageView.image = thumb;
                    [weakCell setNeedsLayout];
                }
            });
        });
    }
    return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    SGAlbumCover *c = self.covers[path.row];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:c.title ?: c.album
                                                                  message:c.artist
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [menu addAction:[UIAlertAction actionWithTitle:SGL(@"Preview")
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
                                               AVPlayerViewController *view = [AVPlayerViewController new];
                                               view.player = [AVPlayer playerWithURL:c.video];
                                               view.player.muted = YES;
                                               SGPresentAfterMenu(view);
                                               [view.player play];
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:SGL(@"Change animated cover")
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
                                               SGChooseCover(c.album);
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:c.enabled ? SGL(@"Disable") : SGL(@"Enable")
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
                                               SGCoverEdit(c, NO);
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:SGL(@"Remove animated cover")
                                             style:UIAlertActionStyleDestructive
                                           handler:^(UIAlertAction *a) {
                                               SGCoverEdit(c, YES);
                                           }]];
    [menu addAction:[UIAlertAction actionWithTitle:SGL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    SGPresentAfterMenu(menu);
}
@end
UIViewController *SGAnimatedCoversPage(void) {
    SGModRow *usage = SGStatRow(@"Storage Usage", ^NSString * {
        long long total = 0;
        for (SGAlbumCover *c in SGCoverLibrary().allValues)
            total += c.bytes;
        return sizeText(total);
    });
    return [[SGModPage alloc]
        initWithTitle:@"Animated Covers"
                intro:nil
             sections:@[
                 SGSection(nil,
                           @[
                               SGSwitchRow(@"Enable Animated Covers", nil, SGKeyCovers),
                               SGSwitchRow(@"Animate in Spotify", nil, SGKeyCoverPlayer),
                               SGSwitchRow(@"Animate on Lock Screen", nil, SGKeyCoverLock)
                           ]),
                 SGSection(nil,
                           @[
                               SGPageRow(@"Manage Custom Covers",
                                         ^UIViewController * {
                                             return [[SGCoverLibraryPage alloc]
                                                 initWithStyle:UITableViewStyleInsetGrouped];
                                         }),
                               usage,
                               SGActionRow(@"Clear Artwork Cache", nil,
                                           ^{
                                               [thumbs removeAllObjects];
                                           }),
                               SGActionRow(@"Remove All Custom Covers", nil,
                                           ^{
                                               SGAskToErase(SGL(@"Remove All Custom Covers"), nil, SGL(@"Remove"), ^{
                                                   SGCoverEdit(nil, YES);
                                               });
                                           })
                           ])
             ]
               footer:nil];
}
