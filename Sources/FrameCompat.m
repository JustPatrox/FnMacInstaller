#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "PointerCompat.h"
#import "TitleBarCompat.h"
#include <stdatomic.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

// Temporary 1.6.1–1.6.4 profiles retain unconditional drawable refresh on window events.
// An unchanged window at a periodic chrome check is not a window event.
// Read once before the first UI callback; no per-frame environment lookups.
static BOOL legacyWindowRefresh;

// Catalyst can keep reporting a portrait interfaceOrientation even when its scene
// coordinate space is landscape. Correct that getter in this process only, so the
// existing Unreal resize path receives the orientation matching the actual scene.
static NSInteger (*originalOrientation)(id,SEL);
static NSInteger sceneOrientation(id scene, SEL cmd) {
    NSInteger orientation=originalOrientation(scene,cmd);
    SEL coordinate=sel_registerName("coordinateSpace");
    if([scene respondsToSelector:coordinate]) {
        id space=((id(*)(id,SEL))objc_msgSend)(scene,coordinate);
        if([space respondsToSelector:sel_registerName("bounds")]) {
            CGRect bounds=((CGRect(*)(id,SEL))objc_msgSend)(space,sel_registerName("bounds"));
            if(bounds.size.width>bounds.size.height && bounds.size.height>0 && orientation!=3 && orientation!=4) return 3;
            if(bounds.size.height>bounds.size.width && bounds.size.width>0 && orientation!=1 && orientation!=2) return 1;
        }
    }
    return orientation;
}
static void installOrientationAdapter(void) {
    if(originalOrientation)return;
    Class cls=NSClassFromString(@"UIWindowScene");
    SEL selector=sel_registerName("interfaceOrientation");
    Method method=class_getInstanceMethod(cls,selector);
    if(!method || method_getNumberOfArguments(method)!=2)return;
    char type[16]={0};method_getReturnType(method,type,sizeof(type));
    if(type[0]!='q' && type[0]!='Q')return;
    originalOrientation=(NSInteger(*)(id,SEL))method_getImplementation(method);
    if(!class_addMethod(cls,selector,(IMP)sceneOrientation,method_getTypeEncoding(method)))
        method_setImplementation(method,(IMP)sceneOrientation);
}
// Diagnostic I/O never runs on the game's main/render thread. Bound both the
// queued work and file size, and reject links/special files before writing.
static atomic_uint displayReports;
static dispatch_queue_t displayQueue;
static void displayLog(NSString *message) {
    if (atomic_fetch_add_explicit(&displayReports,1,memory_order_relaxed)>=64) return;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        displayQueue=dispatch_queue_create("local.fnmacinstaller.frame-diagnostics",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_UTILITY,0));
    });
    NSString *line=[message copy];
    dispatch_async(displayQueue,^{ @autoreleasepool {
        NSLog(@"FNDISPLAY %@",line);
        NSString *path=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/FnMacDisplay.log"];
        NSData *data=[[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        int fd=open(path.fileSystemRepresentation,O_WRONLY|O_CREAT|O_APPEND|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK,0600);
        if(fd<0)return;
        struct stat info;
        if(fstat(fd,&info)!=0 || !S_ISREG(info.st_mode) || info.st_size<0 ||
           (uint64_t)info.st_size+data.length>65536) {close(fd);return;}
        NSFileHandle *file=[[NSFileHandle alloc]initWithFileDescriptor:fd closeOnDealloc:YES];
        @try {[file writeData:data];} @catch(NSException *e){}
        @try {[file closeFile];} @catch(NSException *e){}
    }});
}
// Cache only successful layout requests for this particular view/layer. This
// does not set a resolution, render scale, frame limit or graphics preference.
@interface FnMacDrawableState:NSObject
@property CGSize size;
@property CGFloat scale;
@property(nonatomic,weak)id layer;
@end
@implementation FnMacDrawableState
@end
static char DrawableStateKey;
static const void *WindowConfigured = &WindowConfigured;
static const void *WindowTitleBarLogged = &WindowTitleBarLogged;

static void requestLandscape(void) {
    Class appClass=NSClassFromString(@"UIApplication");
    if (!appClass) return;
    id app=((id(*)(id,SEL))objc_msgSend)(appClass,sel_registerName("sharedApplication"));
    SEL connected=sel_registerName("connectedScenes");
    if (![app respondsToSelector:connected]) return;
    NSSet *scenes=((id(*)(id,SEL))objc_msgSend)(app,connected);
    Class preferencesClass=NSClassFromString(@"UIWindowSceneGeometryPreferencesIOS");
    if (!preferencesClass) return;
    for (id scene in scenes) {
        SEL initializer=sel_registerName("initWithInterfaceOrientations:");
        id prefs=[preferencesClass alloc];
        if (![prefs respondsToSelector:initializer]) continue;
        prefs=((id(*)(id,SEL,NSUInteger))objc_msgSend)(prefs,initializer,(1UL<<3)|(1UL<<4));
        SEL request=sel_registerName("requestGeometryUpdateWithPreferences:errorHandler:");
        if ([scene respondsToSelector:request]) {
            void (^handler)(NSError *)=^(NSError *error) {
                NSLog(@"FNDISPLAY geometry: %@",error.localizedDescription);
            };
            ((void(*)(id,SEL,id,id))objc_msgSend)(scene,request,prefs,handler);
        }
    }
}
// The retargeted iOS renderer does not always rebuild its drawable on a Catalyst resize.
// Ask the game's existing forced-layout entry point to refresh the framebuffer; never
// simulate background/foreground, hide a window, or change authentication/lifecycle state.
static void refreshRenderView(id view, NSUInteger depth, BOOL forceRefresh) {
    if (depth > 24) return;
    Class renderClass=NSClassFromString(@"FIOSView");
    SEL force=sel_registerName("forceLayoutSubviews");
    if(renderClass && [view isKindOfClass:renderClass] && [view respondsToSelector:force]) {
        Method method=class_getInstanceMethod([view class],force);
        char result[16]={0};method_getReturnType(method,result,sizeof(result));
        if(method_getNumberOfArguments(method)==2 && result[0]=='v') {
            CGRect bounds=((CGRect(*)(id,SEL))objc_msgSend)(view,sel_registerName("bounds"));
            id layer=((id(*)(id,SEL))objc_msgSend)(view,sel_registerName("layer"));
            SEL scaleSelector=sel_registerName("contentsScale"),drawableSelector=sel_registerName("drawableSize");
            CGFloat scale=[layer respondsToSelector:scaleSelector] ? ((CGFloat(*)(id,SEL))objc_msgSend)(layer,scaleSelector) : 1;
            if(!isfinite(scale) || scale<=0)scale=1;
            BOOL invalid=NO;
            if([layer respondsToSelector:drawableSelector]) {
                CGSize drawable=((CGSize(*)(id,SEL))objc_msgSend)(layer,drawableSelector);
                invalid=!isfinite(drawable.width) || !isfinite(drawable.height) || drawable.width<=0 || drawable.height<=0;
            }
            FnMacDrawableState *previous=objc_getAssociatedObject(view,&DrawableStateKey);
            BOOL changed=!previous || previous.layer!=layer || !CGSizeEqualToSize(previous.size,bounds.size) || previous.scale!=scale;
            if(legacyWindowRefresh || forceRefresh || changed || invalid) {
                ((void(*)(id,SEL))objc_msgSend)(view,sel_registerName("setNeedsLayout"));
                ((void(*)(id,SEL))objc_msgSend)(view,sel_registerName("layoutIfNeeded"));
                ((void(*)(id,SEL))objc_msgSend)(view,force);
                bounds=((CGRect(*)(id,SEL))objc_msgSend)(view,sel_registerName("bounds"));
                FnMacDrawableState *state=FnMacDrawableState.new;
                state.size=bounds.size;state.scale=scale;state.layer=layer;
                objc_setAssociatedObject(view,&DrawableStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CGSize drawable=CGSizeZero;
                if([layer respondsToSelector:drawableSelector])drawable=((CGSize(*)(id,SEL))objc_msgSend)(layer,drawableSelector);
                displayLog([NSString stringWithFormat:@"resize refreshed: view %.0fx%.0f drawable %.0fx%.0f",bounds.size.width,bounds.size.height,drawable.width,drawable.height]);
            }
        }
    }
    SEL children=sel_registerName("subviews");
    if([view respondsToSelector:children])for(id child in ((id(*)(id,SEL))objc_msgSend)(view,children))refreshRenderView(child,depth+1,forceRefresh);
}
static void refreshSceneDrawables(BOOL forceRefresh) {
    installOrientationAdapter();
    Class cls = NSClassFromString(@"UIApplication");
    if (!cls) return;
    id app=((id(*)(id,SEL))objc_msgSend)(cls,sel_registerName("sharedApplication"));
    SEL connected=sel_registerName("connectedScenes");
    if(![app respondsToSelector:connected])return;
    for(id scene in ((id(*)(id,SEL))objc_msgSend)(app,connected)) {
        SEL windows=sel_registerName("windows");
        if([scene respondsToSelector:windows])for(id window in ((id(*)(id,SEL))objc_msgSend)(scene,windows)) refreshRenderView(window,0,forceRefresh);
    }
}
static NSUInteger resizeGeneration = 0;
static BOOL pendingDrawableForce;
static void scheduleDrawableRefresh(BOOL forceRefresh) {
    pendingDrawableForce=pendingDrawableForce || forceRefresh;
    NSUInteger generation=++resizeGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(generation==resizeGeneration) {
            BOOL force=pendingDrawableForce;pendingDrawableForce=NO;
            refreshSceneDrawables(force);
        }
    });
}
static void configureApplicationMenu(void) {
    NSMenuItem *applicationItem=NSApp.mainMenu.itemArray.firstObject;
    if(!applicationItem)return;
    if(![applicationItem.title isEqualToString:@"Fortnite"])applicationItem.title=@"Fortnite";
    for(NSMenuItem *item in applicationItem.submenu.itemArray) {
        NSString *title=item.title;
        title=[title stringByReplacingOccurrencesOfString:@"FortniteClient-IOS-Shipping" withString:@"Fortnite"];
        if([title isEqualToString:@"Game"])title=@"Fortnite";
        if(![item.title isEqualToString:title])item.title=title;
    }
}
static BOOL titleBarVisible(NSString **source) {
    static BOOL visible = YES;
    static NSString *origin = @"default";
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *env = NSProcessInfo.processInfo.environment[@"FNMAC_SHOW_TITLEBAR"];
        if ([env isEqualToString:@"1"] || [env isEqualToString:@"0"]) {
            visible = [env isEqualToString:@"1"];
            origin = @"env";
            return;
        }
        CFPropertyListRef saved = CFPreferencesCopyAppValue(CFSTR("ShowFortniteTitleBar"), CFSTR("local.fnmacinstaller.options"));
        if (saved && CFGetTypeID(saved) == CFBooleanGetTypeID()) {
            visible = CFBooleanGetValue((CFBooleanRef)saved);
            origin = @"options";
        } else if (getenv("FNMAC_TITLEBAR_POLICY")) {
            origin = @"policy";
        }
        if (saved) CFRelease(saved);
    });
    if (source) *source = origin;
    return visible;
}

