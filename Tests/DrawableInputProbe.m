#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <QuartzCore/CAMetalLayer.h>
@interface FIOSView:NSObject
@property CGRect bounds;
@property(strong)CALayer *layer;
-(BOOL)pointInside:(CGPoint)p withEvent:(id)event;
@end
@implementation FIOSView
-(BOOL)pointInside:(CGPoint)p withEvent:(id)event{return CGRectContainsPoint(self.bounds,p);}
@end
@interface UITouch:NSObject
@property CGPoint fixturePoint;
@property BOOL nested;
-(CGPoint)locationInView:(id)view;
-(CGPoint)previousLocationInView:(id)view;
@end
@implementation UITouch
-(CGPoint)locationInView:(id)view{return self.fixturePoint;}
-(CGPoint)previousLocationInView:(id)view{return self.nested ? [self locationInView:view]:self.fixturePoint;}
@end
static NSString *fixtureHome(void){return @"/dev/null";}
#define NSHomeDirectory fixtureHome
#import FRAME_SOURCE
#undef NSHomeDirectory
static int failed;
static void check(BOOL yes,const char *name){printf("%s=%s\n",name,yes?"PASS":"FAIL");if(!yes)failed=1;}
int main(void){@autoreleasepool{
 [NSApplication sharedApplication];NSApp.activationPolicy=NSApplicationActivationPolicyAccessory;
 FIOSView *view=FIOSView.new;view.bounds=CGRectMake(0,0,1600,900);CAMetalLayer *layer=CAMetalLayer.layer;layer.drawableSize=CGSizeMake(400,900);layer.contentsGravity=kCAGravityResizeAspect;view.layer=layer;
 installAspectInputAdapter();UITouch *touch=UITouch.new;touch.fixturePoint=CGPointMake(625,225);
 check(CGPointEqualToPoint([touch locationInView:view],CGPointMake(100,225)),"PILLARBOX_TOUCH_MAPS_TO_RENDER_CONTENT");
 check(CGPointEqualToPoint([touch previousLocationInView:view],CGPointMake(100,225)),"PREVIOUS_TOUCH_USES_SAME_TRANSFORM");
 touch.nested=YES;check(CGPointEqualToPoint([touch previousLocationInView:view],CGPointMake(100,225)),"NESTED_UIKIT_QUERY_NOT_DOUBLE_TRANSFORMED");
 check(![view pointInside:CGPointMake(200,450) withEvent:nil] && [view pointInside:CGPointMake(800,450) withEvent:nil],"BLACK_BARS_DO_NOT_DELIVER_GAME_CLICKS");
 touch.fixturePoint=CGPointMake(800,450);check(CGPointEqualToPoint([touch locationInView:view],touch.fixturePoint),"CENTER_TOUCH_UNCHANGED");
 NSObject *other=NSObject.new;check(CGPointEqualToPoint([touch locationInView:other],touch.fixturePoint),"UNRELATED_UI_VIEWS_UNCHANGED");
 layer.drawableSize=CGSizeMake(1600,900);touch.fixturePoint=CGPointMake(200,450);check(CGPointEqualToPoint([touch locationInView:view],touch.fixturePoint),"MATCHING_ASPECT_INPUT_UNCHANGED");
 layer.drawableSize=CGSizeZero;check(CGPointEqualToPoint([touch locationInView:view],touch.fixturePoint),"INVALID_DRAWABLE_INPUT_UNCHANGED");
 view.bounds=CGRectMake(10,20,900,1600);layer.drawableSize=CGSizeMake(900,400);touch.fixturePoint=CGPointMake(235,795);
 check(CGPointEqualToPoint([touch locationInView:view],CGPointMake(235,720)),"LETTERBOX_INPUT_AND_BOUNDS_ORIGIN_RESPECTED");
 printf("DRAWABLE_INPUT=%s\n",failed?"FAIL":"PASS");return failed;
}}
