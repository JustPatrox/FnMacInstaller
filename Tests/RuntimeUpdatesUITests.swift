import AppKit
import Foundation
func runtimeUICheck(_ ok:Bool,_ name:String){print(name+"="+(ok ? "PASS":"FAIL"));if !ok{exit(1)}}
func runtimeUIFind(_ id:String,in view:NSView)->NSView? {
 if view.identifier?.rawValue==id || view.accessibilityIdentifier()==id{return view}
 for child in view.subviews{if let found=runtimeUIFind(id,in:child){return found}}
 return nil
}
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let target=root.appendingPathComponent("Fortnite.app")
try FileManager.default.createDirectory(at:target.appendingPathComponent("Contents"),withIntermediateDirectories:true)
try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacinstaller.fortnite","CFBundleVersion":"49","CFBundleShortVersionString":"2.1.2"],format:.xml,options:0).write(to:target.appendingPathComponent("Contents/Info.plist"))
_ = NSApplication.shared;NSApp.setActivationPolicy(.prohibited)
let controller=AppDelegate();controller.profileTargetURL=target;controller.outputURL=root
controller.buildInterface();controller.selectPage(2)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.2))
let content=controller.window.contentView!
guard let disclosure=runtimeUIFind("installer.disclosure.installer-updates",in:content) as? InstallerDisclosureButton else{fatalError("Updates disclosure missing")}
disclosure.performClick(nil)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.2));content.layoutSubtreeIfNeeded()
let button=controller.runtimeUpdateButton
runtimeUICheck(button.action==#selector(AppDelegate.manualRuntimeUpdateCheck) && button.target as? AppDelegate === controller,"RUNTIME_BUTTON_NATIVE_ACTION_BOUND")
let row=button.superview as? NSStackView
runtimeUICheck(row?.arrangedSubviews.first === controller.updateButton && row?.arrangedSubviews.dropFirst().first === button,"RUNTIME_BUTTON_DIRECTLY_BESIDE_INSTALLER_CHECK")
runtimeUICheck(button.isEnabled && !controller.busy && !controller.checkingUpdates,"MANAGED_TARGET_CHECK_ENABLED_WITHOUT_AUTOMATIC_ACTION")
runtimeUICheck(controller.runtimeUpdateStatus.stringValue.contains("2.1.2 (49)") && controller.runtimeUpdateStatus.stringValue.contains("2 hours"),"RUNTIME_VERSION_AND_INTERVAL_VISIBLE")
controller.checkingUpdates=true;controller.syncRuntimeUpdateControls();runtimeUICheck(!button.isEnabled,"OTHER_UPDATE_CHECK_DISABLES_RUNTIME_CHECK")
controller.checkingUpdates=false;controller.busy=true;controller.syncRuntimeUpdateControls();runtimeUICheck(!button.isEnabled,"INSTALLATION_BUSY_DISABLES_RUNTIME_CHECK")
controller.busy=false;controller.syncRuntimeUpdateControls();runtimeUICheck(button.isEnabled,"IDLE_REENABLES_RUNTIME_CHECK")
controller.profileTargetURL=root.appendingPathComponent("Missing.app");controller.syncProfilesPanel()
runtimeUICheck(!button.isEnabled && controller.runtimeUpdateStatus.stringValue.contains("Select an installed"),"MISSING_TARGET_EXPLAINS_DISABLED_BUTTON")
controller.profileTargetURL=target;controller.syncProfilesPanel()
let bundled=root.appendingPathComponent("Bundled.app")
try FileManager.default.createDirectory(at:bundled.appendingPathComponent("Contents"),withIntermediateDirectories:true)
func simulateRuntime(_ build:Int,_ version:String)throws {
 try PropertyListSerialization.data(fromPropertyList:["CFBundleVersion":String(build),"CFBundleShortVersionString":version],format:.xml,options:0).write(to:bundled.appendingPathComponent("Contents/Info.plist"),options:.atomic)
 controller.syncRuntimeUpdateControls(template:bundled)
}
try simulateRuntime(57,"2.2.0")
runtimeUICheck(controller.launcher.runtimeNotice=="Fortnite runtime 2.1.2 → 2.2.0 available" && controller.launcher.runtimeActionEnabled,"RUNTIME_OFFLINE_NOTICE")
controller.checkingUpdates=true;controller.syncRuntimeUpdateControls(template:bundled)
runtimeUICheck(!controller.launcher.runtimeActionEnabled,"RUNTIME_NOTICE_LOCKED_DURING_CHECK")
controller.checkingUpdates=false
try simulateRuntime(49,"2.1.2")
runtimeUICheck(controller.launcher.runtimeNotice==nil,"RUNTIME_NO_EQUAL_OFFER")
try simulateRuntime(48,"2.1.1")
runtimeUICheck(controller.launcher.runtimeNotice==nil,"RUNTIME_NO_DOWNGRADE_OFFER")
controller.profileTargetURL=root.appendingPathComponent("Missing.app")
try simulateRuntime(57,"2.2.0")
runtimeUICheck(controller.launcher.runtimeNotice==nil,"RUNTIME_NO_UNMANAGED_OFFER")
controller.profileTargetURL=target
controller.syncRuntimeUpdateControls(template:bundled)
for size in [InstallerUIScale.defaultWindow,InstallerUIScale.minimumWindow] {
 controller.window.setContentSize(size);RunLoop.main.run(until:Date(timeIntervalSinceNow:0.15));content.layoutSubtreeIfNeeded()
 let rect=button.convert(button.bounds,to:content)
 runtimeUICheck(button.bounds.width>80 && rect.minX>=0 && rect.maxX<=content.bounds.width,"RUNTIME_BUTTON_FITS_WINDOW_WIDTH")
 guard let parent=button.superview else{fatalError("Button parent missing")}
 for x in [4.0,button.bounds.midX,button.bounds.width-4] {
  runtimeUICheck(button.hitTest(button.convert(NSPoint(x:x,y:button.bounds.midY),to:parent))===button,"RUNTIME_BUTTON_LEFT_CENTER_RIGHT_HIT_AREAS")
 }
}
if let folder=ProcessInfo.processInfo.environment["FNMAC_RUNTIME_UI_CAPTURE"],let panel=runtimeUIFind("installer.settings.updates",in:content) {
 controller.window.setContentSize(InstallerUIScale.defaultWindow);RunLoop.main.run(until:Date(timeIntervalSinceNow:0.15));content.layoutSubtreeIfNeeded();panel.scrollToVisible(panel.bounds)
 RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))
 if let rep=content.bitmapImageRepForCachingDisplay(in:content.bounds){content.cacheDisplay(in:content.bounds,to:rep);try rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:folder).appendingPathComponent("RuntimeUpdates.png"))}
}
runtimeUICheck(!controller.busy && !controller.checkingUpdates && !controller.updatingRuntime,"UI_TEST_NEVER_DOWNLOADS_APPLIES_OR_CLOSES_GAME")
controller.window.orderOut(nil)
print("ALL_RUNTIME_UPDATE_UI_TESTS_PASSED")
