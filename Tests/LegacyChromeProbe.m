#import <AppKit/AppKit.h>
#import "../Sources/TitleBarCompat.h"
#include <stdlib.h>
#include <string.h>
static int failures;
static void check(BOOL ok,const char *name){printf("%s=%s\n",name,ok?"PASS":"FAIL");failures+=!ok;}
int main(void){@autoreleasepool{
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 const char *p=getenv("FNMAC_TITLEBAR_POLICY");BOOL native=p && !strcmp(p,"legacy-native");
 NSWindow *w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,800,600) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
 w.releasedWhenClosed=NO;
 FnMacConfigureTitleBar(w,YES);
 check(((w.styleMask&NSWindowStyleMaskFullSizeContentView)==0)==native,"PROFILE_TITLE_AREA_POLICY");
 check(w.titlebarAppearsTransparent==!native,"PROFILE_TITLE_BACKGROUND_POLICY");
 check(w.titleVisibility==NSWindowTitleVisible && ![w standardWindowButton:NSWindowCloseButton].hidden,"PROFILE_NATIVE_BUTTONS_VISIBLE");
 [w standardWindowButton:NSWindowCloseButton].hidden=YES;
 // Chrome repair is coalesced at the next run-loop turn, outside the foreign setter.
 [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
 check(![w standardWindowButton:NSWindowCloseButton].hidden,"PROFILE_BUTTON_HIDE_REPAIRED_AFTER_BURST");
 FnMacConfigureTitleBar(w,NO);
 check((w.styleMask&NSWindowStyleMaskFullSizeContentView)!=0 && w.titlebarAppearsTransparent,"PROFILE_TITLEBAR_OFF_CONTENT_FULLSIZE");
 check([w standardWindowButton:NSWindowCloseButton].hidden,"PROFILE_TITLEBAR_OFF_BUTTONS_HIDDEN");
 printf("TITLEBAR_POLICY=%s\n",native?"legacy-native":"overlay");
 printf("LEGACY_CHROME_PROBE=%s\n",failures?"FAIL":"PASS");return failures;
}}
