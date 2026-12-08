import AppKit
import Foundation
func check(_ okay:Bool,_ name:String) {if !okay {print(name+"=FAIL");exit(1)};print(name+"=PASS")}
check(Bundle.main.bundleIdentifier == "local.fnmacinstaller.fortnite","REAL_LAUNCHER_IDENTITY")
fflush(stdout)
let legacy=FnMacOptions.legacyDefaults
check(legacy === UserDefaults.standard,"OWN_APP_DOMAIN_USES_STANDARD")
check(FnMacOptions.launchEnvironment["FNMAC_SHOW_TITLEBAR"] != nil,"LAUNCH_OPTIONS_READ")
let name="StartupPreferencesRegression-"+UUID().uuidString
let store=UserDefaults(suiteName:name)!
defer{store.removePersistentDomain(forName:name)}
var suiteCalls=0
let own=FnMacOptions.preferenceStore(named:"test.app",applicationID:"test.app",standard:store,makeSuite:{_ in suiteCalls+=1;return nil})
check(own === store && suiteCalls == 0,"OWN_DOMAIN_NEVER_OPENS_SUITE")
let fallback=FnMacOptions.preferenceStore(named:"missing",applicationID:"test.app",standard:store,makeSuite:{_ in suiteCalls+=1;return nil})
check(fallback === store && suiteCalls == 1,"UNAVAILABLE_SUITE_NO_FORCE_UNWRAP")
store.set(false,forKey:FnMacOptions.titleBarKey)
check(!FnMacOptions.value(FnMacOptions.definitions.first{$0.key == FnMacOptions.titleBarKey}!,in:fallback),"FALLBACK_PRESERVES_SAVED_OFF")
print("BUNDLED_STARTUP_OPTIONS=PASS")
