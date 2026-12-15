#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <unistd.h>
static NSString *fixtureHome;
static NSString *fixtureLog;
static atomic_uint mainWrites,otherWrites;
static struct stat logIdentity;
static void (*originalWrite)(id,SEL,NSData*);
static void measuredWrite(id self,SEL cmd,NSData *data) {
 struct stat s;
 if(fstat([self fileDescriptor],&s)==0 && s.st_ino==logIdentity.st_ino && s.st_dev==logIdentity.st_dev) {
  if(NSThread.isMainThread)atomic_fetch_add(&mainWrites,1);else atomic_fetch_add(&otherWrites,1);
  usleep(2000); // deterministic fixture for a slow diagnostic destination
 }
 originalWrite(self,cmd,data);
}
static NSString *testHome(void){return fixtureHome;}
#define NSHomeDirectory testHome
#import "../Sources/FrameCompat.m"
#undef NSHomeDirectory
@interface PerfLayer:NSObject
@property CGSize drawableSize;
@property CGFloat contentsScale;
@end
@implementation PerfLayer
@end
@interface FIOSView:NSObject
@property CGRect frameBounds;
@property(strong)PerfLayer *layer;
@property NSUInteger rebuilds;
-(CGRect)bounds;
-(void)forceLayoutSubviews;
-(void)setNeedsLayout;
-(void)layoutIfNeeded;
-(NSArray*)subviews;
@end
@implementation FIOSView
-(CGRect)bounds{return self.frameBounds;}
-(void)forceLayoutSubviews{self.rebuilds++;CGSize s=self.frameBounds.size;self.layer.drawableSize=CGSizeMake(ceil(s.width*self.layer.contentsScale/4)*4,ceil(s.height*self.layer.contentsScale/4)*4);}
-(void)setNeedsLayout{}
-(void)layoutIfNeeded{}
-(NSArray*)subviews{return @[];}
@end
static void refresh(FIOSView *v) {
#ifdef FRAME_PERFORMANCE_FIX
 refreshRenderView(v,0,NO);
#else
 refreshRenderView(v,0);
#endif
}
static int failed;
static void check(BOOL value,const char *name){printf("%s=%s\n",name,value?"PASS":"FAIL");if(!value)failed=1;}
int main(void){@autoreleasepool{
 NSString *key=@"fnkbm.gfx3.queue";
 NSString *domain=[@"local.fnmac.test." stringByAppendingString:NSUUID.UUID.UUIDString];
 NSUserDefaults *prefs=[[NSUserDefaults alloc] initWithSuiteName:domain];
 check([prefs boolForKey:key],"LOW_LATENCY_DEFAULT_ON");
 check(![prefs persistentDomainForName:domain][key],"DEFAULT_NOT_WRITTEN_TO_DISK");
 [prefs setBool:NO forKey:key];
 check(![[[NSUserDefaults alloc] initWithSuiteName:domain] boolForKey:key],"LOW_LATENCY_SAVED_OFF");
 [prefs setBool:YES forKey:key];
 check([prefs boolForKey:key],"LOW_LATENCY_SAVED_ON");
 [prefs removePersistentDomainForName:domain];
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 fixtureHome=[NSTemporaryDirectory() stringByAppendingPathComponent:[@"FnMacPerf-" stringByAppendingString:NSUUID.UUID.UUIDString]];
 [NSFileManager.defaultManager createDirectoryAtPath:[fixtureHome stringByAppendingPathComponent:@"Documents"] withIntermediateDirectories:YES attributes:nil error:nil];
 fixtureLog=[fixtureHome stringByAppendingPathComponent:@"Documents/FnMacDisplay.log"];
 [NSData.data writeToFile:fixtureLog atomically:YES];stat(fixtureLog.fileSystemRepresentation,&logIdentity);
 NSFileHandle *example=[NSFileHandle fileHandleForWritingAtPath:fixtureLog];
 Method m=class_getInstanceMethod(object_getClass(example),@selector(writeData:));[example closeFile];originalWrite=(void*)method_setImplementation(m,(IMP)measuredWrite);
 FIOSView *v=FIOSView.new;v.frameBounds=CGRectMake(0,0,1000,700);v.layer=PerfLayer.new;v.layer.contentsScale=1;v.layer.drawableSize=CGSizeMake(1000,700);
 refresh(v);for(int i=0;i<10;i++)refresh(v);
 printf("STABLE_GEOMETRY_REBUILDS=%lu\n",(unsigned long)v.rebuilds);
 printf("REFRESH_POLICY=%s\n",legacyWindowRefresh?getenv("FNMAC_WINDOW_REFRESH_POLICY"):"current");
 if(legacyWindowRefresh)check(v.rebuilds==11,"LEGACY_UNCONDITIONAL_REFRESH");
 else check(v.rebuilds==1,"UNCHANGED_GEOMETRY_NO_REBUILD");
 NSUInteger before=v.rebuilds;v.frameBounds=CGRectMake(0,0,720,900);refresh(v);check(v.rebuilds==before+1,"REAL_RESIZE_STILL_REBUILDS");
 before=v.rebuilds;v.layer.contentsScale=2;refresh(v);check(v.rebuilds==before+1,"SCALE_CHANGE_STILL_REBUILDS");
 before=v.rebuilds;v.layer=PerfLayer.new;v.layer.contentsScale=2;v.layer.drawableSize=CGSizeMake(1440,1800);refresh(v);check(v.rebuilds==before+1,"LAYER_REPLACEMENT_STILL_REBUILDS");
 before=v.rebuilds;v.layer.drawableSize=CGSizeZero;refresh(v);check(v.rebuilds==before+1,"INVALID_DRAWABLE_STILL_REBUILDS");
#ifdef FRAME_PERFORMANCE_FIX
 before=v.rebuilds;refreshRenderView(v,0,YES);check(v.rebuilds==before+1,"EXPLICIT_REFRESH_PRESERVED");
#endif
 atomic_store(&mainWrites,0);atomic_store(&otherWrites,0);
 CFAbsoluteTime start=CFAbsoluteTimeGetCurrent();
 for(int i=0;i<30;i++)displayLog(@"bounded performance fixture");
 double elapsed=CFAbsoluteTimeGetCurrent()-start;
 for(int i=0;i<2000 && atomic_load(&mainWrites)+atomic_load(&otherWrites)<30;i++)usleep(1000);
 printf("MAIN_THREAD_LOG_WRITES=%u\n",atomic_load(&mainWrites));
 printf("LOG_CALLER_MILLISECONDS=%.3f\n",elapsed*1000);
 check(atomic_load(&mainWrites)==0 && atomic_load(&otherWrites)>=30,"DIAGNOSTICS_OFF_RENDER_THREAD");
#ifdef FRAME_PERFORMANCE_FIX
 dispatch_sync(displayQueue,^{});
 NSString *target=[fixtureHome stringByAppendingPathComponent:@"sentinel"];
 NSData *sentinel=[@"unchanged" dataUsingEncoding:NSUTF8StringEncoding];
 [sentinel writeToFile:target atomically:YES];
 [NSFileManager.defaultManager removeItemAtPath:fixtureLog error:nil];
 [NSFileManager.defaultManager createSymbolicLinkAtPath:fixtureLog withDestinationPath:target error:nil];
 displayLog(@"must not follow symlink");dispatch_sync(displayQueue,^{});
 check([[NSData dataWithContentsOfFile:target]isEqual:sentinel],"DIAGNOSTIC_SYMLINK_UNTOUCHED");
 [NSFileManager.defaultManager removeItemAtPath:fixtureLog error:nil];
 [[NSMutableData dataWithLength:65536]writeToFile:fixtureLog atomically:YES];
 displayLog(@"must not grow a full diagnostic file");dispatch_sync(displayQueue,^{});
 check([NSData dataWithContentsOfFile:fixtureLog].length==65536,"DIAGNOSTIC_FILE_SIZE_BOUNDED");
 [NSData.data writeToFile:fixtureLog atomically:YES];
 for(int i=0;i<1000;i++)displayLog(@"bounded work queue");dispatch_sync(displayQueue,^{});
 NSData *logged=[NSData dataWithContentsOfFile:fixtureLog];NSUInteger lines=0;
 for(NSUInteger i=0;i<logged.length;i++)if(((const char*)logged.bytes)[i]=='\n')lines++;
 check(lines<=64,"DIAGNOSTIC_QUEUE_WORK_BOUNDED");
#endif
 method_setImplementation(m,(IMP)originalWrite);
 [NSFileManager.defaultManager removeItemAtPath:fixtureHome error:nil];
 printf("PERFORMANCE_GUARDS=%s\n",failed?"FAIL":"PASS");return failed;
}}
