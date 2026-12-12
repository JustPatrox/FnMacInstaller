import AppKit
import Foundation
import Darwin

if CommandLine.arguments.contains("--discord-rpc-check") {
    // Handshake only: does not launch Fortnite, publish activity, or request account data.
    let connection = DiscordRPC()
    do { try connection.connectAvailable(); print("DISCORD_RPC_READY: Fortnite"); exit(0) }
    catch { print("DISCORD_RPC_UNAVAILABLE"); exit(1) }
}
StartupDiagnostics.record("BOOTSTRAP_START")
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
if let index = CommandLine.arguments.firstIndex(of: "--discord-pass") {
    guard index + 1 < CommandLine.arguments.count else { stop("Use --discord-pass free, premium or auto.", status: 64) }
    let value = CommandLine.arguments[index + 1]
    guard value == "auto" || FortnitePresence.PassKind(rawValue: value) != nil else { stop("Use --discord-pass free, premium or auto.", status: 64) }
    do {
        try FortnitePresence.confirmPass(value == "auto" ? nil : FortnitePresence.PassKind(rawValue: value), game: game)
        print("DISCORD_PASS_CONFIRMED=" + value)
        exit(0)
    } catch { stop("The game version is missing; the pass was not changed.", status: 66) }
}
if checkOnly { print("READY: single Fortnite.app contains the game and all three adapters."); exit(0) }
// Serialize bootstrap processes until the child is registered; no update can race a second launch.
let startupDirectory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
    .appendingPathComponent("FnMacInstaller/StartupLocks",isDirectory:true)
