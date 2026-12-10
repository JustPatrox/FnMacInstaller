import Foundation
func check(_ okay:Bool,_ name:String) {guard okay else{fatalError(name)};print(name+"=PASS")}
let domain="FnMacInstallerUpdateTests-"+UUID().uuidString
let store=UserDefaults(suiteName:domain)!
defer {store.removePersistentDomain(forName:domain)}
check(InstallerUpdatePreferences.checks(in:store),"AUTOMATIC_CHECKS_DEFAULT_ON")
check(InstallerUpdatePreferences.downloads(in:store),"AUTOMATIC_DOWNLOADS_DEFAULT_ON")
InstallerUpdatePreferences.set(false,key:InstallerUpdatePreferences.checksKey,in:store)
check(!InstallerUpdatePreferences.shouldCheck(manual:false,in:store),"DISABLED_CHECKS_SKIP_AUTOMATIC_REQUEST")
check(InstallerUpdatePreferences.shouldCheck(manual:true,in:store),"MANUAL_CHECK_ALWAYS_ALLOWED")
InstallerUpdatePreferences.set(false,key:InstallerUpdatePreferences.downloadsKey,in:store)
check(!InstallerUpdatePreferences.downloads(in:store),"AUTOMATIC_DOWNLOADS_CAN_DISABLE")
InstallerUpdatePreferences.set(true,key:"unknown",in:store)
check(store.object(forKey:"unknown")==nil,"UNKNOWN_PREFERENCE_IGNORED")
InstallerUpdatePreferences.reset(in:store)
check(InstallerUpdatePreferences.checks(in:store) && InstallerUpdatePreferences.downloads(in:store),"UPDATE_DEFAULTS_RESET")
print("INSTALLER_UPDATE_PREFERENCES=PASS")
