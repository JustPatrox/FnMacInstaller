#import <Foundation/Foundation.h>
#import "../Sources/PointerCompat.h"
#include <dlfcn.h>
static void expect(bool value,const char *name) {
    if(!value){fprintf(stderr,"%s=FAIL\n",name);exit(1);}
    printf("%s=PASS\n",name);
}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc==3) {
        void *module=dlopen(argv[1],RTLD_NOW|RTLD_LOCAL);
        expect(module!=NULL,"LOCAL_PROVIDER_LOADED");
        expect(dlsym(RTLD_DEFAULT,"isMouseLocked")==NULL,"PROCESS_DEFAULT_DOES_NOT_SEE_LOCAL_PROVIDER");
        void *existing=dlopen(argv[1],RTLD_LAZY|RTLD_NOLOAD);
        expect(existing!=NULL,"EXISTING_LOCAL_PROVIDER_RESOLVED_WITH_NOLOAD");
        volatile uint8_t *flag=FnMacPointerFlagFromModule(existing,"isMouseLocked");
        expect(flag && *flag==0,"MODULE_SCOPED_WRITABLE_FLAG_RESOLVED");
        *flag=1;expect(*(volatile uint8_t*)dlsym(module,"isMouseLocked")==1,"MODULE_CAPTURE_FLAG_SET");
        *flag=0;expect(*(volatile uint8_t*)dlsym(module,"isMouseLocked")==0,"MODULE_CAPTURE_FLAG_RELEASED");
        expect(FnMacPointerFlagFromModule(module,"unrelatedSymbol")==NULL,"UNRELATED_SYMBOL_REJECTED");
        void *readOnly=dlopen(argv[2],RTLD_NOW|RTLD_LOCAL);
        expect(readOnly!=NULL,"READ_ONLY_PROVIDER_LOADED");
        expect(FnMacPointerFlagFromModule(readOnly,"isMouseLocked")==NULL,"READ_ONLY_FLAG_REJECTED");
        dlclose(readOnly);dlclose(existing);dlclose(module);
    }
    FnMacPointerSnapshot lobby={1,2,false,false,true};
    FnMacPointerSnapshot game={1,2,true,false,true};
    FnMacPointerSnapshot locked={1,2,true,true,true};
    FnMacPointerSnapshot menu={1,2,false,true,true};
    FnMacPointerSnapshot inactive={1,2,true,false,false};
    FnMacPointerSnapshot other={3,4,true,false,true};
    FnMacPointerSnapshot empty={0};
    expect(!FnMacPointerShouldRefresh(empty,lobby),"LOBBY_CURSOR_NOT_CAPTURED");
    expect(FnMacPointerShouldRefresh(lobby,game),"INITIAL_GAME_ENTRY_REFRESH");
    expect(!FnMacPointerShouldRefresh(game,game),"NO_REPEATED_STABLE_REQUESTS");
    expect(!FnMacPointerShouldRefresh(game,locked),"ALREADY_LOCKED_UNCHANGED");
    expect(!FnMacPointerShouldRefresh(game,inactive),"BACKGROUND_NEVER_CAPTURED");
    expect(FnMacPointerShouldRefresh(inactive,game),"FOREGROUND_PREFERENCE_RECHECK");
    expect(FnMacPointerShouldRefresh(locked,menu),"MENU_PREFERENCE_RELEASE_REFRESH");
    expect(FnMacPointerShouldRefresh(game,other),"CONTROLLER_TRANSITION_REFRESH");
    expect(!FnMacPointerShouldRefresh(game,empty),"NO_WINDOW_NO_CAPTURE");
    FnMacPointerEngineState state={0};
    state=FnMacPointerObserveLine(state,"[now][0]LogUIActionRouter: Display: InputMode: Previous (None), New (ECommonInputMode::Game)",false);
    expect(state.known && state.capture,"ENGINE_INITIAL_GAME_TRANSITION");
    state=FnMacPointerObserveLine(state,"[now][0]LogUIActionRouter: Display: InputMode: Previous (ECommonInputMode::Game), New (ECommonInputMode::All)",true);
    expect(state.capture,"ADS_RIGHT_BUTTON_PRESERVES_CAPTURE");
    state=FnMacPointerObserveLine(state,"[now][0]LogUIActionRouter: Display: InputMode: Previous (ECommonInputMode::Game), New (ECommonInputMode::Menu)",true);
    expect(!state.capture,"EXPLICIT_MENU_RELEASES_WITH_RIGHT_BUTTON");
    state=FnMacPointerObserveLine(state,"[now][0]LogViewport: Display: Viewport MouseCaptureMode Changed, NoCapture -> CapturePermanently",false);
    expect(state.capture,"VIEWPORT_PERMANENT_CAPTURE");
    state=FnMacPointerObserveLine(state,"[now][0]LogUIActionRouter: Display: InputMode: Previous (ECommonInputMode::Game), New (ECommonInputMode::All)",false);
    expect(!state.capture,"UI_ALL_RELEASES_CAPTURE");
    state=FnMacPointerObserveLine(state,"[now][0]LogViewport: Display: Player bShowMouseCursor Changed, True -> False",false);
    expect(state.capture,"HIDDEN_GAME_CURSOR_REQUESTS_CAPTURE");
    state=FnMacPointerObserveLine(state,"[now][0]LogViewport: Display: Viewport MouseCaptureMode Changed, CapturePermanently -> NoCapture",true);
    expect(!state.capture,"VIEWPORT_NO_CAPTURE_RELEASES");
    state=FnMacPointerObserveLine(state,"[now][0]LogChat: InputMode: New (ECommonInputMode::Game)",false);
    expect(!state.capture,"UNRELATED_LOG_TEXT_IGNORED");
    state=FnMacPointerObserveLine(state,"[now][0]LogLoad: LoadMap: /Game/Maps/Frontend",false);
    state=FnMacPointerObserveLine(state,"[now][0]LogUIActionRouter: Display: InputMode: Previous (None), New (ECommonInputMode::Game)",false);
    expect(state.frontend && !state.capture,"FRONTEND_GAME_MODE_NEVER_CAPTURES_LOBBY");
    state=FnMacPointerObserveLine(state,"[now][0]LogWorld: Bringing World /Island/Map.Map up for play",false);
    state=FnMacPointerObserveLine(state,"[now][0]LogViewport: Display: Viewport MouseCaptureMode Changed, NoCapture -> CapturePermanently",false);
    expect(!state.frontend && state.capture,"MATCH_WORLD_ALLOWS_CAPTURE");
    printf("POINTER_PREFERENCE_POLICY=PASS\n");return 0;
}}
