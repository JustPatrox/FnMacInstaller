#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
static NSString *fixtureHome(void){return @"/dev/null";}
#define NSHomeDirectory fixtureHome
#import FRAME_SOURCE
#undef NSHomeDirectory
static NSWindow *testWindow;
@interface GeometryApp:NSApplication @end
@implementation GeometryApp
-(NSArray *)windows{return testWindow ? @[testWindow]:@[];}
@end
@interface GeometryWindow:NSWindow
@property BOOL fixtureFullscreen;
@property NSUInteger resizes,centers,toggles;
@end
@implementation GeometryWindow
-(BOOL)isVisible{return YES;}
-(NSWindowStyleMask)styleMask{return [super styleMask] | (self.fixtureFullscreen ? NSWindowStyleMaskFullScreen:0);}
-(void)setContentSize:(NSSize)size{self.resizes++;[super setContentSize:size];}
-(void)center{self.centers++;}
-(void)toggleFullScreen:(id)sender{self.toggles++;self.fixtureFullscreen=!self.fixtureFullscreen;}
@end
@interface LaunchSceneFixture : NSObject
@property BOOL allowsFullScreen;
@end
@implementation LaunchSceneFixture
-(id)sizeRestrictions{return self;}
@end
static int failed;
static void check(BOOL okay,const char *name){printf("%s=%s\n",name,okay?"PASS":"FAIL");if(!okay)failed=1;}
static void settle(void){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:.15];while(end.timeIntervalSinceNow>0)[NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:end];}
static GeometryWindow *make(BOOL fullscreen,NSSize size){
 GeometryWindow *w=[[GeometryWindow alloc]initWithContentRect:NSMakeRect(100,100,size.width,size.height) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
 w.fixtureFullscreen=fullscreen;w.resizes=0;w.centers=0;testWindow=w;return w;
}
int main(void){@autoreleasepool{
 [GeometryApp sharedApplication];NSApp.activationPolicy=NSApplicationActivationPolicyAccessory;
 NSString *suite=[@"local.fnmacinstaller.geometry-test." stringByAppendingString:NSUUID.UUID.UUIDString];
 NSUserDefaults *store=[[NSUserDefaults alloc]initWithSuiteName:suite];
 Method defaults=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
 IMP old=method_setImplementation(defaults,imp_implementationWithBlock(^id(id cls){return store;}));
 settle();
 NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
 LaunchSceneFixture *mainScene=LaunchSceneFixture.new;
 mainScene.allowsFullScreen=YES;
 LaunchSceneFixture *otherScene=LaunchSceneFixture.new;
 otherScene.allowsFullScreen=YES;
 [center postNotificationName:@"UISceneWillConnectNotification" object:NSObject.new];
 [center postNotificationName:@"UISceneWillConnectNotification" object:mainScene];
 check(!mainScene.allowsFullScreen,"SCENE_WINDOWED_BEFORE_PRESENTATION");
 [center postNotificationName:@"UISceneDidActivateNotification" object:mainScene];
 [center postNotificationName:@"UISceneWillConnectNotification" object:otherScene];
 [center postNotificationName:@"UISceneDidDisconnectNotification" object:otherScene];
 check(!mainScene.allowsFullScreen && otherScene.allowsFullScreen,"ACTIVATION_AND_OTHER_SCENES_DO_NOT_RELEASE_STARTUP");
 NSString *legacyKey=@"FnMacLastNativeFullscreen";
 [store setBool:YES forKey:legacyKey];
 GeometryWindow *cold=make(NO,NSMakeSize(900,640));configureWindows();
 check(!cold.fixtureFullscreen && !cold.toggles && !cold.resizes,"FIRST_FRAME_WINDOWED");
 GeometryWindow *wide=make(NO,NSMakeSize(1360,760));configureWindows();
 if(NSWidth(wide.screen.visibleFrame)>=NSWidth(wide.frame) && NSHeight(wide.screen.visibleFrame)>=NSHeight(wide.frame))
     check(wide.resizes==0,"NO_FIXED_WINDOW_SIZE_CAP");
 [store setBool:NO forKey:legacyKey];
 GeometryWindow *manual=make(NO,NSMakeSize(900,640));configureWindows();
 [center postNotificationName:NSMenuDidBeginTrackingNotification object:NSMenu.new];
 check(mainScene.allowsFullScreen,"FIRST_MENU_ENABLES_MANUAL_FULLSCREEN");
 [center postNotificationName:@"UISceneWillConnectNotification" object:mainScene];
 check(mainScene.allowsFullScreen,"ACTIVATING_AGAIN_DOES_NOT_ARM_STARTUP");
 [center postNotificationName:NSWindowWillEnterFullScreenNotification object:manual];
 manual.fixtureFullscreen=YES;
 [center postNotificationName:NSWindowDidEnterFullScreenNotification object:manual];
 GeometryWindow *full=make(YES,NSMakeSize(1800,1000));NSSize original=full.contentView.bounds.size;
 configureWindows();
 check(NSEqualSizes(full.contentView.bounds.size,original) && full.resizes==0 && full.centers==0,"FULLSCREEN_GEOMETRY_PRESERVED");
 GeometryWindow *transition=make(NO,NSMakeSize(1800,1000));
 [center postNotificationName:NSWindowWillEnterFullScreenNotification object:transition];
 configureWindows();check(transition.resizes==0 && transition.centers==0,"ENTERING_FULLSCREEN_NOT_NORMALIZED");
 transition.fixtureFullscreen=YES;
 [center postNotificationName:NSWindowDidEnterFullScreenNotification object:transition];
 GeometryWindow *overlay=make(NO,NSMakeSize(1800,1000));overlay.alphaValue=.01;configureWindows();
 check(overlay.resizes==0 && overlay.centers==0 && overlay.toggles==0,"TRANSPARENT_KBM_OVERLAY_UNTOUCHED");
 [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2.5]];
 testWindow=cold;for(int i=0;i<4;i++)configureWindows();
 check(!cold.fixtureFullscreen && !cold.toggles,"STALE_FULLSCREEN_FLAG_IGNORED");
 check(manual.fixtureFullscreen && !manual.toggles,"IMMEDIATE_MANUAL_FULLSCREEN_RESPECTED");
 check(full.fixtureFullscreen && !full.toggles,"NO_AUTOMATIC_EXIT_AFTER_PRESENTATION");
 [store removeObjectForKey:legacyKey];
 testWindow=manual;
 [center postNotificationName:NSWindowWillExitFullScreenNotification object:manual];
 manual.fixtureFullscreen=NO;
 [center postNotificationName:NSWindowDidExitFullScreenNotification object:manual];
 configureWindows();settle();
 check(!manual.fixtureFullscreen && !manual.toggles && !windowTransitioning(manual),"MANUAL_WINDOWED_REMAINS_WINDOWED");
 check(![store objectForKey:legacyKey],"NO_DUPLICATE_WINDOW_MODE_WRITES");
 [store removePersistentDomainForName:suite];method_setImplementation(defaults,old);
 printf("WINDOWED_START_AND_NATIVE_FULLSCREEN=%s\n",failed?"FAIL":"PASS");return failed;
}}
