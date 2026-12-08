#import <AppKit/AppKit.h>
#import "../Sources/TitleBarCompat.h"
static void check(BOOL value,const char *name) { printf("%s=%s\n",name,value?"PASS":"FAIL"); if(!value)exit(1); }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSWindowStyleMask flags=NSWindowStyleMaskTitled|NSWindowStyleMaskResizable|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable;
    NSWindow *window=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,800,600) styleMask:flags backing:NSBackingStoreBuffered defer:NO];
    window.title=@"Title bar fixture";
    FnMacConfigureTitleBar(window,NO);
    check(window.titleVisibility==NSWindowTitleHidden && window.titlebarAppearsTransparent,"TITLEBAR_HIDDEN");
    check((window.styleMask & flags)==flags && (window.styleMask & NSWindowStyleMaskFullSizeContentView),"FUNCTIONAL_WINDOW_FLAGS_PRESERVED");
    check([window standardWindowButton:NSWindowCloseButton].hidden && [window standardWindowButton:NSWindowZoomButton].hidden && [window standardWindowButton:NSWindowMiniaturizeButton].hidden,"TRAFFIC_LIGHTS_HIDDEN");
    check(!FnMacConfigureTitleBar(window,NO),"HIDDEN_STATE_IDEMPOTENT");
    FnMacConfigureTitleBar(window,YES);
    check(window.titleVisibility==NSWindowTitleVisible && window.titlebarAppearsTransparent && (window.styleMask & NSWindowStyleMaskFullSizeContentView),"TITLEBAR_RESTORED_AS_OVERLAY");
    check(![window standardWindowButton:NSWindowCloseButton].hidden && ![window standardWindowButton:NSWindowZoomButton].hidden && ![window standardWindowButton:NSWindowMiniaturizeButton].hidden,"TRAFFIC_LIGHTS_RESTORED");
    check(!FnMacConfigureTitleBar(window,YES),"VISIBLE_STATE_IDEMPOTENT");
    for(int i=0;i<10;i++){FnMacConfigureTitleBar(window,NO);FnMacConfigureTitleBar(window,YES);}
    check((window.styleMask & flags)==flags,"REPEATED_TOGGLE_PRESERVES_FLAGS");
    NSPanel *panel=[[NSPanel alloc]initWithContentRect:NSMakeRect(0,0,400,300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    check(!FnMacConfigureTitleBar(panel,NO),"PANELS_UNCHANGED");
    NSWindow *borderless=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,500,400) styleMask:NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    FnMacConfigureTitleBar(borderless,YES);
    check((borderless.styleMask & NSWindowStyleMaskTitled) && ![borderless standardWindowButton:NSWindowCloseButton].hidden,"BORDERLESS_WINDOW_CAN_SHOW_TITLEBAR");
    puts("ALL_TITLEBAR_TESTS_PASSED"); return 0;
}}
