#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "PointerCompat.h"
#import "TitleBarCompat.h"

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
static void displayLog(NSString *message) {
    NSLog(@"FNDISPLAY %@",message);
    NSString *path=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/FnMacDisplay.log"];
    NSData *data=[[message stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    if(![[NSFileManager defaultManager] fileExistsAtPath:path]) [data writeToFile:path atomically:YES];
    else { NSFileHandle *file=[NSFileHandle fileHandleForWritingAtPath:path];
        @try{[file seekToEndOfFile];[file writeData:data];[file closeFile];}@catch(NSException *e){} }
}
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
static void refreshRenderView(id view, NSUInteger depth) {
    if (depth > 24) return;
    Class renderClass = NSClassFromString(@"FIOSView");
    SEL force = sel_registerName("forceLayoutSubviews");
    if (renderClass && [view isKindOfClass:renderClass] && [view respondsToSelector:force]) {
        Method method = class_getInstanceMethod([view class], force);
        char result[16] = {0};
        method_getReturnType(method, result, sizeof(result));
        if (method_getNumberOfArguments(method) == 2 && result[0] == 'v') {
            ((void(*)(id,SEL))objc_msgSend)(view,sel_registerName("setNeedsLayout"));
            ((void(*)(id,SEL))objc_msgSend)(view,sel_registerName("layoutIfNeeded"));
            ((void(*)(id,SEL))objc_msgSend)(view,force);
            CGRect bounds=((CGRect(*)(id,SEL))objc_msgSend)(view,sel_registerName("bounds"));
            id layer=((id(*)(id,SEL))objc_msgSend)(view,sel_registerName("layer"));
            CGSize drawable=CGSizeZero;
            if([layer respondsToSelector:sel_registerName("drawableSize")])
                drawable=((CGSize(*)(id,SEL))objc_msgSend)(layer,sel_registerName("drawableSize"));
            displayLog([NSString stringWithFormat:@"resize queued: view %.0fx%.0f previous drawable %.0fx%.0f",bounds.size.width,bounds.size.height,drawable.width,drawable.height]);
            __weak id weakView=view;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                id current=weakView;if(!current)return;
                CGRect b=((CGRect(*)(id,SEL))objc_msgSend)(current,sel_registerName("bounds"));
                id l=((id(*)(id,SEL))objc_msgSend)(current,sel_registerName("layer"));
                if([l respondsToSelector:sel_registerName("drawableSize")]) {
                    CGSize d=((CGSize(*)(id,SEL))objc_msgSend)(l,sel_registerName("drawableSize"));
                    displayLog([NSString stringWithFormat:@"resize settled: view %.0fx%.0f drawable %.0fx%.0f",b.size.width,b.size.height,d.width,d.height]);
                }
            });
        }
    }
    SEL children = sel_registerName("subviews");
    if ([view respondsToSelector:children]) for(id child in ((id(*)(id,SEL))objc_msgSend)(view,children)) refreshRenderView(child,depth+1);
}
static void refreshSceneDrawables(void) {
    installOrientationAdapter();
    Class cls = NSClassFromString(@"UIApplication");
    if (!cls) return;
    id app=((id(*)(id,SEL))objc_msgSend)(cls,sel_registerName("sharedApplication"));
    SEL connected=sel_registerName("connectedScenes");
    if(![app respondsToSelector:connected])return;
    for(id scene in ((id(*)(id,SEL))objc_msgSend)(app,connected)) {
        SEL windows=sel_registerName("windows");
        if([scene respondsToSelector:windows])for(id window in ((id(*)(id,SEL))objc_msgSend)(scene,windows)) refreshRenderView(window,0);
    }
}
static NSUInteger resizeGeneration = 0;
static void scheduleDrawableRefresh(void) {
    NSUInteger generation=++resizeGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(generation==resizeGeneration) refreshSceneDrawables();
    });
}
static void configureApplicationMenu(void) {
    NSMenuItem *applicationItem=NSApp.mainMenu.itemArray.firstObject;
    if(!applicationItem)return;
    applicationItem.title=@"Fortnite";
    for(NSMenuItem *item in applicationItem.submenu.itemArray) {
        NSString *title=item.title;
        title=[title stringByReplacingOccurrencesOfString:@"FortniteClient-IOS-Shipping" withString:@"Fortnite"];
        if([title isEqualToString:@"Game"])title=@"Fortnite";
        item.title=title;
    }
}
static void configureWindows(void) {
    configureApplicationMenu();
    for (NSWindow *window in [NSApplication sharedApplication].windows) {
        if ([window isKindOfClass:NSPanel.class] || !window.isVisible || window.contentView==nil) continue;
        if (window.contentView.bounds.size.width<300 || window.contentView.bounds.size.height<250) continue;
        BOOL titleBar = [NSProcessInfo.processInfo.environment[@"FNMAC_SHOW_TITLEBAR"] isEqualToString:@"1"];
        BOOL chromeChanged = FnMacConfigureTitleBar(window,titleBar);
        if (chromeChanged || !objc_getAssociatedObject(window,WindowTitleBarLogged)) {
            objc_setAssociatedObject(window,WindowTitleBarLogged,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            displayLog([NSString stringWithFormat:@"titlebar=%@ style=%lu closeHidden=%d miniHidden=%d zoomHidden=%d",
                titleBar?@"on":@"off",(unsigned long)window.styleMask,
                [window standardWindowButton:NSWindowCloseButton].hidden,
                [window standardWindowButton:NSWindowMiniaturizeButton].hidden,
                [window standardWindowButton:NSWindowZoomButton].hidden]);
        }
        if (chromeChanged) scheduleDrawableRefresh();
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
        [window setContentSize:NSMakeSize(width,height)];
        [window center];
        NSLog(@"FNDISPLAY content %.0fx%.0f; scale %.2f",window.contentView.bounds.size.width,
              window.contentView.bounds.size.height,window.backingScaleFactor);
        requestLandscape();
        scheduleDrawableRefresh();
    }
}
__attribute__((constructor)) static void loadFrameAdapter(void) {
    @autoreleasepool { NSProcessInfo.processInfo.processName = @"Fortnite"; }
    dispatch_async(dispatch_get_main_queue(), ^{
        installOrientationAdapter();
        for(NSNotificationName name in @[NSWindowDidResizeNotification, NSWindowDidEndLiveResizeNotification,
                NSWindowDidChangeBackingPropertiesNotification, NSWindowDidEnterFullScreenNotification,
                NSWindowDidExitFullScreenNotification]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
                    NSWindow *window=notification.object;
                    if([window isKindOfClass:NSWindow.class] && ![window isKindOfClass:NSPanel.class] && window.isVisible)
                        scheduleDrawableRefresh();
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
