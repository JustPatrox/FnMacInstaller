#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <QuartzCore/CAMetalLayer.h>
@interface AspectMetal:CAMetalLayer
@property NSUInteger gravityWrites;
@property NSUInteger queueWrites;
@end
@implementation AspectMetal
-(void)setMaximumDrawableCount:(NSUInteger)value{self.queueWrites++;[super setMaximumDrawableCount:value];}
-(void)setContentsGravity:(CALayerContentsGravity)value{self.gravityWrites++;[super setContentsGravity:value];}
@end
@interface FIOSView:NSObject
@property(strong)CALayer *layer;
@property NSUInteger originalCalls;
-(void)UpdateRenderWidth:(unsigned int)width andHeight:(unsigned int)height;
@end
@implementation FIOSView
-(void)UpdateRenderWidth:(unsigned int)width andHeight:(unsigned int)height{self.originalCalls++;if([self.layer isKindOfClass:CAMetalLayer.class])((CAMetalLayer*)self.layer).drawableSize=CGSizeMake(width,height);}
@end
static BOOL rendererPending=YES;
static Class fixtureClass(NSString *name){if(rendererPending && [name isEqualToString:@"FIOSView"])return Nil;return NSClassFromString(name);}
static NSString *fixtureHome(void){return @"/dev/null";}
#define NSHomeDirectory fixtureHome
#define NSClassFromString fixtureClass
#import FRAME_SOURCE
#undef NSHomeDirectory
#undef NSClassFromString
static int failed;
static void check(BOOL yes,const char *name){printf("%s=%s\n",name,yes?"PASS":"FAIL");if(!yes)failed=1;}
int main(void){@autoreleasepool{
 [NSApplication sharedApplication];NSApp.activationPolicy=NSApplicationActivationPolicyAccessory;
 FIOSView *view=FIOSView.new;AspectMetal *layer=AspectMetal.layer;view.layer=layer;
 installDrawableAspectAdapter();
 check(originalRenderDimensions==NULL,"LATE_RENDERER_NOT_HOOKED_BEFORE_AVAILABLE");
 rendererPending=NO;configureWindows();
 check(originalRenderDimensions!=NULL,"LATE_RENDERER_HOOKED_ON_WINDOW_CONFIGURATION");
 layer.maximumDrawableCount=3;
 NSUInteger before=layer.queueWrites;
 BOOL sync=layer.displaySyncEnabled;
 [view UpdateRenderWidth:400 andHeight:900];
 check(layer.maximumDrawableCount==2 && layer.queueWrites==before+1,"METAL_DOUBLE_BUFFERING");
 check(layer.displaySyncEnabled==sync,"DISPLAY_SYNC_UNCHANGED");
 check(CGSizeEqualToSize(layer.drawableSize,CGSizeMake(400,900)) && view.originalCalls==1,"ORIGINAL_PORTRAIT_RENDER_RESOLUTION_PRESERVED");
 check([layer.contentsGravity isEqualToString:kCAGravityResizeAspect],"PORTRAIT_PRESENTATION_PRESERVES_ASPECT");
 check(CGColorEqualToColor(layer.backgroundColor,CGColorGetConstantColor(kCGColorBlack)),"LETTERBOX_BACKGROUND_BLACK");
 NSUInteger writes=layer.gravityWrites;
 for(int i=0;i<1000;i++)[view UpdateRenderWidth:400 andHeight:900];
 check(layer.gravityWrites==writes && view.originalCalls==1001,"UNCHANGED_PRESENTATION_NO_REPEATED_SETTERS");
 [view UpdateRenderWidth:1920 andHeight:1080];
 check(CGSizeEqualToSize(layer.drawableSize,CGSizeMake(1920,1080)) && [layer.contentsGravity isEqualToString:kCAGravityResizeAspect],"LANDSCAPE_RESOLUTION_ALSO_PRESERVED");
 check(layer.queueWrites==before+1,"NO_REPEATED_QUEUE_CHANGE");
 AspectMetal *replacement=AspectMetal.layer;replacement.maximumDrawableCount=2;
 NSUInteger initial=replacement.queueWrites;view.layer=replacement;
 [view UpdateRenderWidth:1920 andHeight:1080];
 check(replacement.maximumDrawableCount==2 && replacement.queueWrites==initial,"EXISTING_DOUBLE_BUFFER_UNTOUCHED");
 view.layer=CALayer.layer;[view UpdateRenderWidth:100 andHeight:200];check([view.layer.contentsGravity isEqualToString:kCAGravityResize],"NON_METAL_LAYERS_UNTOUCHED");
 printf("DRAWABLE_ASPECT=%s\n",failed?"FAIL":"PASS");return failed;
}}
