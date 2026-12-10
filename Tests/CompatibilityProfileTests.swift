import AppKit
import Foundation

func check(_ ok: @autoclosure () -> Bool, _ name: String) {
    guard ok() else { print(name + "=FAIL"); exit(1) }
    print(name + "=PASS")
}
let suite = "FnMacProfilesTests-" + UUID().uuidString
let store = UserDefaults(suiteName: suite)!
defer { store.removePersistentDomain(forName: suite) }
check(FnMacCompatibilityProfile.selected(in: store) == .recommended, "PROFILE_DEFAULT_RECOMMENDED")
store.set("unknown-future-profile", forKey: FnMacCompatibilityProfile.key)
check(FnMacCompatibilityProfile.selected(in: store) == .recommended, "PROFILE_UNKNOWN_FALLS_BACK")
FnMacOptions.prepareDefaults(in: store, legacy: nil)
FnMacOptions.set(false, key: FnMacOptions.discordRPCKey, in: store, legacy: nil)
FnMacOptions.set(false, key: FnMacOptions.titleBarKey, in: store, legacy: nil)
for profile in FnMacCompatibilityProfile.allCases {
    check(profile.detail.hasPrefix("Adds "), "PROFILE_DESCRIPTION_ADDITIVE_" + profile.rawValue)
    FnMacCompatibilityProfile.select(profile, in: store)
    let reopened = UserDefaults(suiteName: suite)!
    check(FnMacCompatibilityProfile.selected(in: reopened) == profile, "PROFILE_PERSISTS_" + profile.rawValue)
    let env = FnMacOptions.launchEnvironment(in: store)
    check(env["FNMAC_COMPATIBILITY_PROFILE"] == profile.rawValue, "PROFILE_LAUNCH_" + profile.rawValue)
    check(env["FNMAC_CONTINUE_RUN"] == ([FnMacCompatibilityProfile.recommended, .continueRun].contains(profile) ? "1" : "0"), "PROFILE_MOVIES_" + profile.rawValue)
    check(env["FNMAC_WINDOW_REFRESH_POLICY"] == (profile.historicalWindowVersion ?? "current"), "PROFILE_WINDOW_REFRESH_" + profile.rawValue)
    check(env["FNMAC_TITLEBAR_POLICY"] == (profile.legacyNativeTitleBar ? "legacy-native" : "overlay"), "PROFILE_TITLEBAR_POLICY_" + profile.rawValue)
    check(FnMacOptions.gameArguments(showTitleBar:true,profile:profile).last == (profile.legacyNativeTitleBar ? "NO" : "YES"), "PROFILE_KBM_TITLEBAR_ARGUMENT_" + profile.rawValue)
    check(FnMacOptions.gameArguments(showTitleBar:false,profile:profile).last == "YES", "PROFILE_KBM_BORDERLESS_ARGUMENT_" + profile.rawValue)
    check(env["FNMAC_FRAME_PACING"] == (profile == .recommended ? "1" : "0"), "PROFILE_PACING_" + profile.rawValue)
    check(env["FNMAC_SHOW_TITLEBAR"] == "0" && !FnMacOptions.discordRPCEnabled(arguments: [], in: store), "PROFILE_PRESERVES_OPTIONS_" + profile.rawValue)
}
FnMacCompatibilityProfile.select(.recommended, in: store)
FnMacOptions.set(false, key: FnMacOptions.framePacingKey, in: store, legacy: nil)
check(FnMacOptions.launchEnvironment(in: store)["FNMAC_FRAME_PACING"] == "0", "PROFILE_RESPECTS_PACING_OFF")
FnMacOptions.reset(in: store, legacy: nil)
check(FnMacCompatibilityProfile.selected(in: store) == .recommended, "PROFILE_RESET_RECOMMENDED")
check(FnMacOptions.launchEnvironment(in: store)["FNMAC_CONTINUE_RUN"] == "1", "PROFILE_RESET_MOVIE_FIX_ON")
check(FnMacCompatibilityProfile.legacy164.title == "1.6.4 (Temporary)", "PROFILE_164_MARKED_TEMPORARY")
check(FnMacOptions.launchEnvironment(in: store)["FNMAC_WINDOW_REFRESH_POLICY"] == "current", "PROFILE_RESET_CURRENT_REFRESH")
check(FnMacCompatibilityProfile.allCases.count==7,"SEVEN_PROFILE_CHOICES")
for p in [FnMacCompatibilityProfile.legacy161,.legacy162,.legacy163] {
    check(p.title.contains("Temporary"),"HISTORICAL_PROFILE_TEMPORARY_"+p.rawValue)
}
print("PROFILE_MODEL_TESTS=PASS")
