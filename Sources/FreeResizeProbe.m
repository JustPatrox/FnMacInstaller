// Isolated AppKit fixture: reproduces a stale iOS drawable and portrait scene getter.
// This does not substitute for the separately recorded real-game resize test.
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#include <math.h>
static NSWindow *nativeWindow;
static CGSize rendered;
static int failures=0;
@interface ProbeLayer:NSObject
@property CGSize drawableSize;
@end
@implementation ProbeLayer
@end
@interface UIWindowScene:NSObject
-(NSInteger)interfaceOrientation;
-(id)coordinateSpace;
-(CGRect)bounds;
-(NSArray*)windows;
@end
@interface FIOSView:NSObject
@property(strong)ProbeLayer *layer;
-(CGRect)bounds;
-(void)forceLayoutSubviews;
-(void)setNeedsLayout;
-(void)layoutIfNeeded;
-(NSArray*)subviews;
@end
static UIWindowScene *scene;
static FIOSView *renderView;
@implementation UIWindowScene
-(NSInteger)interfaceOrientation{return 1;}
-(id)coordinateSpace{return self;}
-(CGRect)bounds{CGSize size=nativeWindow.contentView.bounds.size;return CGRectMake(0,0,size.width*1.3,size.height*1.3);}
-(NSArray*)windows{return @[renderView];}
@end
@implementation FIOSView
-(CGRect)bounds{return [scene bounds];}
-(void)forceLayoutSubviews{CGSize size=self.bounds.size;NSInteger o=scene.interfaceOrientation;BOOL landscape=o==3||o==4;if((landscape&&size.height>size.width)||(!landscape&&size.width>size.height)){CGFloat v=size.width;size.width=size.height;size.height=v;}size.width=ceil(size.width/4)*4;size.height=ceil(size.height/4)*4;self.layer.drawableSize=size;rendered=size;}
-(void)setNeedsLayout{}
-(void)layoutIfNeeded{}
-(NSArray*)subviews{return @[];}
@end
@interface UIApplication:NSObject
+(id)sharedApplication;
-(NSSet*)connectedScenes;
@end
@implementation UIApplication
+(id)sharedApplication{static UIApplication *a; if(!a)a=[UIApplication new];return a;}
-(NSSet*)connectedScenes{return [NSSet setWithObject:scene];}
@end
int main(void){@autoreleasepool{
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 nativeWindow=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,1280,720) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
 nativeWindow.title=@"Resize regression fixture";[nativeWindow orderFront:nil];
 scene=[UIWindowScene new];renderView=[FIOSView new];renderView.layer=[ProbeLayer new];
 rendered=CGSizeMake(1664,936);renderView.layer.drawableSize=rendered;
 NSArray<NSValue*>*sizes=@[[NSValue valueWithSize:NSMakeSize(1000,700)], [NSValue valueWithSize:NSMakeSize(800,800)], [NSValue valueWithSize:NSMakeSize(720,900)]];
 for(NSUInteger i=0;i<sizes.count;i++) {
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(2+i*2)*NSEC_PER_SEC),dispatch_get_main_queue(),^{[nativeWindow setContentSize:sizes[i].sizeValue];});
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(3+i*2)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
   CGSize bounds=[scene bounds].size,actual=renderView.layer.drawableSize,ratio=nativeWindow.contentAspectRatio;
   BOOL free=ratio.width==0 || ratio.height==0;
   BOOL updated=actual.width==ceil(bounds.width/4)*4 && actual.height==ceil(bounds.height/4)*4;
   if(!free||!updated)failures++;
   printf("RESIZE %.0fx%.0f: aspect=%.0f:%.0f drawable=%.0fx%.0f render=%s result=%s\n",nativeWindow.contentView.bounds.size.width,nativeWindow.contentView.bounds.size.height,ratio.width,ratio.height,actual.width,actual.height,updated?"UPDATED":"STALE",free&&updated?"FREE":"LOCKED");
   fflush(stdout);
   if(i+1==sizes.count)exit(failures?2:0);
  });
 }
 [NSApp run];return 3;
}}
