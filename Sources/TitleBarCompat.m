#import "TitleBarCompat.h"

BOOL FnMacConfigureTitleBar(NSWindow *window, BOOL visible) {
    if ([window isKindOfClass:NSPanel.class]) return NO;
    // macOS owns fullscreen chrome/auto-hide; do not rewrite its window style.
    if (window.styleMask & NSWindowStyleMaskFullScreen) {
        for (NSNumber *kind in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)])
            [window standardWindowButton:kind.unsignedIntegerValue].hidden = NO;
        return NO;
    }
    if (!visible && !(window.styleMask & NSWindowStyleMaskTitled)) return NO;
    BOOL changed = NO;
    NSWindowStyleMask mask = visible ? (window.styleMask | NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable) & ~NSWindowStyleMaskFullSizeContentView
                                    : window.styleMask | NSWindowStyleMaskFullSizeContentView;
    if (window.styleMask != mask) { window.styleMask = mask; changed = YES; }
    NSWindowTitleVisibility visibility = visible ? NSWindowTitleVisible : NSWindowTitleHidden;
    if (window.titleVisibility != visibility) { window.titleVisibility = visibility; changed = YES; }
    if (window.titlebarAppearsTransparent != !visible) { window.titlebarAppearsTransparent = !visible; changed = YES; }
    for (NSNumber *kind in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)]) {
        NSButton *button = [window standardWindowButton:kind.unsignedIntegerValue];
        if (button && button.hidden != !visible) { button.hidden = !visible; changed = YES; }
    }
    return changed;
}
