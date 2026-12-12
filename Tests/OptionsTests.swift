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
var suiteCalls=0
let ownStore=FnMacOptions.preferenceStore(named:"test.app",applicationID:"test.app",standard:store,makeSuite:{_ in suiteCalls+=1;return nil})
check(ownStore === store && suiteCalls == 0,"OWN_APP_DOMAIN_USES_STANDARD_NOT_SUITE")
let unavailable=FnMacOptions.preferenceStore(named:"missing.suite",applicationID:"test.app",standard:store,makeSuite:{_ in suiteCalls+=1;return nil})
check(unavailable === store && suiteCalls == 1,"UNAVAILABLE_SUITE_NO_STARTUP_CRASH")
let other=FnMacOptions.preferenceStore(named:"valid.suite",applicationID:"test.app",standard:store,makeSuite:{_ in legacy})
check(other === legacy,"OTHER_APP_SHARED_SUITE_PRESERVED")
let definition=FnMacOptions.definitions.first{$0.key == FnMacOptions.titleBarKey}!
let backupSetting=FnMacOptions.definitions.first{$0.key == FnMacOptions.keepPreviousAppKey}!
check(backupSetting.section=="Installation" && !backupSetting.defaultValue && !FnMacOptions.value(backupSetting,in:store),"REPLACEMENT_BACKUP_INSTALLATION_DEFAULT_OFF")
FnMacOptions.set(true,key:backupSetting.key,in:store,legacy:legacy)
check(FnMacOptions.value(backupSetting,in:store),"REPLACEMENT_BACKUP_OPT_IN_PERSISTS")
FnMacOptions.reset(in:store,legacy:legacy)
check(!FnMacOptions.value(backupSetting,in:store),"REPLACEMENT_BACKUP_RESET_OFF")

