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
@interface FixtureApp:NSApplication @end
@implementation FixtureApp
- (NSArray *)windows {return testWindow ? @[testWindow] : [super windows];}
@end
@interface FixtureWindow:NSWindow @end
@implementation FixtureWindow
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
    return !(initial>=1 && idle==0 && resize==1 && backing==1);
}}
