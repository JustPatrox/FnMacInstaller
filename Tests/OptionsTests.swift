import AppKit
import Foundation
func check(_ value: @autoclosure () -> Bool, _ name: String) {
    guard value() else {print(name+"=FAIL");exit(1)}
    print(name+"=PASS")
}
let suite="FnMacOptionsTests-"+UUID().uuidString
let legacySuite="FnMacOptionsLegacyTests-"+UUID().uuidString
let store=UserDefaults(suiteName:suite)!,legacy=UserDefaults(suiteName:legacySuite)!
defer {store.removePersistentDomain(forName:suite);legacy.removePersistentDomain(forName:legacySuite)}
let definition=FnMacOptions.definitions.first{$0.key == FnMacOptions.titleBarKey}!
check(FnMacOptions.value(definition,in:store),"TITLEBAR_DEFAULT_ON")
check(FnMacOptions.gameArguments(showTitleBar:true) == ["-fnmactweak.borderlessWindowEnabled","YES"],"TITLEBAR_ON_RENDERS_BEHIND_NATIVE_CONTROLS")
check(FnMacOptions.gameArguments(showTitleBar:false) == ["-fnmactweak.borderlessWindowEnabled","YES"],"TITLEBAR_OFF_ALIGNS_KBM_BORDERLESS")
store.set(false,forKey:definition.key)
FnMacOptions.prepareDefaults(in:store,legacy:legacy)
check(!FnMacOptions.value(definition,in:store),"TITLEBAR_EXPLICIT_OFF_PRESERVED")
store.set("invalid",forKey:definition.key)
check(FnMacOptions.value(definition,in:store),"TITLEBAR_INVALID_VALUE_DEFAULTS_ON")
store.removeObject(forKey:definition.key)
store.removeObject(forKey:FnMacOptions.discordRPCKey)
legacy.set(false,forKey:FnMacOptions.discordRPCKey)
FnMacOptions.prepareDefaults(in:store,legacy:legacy)
check(!FnMacOptions.discordRPCEnabled(arguments:[],in:store),"LEGACY_RPC_DISABLED_CHOICE_MIGRATED")
check(store.object(forKey:definition.key) as? Bool == true,"DEFAULT_ON_PERSISTED_FOR_OLDER_LAUNCHERS")
FnMacOptions.reset(in:store,legacy:legacy)
check(FnMacOptions.discordRPCEnabled(arguments:[],in:store),"RPC_DEFAULT_ON")
check(!FnMacOptions.discordRPCEnabled(arguments:["--no-discord-rpc"],in:store),"RPC_COMMAND_LINE_DISABLE_WINS")
let _=NSApplication.shared
let options=OptionsWindowController(store:store,legacyStore:legacy)
check(options.window?.minSize.width == 460,"OPTIONS_RESIZABLE_FOR_FUTURE_SETTINGS")
check(options.settingsStartAtTop,"OPTIONS_START_AT_TOP")
func control(_ view:NSView?,key:String)->NSButton? {
 guard let view else{return nil}
 if let b=view as? NSButton,(b.identifier?.rawValue == key || b.title == key){return b}
 return view.subviews.lazy.compactMap{control($0,key:key)}.first
}
let rpc=control(options.window?.contentView,key:FnMacOptions.discordRPCKey)!
check(rpc.state == .on,"RPC_CHECKBOX_DEFAULT_ON")
rpc.performClick(nil)
check(!FnMacOptions.discordRPCEnabled(arguments:[],in:store),"RPC_CHECKBOX_DISABLE_PERSISTED")
check(legacy.object(forKey:FnMacOptions.discordRPCKey) as? Bool == false,"RPC_DISABLE_MIRRORED_TO_EXISTING_CLIENT")
let reopened=OptionsWindowController(store:store,legacyStore:legacy)
check(control(reopened.window?.contentView,key:FnMacOptions.discordRPCKey)?.state == .off,"RPC_CHOICE_SURVIVES_OPTIONS_REOPEN")
control(reopened.window?.contentView,key:"Reset to Defaults")!.performClick(nil)
check(FnMacOptions.value(definition,in:store) && FnMacOptions.discordRPCEnabled(arguments:[],in:store),"RESET_RESTORES_BOTH_DEFAULTS_ON")
check(control(reopened.window?.contentView,key:FnMacOptions.discordRPCKey)?.state == .on,"RESET_UPDATES_RPC_CHECKBOX")
check(legacy.object(forKey:FnMacOptions.discordRPCKey) as? Bool == true,"RESET_UPDATES_LEGACY_RPC_PREFERENCE")
check(Set(FnMacOptions.definitions.map(\.key)).count == FnMacOptions.definitions.count,"OPTIONS_KEYS_UNIQUE")
print("ALL_OPTIONS_TESTS_PASSED")
