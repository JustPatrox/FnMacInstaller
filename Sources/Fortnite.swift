import AppKit
import Foundation
import Darwin

let checkOnly = CommandLine.arguments.contains("--check")
func stop(_ message: String, status: Int32) -> Never {
    if !checkOnly {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Fortnite"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}
let _ = NSApplication.shared
NSApp.setActivationPolicy(.accessory)
guard let resources = Bundle.main.resourceURL else { stop("Application resources are missing. Run FnMacInstaller again.", status: 64) }
let game = resources.appendingPathComponent("Fortnite.app").standardizedFileURL
let names = ["FnMacMemoryCompat.dylib", "FnMacFrameCompat.dylib", "FnMacAudioCompat.dylib"]
let adapters = names.map { resources.appendingPathComponent($0) }
guard FileManager.default.fileExists(atPath: game.appendingPathComponent("Info.plist").path),
      adapters.allSatisfy({ FileManager.default.isReadableFile(atPath: $0.path) }) else {
    stop("Some application components are missing. Move Fortnite.app as a complete application, or reinstall it.", status: 66)
}
guard !([game.path] + adapters.map(\.path)).contains(where: { $0.contains(":") }) else {
    stop("Move Fortnite.app to a path without a colon (:) before opening it.", status: 64)
}
if checkOnly { print("READY: single Fortnite.app contains the game and all three adapters."); exit(0) }
// Serialize bootstrap processes until the child is registered; no update can race a second launch.
let startupDirectory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
    .appendingPathComponent("FnMacInstaller/StartupLocks",isDirectory:true)
try? FileManager.default.createDirectory(at:startupDirectory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
let startupPath = startupDirectory.appendingPathComponent(String(ReleaseUpdater.hash(Data(Bundle.main.bundleURL.path.utf8)).prefix(16))+".lock").path
let startupLock = Darwin.open(startupPath,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0o600)
if startupLock >= 0 && flock(startupLock,LOCK_EX|LOCK_NB) != 0 { print("STARTUP_ALREADY_IN_PROGRESS");exit(0) }
let running = NSWorkspace.shared.runningApplications.filter {
    $0.bundleIdentifier == "com.epicgames.FortniteGame" && !$0.isTerminated
}
if running.count == 1, let existing = running.first, existing.bundleURL?.standardizedFileURL == game {
    existing.activate(options: [])
    print("REUSED_PID=\(existing.processIdentifier)")
    exit(0)
}
if !running.isEmpty { stop("Another copy of Fortnite is already running. Close it before opening this installation to avoid download-session conflicts.", status: 4) }
if !CommandLine.arguments.contains("--skip-updates") {
    do {
        if let update = try ReleaseUpdater.latest(for:Bundle.main.bundleURL,force:CommandLine.arguments.contains("--check-updates")) {
            let (data, payload) = try ReleaseUpdater.payload(update,installer:false)
            try ReleaseUpdater.applyCompatibility(data,expected:payload,manifest:update.manifest,to:Bundle.main.bundleURL)
            print("COMPATIBILITY_UPDATED=" + update.manifest.version)
        }
    } catch {
        // A network / verification / permission failure must not prevent offline startup.
        print("COMPATIBILITY_UPDATE_DEFERRED: " + error.localizedDescription)
    }
}
let config = NSWorkspace.OpenConfiguration()
config.activates = true
config.createsNewApplicationInstance = false
config.addsToRecentItems = false
let info = (try? Data(contentsOf:game.appendingPathComponent("Info.plist")))
    .flatMap { try? PropertyListSerialization.propertyList(from:$0,format:nil) as? [String:Any] }
guard let executableName = info?["CFBundleExecutable"] as? String,
      !executableName.contains("/"), executableName != ".", executableName != ".." else {
    stop("The embedded application has an invalid executable.",status:66)
}
let linked = AdapterLoader.isLinked(game.appendingPathComponent(executableName))
if linked {
    config.environment = [:]
    print("ADAPTER_LOADING=EXECUTABLE_DEPENDENCIES")
} else {
    let frameworks = game.appendingPathComponent("Frameworks")
    let names = (try? FileManager.default.contentsOfDirectory(atPath:frameworks.path)) ?? []
    if names.contains(where:{$0.hasPrefix("FnMacBypass") && $0.hasSuffix(".dylib")}) {
        stop("This corrected IPA needs a one-time reinstall with FnMacInstaller 1.5.4 or newer to repair adapter loading. Your game downloads are not removed.",status:65)
    }
    config.environment = ["DYLD_INSERT_LIBRARIES": adapters.map(\.path).joined(separator: ":")]
    print("ADAPTER_LOADING=LEGACY_ENVIRONMENT")
}
if CommandLine.arguments.contains("--session-diagnostics") {
    config.environment["FNMAC_SESSION_DIAGNOSTICS"] = "1"
}
NSWorkspace.shared.openApplication(at: game, configuration: config) { app, error in
    if let error { stop("Could not open Fortnite: " + error.localizedDescription, status: 1) }
    guard let app else { stop("macOS did not return a running application.", status: 2) }
    print("OPENED_PID=\(app.processIdentifier)")
    exit(0)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 40) { stop("Timed out waiting for macOS to open Fortnite.", status: 3) }
RunLoop.main.run()