static BOOL focusInterrupted;
static id focusActivity;
static const void *FocusStateKey=&FocusStateKey;
static BOOL keepFullscreenRunning(void) {
    NSString *override=NSProcessInfo.processInfo.environment[@"FNMAC_KEEP_RUNNING_UNFOCUSED"];
    if([override isEqualToString:@"0"])return NO;
    if(![override isEqualToString:@"1"]) {
        CFPropertyListRef saved=CFPreferencesCopyAppValue(CFSTR("KeepRunningWhenUnfocused"),CFSTR("local.fnmacinstaller.options"));
        BOOL enabled=!saved || CFGetTypeID(saved)!=CFBooleanGetTypeID() || CFBooleanGetValue((CFBooleanRef)saved);
        if(saved)CFRelease(saved);
        if(!enabled)return NO;
    }
    if(focusInterrupted || NSApp.hidden)return NO;
    for(NSWindow *window in NSApp.windows) {
        if(![window isKindOfClass:NSPanel.class] && !window.miniaturized &&
           (window.styleMask & NSWindowStyleMaskFullScreen) &&
           window.contentView.bounds.size.width>=300 && window.contentView.bounds.size.height>=250)return YES;
    }
    return NO;
}
static void updateFocusActivity(void) {
    BOOL needed=!NSApp.active && keepFullscreenRunning();
    if(needed && !focusActivity)focusActivity=[NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"Keep Fortnite running while switching fullscreen apps"];
    if(!needed && focusActivity) {[NSProcessInfo.processInfo endActivity:focusActivity];focusActivity=nil;}
}
static void installFocusDelegate(id delegate,BOOL scene) {
    if(!delegate)return;
    static NSMutableSet<NSString *> *installed;
    if(!installed)installed=NSMutableSet.new;
    NSArray<NSString *> *names=scene ? @[@"sceneWillResignActive:",@"sceneDidEnterBackground:",@"sceneWillEnterForeground:",@"sceneDidBecomeActive:"] :
        @[@"applicationWillResignActive:",@"applicationDidEnterBackground:",@"applicationWillEnterForeground:",@"applicationDidBecomeActive:"];
    Class cls=object_getClass(delegate);
    for(NSUInteger i=0;i<names.count;i++) {
        SEL selector=NSSelectorFromString(names[i]);
        Method method=class_getInstanceMethod(cls,selector);
        if(!method || method_getNumberOfArguments(method)!=3)continue;
        char result[16]={0},argument[16]={0};method_getReturnType(method,result,sizeof(result));method_getArgumentType(method,2,argument,sizeof(argument));
        if(result[0]!='v' || argument[0]!='@')continue;
        NSString *identity=[NSString stringWithFormat:@"%p/%@",cls,names[i]];
        if([installed containsObject:identity])continue;
        IMP original=method_getImplementation(method);
        NSUInteger bit=(scene?4:1)*(i==0 || i==3 ? 1:2);
        BOOL leaving=i<2;
        IMP replacement=imp_implementationWithBlock(^(id object,id appOrScene) {
            NSMutableSet<NSNumber *> *state=objc_getAssociatedObject(object,FocusStateKey);
            if(!state) {state=NSMutableSet.new;objc_setAssociatedObject(object,FocusStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
            if(leaving && keepFullscreenRunning()) {
                [state addObject:@(bit)];updateFocusActivity();return;
            }
            if(!leaving && [state containsObject:@(bit)]) {
                [state removeObject:@(bit)];updateFocusActivity();return;
            }
            if(leaving) {
                [state removeObject:@(bit)];
                if(i==1)[state removeObject:@(scene?4:1)];
            }
            ((void(*)(id,SEL,id))original)(object,selector,appOrScene);
        });
        if(!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method)))method_setImplementation(method,replacement);
        [installed addObject:identity];
    }
}
static void installFocusCompatibility(void) {
    Class cls=NSClassFromString(@"UIApplication");
    SEL shared=sel_registerName("sharedApplication"),delegate=sel_registerName("delegate"),connected=sel_registerName("connectedScenes");
    if(!cls || ![cls respondsToSelector:shared])return;
    id app=((id(*)(id,SEL))objc_msgSend)(cls,shared);
    if([app respondsToSelector:delegate])installFocusDelegate(((id(*)(id,SEL))objc_msgSend)(app,delegate),NO);
    if([app respondsToSelector:connected])for(id scene in ((id(*)(id,SEL))objc_msgSend)(app,connected))
        if([scene respondsToSelector:delegate])installFocusDelegate(((id(*)(id,SEL))objc_msgSend)(scene,delegate),YES);
    updateFocusActivity();
}

