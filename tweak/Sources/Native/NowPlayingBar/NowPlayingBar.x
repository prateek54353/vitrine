#import "Shared/AnimatedCovers/SGAnimatedCovers.h"
// The device button of Spotify's own now playing bar, hidden on request.
//
// Tree (trees/test6.txt): the button row is a UIStackView holding Connect_EntryPointsImpl.ConnectStateView
// (the connected device) and .ConnectButtonView, each wrapped; hiding the wrapper closes the gap.
// The ConnectStateView under the title ("playing on ...") sits in InformationContainer and stays.
#import "Core/SGCore.h"
#import "NowPlayingBar.h"

// `marker` is a literal: SGClassNamed keeps its answers by the marker's address.
static BOOL insideClass(UIView *view, NSString *marker) {
    for (UIView *v = view; v; v = v.superview) if (SGClassNamed(v.class, marker)) return YES;
    return NO;
}

static void hideConnectButton(UIView *bar) {
    SGForEachView(bar, ^(UIView *v) {
        Class cls = v.class;
        if (!SGClassNamed(cls, @"ConnectButtonView") && !SGClassNamed(cls, @"ConnectStateView")) return;
        if (insideClass(v, @"InformationContainer")) return;
        UIView *item = v;
        while (item.superview && ![item.superview isKindOfClass:UIStackView.class]) item = item.superview;
        if (item.superview && !item.hidden) item.hidden = YES;
    });
}

// The card has its identifier on 9.1.90 and 9.2.10. Kept once found: the search goes through the window.
CGRect SGNowPlayingCardFrameIn(UIView *host) {
    static __weak UIView *card;
    if (!host.window) return CGRectNull;
    if (card.window != host.window) {
        __block UIView *found = nil;
        SGForEachView(host.window, ^(UIView *v) {
            if (!found && [v.accessibilityIdentifier isEqualToString:@"SPTNowPlayingBar"]) found = v;
        });
        card = found;
    }
    return card.bounds.size.width > 0 ? [host convertRect:card.bounds fromView:card] : CGRectNull;
}

%hook _TtC18NowPlaying_BarImpl27NowPlayingBarViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *bar = ((UIViewController *)self).view;
    if (SGHidden(SGHideBarConnect)) hideConnectButton(bar);
    if (@available(iOS 26.0, *)) {
        __block UIView *art = nil;
        SGForEachView(bar, ^(UIView *v) {
            CGFloat w = v.bounds.size.width;
            if (!art && w >= 36 && w <= 48 && fabs(w - v.bounds.size.height) < 1 &&
                SGClassNamed(v.class, @"CoverArtTiltView")) art = v;
        });
        SGCoverHost(art, YES);
    }
}
%end

%ctor {
    if (!SGNativeUI()) return;
    if (@available(iOS 26.0, *)) {} else if (!SGHidden(SGHideBarConnect)) return;
    %init;
    SGRequireClasses(@[@"_TtC18NowPlaying_BarImpl27NowPlayingBarViewController"]);
}
