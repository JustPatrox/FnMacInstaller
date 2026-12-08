import AppKit
import Foundation
func check(_ value: @autoclosure () -> Bool, _ name: String) {
    guard value() else { print(name + "=FAIL"); exit(1) }
    print(name + "=PASS")
}
let suite = "FnMacOptionsTests-" + UUID().uuidString
let store = UserDefaults(suiteName: suite)!
defer { store.removePersistentDomain(forName: suite) }
let definition = FnMacOptions.definitions.first!
check(!FnMacOptions.value(definition, in: store), "TITLEBAR_DEFAULT_OFF")
check(FnMacOptions.gameArguments(showTitleBar: true) == ["-fnmactweak.borderlessWindowEnabled", "YES"], "TITLEBAR_ON_RENDERS_BEHIND_NATIVE_CONTROLS")
check(FnMacOptions.gameArguments(showTitleBar: false) == ["-fnmactweak.borderlessWindowEnabled", "YES"], "TITLEBAR_OFF_ALIGNS_KBM_BORDERLESS")
store.set(true, forKey: definition.key)
check(FnMacOptions.value(definition, in: store), "TITLEBAR_CAN_ENABLE")
store.set(false, forKey: definition.key)
check(!FnMacOptions.value(definition, in: store), "TITLEBAR_CAN_DISABLE")
store.set("invalid", forKey: definition.key)
check(!FnMacOptions.value(definition, in: store), "TITLEBAR_INVALID_VALUE_DEFAULTS_OFF")
store.removeObject(forKey: definition.key)
let _ = NSApplication.shared
let options = OptionsWindowController(store: store)
check(options.window?.minSize.width == 460, "OPTIONS_RESIZABLE_FOR_FUTURE_SETTINGS")
check(options.settingsStartAtTop, "OPTIONS_START_AT_TOP")
check(FnMacOptions.definitions.allSatisfy { !$0.key.isEmpty && !$0.section.isEmpty && !$0.title.isEmpty }, "OPTIONS_DESCRIPTOR_SCHEMA")
print("ALL_OPTIONS_TESTS_PASSED")
