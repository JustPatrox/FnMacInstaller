// Integration fixture: an enrolled window and UIKit scene in an accessory process.
// No game, GPU capture, screen recording or active user window is needed.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
// Capture the real installation's once-per-second timer; advance its callbacks by hand
// so an unrelated wall-clock tick cannot make the before/after assertions flaky.
static NSTimer *testTick;
@interface NSTimer (FixtureClock)
+ (NSTimer *)fixtureTimerWithTimeInterval:(NSTimeInterval)s repeats:(BOOL)repeats block:(void (^)(NSTimer *))block;
@end
@implementation NSTimer (FixtureClock)
+ (NSTimer *)fixtureTimerWithTimeInterval:(NSTimeInterval)s repeats:(BOOL)repeats block:(void (^)(NSTimer *))block {
    NSTimer *timer=[self timerWithTimeInterval:s repeats:repeats block:block];
    if (s==1.0) testTick=timer;
    return timer;
}
@end
static NSString *fixtureHome(void) {return @"/dev/null";}
#define NSHomeDirectory fixtureHome
#define scheduledTimerWithTimeInterval fixtureTimerWithTimeInterval
#import "../Sources/FrameCompat.m"
#undef scheduledTimerWithTimeInterval
#undef NSHomeDirectory

static NSWindow *testWindow;
static BOOL fixtureFullscreen,fixtureOccluded,fixtureActive;
@interface FixtureApp:NSApplication @end
@implementation FixtureApp
- (BOOL)isActive {return fixtureActive;}
- (NSArray *)windows {return testWindow ? @[testWindow] : [super windows];}
@end
@interface FixtureWindow:NSWindow @end
@implementation FixtureWindow
- (NSWindowStyleMask)styleMask {return [super styleMask] | (fixtureFullscreen ? NSWindowStyleMaskFullScreen:0);}
- (NSWindowOcclusionState)occlusionState {return fixtureOccluded ? 0:NSWindowOcclusionStateVisible;}
- (BOOL)isVisible {return YES;}
@end
@interface FIOSView:NSObject
@property CGRect bounds;
@property(strong) CALayer *layer;
@property NSUInteger rebuilds;
@end
@implementation FIOSView
- (void)setNeedsLayout {}
- (void)layoutIfNeeded {}
- (void)forceLayoutSubviews {self.rebuilds++;}
@end
@interface FixtureScene:NSObject
@property(copy) NSArray *windows;
@end
@implementation FixtureScene @end
@interface UIApplication:NSObject
@property(copy) NSSet *connectedScenes;
@end
@implementation UIApplication
+ (instancetype)sharedApplication {static UIApplication *app; if (!app) app=[self new]; return app;}
@end
static void settle(void) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:0.14];
    while(until.timeIntervalSinceNow>0) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:until];
}
int main(void){@autoreleasepool {
    [FixtureApp sharedApplication];NSApp.activationPolicy=NSApplicationActivationPolicyAccessory;
    FIOSView *view=FIOSView.new;view.bounds=CGRectMake(0,0,900,640);view.layer=CALayer.layer;
    FixtureScene *scene=FixtureScene.new;scene.windows=@[view];[UIApplication sharedApplication].connectedScenes=[NSSet setWithObject:scene];
    testWindow=[[FixtureWindow alloc] initWithContentRect:NSMakeRect(0,0,900,640)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
    settle(); if (!testTick) return 2; [testTick fire];settle();
    // Before the fix the first tick also grew an already usable window to 1280x800.
    // Compare width only: AppKit may add a titlebar to the content's height.
    NSRect screen=(testWindow.screen ?: NSScreen.mainScreen).visibleFrame;
    if (screen.size.width>=960 && screen.size.height>=780 &&
        fabs(testWindow.contentView.bounds.size.width-900)>0.5) {
        puts("SMALL_LANDSCAPE_SIZE=FAIL");return 1;
    }
    NSUInteger initial=view.rebuilds;
    for(int i=0;i<3;i++){[testTick fire];settle();}
    NSUInteger idle=view.rebuilds-initial;
    NSUInteger before=view.rebuilds;
    view.bounds=CGRectMake(0,0,780,560);
    for(int i=0;i<20;i++) [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidResizeNotification object:testWindow];
    settle();NSUInteger resize=view.rebuilds-before;
    before=view.rebuilds;
    [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
    settle();NSUInteger backing=view.rebuilds-before;
    printf("PROFILE=%s INITIAL=%lu IDLE_REBUILDS=%lu RESIZE_BURST=%lu BACKING_CHANGE=%lu\n",getenv("FNMAC_WINDOW_REFRESH_POLICY"),(unsigned long)initial,(unsigned long)idle,(unsigned long)resize,(unsigned long)backing);
    fixtureFullscreen=YES;
    NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
    before=view.rebuilds;
    [center postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
    fixtureOccluded=YES;
    settle();
    for(int i=0;i<3;i++) {
        [center postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
        [center postNotificationName:NSWindowDidResizeNotification object:testWindow];
        settle();
    }
    NSUInteger hidden=view.rebuilds-before;
    before=view.rebuilds;
    fixtureOccluded=NO;
    for(int i=0;i<20;i++)[center postNotificationName:NSWindowDidChangeOcclusionStateNotification object:testWindow];
    settle();
    NSUInteger resumed=view.rebuilds-before;
    before=view.rebuilds;
    [center postNotificationName:NSWindowDidChangeOcclusionStateNotification object:testWindow];
    settle();
    NSUInteger redundant=view.rebuilds-before;
    fixtureOccluded=YES;
    [center postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
    settle();
    before=view.rebuilds;
    fixtureActive=YES;
    [center postNotificationName:NSApplicationDidBecomeActiveNotification object:NSApp];
    settle();
    NSUInteger activated=view.rebuilds-before;
    printf("HIDDEN=%lu RESUMED=%lu REDUNDANT=%lu ACTIVATED=%lu\n",(unsigned long)hidden,(unsigned long)resumed,(unsigned long)redundant,(unsigned long)activated);
    fixtureOccluded=NO;
    NSUInteger during=0,completed=0;
    for(int i=0;i<2;i++) {
        before=view.rebuilds;
        [center postNotificationName:i?NSWindowWillEnterFullScreenNotification:NSWindowWillExitFullScreenNotification object:testWindow];
        view.bounds=CGRectMake(0,0,i?3325:900,i?1403:640);
        [center postNotificationName:NSWindowDidResizeNotification object:testWindow];
        settle();
        [center postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
        settle();
        during+=view.rebuilds-before;
        before=view.rebuilds;
        fixtureFullscreen=i!=0;
        [center postNotificationName:i?NSWindowDidEnterFullScreenNotification:NSWindowDidExitFullScreenNotification object:testWindow];
        settle();
        completed+=view.rebuilds-before;
    }
    before=view.rebuilds;
    [center postNotificationName:NSWindowWillExitFullScreenNotification object:testWindow];
    [center postNotificationName:NSWindowDidChangeBackingPropertiesNotification object:testWindow];
    settle();
    NSUInteger early=view.rebuilds-before;
    before=view.rebuilds;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.1]];
    [testTick fire];settle();
    NSUInteger recovery=view.rebuilds-before;
    printf("DURING=%lu COMPLETED=%lu EARLY=%lu RECOVERY=%lu\n",(unsigned long)during,(unsigned long)completed,(unsigned long)early,(unsigned long)recovery);
    return !(during==0 && completed==2 && early==0 && recovery==1 && hidden==0 && resumed==1 && redundant==0 && activated==1 && initial>=1 && idle==0 && resize==1 && backing==1);
}}
