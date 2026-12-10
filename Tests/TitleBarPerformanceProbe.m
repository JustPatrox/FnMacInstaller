// Synthetic KVO-burst regression test; counts work, not in-game FPS.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
BOOL FnMacConfigureTitleBar(NSWindow *,BOOL);
static NSUInteger applications;
static BOOL (*originalApply)(id,SEL);
static BOOL measured(id self,SEL cmd) { ++applications;return originalApply(self,cmd); }
static void drain(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; }
int main(int argc,char **argv) { @autoreleasepool {
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 NSWindow *w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,800,600) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
 w.releasedWhenClosed=NO;FnMacConfigureTitleBar(w,YES);drain();
 Method m=class_getInstanceMethod(NSClassFromString(@"FnMacTitleBarPolicy"),@selector(apply));
 NSCAssert(m,@"policy exists");originalApply=(void*)method_setImplementation(m,(IMP)measured);
 applications=0;
 CFAbsoluteTime start=CFAbsoluteTimeGetCurrent();
 for(int i=0;i<5000;i++)w.titleVisibility=w.titleVisibility;
 double noop=1000*(CFAbsoluteTimeGetCurrent()-start);drain();
 NSUInteger noops=applications;applications=0;NSRect frame=w.frame;
 start=CFAbsoluteTimeGetCurrent();
 for(int i=0;i<500;i++) {
  w.styleMask &= ~NSWindowStyleMaskFullSizeContentView;
  w.titleVisibility=NSWindowTitleHidden;w.titlebarAppearsTransparent=NO;
  [w standardWindowButton:NSWindowCloseButton].superview.hidden=YES;
  for(NSNumber *kind in @[@(NSWindowCloseButton),@(NSWindowMiniaturizeButton),@(NSWindowZoomButton)]) [w standardWindowButton:kind.unsignedIntegerValue].hidden=YES;
 }
 double hot=1000*(CFAbsoluteTimeGetCurrent()-start);drain();
 BOOL visible=YES;
 for(NSNumber *kind in @[@(NSWindowCloseButton),@(NSWindowMiniaturizeButton),@(NSWindowZoomButton)]) if([w standardWindowButton:kind.unsignedIntegerValue].hiddenOrHasHiddenAncestor)visible=NO;
 BOOL stable=NSEqualRects(frame,w.frame);
 printf("NOOP_WRITES=5000 POLICY_APPLIES=%lu HOT_PATH_MS=%.3f\n",(unsigned long)noops,noop);
 printf("EXTERNAL_BURSTS=500 POLICY_APPLIES=%lu HOT_PATH_MS=%.3f\n",(unsigned long)applications,hot);
 printf("BUTTONS_SETTLED=%s WINDOW_FRAME=%s\n",visible?"VISIBLE":"HIDDEN",stable?"UNCHANGED":"CHANGED");
 if(argc>1 && !strcmp(argv[1],"--optimized")) NSCAssert(noops==0 && applications<=2 && visible && stable,@"coalesced behavior");
 method_setImplementation(m,(IMP)originalApply);return visible&&stable?0:1;
}}
