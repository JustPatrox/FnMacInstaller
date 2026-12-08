import AppKit
import Foundation
import Darwin

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { print("DISCORD_TEST_FAIL=" + message); exit(1) }
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--replay-safe", let epoch = Double(CommandLine.arguments[3]) {
    let log = FortnitePresenceLog(started: Date(timeIntervalSince1970: epoch), logURL: URL(fileURLWithPath: CommandLine.arguments[2]))
    for _ in 0..<8 { _ = log.update() }
    var context = log.context; context.pass = .free
    let activity = FortnitePresence.activity(context: context, started: Date(timeIntervalSince1970: epoch))
    print(String(data: try JSONSerialization.data(withJSONObject: activity, options: [.sortedKeys]), encoding: .utf8)!)
    exit(0)
}
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--inspect" {
    guard let pid = Int32(CommandLine.arguments[2]), let app = NSRunningApplication(processIdentifier: pid), let started = app.launchDate else { print("GAME_PROCESS_NOT_FOUND"); exit(1) }
    let log = FortnitePresenceLog(started: started)
    print("LAUNCH_EPOCH=\(started.timeIntervalSince1970)")
    print("LOG_DISCOVERED=\(FortnitePresenceLog.locate() != nil)")
    print("LOG_PHASE=" + log.update().rawValue)
    exit(0)
}
if CommandLine.arguments.count > 2 && CommandLine.arguments[1] == "--client" {
    let connection = DiscordRPC()
    do {
        try connection.connect(path: CommandLine.arguments[2])
        if CommandLine.arguments.last == "--handshake" { print("RPC_READY"); exit(0) }
        try connection.setActivity(pid: getpid(), activity: FortnitePresence.activity(phase: .lobby, started: Date(timeIntervalSince1970: 1_700_000_000)))
        print("RPC_ACTIVITY_ACK")
        try connection.setActivity(pid: getpid(), activity: nil)
        print("RPC_CLEARED_ACK")
        exit(0)
    } catch DiscordRPCError.rejected(let code) { print("RPC_REJECTED=\(code)"); exit(2) }
    catch { print("RPC_ERROR"); exit(1) }
}