check(!FnMacOptions.definitions.contains{$0.key == FnMacOptions.framePacingKey},"VSYNC_CHECKBOX_REMOVED")
let untested=FnMacOptions.definitions.first{$0.key == FnMacOptions.untestedIPAKey}!
check(!FnMacOptions.value(untested,in:store),"UNTESTED_IPA_DEFAULT_OFF")
check(!FnMacOptions.launchEnvironment(in:store).keys.contains("FNMAC_ALLOW_UNTESTED"),"INSTALLER_OPTION_NOT_FORWARDED_TO_GAME")
check(FnMacOptions.launchEnvironment(in:store)["FNMAC_FRAME_PACING"] == "0","GAME_VSYNC_NOT_FORCED_BY_DEFAULT")
store.set(true,forKey:FnMacOptions.framePacingKey)
check(FnMacOptions.launchEnvironment(in:store)["FNMAC_FRAME_PACING"] == "0","OLD_ENABLED_PREFERENCE_IGNORED")
store.set(false,forKey:FnMacOptions.framePacingKey)
check(FnMacOptions.launchEnvironment(in:store)["FNMAC_FRAME_PACING"] == "0","OLD_DISABLED_PREFERENCE_IGNORED")
store.removeObject(forKey:FnMacOptions.framePacingKey)
check(FnMacOptions.value(definition,in:store),"TITLEBAR_DEFAULT_ON")
let initialWindow = ["-ApplePersistenceIgnoreState", "YES", "-windowed"]
check(FnMacOptions.gameArguments(launchArguments:[]) == initialWindow,"WINDOWED_BEFORE_OPEN_WITHOUT_BORDERLESS_OVERRIDE")
check(FnMacOptions.gameArguments(launchArguments:["-fnmactweak.borderlessWindowEnabled","NO"]) == initialWindow + ["-fnmactweak.borderlessWindowEnabled","NO"],"BORDERLESS_EXPLICIT_NO_FORWARDED")
check(FnMacOptions.gameArguments(launchArguments:["-fnmactweak.borderlessWindowEnabled","yes"]) == initialWindow + ["-fnmactweak.borderlessWindowEnabled","YES"],"BORDERLESS_EXPLICIT_YES_FORWARDED")
check(FnMacOptions.gameArguments(launchArguments:["-fnmactweak.borderlessWindowEnabled","maybe"]) == initialWindow,"BORDERLESS_INVALID_IGNORED")
check(FnMacOptions.gameArguments(launchArguments:["-ResX=2560", "-fullscreen", "-vsync", "-fnmactweak.borderlessWindowEnabled"]) == initialWindow,"NO_RESOLUTION_OR_GRAPHICS_OVERRIDES")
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
// Check every visible settings leaf, not only the first section. A tall
// viewport must add empty space below the form, never between its sections.
func checkPackedSettings(_ controller:OptionsWindowController,_ name:String) {
 let content=controller.window!.contentView!
 content.layoutSubtreeIfNeeded()
 let scroll=content.subviews.compactMap{$0 as? NSScrollView}.first!
 let document=scroll.documentView!
 let rows=document.subviews.first as! NSStackView
 var leaves:[NSView]=[],expected:[CGFloat]=[]
 for group in rows.views(in:.top) {
  let children=(group as? NSStackView)?.arrangedSubviews ?? [group]
  for (index,child) in children.enumerated() {
   if !leaves.isEmpty {expected.append(index == 0 ? rows.spacing : (group as! NSStackView).spacing)}
   leaves.append(child)
  }
 }
 let frames=leaves.map{$0.convert($0.bounds,to:document)}
 check(document.isFlipped && abs(frames[0].minY)<2,name+"_FIRST_AT_TOP")
 let gaps=(1..<frames.count).map{frames[$0].minY-frames[$0-1].maxY}
 check(zip(gaps,expected).allSatisfy{abs($0-$1)<2},name+"_ALL_ROWS_TOP_PACKED")
 check(frames.allSatisfy{$0.height>0 && $0.minY>=0 && $0.maxY<=document.bounds.height+1},name+"_NO_CLIPPED_ROWS")
 check(document.bounds.height+1>=scroll.contentView.bounds.height,name+"_DOCUMENT_FILLS_VIEWPORT")
 // NSClipView controls document position; assert its solved content height
 // rather than treating that externally managed position as an app constraint.
 check(!rows.hasAmbiguousLayout,name+"_ROW_LAYOUT_UNAMBIGUOUS")
 check(abs(document.bounds.height-max(scroll.contentView.bounds.height,frames.last!.maxY))<2,name+"_NATURAL_DOCUMENT_HEIGHT")
}
for (name,size) in [("COMPACT",NSSize(width:460,height:300)),("DEFAULT",NSSize(width:520,height:420)),("LARGE",NSSize(width:2560,height:900)),("NARROW_TALL",NSSize(width:460,height:1000)),("RESIZED_BACK",NSSize(width:520,height:420))] {
 options.window!.setContentSize(size)
 checkPackedSettings(options,name)
}
func control(_ view:NSView?,key:String)->NSButton? {
 guard let view else{return nil}
 if let b=view as? NSButton,(b.identifier?.rawValue == key || b.title == key){return b}
 return view.subviews.lazy.compactMap{control($0,key:key)}.first
}
for definition in FnMacOptions.definitions {
 let button=control(options.window?.contentView,key:definition.key)!
 check(button.font.map{NSFontManager.shared.traits(of:$0).contains(.boldFontMask)} ?? false,"SETTING_TITLE_BOLD_"+definition.key)
}
let rpc=control(options.window?.contentView,key:FnMacOptions.discordRPCKey)!
let experimental=control(options.window?.contentView,key:FnMacOptions.untestedIPAKey)!
check(experimental.state == .off,"UNTESTED_CHECKBOX_DEFAULT_OFF")
experimental.performClick(nil)
check(FnMacOptions.value(untested,in:store),"UNTESTED_CHECKBOX_ENABLE_PERSISTED")
check(rpc.state == .on,"RPC_CHECKBOX_DEFAULT_ON")
rpc.performClick(nil)
check(!FnMacOptions.discordRPCEnabled(arguments:[],in:store),"RPC_CHECKBOX_DISABLE_PERSISTED")
check(legacy.object(forKey:FnMacOptions.discordRPCKey) as? Bool == false,"RPC_DISABLE_MIRRORED_TO_EXISTING_CLIENT")
let reopened=OptionsWindowController(store:store,legacyStore:legacy)
check(control(reopened.window?.contentView,key:FnMacOptions.untestedIPAKey)?.state == .on,"UNTESTED_CHOICE_SURVIVES_OPTIONS_REOPEN")
check(control(reopened.window?.contentView,key:FnMacOptions.discordRPCKey)?.state == .off,"RPC_CHOICE_SURVIVES_OPTIONS_REOPEN")
reopened.window!.setContentSize(NSSize(width:2560,height:900))
checkPackedSettings(reopened,"REOPENED_LARGE")
control(reopened.window?.contentView,key:"Reset to Defaults")!.performClick(nil)
check(!FnMacOptions.value(untested,in:store),"RESET_RESTORES_UNTESTED_OFF")
check(FnMacOptions.value(definition,in:store) && FnMacOptions.discordRPCEnabled(arguments:[],in:store),"RESET_RESTORES_BOTH_DEFAULTS_ON")
check(control(reopened.window?.contentView,key:FnMacOptions.discordRPCKey)?.state == .on,"RESET_UPDATES_RPC_CHECKBOX")
check(legacy.object(forKey:FnMacOptions.discordRPCKey) as? Bool == true,"RESET_UPDATES_LEGACY_RPC_PREFERENCE")
check(Set(FnMacOptions.definitions.map(\.key)).count == FnMacOptions.definitions.count,"OPTIONS_KEYS_UNIQUE")
print("ALL_OPTIONS_TESTS_PASSED")
