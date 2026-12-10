import Foundation

// Installer preferences only; these do not change the game's compatibility updater.
enum InstallerUpdatePreferences {
    static let checksKey="AutomaticallyCheckForInstallerUpdates"
    static let downloadsKey="AutomaticallyDownloadInstallerUpdates"
    static var defaults:UserDefaults {UserDefaults(suiteName:"local.fnmacinstaller.installerUpdates") ?? .standard}
    static func checks(in store:UserDefaults = defaults) -> Bool {store.object(forKey:checksKey) as? Bool ?? true}
    // Downloading prepares a verified update in memory; applying still requires Update Now.
    static func downloads(in store:UserDefaults = defaults) -> Bool {store.object(forKey:downloadsKey) as? Bool ?? true}
    static func shouldCheck(manual:Bool,in store:UserDefaults = defaults) -> Bool {manual || checks(in:store)}
    static func set(_ value:Bool,key:String,in store:UserDefaults = defaults) {
        guard [checksKey,downloadsKey].contains(key) else{return}
        store.set(value,forKey:key);store.synchronize()
    }
    static func reset(in store:UserDefaults = defaults) {
        set(true,key:checksKey,in:store);set(true,key:downloadsKey,in:store)
    }
}
