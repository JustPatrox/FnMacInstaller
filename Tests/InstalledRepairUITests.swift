import AppKit
import Foundation

func repairUICheck(_ value:Bool,_ name:String) {
    print(name+"="+(value ? "PASS":"FAIL"))
    if !value {exit(1)}
}
func repairUIFixture(_ root:URL,_ name:String)throws->URL {
    let app=root.appendingPathComponent(name,isDirectory:true)
    try FileManager.default.createDirectory(at:app.appendingPathComponent("Contents"),withIntermediateDirectories:true)
    try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacinstaller.fortnite"],format:.xml,options:0).write(to:app.appendingPathComponent("Contents/Info.plist"))
    return app
}
func repairUIFind(_ identifier:String,in view:NSView)->NSView? {
    if view.identifier?.rawValue==identifier || view.accessibilityIdentifier()==identifier {return view}
    for child in view.subviews {if let found=repairUIFind(identifier,in:child) {return found}}
    return nil
}

let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let first=try repairUIFixture(root,"First.app")
let second=try repairUIFixture(root,"Second.app")
_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
let controller=AppDelegate()
controller.profileTargetURL=first
controller.outputURL=root
controller.buildInterface()
controller.selectPage(2)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.2))
controller.window.contentView!.layoutSubtreeIfNeeded()
repairUICheck(controller.repairButton.title=="Repair Base Library" && controller.repairButton.target as? AppDelegate === controller && controller.repairButton.action==#selector(AppDelegate.repairInstalledGame),"REPAIR_BUTTON_TARGET_AND_ACTION")
repairUICheck(controller.repairChooseButton.target as? AppDelegate === controller && controller.repairChooseButton.action==#selector(AppDelegate.chooseProfileTarget),"CHOOSE_BUTTON_USES_SHARED_PROFILE_TARGET")
repairUICheck(controller.repairBackupButton.target as? AppDelegate === controller && controller.repairBackupButton.action==#selector(AppDelegate.showRepairBackup),"BACKUP_BUTTON_TARGET_AND_ACTION")
repairUICheck(controller.repairTarget.stringValue.contains(first.path) && controller.repairTarget.toolTip==first.path,"INITIAL_REPAIR_TARGET_BOUND_TO_PROFILE_TARGET")
repairUICheck(controller.repairStatus.stringValue=="Ready. No IPA required." && !controller.repairing && !controller.busy && !controller.launcher.hasProgress,"INITIAL_REPAIR_STATUS_NO_AUTOMATIC_OPERATION")
repairUICheck(controller.repairButton.isEnabled && controller.repairChooseButton.isEnabled && !controller.repairBackupButton.isEnabled,"INITIAL_REPAIR_BUTTON_AVAILABILITY")

guard let content=controller.window.contentView,
      let compatibility=repairUIFind("installer.disclosure.compatibility-profile",in:content) as? InstallerDisclosureButton,
      let panel=repairUIFind("installer.settings.repair",in:content),
      let document=panel.enclosingScrollView?.documentView else {repairUICheck(false,"REPAIR_PANEL_IN_SETTINGS");exit(1)}
repairUICheck(!panel.isHidden && repairUIFind("installer.disclosure.repair-installed-fortnite",in:content)==nil,"REPAIR_ALWAYS_OPEN_WITHOUT_DISCLOSURE")
let horizontal=panel.convert(panel.bounds,to:content)
repairUICheck(horizontal.minX>=InstallerUIScale.points(18)-2 && horizontal.maxX<=content.bounds.maxX-InstallerUIScale.points(18)+2,"REPAIR_PANEL_FITS_SETTINGS_VIEWPORT_WIDTH")
let compatibilityRect=compatibility.convert(compatibility.bounds,to:document),repairRect=panel.convert(panel.bounds,to:document)
repairUICheck(document.isFlipped && repairRect.minY>=compatibilityRect.maxY && repairRect.minY-compatibilityRect.maxY<=InstallerUIScale.points(16),"REPAIR_IMMEDIATELY_BELOW_COMPATIBILITY_PROFILE")
func installationTitle(_ view:NSView)->NSView? {
    if let label=view as? NSTextField,label.stringValue=="Installation" {return label}
    for child in view.subviews {if let found=installationTitle(child){return found}}
    return nil
}
guard let installation=installationTitle(content) else {repairUICheck(false,"GENERAL_SETTINGS_TITLE_FOUND");exit(1)}
let optionsRect=installation.convert(installation.bounds,to:document)
repairUICheck(repairRect.maxY<=optionsRect.minY,"REPAIR_ABOVE_GENERAL_SETTINGS")
repairUICheck(controller.repairTarget.stringValue.contains(first.path) && controller.repairStatus.stringValue=="Ready. No IPA required." && !controller.busy && !controller.repairing,"SHOWING_PANEL_NEVER_STARTS_REPAIR")
if let folder=ProcessInfo.processInfo.environment["FNMAC_REPAIR_UI_CAPTURE"] {
    controller.window.setContentSize(InstallerUIScale.defaultWindow)
    RunLoop.main.run(until:Date(timeIntervalSinceNow:0.2))
    content.layoutSubtreeIfNeeded()
    RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))
    let frame=content.superview ?? content
    frame.layoutSubtreeIfNeeded()
    if let bitmap=frame.bitmapImageRepForCachingDisplay(in:frame.bounds) {
        frame.cacheDisplay(in:frame.bounds,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:folder).appendingPathComponent("Repair.png"))
    }
}
controller.profileTargetURL=second
controller.syncProfilesPanel()
repairUICheck(controller.repairTarget.stringValue.contains(second.path) && controller.profileTarget.stringValue.contains(second.path) && controller.repairButton.isEnabled,"PROFILE_TARGET_CHANGE_SYNCS_REPAIR_TARGET")
controller.profileTargetURL=root.appendingPathComponent("Missing.app")
controller.syncRepairPanel()
repairUICheck(!controller.repairButton.isEnabled && controller.repairChooseButton.isEnabled,"MISSING_INSTALLATION_DISABLES_REPAIR_ONLY")
controller.profileTargetURL=second
controller.syncRepairPanel()
controller.checkingUpdates=true
controller.syncRepairPanel()
repairUICheck(!controller.repairButton.isEnabled && !controller.repairChooseButton.isEnabled,"UPDATE_CHECK_DISABLES_REPAIR_ACTIONS")
controller.checkingUpdates=false
controller.busy=true
controller.setBusyControls(true)
repairUICheck(!controller.repairButton.isEnabled && !controller.repairChooseButton.isEnabled && !controller.repairBackupButton.isEnabled,"BUSY_STATE_DISABLES_REPAIR_CONTROLS")
controller.busy=false
controller.setBusyControls(false)
repairUICheck(controller.repairButton.isEnabled && controller.repairChooseButton.isEnabled,"IDLE_STATE_REENABLES_REPAIR_CONTROLS")
let backup=try repairUIFixture(root,"Previous.app")
controller.repairBackupURL=backup
controller.syncRepairPanel()
repairUICheck(controller.repairBackupButton.isEnabled,"EXISTING_BACKUP_ENABLES_REVEAL_BUTTON")
repairUICheck(!controller.repairing && !controller.busy && controller.repairStatus.stringValue=="Ready. No IPA required.","UI_TEST_NEVER_EXECUTES_REPAIR_OR_DOWNLOAD")
controller.window.orderOut(nil)
print("ALL_INSTALLED_REPAIR_UI_TESTS_PASSED")
