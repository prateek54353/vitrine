#import "SGAnimatedCovers.h"
#import "Core/SGCore.h"
#import "Core/SGMenuFooter.h"
#import "Settings/SGPageStyle.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

@interface SGCoverPicker : NSObject <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property(copy) NSString *album;
@property(strong) NSProgress *progress;
@end
static SGCoverPicker *active;
static char pickerKey;
void SGCoverFinish(BOOL success) {
    dispatch_async(dispatch_get_main_queue(), ^{
        SGCoverPicker *picker = active;
        active = nil;
        UIViewController *panel = objc_getAssociatedObject(picker, &pickerKey);
        dispatch_block_t notify = ^{
            if (!picker.progress.cancelled)
                SGShowNotice(nil, SGL(@"Animated Covers"),
                             success ? SGL(@"Cover saved")
                                     : SGL(@"Could not save cover. Use a GIF, animated WebP, MP4 or MOV up to 15 "
                                           @"seconds and 100 MB."));
        };
        if (panel.presentingViewController)
            [panel dismissViewControllerAnimated:YES completion:notify];
        else
            notify();
    });
}
static NSArray<UTType *> *types(void) { return @[ UTTypeGIF, UTTypeWebP, UTTypeMPEG4Movie, UTTypeQuickTimeMovie ]; }
@implementation SGCoverPicker
- (void)begin {
    active = self;
    self.progress = [NSProgress progressWithTotalUnitCount:451];
    UIAlertController *panel = [UIAlertController alertControllerWithTitle:SGL(@"Animated Covers")
                                                                   message:@"\n"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    objc_setAssociatedObject(self, &pickerKey, panel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSProgress *p = self.progress;
    [panel addAction:[UIAlertAction actionWithTitle:SGL(@"Cancel")
                                              style:UIAlertActionStyleCancel
                                            handler:^(UIAlertAction *a) {
                                                [p cancel];
                                            }]];
    UIProgressView *bar = [UIProgressView new];
    bar.observedProgress = p;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [panel.view addSubview:bar];
    [NSLayoutConstraint activateConstraints:@[
        [bar.centerYAnchor constraintEqualToAnchor:panel.view.centerYAnchor],
        [bar.centerXAnchor constraintEqualToAnchor:panel.view.centerXAnchor],
        [bar.widthAnchor constraintEqualToAnchor:panel.view.widthAnchor multiplier:0.8]
    ]];
    SGPresentAfterMenu(panel);
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker
        dismissViewControllerAnimated:YES
                           completion:^{
                               if (!provider)
                                   return;
                               [self begin];
                               for (UTType *type in types()) {
                                   if (![provider hasItemConformingToTypeIdentifier:type.identifier])
                                       continue;
                                   NSProgress *load = [provider
                                       loadFileRepresentationForTypeIdentifier:type.identifier
                                                             completionHandler:^(NSURL *url, NSError *error) {
                                                                 if (error)
                                                                     SGLog(@"covers: Photos %@", SGErrorCode(error));
                                                                 SGCoverImport(url, self.album, self.progress);
                                                             }];
                                   self.progress.cancellationHandler = ^{
                                       [load cancel];
                                   };
                                   return;
                               }
                               SGCoverFinish(NO);
                           }];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url)
        return;
    [self begin];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL access = [url startAccessingSecurityScopedResource];
        NSError *error = nil;
        [[[NSFileCoordinator alloc] initWithFilePresenter:nil]
            coordinateReadingItemAtURL:url
                               options:0
                                 error:&error
                            byAccessor:^(NSURL *local) {
                                SGCoverImport(local, self.album, self.progress);
                            }];
        if (access)
            [url stopAccessingSecurityScopedResource];
        if (error) {
            SGLog(@"covers: Files %@", SGErrorCode(error));
            SGCoverFinish(NO);
        }
    });
}
@end

void SGChooseCover(NSString *album) {
    if (active)
        return;
    SGCoverPicker *delegate = [SGCoverPicker new];
    delegate.album = album;
    UIAlertController *options = [UIAlertController alertControllerWithTitle:SGL(@"Animated Covers")
                                                                     message:nil
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [options addAction:[UIAlertAction actionWithTitle:SGL(@"Choose from Photos")
                                                style:UIAlertActionStyleDefault
                                              handler:^(UIAlertAction *action) {
                                                  PHPickerConfiguration *config = [PHPickerConfiguration new];
                                                  config.preferredAssetRepresentationMode =
                                                      PHPickerConfigurationAssetRepresentationModeCurrent;
                                                  PHPickerViewController *picker =
                                                      [[PHPickerViewController alloc] initWithConfiguration:config];
                                                  picker.delegate = delegate;
                                                  objc_setAssociatedObject(picker, &pickerKey, delegate,
                                                                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                                                  SGPresentAfterMenu(picker);
                                              }]];
    [options addAction:[UIAlertAction actionWithTitle:SGL(@"Choose from Files")
                                                style:UIAlertActionStyleDefault
                                              handler:^(UIAlertAction *action) {
                                                  UIDocumentPickerViewController *picker =
                                                      [[UIDocumentPickerViewController alloc]
                                                          initForOpeningContentTypes:types()
                                                                              asCopy:NO];
                                                  picker.delegate = delegate;
                                                  objc_setAssociatedObject(picker, &pickerKey, delegate,
                                                                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                                                  SGPresentAfterMenu(picker);
                                              }]];
    [options addAction:[UIAlertAction actionWithTitle:SGL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    SGPresentAfterMenu(options);
}
void SGCoverMenu(UITableView *table, UIViewController *menu, NSString *album) {
    static char key;
    NSArray *rows = objc_getAssociatedObject(menu, &key);
    if (!rows) {
        NSMutableArray *items = [NSMutableArray array];
        SGAlbumCover *existing = SGCoverLibrary()[album];
        __weak UIViewController *owner = menu;
        for (int i = 0; i < (existing ? 2 : 1); i++) {
            SGSheetMenuRow *row = [[SGSheetMenuRow alloc]
                initWithIdentifier:i ? @"spotifyglass.cover.remove" : @"spotifyglass.cover.add"];
            [row showTitle:i          ? SGL(@"Remove animated cover")
                           : existing ? SGL(@"Change animated cover")
                                      : SGL(@"Add animated cover")
                    symbol:i ? @"trash" : @"photo"];
            [row addAction:[UIAction actionWithHandler:^(UIAction *action) {
                     [owner
                         dismissViewControllerAnimated:YES
                                            completion:^{
                                                if (i)
                                                    SGAskToErase(SGL(@"Remove animated cover"), nil, SGL(@"Remove"), ^{
                                                        SGCoverEdit(existing, YES);
                                                    });
                                                else
                                                    SGChooseCover(album);
                                            }];
                 }]
                forControlEvents:UIControlEventTouchUpInside];
            [items addObject:row];
        }
        rows = items;
        objc_setAssociatedObject(menu, &key, rows, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (SGSheetMenuRow *row in rows)
        SGMenuFooterPlace(table, row);
}