do {
    let (op, count) = try DiscordFrame.decodeHeader(DiscordFrame.header(opcode: 3, length: 42))
    require(op == 3 && count == 42, "little endian framing")
} catch { require(false, "valid header rejected") }
for data in [Data([1,2,3]), DiscordFrame.header(opcode: 1, length: 65_537)] {
    do { _ = try DiscordFrame.decodeHeader(data); require(false, "unbounded header accepted") } catch {}
}
let paths = DiscordRPC.socketPaths(environment: ["TMPDIR": "/tmp", "TEMP": "/tmp", "XDG_RUNTIME_DIR": "relative"])
require(paths.count == 10 && paths[0] == "/tmp/discord-ipc-0", "socket precedence and deduplication")
let now = Date(), started = now.addingTimeInterval(-10)
let formatter = DateFormatter()
formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0)
formatter.dateFormat = "yyyy.MM.dd-HH.mm.ss:SSS"
func line(_ body: String, at date: Date = Date()) -> String { "[" + formatter.string(from: date) + "][001]" + body }
let state = FortnitePresenceLog(started: started)
require(state.phase == .playing, "unknown phase must not invent lobby")
state.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play", at: now.addingTimeInterval(-60)))
require(state.phase == .playing, "stale log ignored")
state.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play", at: now.addingTimeInterval(120)))
require(state.phase == .playing, "future log ignored")
state.consume(line("LogLoad: LoadMap: /Game/Maps/Frontend"))
require(state.phase == .loading, "loading transition")
state.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
require(state.phase == .lobby, "lobby transition")
state.consume(line("LogWorld: Bringing World /Engine/Maps/Entry.Entry up for play"))
require(state.phase == .lobby, "engine entry is not a match")
state.consume(line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play"))
require(state.phase == .match, "non-Game world transition")
state.consume("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play")
require(state.phase == .match, "undated line ignored")
state.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
require(state.phase == .lobby, "return to lobby")

let manager = FileManager.default
let temporary = manager.temporaryDirectory.appendingPathComponent("FnMacDiscordTests-" + UUID().uuidString, isDirectory: true)
try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
defer { try? manager.removeItem(at: temporary) }
let container = temporary.appendingPathComponent("containers/UUID", isDirectory: true)
try manager.createDirectory(at: container, withIntermediateDirectories: true)
let metadata = try PropertyListSerialization.data(fromPropertyList: ["MCMMetadataIdentifier": "com.epicgames.FortniteGame"], format: .binary, options: 0)
try metadata.write(to: container.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))
let logURL = container.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/FortniteGame.log")
try manager.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try Data((line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play") + "\n").utf8).write(to: logURL)
let located = FortnitePresenceLog.locate(containers: temporary.appendingPathComponent("containers"))
require(located?.resolvingSymlinksInPath().path == logURL.resolvingSymlinksInPath().path, "UUID container discovery")

// Finder cannot read protected metadata, but this launch owns a verified container.
let finderRoot = temporary.appendingPathComponent("finder-containers/UUID")
let finderLog = finderRoot.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/FortniteGame.log")
try manager.createDirectory(at:finderLog.deletingLastPathComponent(),withIntermediateDirectories:true)
let finderLines = [line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"),line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_NoBuildBR_Solo]")]
try Data((finderLines.joined(separator:"\n")+"\n").utf8).write(to:finderLog)
require(FortnitePresenceLog.locate(containers:temporary.appendingPathComponent("finder-containers")) == nil,"no readable container metadata fixture")
let finderReader = FortnitePresenceLog(started:started,logLocator:{ finderLog })
require(finderReader.update() == .lobby && finderReader.context.mode == .zeroBuild,"verified launch container restores mode without metadata")
require(FortnitePresence.activity(context:finderReader.context,started:started)["details"] as? String == "Zero Build - Solo","Finder activity includes mode details")
// A temporarily missing file must retry the same verified launch, not fall back
// to an ambiguous container scan or retain another game's context.
let lateLog = finderRoot.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/Late.log")
let lateReader = FortnitePresenceLog(started:started,logLocator:{lateLog})
require(lateReader.update() == .playing,"missing verified log stays unknown")
try Data((finderLines.joined(separator:"\n")+"\n").utf8).write(to:lateLog)
Thread.sleep(forTimeInterval:1.05)
require(lateReader.update() == .lobby && lateReader.context.mode == .zeroBuild,"late log discovery retries verified launch")
let tail = FortnitePresenceLog(started: started, logURL: logURL)
require(tail.update() == .lobby, "initial log tail")
let append = try FileHandle(forWritingTo: logURL); try append.seekToEnd()
let matchLine = line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play")
try append.write(contentsOf: Data(matchLine.utf8)); require(tail.update() == .lobby, "partial line deferred")
try append.write(contentsOf: Data("\n".utf8)); try append.close()
require(tail.update() == .match, "partial line completion")
try Data((line("LogLoad: LoadMap: /Game/Maps/Frontend") + "\n").utf8).write(to: logURL, options: .atomic)
require(tail.update() == .loading, "log rotation")
let burst = String(repeating: "ignored startup log line\n", count: 120_000)
try Data((burst + line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play") + "\n" + burst).utf8).write(to: logURL, options: .atomic)
require(tail.update() == .lobby, "multi-megabyte startup does not skip world events")
let overwrite = try FileHandle(forWritingTo: logURL)
try overwrite.seek(toOffset: 0)
let replacement = line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play") + "\n" + burst + burst + burst
try overwrite.write(contentsOf: Data(replacement.utf8)); try overwrite.close()
require(tail.update() == .match, "in-place log rewrite detected even when file grew")
let duplicate = temporary.appendingPathComponent("containers/UUID2")
try manager.copyItem(at: container, to: duplicate)
require(FortnitePresenceLog.locate(containers: temporary.appendingPathComponent("containers")) == nil, "ambiguous containers do not guess")
try manager.removeItem(at: logURL)
try manager.createSymbolicLink(at: logURL, withDestinationURL: duplicate.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/FortniteGame.log"))
let linkedLog = FortnitePresenceLog(started: started, logURL: logURL)
require(linkedLog.update() == .playing, "symlink log rejected")
let activity = FortnitePresence.activity(phase: .match, started: started)
require((activity["assets"] as? [String: String])?["large_image"] == FortnitePresence.artworkURL, "current purple app icon")
require(FortnitePresence.artworkURL.hasPrefix("https://raw.githubusercontent.com/JustPatrox/FnMacInstaller/"), "pinned public artwork source")
require(Set(activity.keys) == ["type", "details", "state", "timestamps", "assets", "instance"], "presence allowlist")
require(activity["state"] as? String == "In a Match", "match presence")
let lockDirectory = temporary.appendingPathComponent("locks")
try manager.createDirectory(at: lockDirectory, withIntermediateDirectories: true)
let first = DiscordPresenceMonitor(app: .current, lockDirectory: lockDirectory)
require(first != nil, "monitor lock acquired")
require(DiscordPresenceMonitor(app: .current, lockDirectory: lockDirectory) == nil, "duplicate monitor rejected")
withExtendedLifetime(first) {}

// Exact templates observed in the game's shipping log, with private identifiers replaced.
let richLog = FortnitePresenceLog(started: started)
richLog.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
richLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=2[LinkOptions] MaxPartySize=2[LinkOptions:Squad]"))
richLog.consume(line("LogMatchmaking: [MemberCoordinator:TEST][init_succeeded] GroupMembers=[MCP:1 (PRIVATE_A),MCP:2 (PRIVATE_B)]"))
require(richLog.context.mode == .battleRoyale && richLog.context.squadCapacity == 2, "observed lobby mode/capacity")
require(richLog.context.partySize == 2 && richLog.context.partyCapacity == 2, "observed group count, no identifiers retained")
richLog.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_NoBuildBR_Solo]"))
require(richLog.context.mode == .zeroBuild && richLog.context.squadCapacity == 1, "selected lobby product preload")
richLog.consume(line("LogStreaming: Loading arbitrary Playlist_DefaultSquad"))
require(richLog.context.mode == .zeroBuild, "generic asset loading is not selected mode evidence")
richLog.consume(line("LogMatchmaking: [MatchmakingClient:TEST][register] AccountId=[DO_NOT_PUBLISH]"))
require(richLog.phase == .queued, "queue transition")
richLog.consume(line("LogMatchmaking: [MatchmakingClient:TEST][client_match_assigned]"))
require(richLog.phase == .joining, "match found transition")
richLog.consume(line("LogMatchmaking: [FortLinksMatchmaking:TEST][squadfill_source] LinkCode [playlist_nobuildbr_solo]"))
richLog.consume(line("LogFort: PLAYLIST: Playlist Object replicated to client PlaylistName is Playlist_NoBuildBR_Solo (Client Only)"))
richLog.consume(line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play"))
require(richLog.context.mode == .zeroBuild && richLog.context.squadCapacity == 1, "actual Zero Build playlist")
require(richLog.context.matchStarted != nil, "match timer starts at observed world event")
let matchStart = richLog.context.matchStarted
richLog.consume(line("LogWorld: Bringing World /Vega_Map/Maps/SubMap.SubMap up for play"))
require(richLog.context.matchStarted == matchStart, "streamed subworld does not reset match clock")
var rich = richLog.context; rich.partySize = 1; rich.pass = .free
let freeActivity = FortnitePresence.activity(context: rich, started: started)
let freeAssets = freeActivity["assets"] as! [String: String]
require(freeAssets["small_image"] == "freepass" && freeAssets["small_text"] == "Free Pass", "original free pass badge")
require(freeActivity["details"] as? String == "Zero Build - Solo", "original-style mode line")
require((freeActivity["party"] as? [String: [Int]])?["size"] == [1,1], "party size and capacity")
require((freeActivity["timestamps"] as? [String: Int])?["start"] == Int(matchStart!.timeIntervalSince1970), "match timer payload")
rich.pass = .premium; rich.level = 42
let premiumAssets = FortnitePresence.activity(context: rich, started: started)["assets"] as! [String: String]
require(premiumAssets["small_image"] == "battlepass" && premiumAssets["small_text"] == "Battle Pass | Level 42", "original premium badge and confirmed level renderer")
rich.pass = nil
require((FortnitePresence.activity(context: rich, started: started)["assets"] as? [String: String])?["small_image"] == nil, "unknown pass is not guessed")
rich.partySize = 3; rich.partyCapacity = 1
require(FortnitePresence.activity(context: rich, started: started)["party"] == nil, "conflicting party values omitted")
richLog.consume(line("LogFort: PLAYLIST: PlaylistName is Unknown_Personal_Island_Code"))
require(richLog.context.mode == nil && richLog.context.partyCapacity == nil, "unknown playlist never leaks island code or old mode")
richLog.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
require(richLog.context.matchStarted == nil, "return to lobby resets match timer")

let firstPerson = FortnitePresenceLog(started: started)
firstPerson.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_brotherbouquet v1 PlayersPerSquad=1[LinkOptions] MaxPartySize=1[LinkOptions:Squad]"))
require(firstPerson.context.mode == .zeroBuild,"44.00 first-person experience is Zero Build")
firstPerson.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_BrotherBouquet_NoBuild_Solo]"))
firstPerson.consume(line("LogFort: PLAYLIST: Playlist Object replicated to client PlaylistName is Playlist_BrotherBouquet_NoBuild_Solo (Client Only)"))
require(FortnitePresence.activity(context:firstPerson.context,started:started)["details"] as? String == "Zero Build - Solo","44.00 first-person playlist retained")
firstPerson.consume(line("LogFort: PLAYLIST: PlaylistName is Unknown_Private_NoBuild_Solo"))
require(firstPerson.context.mode == nil,"unknown NoBuild strings are not guessed")
let suiteName = "FnMacPresenceTests-" + UUID().uuidString
let preferences = UserDefaults(suiteName: suiteName)!
defer { preferences.removePersistentDomain(forName: suiteName) }
let gameFixture = temporary.appendingPathComponent("Game.app")
try manager.createDirectory(at: gameFixture, withIntermediateDirectories: true)
try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString":"44.00"], format:.xml, options:0).write(to:gameFixture.appendingPathComponent("Info.plist"))
require(FortnitePresence.confirmedPass(game: gameFixture, defaults: preferences) == nil, "initial pass unknown")
try FortnitePresence.confirmPass(.free, game: gameFixture, defaults: preferences)
require(FortnitePresence.confirmedPass(game: gameFixture, defaults: preferences) == .free, "explicit user-confirmed free pass")
try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString":"45.00"], format:.xml, options:0).write(to:gameFixture.appendingPathComponent("Info.plist"))
require(FortnitePresence.confirmedPass(game: gameFixture, defaults: preferences) == nil, "confirmation expires on game version change")
preferences.set(["kind":"premium", "gameVersion":"45.00", "confirmedAt":Date().addingTimeInterval(-31*86400)], forKey:"DiscordBattlePassConfirmation")
require(FortnitePresence.confirmedPass(game: gameFixture, defaults: preferences) == nil, "old pass confirmation expires")
try FortnitePresence.confirmPass(nil, game: gameFixture, defaults: preferences)
require(FortnitePresence.confirmedPass(game: gameFixture, defaults: preferences) == nil, "automatic unknown state restored")
let serialized = String(data: try JSONSerialization.data(withJSONObject: freeActivity), encoding: .utf8)!
require(!serialized.contains("PRIVATE_") && !serialized.contains("DO_NOT_PUBLISH") && !serialized.contains("secrets"), "no account/party identifiers or fake join secret")
print("DISCORD_ORIGINAL_STYLE_TESTS=PASS")
var handedOff = false
DispatchQueue.global(qos: .utility).async {
    DiscordPresenceMonitor.performOnMain {
        require(Thread.isMainThread, "launch-completion timer handed to main run loop")
        handedOff = true
    }
}
let handoffDeadline = Date().addingTimeInterval(2)
while !handedOff && Date() < handoffDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
require(handedOff, "background launch callback dispatched to main")
print("DISCORD_MAIN_RUNLOOP_HANDOFF=PASS")

print("DISCORD_STATE_TESTS=PASS")
