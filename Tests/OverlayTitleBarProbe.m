#import <AppKit/AppKit.h>
#import "../Sources/TitleBarCompat.h"
static void check(BOOL value,const char *name){printf("%s=%s\n",name,value?"PASS":"FAIL");if(!value)exit(1);}
int main(void){@autoreleasepool{
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 NSWindow *w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,800,600)
  styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
  backing:NSBackingStoreBuffered defer:NO];
 FnMacConfigureTitleBar(w,YES);
 check((w.styleMask&NSWindowStyleMaskFullSizeContentView)!=0,"GAME_CONTENT_UNDER_TITLEBAR");
 check(w.titlebarAppearsTransparent,"NO_TITLEBAR_BACKGROUND_OR_BLUR");
 check(w.titleVisibility==NSWindowTitleVisible && ![w standardWindowButton:NSWindowCloseButton].hiddenOrHasHiddenAncestor,"TITLE_AND_BUTTONS_VISIBLE");
 FnMacConfigureTitleBar(w,NO);
 check(w.titlebarAppearsTransparent && [w standardWindowButton:NSWindowCloseButton].hidden,"OFF_HAS_NO_TITLEBAR_BACKGROUND");
 puts("OVERLAY_TITLEBAR_POLICY=PASS");return 0;
}}
