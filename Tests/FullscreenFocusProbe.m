#import <AppKit/AppKit.h>
@interface FocusApplication:NSApplication
@property BOOL fixtureHidden;
@property BOOL fixtureActive;
@property(strong)NSArray *fixtureWindows;
@end
@implementation FocusApplication
-(NSArray *)windows{return self.fixtureWindows ?: @[];}
-(BOOL)isHidden{return self.fixtureHidden;}
-(BOOL)isActive{return self.fixtureActive;}
@end
@interface FocusWindow:NSWindow
@property BOOL fixtureFullscreen;
@property BOOL fixtureMinimized;
@end
@implementation FocusWindow
-(NSWindowStyleMask)styleMask{return [super styleMask] | (self.fixtureFullscreen ? NSWindowStyleMaskFullScreen:0);}
-(BOOL)isMiniaturized{return self.fixtureMinimized;}
@end
#import "../Sources/FrameCompat.m"
@interface FocusDelegate:NSObject
@property NSUInteger calls;
@end
@implementation FocusDelegate
-(void)applicationWillResignActive:(id)a{self.calls++;}
-(void)applicationDidEnterBackground:(id)a{self.calls++;}
-(void)applicationWillEnterForeground:(id)a{self.calls++;}
-(void)applicationDidBecomeActive:(id)a{self.calls++;}
-(void)sceneWillResignActive:(id)a{self.calls++;}
-(void)sceneDidEnterBackground:(id)a{self.calls++;}
-(void)sceneWillEnterForeground:(id)a{self.calls++;}
-(void)sceneDidBecomeActive:(id)a{self.calls++;}
@end
static void check(BOOL yes,const char *name){printf("%s=%s\n",name,yes?"PASS":"FAIL");if(!yes)exit(1);}
int main(void){@autoreleasepool{
 setenv("FNMAC_KEEP_RUNNING_UNFOCUSED","1",1);
 FocusApplication *app=[FocusApplication sharedApplication];[app setActivationPolicy:NSApplicationActivationPolicyProhibited];
 FocusWindow *window=[[FocusWindow alloc]initWithContentRect:NSMakeRect(0,0,640,480) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
 app.fixtureWindows=@[window];window.fixtureFullscreen=YES;app.fixtureActive=NO;
 FocusDelegate *delegate=FocusDelegate.new;installFocusDelegate(delegate,NO);installFocusDelegate(delegate,YES);installFocusDelegate(delegate,NO);
 [delegate applicationWillResignActive:nil];[delegate applicationDidEnterBackground:nil];
 [delegate sceneWillResignActive:nil];[delegate sceneDidEnterBackground:nil];
 check(delegate.calls==0,"FULLSCREEN_APP_AND_SCENE_PAUSE_CALLBACKS_WITHHELD");
 [delegate applicationWillEnterForeground:nil];[delegate applicationDidBecomeActive:nil];[delegate sceneWillEnterForeground:nil];[delegate sceneDidBecomeActive:nil];
 check(delegate.calls==0,"MATCHING_FOREGROUND_CALLBACKS_BALANCED");
 check(!NSApp.active,"REAL_FOCUS_STATE_NOT_SPOOFED");
 __block NSUInteger notifications=0;
 id observer=[NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n){notifications++;}];
 [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidResignActiveNotification object:app];
 check(notifications==1,"INPUT_AND_APPKIT_FOCUS_NOTIFICATIONS_UNCHANGED");[NSNotificationCenter.defaultCenter removeObserver:observer];
 window.fixtureFullscreen=NO;[delegate applicationWillResignActive:nil];[delegate applicationDidEnterBackground:nil];[delegate applicationWillEnterForeground:nil];[delegate applicationDidBecomeActive:nil];
 check(delegate.calls==4,"WINDOWED_LIFECYCLE_UNCHANGED");
 window.fixtureFullscreen=YES;app.fixtureHidden=YES;[delegate applicationWillResignActive:nil];[delegate applicationDidEnterBackground:nil];
 check(delegate.calls==6,"HIDING_STILL_PAUSES");app.fixtureHidden=NO;
 window.fixtureMinimized=YES;[delegate applicationWillResignActive:nil];check(delegate.calls==7,"MINIMIZING_STILL_PAUSES");window.fixtureMinimized=NO;
 focusInterrupted=YES;[delegate applicationWillResignActive:nil];[delegate applicationDidEnterBackground:nil];check(delegate.calls==9,"LOCK_AND_SLEEP_STILL_PAUSE");focusInterrupted=NO;
 [delegate applicationWillResignActive:nil];focusInterrupted=YES;[delegate applicationDidEnterBackground:nil];[delegate applicationWillEnterForeground:nil];[delegate applicationDidBecomeActive:nil];
 check(delegate.calls==12,"REAL_BACKGROUND_AFTER_SWITCH_RESUMES_NORMALLY");focusInterrupted=NO;
 setenv("FNMAC_KEEP_RUNNING_UNFOCUSED","0",1);[delegate applicationWillResignActive:nil];check(delegate.calls==13,"DISABLED_OPTION_PRESERVES_LIFECYCLE");
 app.fixtureWindows=@[];updateFocusActivity();check(focusActivity==nil,"BACKGROUND_ACTIVITY_RELEASED");
 printf("ALL_FULLSCREEN_FOCUS_TESTS_PASSED\n");return 0;
}}
