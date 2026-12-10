#import "TitleBarCompat.h"
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

static BOOL usesLegacyNativeTitleBar(void) {
    static BOOL native;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *policy=getenv("FNMAC_TITLEBAR_POLICY");
        native=policy && !strcmp(policy,"legacy-native");
    });
    return native;
}

static char policyKey, observationContext;

// Observe only windows enrolled by FrameCompat and their actual standard controls.
// No global setter hooks, replacement delegates, private view classes or KBM symbols.
@interface FnMacTitleBarPolicy : NSObject
@property(nonatomic, weak) NSWindow *window;
@property(nonatomic) BOOL visible, applying, transitioning;
@property(nonatomic) BOOL applyPending;
@property(nonatomic, strong) NSMutableArray<NSView *> *views;
@property(nonatomic, strong) NSMutableArray *tokens;
- (instancetype)initWithWindow:(NSWindow *)window;
- (BOOL)apply;
- (void)enqueueApply;
@end

@implementation FnMacTitleBarPolicy
- (instancetype)initWithWindow:(NSWindow *)window {
    if (!(self = [super init])) return nil;
    _window = window;
    _views = NSMutableArray.new;
    _tokens = NSMutableArray.new;
    for (NSString *key in @[@"styleMask", @"titleVisibility", @"titlebarAppearsTransparent"])
        [window addObserver:self forKeyPath:key options:NSKeyValueObservingOptionOld|NSKeyValueObservingOptionNew context:&observationContext];
    __weak FnMacTitleBarPolicy *weakSelf = self;
    for (NSNotificationName name in @[NSWindowWillEnterFullScreenNotification, NSWindowWillExitFullScreenNotification,
            NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification]) {
        id token = [NSNotificationCenter.defaultCenter addObserverForName:name object:window queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                FnMacTitleBarPolicy *policy = weakSelf;
                if (!policy) return;
                policy.transitioning = [note.name isEqualToString:NSWindowWillEnterFullScreenNotification] ||
                                       [note.name isEqualToString:NSWindowWillExitFullScreenNotification];
                if (!policy.transitioning) [policy apply];
            }];
        [_tokens addObject:token];
    }
    return self;
}
- (void)dealloc {
    NSWindow *window = _window;
    for (NSString *key in @[@"styleMask", @"titleVisibility", @"titlebarAppearsTransparent"])
        [window removeObserver:self forKeyPath:key context:&observationContext];
    for (NSView *view in _views) [view removeObserver:self forKeyPath:@"hidden" context:&observationContext];
    for (id token in _tokens) [NSNotificationCenter.defaultCenter removeObserver:token];
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context != &observationContext) {
        [super observeValueForKeyPath:key ofObject:object change:change context:context];
        return;
    }
    if (NSThread.isMainThread && (self.applying || self.transitioning)) return;
    id oldValue = change[NSKeyValueChangeOldKey], newValue = change[NSKeyValueChangeNewKey];
    if (oldValue && newValue && [oldValue isEqual:newValue]) return;
    // KBM may rewrite several window/control properties in one update. Repair
    // once after the burst, not synchronously inside every foreign setter.
    [self enqueueApply];
}
- (void)enqueueApply {
    @synchronized(self) {
        if (self.applyPending) return;
        self.applyPending = YES;
    }
    __weak FnMacTitleBarPolicy *weakSelf = self;
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        FnMacTitleBarPolicy *policy = weakSelf;
        if (!policy) return;
        @synchronized(policy) { policy.applyPending = NO; }
        [policy apply];
    });
    CFRunLoopWakeUp(CFRunLoopGetMain());
}
- (BOOL)apply {
    NSWindow *window = self.window;
    // Leave native fullscreen/auto-hide and both transition animations to AppKit.
    if (!window || self.applying || self.transitioning || (window.styleMask & NSWindowStyleMaskFullScreen)) return NO;
    BOOL visible = self.visible;
    if (!visible && !(window.styleMask & NSWindowStyleMaskTitled)) return NO;
    self.applying = YES;
    BOOL changed = NO;
    @try {
    // Overlay profiles keep content under the title area. The temporary
    // 1.6.1/1.6.2 presets select the older native reserved-title-area method.
    NSWindowStyleMask mask = visible ? window.styleMask | NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskFullSizeContentView
                                    : window.styleMask | NSWindowStyleMaskFullSizeContentView;
    // 1.6.1/1.6.2 used the native reserved title area. Later profiles overlay it.
    BOOL legacyNative=usesLegacyNativeTitleBar() && visible;
    if (legacyNative) mask &= ~NSWindowStyleMaskFullSizeContentView;
    if (window.styleMask != mask) { window.styleMask = mask; changed = YES; }
    NSWindowTitleVisibility visibility = visible ? NSWindowTitleVisible : NSWindowTitleHidden;
    if (window.titleVisibility != visibility) { window.titleVisibility = visibility; changed = YES; }
    if (window.titlebarAppearsTransparent != !legacyNative) { window.titlebarAppearsTransparent = !legacyNative; changed = YES; }
    NSMutableArray<NSView *> *current = NSMutableArray.new;
    for (NSNumber *kind in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)]) {
        NSButton *button = [window standardWindowButton:kind.unsignedIntegerValue];
        if (button) [current addObject:button];
        if (button && button.hidden != !visible) { button.hidden = !visible; changed = YES; }
    }
    // KBM also hides this parent. Unhiding the child alone leaves it invisible.
    // Never expose/hide a frame root containing game content or an unrelated view.
    NSView *container = [window standardWindowButton:NSWindowCloseButton].superview;
    BOOL chromeOnly = container && current.count == 3 && window.contentView &&
        ![window.contentView isDescendantOf:container];
    for (NSView *button in current) if (![button isDescendantOf:container]) chromeOnly = NO;
    if (chromeOnly) {
        [current addObject:container];
        if (visible && container.hidden) { container.hidden = NO; changed = YES; }
    }
    // AppKit may replace its titlebar hierarchy after a style/fullscreen change.
    for (NSView *old in self.views.copy) if (![current containsObject:old]) {
        [old removeObserver:self forKeyPath:@"hidden" context:&observationContext];
        [self.views removeObjectIdenticalTo:old];
    }
    for (NSView *view in current) if (![self.views containsObject:view]) {
        [view addObserver:self forKeyPath:@"hidden" options:NSKeyValueObservingOptionOld|NSKeyValueObservingOptionNew context:&observationContext];
        [self.views addObject:view];
    }
    } @finally { self.applying = NO; }
    return changed;
}
@end

BOOL FnMacConfigureTitleBar(NSWindow *window, BOOL visible) {
    if (!NSThread.isMainThread || !window || [window isKindOfClass:NSPanel.class]) return NO;
    FnMacTitleBarPolicy *policy = objc_getAssociatedObject(window, &policyKey);
    if (!policy) {
        policy = [[FnMacTitleBarPolicy alloc] initWithWindow:window];
        objc_setAssociatedObject(window, &policyKey, policy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    policy.visible = visible;
    return [policy apply];
}
