#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSString * const Playback=@"AVAudioSessionCategoryPlayback";
static NSString * const DefaultMode=@"AVAudioSessionModeDefault";
static BOOL isInputCategory(NSString *category) {
    return [category isEqualToString:@"AVAudioSessionCategoryPlayAndRecord"] ||
           [category isEqualToString:@"AVAudioSessionCategoryRecord"];
}
static void record(NSString *message) {
    NSLog(@"FNAUDIO %@",message);
    // Only app-local diagnostics: no account, authentication or microphone data.
    NSString *path=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/FnMacAudio.log"];
    NSData *data=[[message stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) [data writeToFile:path atomically:YES];
    else {
        NSFileHandle *file=[NSFileHandle fileHandleForWritingAtPath:path];
        @try { [file seekToEndOfFile]; [file writeData:data]; [file closeFile]; }
        @catch (NSException *exception) { /* Diagnostics never alter the method result. */ }
    }
}
static BOOL (*oldMode)(id,SEL,NSString *,NSError **);
static BOOL sessionMode(id self,SEL cmd,NSString *mode,NSError **error) {
    NSString *category=((id(*)(id,SEL))objc_msgSend)(self,sel_registerName("category"));
    BOOL voice=[mode isEqualToString:@"AVAudioSessionModeVoiceChat"] ||
               [mode isEqualToString:@"AVAudioSessionModeGameChat"] ||
               [mode isEqualToString:@"AVAudioSessionModeVideoChat"];
    return oldMode(self,cmd,[category isEqualToString:Playback]&&voice?DefaultMode:mode,error);
}
static NSString *describePorts(id ports) {
    if(![ports isKindOfClass:[NSArray class]])return @"( )";
    NSMutableArray *items=[NSMutableArray array];
    for(id port in (NSArray *)ports) {
        NSString *name=[port respondsToSelector:sel_registerName("portName")]?((id(*)(id,SEL))objc_msgSend)(port,sel_registerName("portName")):nil;
        NSString *type=[port respondsToSelector:sel_registerName("portType")]?((id(*)(id,SEL))objc_msgSend)(port,sel_registerName("portType")):nil;
        [items addObject:[NSString stringWithFormat:@"%@[%@]",name?:@"?",type?:@"?"]];
    }
    return [NSString stringWithFormat:@"(%@)",[items componentsJoinedByString:@", "]];
}
static NSUInteger currentInputCount(id session) {
    if(![session respondsToSelector:sel_registerName("currentRoute")])return 0;
    id route=((id(*)(id,SEL))objc_msgSend)(session,sel_registerName("currentRoute"));
    id inputs=[route respondsToSelector:sel_registerName("inputs")]?((id(*)(id,SEL))objc_msgSend)(route,sel_registerName("inputs")):nil;
    return [inputs isKindOfClass:[NSArray class]]?[(NSArray *)inputs count]:0;
}
static void recordInputDiagnostics(id session) {
    id route=[session respondsToSelector:sel_registerName("currentRoute")]?((id(*)(id,SEL))objc_msgSend)(session,sel_registerName("currentRoute")):nil;
    id inputs=[route respondsToSelector:sel_registerName("inputs")]?((id(*)(id,SEL))objc_msgSend)(route,sel_registerName("inputs")):nil;
    id outputs=[route respondsToSelector:sel_registerName("outputs")]?((id(*)(id,SEL))objc_msgSend)(route,sel_registerName("outputs")):nil;
    record([NSString stringWithFormat:@"MICDIAG route inputs=%@ outputs=%@",describePorts(inputs),describePorts(outputs)]);
    id available=[session respondsToSelector:sel_registerName("availableInputs")]?((id(*)(id,SEL))objc_msgSend)(session,sel_registerName("availableInputs")):nil;
    record([NSString stringWithFormat:@"MICDIAG availableInputs=%@",describePorts(available)]);
    NSString *inputAvailable=[session respondsToSelector:sel_registerName("isInputAvailable")]?
        [NSString stringWithFormat:@"%d",((BOOL(*)(id,SEL))objc_msgSend)(session,sel_registerName("isInputAvailable"))]:@"unsupported";
    id preferred=[session respondsToSelector:sel_registerName("preferredInput")]?((id(*)(id,SEL))objc_msgSend)(session,sel_registerName("preferredInput")):nil;
    NSString *permission=@"unsupported";
    if([session respondsToSelector:sel_registerName("recordPermission")]) {
        NSUInteger value=((NSUInteger(*)(id,SEL))objc_msgSend)(session,sel_registerName("recordPermission"));
        NSString *label=value==0x756e6474?@"undetermined":value==0x64656e79?@"denied":value==0x67726e74?@"granted":@"unknown";
        permission=[NSString stringWithFormat:@"%@(0x%lx)",label,(unsigned long)value];
    }
    record([NSString stringWithFormat:@"MICDIAG isInputAvailable=%@ preferredInput=%@ recordPermission=%@",
        inputAvailable,preferred?describePorts(@[preferred]):@"none",permission]);
}
static void observeRouteChanges(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:@"AVAudioSessionRouteChangeNotification" object:nil queue:nil usingBlock:^(NSNotification *note) {
            id reason=note.userInfo[@"AVAudioSessionRouteChangeReasonKey"];
            id session=((id(*)(id,SEL))objc_msgSend)(NSClassFromString(@"AVAudioSession"),sel_registerName("sharedInstance"));
            record([NSString stringWithFormat:@"MICDIAG routeChange reason=%@ inputs=%lu",reason?:@"?",(unsigned long)currentInputCount(session)]);
        }];
    });
}
static BOOL installed=NO;
static void installAdapter(void) {
    if(installed)return;
    Class cls=NSClassFromString(@"AVAudioSession");
    if(!cls)return;
#define HOOK(selector,replacement,storage) do { \
    Method method=class_getInstanceMethod(cls,sel_registerName(selector)); \
    if(method)storage=(__typeof__(storage))method_setImplementation(method,(IMP)replacement); \
} while(0)
    HOOK("setMode:error:",sessionMode,oldMode);
    installed=YES;
    observeRouteChanges();
    record(@"Session adapter installed. Input categories pass through unchanged.");
}
static void activatePlayback(void) {
    installAdapter();
    if(!installed)return;
    id session=((id(*)(id,SEL))objc_msgSend)(NSClassFromString(@"AVAudioSession"),sel_registerName("sharedInstance"));
    NSString *current=((id(*)(id,SEL))objc_msgSend)(session,sel_registerName("category"));
    if(isInputCategory(current)) {
        record([NSString stringWithFormat:@"Input category %@ kept; playback activation skipped.",current]);
        recordInputDiagnostics(session);
        return;
    }
    NSError *error=nil;
    SEL category=sel_registerName("setCategory:mode:options:error:");
    if([session respondsToSelector:category]) {
        BOOL ok=((BOOL(*)(id,SEL,id,id,NSUInteger,NSError **))objc_msgSend)(
            session,category,Playback,DefaultMode,0,&error);
        record([NSString stringWithFormat:@"Playback category result=%d error=%@",ok,error.localizedDescription?:@"none"]);
    }
    error=nil;
    SEL active=sel_registerName("setActive:error:");
    if([session respondsToSelector:active]) {
        BOOL ok=((BOOL(*)(id,SEL,BOOL,NSError **))objc_msgSend)(session,active,YES,&error);
        record([NSString stringWithFormat:@"Activate playback result=%d error=%@",ok,error.localizedDescription?:@"none"]);
    }
    SEL route=sel_registerName("currentRoute");
    if([session respondsToSelector:route])
        record([NSString stringWithFormat:@"Current route: %@",((id(*)(id,SEL))objc_msgSend)(session,route)]);
}
__attribute__((constructor)) static void loadAudioAdapter(void) {
    @autoreleasepool { installAdapter(); }
    dispatch_async(dispatch_get_main_queue(), ^{
        activatePlayback();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{ activatePlayback(); });
    });
}
