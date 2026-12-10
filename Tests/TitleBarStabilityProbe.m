#import <AppKit/AppKit.h>
#import "../Sources/TitleBarCompat.h"

// Accessory test processes may have native Minimize disabled. The title-bar
// policy must preserve native eligibility, not force unavailable controls on.
static NSMapTable<NSWindow *,NSArray<NSNumber *> *> *nativeEnabled;
static BOOL usable(NSWindow *window) {
    for (NSNumber *kind in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)]) {
        NSButton *button = [window standardWindowButton:kind.unsignedIntegerValue];
        if (!button || button.hiddenOrHasHiddenAncestor || button.enabled != [nativeEnabled objectForKey:window][kind.unsignedIntegerValue].boolValue) return NO;
    }
    return YES;
}
static void check(BOOL value, const char *name) {
    printf("%s=%s\n", name, value ? "PASS" : "FAIL");
    if (!value) exit(1);
}
static void settleChrome(void) {
    // Foreign setter bursts are coalesced on the next main run-loop turn. Explicit
    // option changes remain synchronous; final controls must still be usable.
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
}
static NSWindow *makeWindow(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,800,600)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    if(!nativeEnabled)nativeEnabled=[NSMapTable weakToStrongObjectsMapTable];
    NSMutableArray<NSNumber *> *eligibility=NSMutableArray.new;
    for(NSNumber *kind in @[@(NSWindowCloseButton),@(NSWindowMiniaturizeButton),@(NSWindowZoomButton)])
        [eligibility addObject:@([window standardWindowButton:kind.unsignedIntegerValue].enabled)];
    [nativeEnabled setObject:eligibility forKey:window];
    return window;
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSWindow *window = makeWindow();
    FnMacConfigureTitleBar(window, YES);
    NSView *container = [window standardWindowButton:NSWindowCloseButton].superview;
    // Reproduce KBM's borderless path: it hides the parent, not just each button.
    container.hidden = YES;
    FnMacConfigureTitleBar(window, YES);
    check(usable(window), "HIDDEN_CONTAINER_RECOVERED");
    NSRect before = window.frame;
    BOOL stable = YES;
    for (int i=0; i<100; i++) {
        // Writes can arrive after initial setup or whenever the window becomes key.
        window.styleMask &= ~NSWindowStyleMaskFullSizeContentView;
        window.titleVisibility = NSWindowTitleHidden;
        window.titlebarAppearsTransparent = NO;
        [window standardWindowButton:NSWindowCloseButton].superview.hidden = YES;
        for (NSNumber *kind in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)])
            [window standardWindowButton:kind.unsignedIntegerValue].hidden = YES;
        settleChrome();
        stable = stable && usable(window);
    }
    check(stable, "EXTERNAL_HIDE_RECOVERED_AFTER_BURST_100_CYCLES");
    check(NSEqualRects(before, window.frame), "NO_WINDOW_FRAME_OSCILLATION");
    check(window.titleVisibility == NSWindowTitleVisible && window.titlebarAppearsTransparent &&
          (window.styleMask & NSWindowStyleMaskFullSizeContentView), "OVERLAY_CHROME_POLICY_STABLE");
    FnMacConfigureTitleBar(window, NO);
    [window standardWindowButton:NSWindowCloseButton].hidden = NO;
    settleChrome();
    check([window standardWindowButton:NSWindowCloseButton].hidden, "OFF_POLICY_STAYS_OFF");
    FnMacConfigureTitleBar(window, YES);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center postNotificationName:NSWindowWillEnterFullScreenNotification object:window];
    [window standardWindowButton:NSWindowCloseButton].hidden = YES;
    check([window standardWindowButton:NSWindowCloseButton].hidden, "FULLSCREEN_TRANSITION_NOT_OVERRIDDEN");
    [center postNotificationName:NSWindowDidExitFullScreenNotification object:window];
    check(usable(window), "WINDOWED_CHROME_RESTORED_AFTER_FULLSCREEN");
    NSWindow *other = makeWindow();
    [other standardWindowButton:NSWindowCloseButton].superview.hidden = YES;
    check([other standardWindowButton:NSWindowCloseButton].hiddenOrHasHiddenAncestor, "UNMANAGED_WINDOW_UNCHANGED");
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,400,300)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    check(!FnMacConfigureTitleBar(panel, YES), "PANEL_NOT_MANAGED");
    for (int i=0; i<40; i++) { @autoreleasepool {
        NSWindow *temporary = makeWindow();
        FnMacConfigureTitleBar(temporary, YES);
        FnMacConfigureTitleBar(temporary, NO);
    }}
    puts("WINDOW_BUTTON_STABILITY=PASS");
    return 0;
}}