try? FileManager.default.createDirectory(at:startupDirectory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
let startupPath = startupDirectory.appendingPathComponent(String(ReleaseUpdater.hash(Data(Bundle.main.bundleURL.path.utf8)).prefix(16))+".lock").path
let startupLock = Darwin.open(startupPath,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0o600)
if startupLock >= 0 && flock(startupLock,LOCK_EX|LOCK_NB) != 0 { print("STARTUP_ALREADY_IN_PROGRESS");exit(0) }
var presenceMonitor: DiscordPresenceMonitor?
var sessionBroker: SessionBroker?
var lifetimeTimer: Timer?
let sessionChannel = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
atexit { sessionBroker?.stop() }
SessionBroker.diagnostic = StartupDiagnostics.record
var opened = false
@Sendable func startSessionBroker(_ app: NSRunningApplication, attempt: Int = 0) {
    guard !app.isTerminated else { StartupDiagnostics.record("BROKER_CHILD_TERMINATED"); return }
    if let home = FnMacSessionDiscoverHome(sessionChannel, app.processIdentifier) ??
        (attempt == 0 ? SessionBroker.containerHome(identifier: "com.epicgames.FortniteGame") : nil) {
        do {
            sessionBroker = try SessionBroker(home: home, channel: sessionChannel, peer: app.processIdentifier)
            print("SESSION_BRIDGE=NATIVE_PID_CHECKED")
            StartupDiagnostics.record("BROKER_READY")
        } catch { print("SESSION_BRIDGE=UNAVAILABLE"); StartupDiagnostics.record("BROKER_FAILED errno=\(errno)") }
    } else if attempt < 80 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { startSessionBroker(app, attempt: attempt + 1) }
    } else { print("SESSION_BRIDGE=CONTAINER_NOT_FOUND"); StartupDiagnostics.record("BROKER_CONTAINER_NOT_FOUND") }
}
func watchGame(_ app: NSRunningApplication, startSession: Bool = true) {
    // NSWorkspace's completion may run off-main; its callback thread has no timer run loop.
    if !Thread.isMainThread {
        DispatchQueue.main.async { watchGame(app, startSession: startSession) }
        return
    }
    opened = true
    if startupLock >= 0 { flock(startupLock, LOCK_UN); Darwin.close(startupLock) }
    if startSession { startSessionBroker(app) }
    // Session storage must keep working even when Discord is absent/disabled.
    lifetimeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
        if app.isTerminated { sessionBroker?.stop(); exit(0) }
    }
    if FnMacOptions.discordRPCEnabled(arguments:CommandLine.arguments),
       let monitor = DiscordPresenceMonitor(app: app, lockDirectory: startupDirectory, logLocator: {
           // The same per-launch child announcement used by the session bridge.
           // Finder cannot read protected container metadata; do not scan it here.
           guard let home = FnMacSessionDiscoverHome(sessionChannel, app.processIdentifier) else { return nil }
           return home.appendingPathComponent("Documents/FortniteGame/Saved/Logs/FortniteGame.log")
       }, diagnostics: StartupDiagnostics.record) {
        presenceMonitor = monitor
        monitor.start()
    }
}
let running = NSWorkspace.shared.runningApplications.filter {
    !$0.isTerminated && ($0.bundleURL?.standardizedFileURL == game ||
        ["com.epicgames.FortniteGame", "com.epicgames.fortnite"].contains($0.bundleIdentifier ?? ""))
}
if running.count == 1, let existing = running.first, existing.bundleURL?.standardizedFileURL == game {
    existing.activate(options: [])
    StartupDiagnostics.record("REUSED_GAME_WITHOUT_NEW_BRIDGE")
    print("REUSED_PID=\(existing.processIdentifier)")
    fflush(stdout)
    watchGame(existing, startSession: false)
    RunLoop.main.run()
    exit(0)
}
if !running.isEmpty { stop("Another copy of Fortnite is already running. Close it before opening this installation to avoid download-session conflicts.", status: 4) }
if !CommandLine.arguments.contains("--skip-updates") {
    do {
        if let update = try ReleaseUpdater.latest(for:Bundle.main.bundleURL,force:CommandLine.arguments.contains("--check-updates")) {
            let (data, payload) = try ReleaseUpdater.payload(update,installer:false)
            try ReleaseUpdater.applyCompatibility(data,expected:payload,manifest:update.manifest,to:Bundle.main.bundleURL)
            print("COMPATIBILITY_UPDATED=" + update.manifest.version)
            // Do not ask the keychain to authorize an old executable whose bundle
            // has just been replaced. Execute the freshly verified bootstrap first.
            guard let executable = Bundle.main.executableURL else { stop("Restart Fortnite to finish the update.", status:75) }
            let strings = [executable.path] + Array(CommandLine.arguments.dropFirst()) + ["--skip-updates"]
            var arguments = strings.map { strdup($0) } + [nil]
            fflush(stdout)
            arguments.withUnsafeMutableBufferPointer { _ = execv(executable.path, $0.baseAddress!) }
            for pointer in arguments { free(pointer) }
            stop("The update was installed. Quit Fortnite and open it again to finish.", status:75)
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
// Feature profiles remain in preferences across signed runtime updates; no
// historical executables, library swaps or session-store downgrades are needed.
print("COMPATIBILITY_PROFILE=" + FnMacCompatibilityProfile.selected(in: FnMacOptions.defaults).rawValue)
// Native preferences are passed explicitly into the sandboxed game process.
config.environment.merge(FnMacOptions.launchEnvironment) { _, new in new }
config.environment["FNMAC_SESSION_CHANNEL"] = sessionChannel
config.environment["FNMAC_SESSION_HOST_PID"] = String(getpid())
config.arguments = FnMacOptions.gameArguments()
let borderless = config.arguments.firstIndex(of: "-" + FnMacOptions.borderlessKey).map { config.arguments[$0 + 1] }
print("BORDERLESS_ARGUMENT=" + (borderless ?? "saved-or-default"))
if ProcessInfo.processInfo.environment["FNMAC_EXPERIMENTAL_POINTER_LOCK"] == "1" {
    config.environment["FNMAC_EXPERIMENTAL_POINTER_LOCK"] = "1"
}
if CommandLine.arguments.contains("--session-diagnostics") {
    config.environment["FNMAC_SESSION_DIAGNOSTICS"] = "1"
}
NSWorkspace.shared.openApplication(at: game, configuration: config) { app, error in
    if let error { stop("Could not open Fortnite: " + error.localizedDescription, status: 1) }
    guard let app else { stop("macOS did not return a running application.", status: 2) }
    StartupDiagnostics.record("GAME_OPEN_CALLBACK")
    print("OPENED_PID=\(app.processIdentifier)")
    fflush(stdout)
    watchGame(app)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
    if !opened { stop("Timed out waiting for macOS to open Fortnite.", status: 3) }
}
RunLoop.main.run()