static void configureWindows(void) {
    installFocusCompatibility();
    configureApplicationMenu();
    for (NSWindow *window in [NSApplication sharedApplication].windows) {
        if ([window isKindOfClass:NSPanel.class] || !window.isVisible || window.contentView==nil) continue;
        if (window.contentView.bounds.size.width<300 || window.contentView.bounds.size.height<250) continue;
        NSString *titleBarSource = nil;
        BOOL titleBar = titleBarVisible(&titleBarSource);
        BOOL chromeChanged = FnMacConfigureTitleBar(window,titleBar);
        if (chromeChanged || !objc_getAssociatedObject(window,WindowTitleBarLogged)) {
            objc_setAssociatedObject(window,WindowTitleBarLogged,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            id borderless = [NSUserDefaults.standardUserDefaults objectForKey:@"fnmactweak.borderlessWindowEnabled"];
            displayLog([NSString stringWithFormat:@"titlebar=%@ style=%lu closeHidden=%d miniHidden=%d zoomHidden=%d source=%@ borderless=%@ fullscreen=%d",
                titleBar?@"on":@"off",(unsigned long)window.styleMask,
                [window standardWindowButton:NSWindowCloseButton].hidden,
                [window standardWindowButton:NSWindowMiniaturizeButton].hidden,
                [window standardWindowButton:NSWindowZoomButton].hidden,
                titleBarSource, borderless ? ([borderless boolValue] ? @"YES" : @"NO") : @"unset",
                (window.styleMask & NSWindowStyleMaskFullScreen) != 0]);
        }
        // Older profiles still force layout on real resize/backing events. The
        // periodic chrome poll itself must never reconstruct an unchanged surface.
        if (chromeChanged) scheduleDrawableRefresh(NO);
        // Resize increments and aspect ratios are mutually exclusive in AppKit.
        // Clear both frame/content ratio constraints without replacing the delegate.
        // Preserve the scene delegate and all functional window style flags.
        if(!NSEqualSizes(window.resizeIncrements, NSMakeSize(1,1)) || window.aspectRatio.width>0)
            window.resizeIncrements=NSMakeSize(1,1);
        if(!NSEqualSizes(window.contentResizeIncrements, NSMakeSize(1,1)) || window.contentAspectRatio.width>0)
            window.contentResizeIncrements=NSMakeSize(1,1);
        if(objc_getAssociatedObject(window,WindowConfigured))continue;
        objc_setAssociatedObject(window,WindowConfigured,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSRect screen=(window.screen ?: NSScreen.mainScreen).visibleFrame;
        CGFloat width=MIN(1280.0,screen.size.width-60.0);
        CGFloat height=MIN(800.0,screen.size.height-80.0);
        window.contentMinSize=NSMakeSize(480,320);
        window.resizeIncrements=NSMakeSize(1,1);
        window.contentResizeIncrements=NSMakeSize(1,1);
        // A valid smaller landscape window may already reflect the player's
        // chosen size. Avoid expanding its drawable merely because it appeared.
        NSSize size=window.contentView.bounds.size;
        BOOL keep=size.width>size.height && size.width>=480 && size.height>=320 &&
                  size.width<=width && size.height<=height;
        if(!keep) [window setContentSize:NSMakeSize(width,height)];
        if(!keep || !NSIntersectsRect(screen,window.frame)) [window center];
        NSLog(@"FNDISPLAY content %.0fx%.0f; scale %.2f",window.contentView.bounds.size.width,
              window.contentView.bounds.size.height,window.backingScaleFactor);
        requestLandscape();
        scheduleDrawableRefresh(NO);
    }
}
__attribute__((constructor)) static void loadFrameAdapter(void) {
    const char *policy=getenv("FNMAC_WINDOW_REFRESH_POLICY");
    legacyWindowRefresh=policy && (!strcmp(policy,"1.6.1") || !strcmp(policy,"1.6.2") || !strcmp(policy,"1.6.3") || !strcmp(policy,"1.6.4"));
    @autoreleasepool {
        NSProcessInfo.processInfo.processName = @"Fortnite";
        [NSUserDefaults.standardUserDefaults registerDefaults:@{@"fnmactweak.borderlessWindowEnabled": @NO}];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        installOrientationAdapter();
        for(NSNotificationName name in @[NSApplicationDidBecomeActiveNotification,NSApplicationDidResignActiveNotification,NSApplicationDidHideNotification,NSApplicationDidUnhideNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){updateFocusActivity();}];
        }
        NSNotificationCenter *workspace=NSWorkspace.sharedWorkspace.notificationCenter;
        for(NSNotificationName name in @[NSWorkspaceWillSleepNotification,NSWorkspaceSessionDidResignActiveNotification]) {
            [workspace addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){focusInterrupted=YES;updateFocusActivity();}];
        }
        for(NSNotificationName name in @[NSWorkspaceDidWakeNotification,NSWorkspaceSessionDidBecomeActiveNotification]) {
            [workspace addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){focusInterrupted=NO;updateFocusActivity();}];
        }
        for(NSNotificationName name in @[NSWindowDidResizeNotification, NSWindowDidEndLiveResizeNotification,
                NSWindowDidChangeBackingPropertiesNotification, NSWindowDidEnterFullScreenNotification,
                NSWindowDidExitFullScreenNotification]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
                    NSWindow *window=notification.object;
                    if([window isKindOfClass:NSWindow.class] && ![window isKindOfClass:NSPanel.class] && window.isVisible) {
                        // A real backing/fullscreen/final-live-resize transition may
                        // require a refresh even if UIKit reports the old geometry.
                        BOOL force=![notification.name isEqualToString:NSWindowDidResizeNotification];
                        scheduleDrawableRefresh(force);
                    }
                }];
        }
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
            configureWindows();
        }];
        // Keep the unverified mouse experiment opt-in, not part of this public fix.
        if ([NSProcessInfo.processInfo.environment[@"FNMAC_EXPERIMENTAL_POINTER_LOCK"] isEqualToString:@"1"]) {
            [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
                FnMacUpdatePointerLock();
            }];
        }
    });
}
