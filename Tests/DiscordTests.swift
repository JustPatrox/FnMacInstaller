import AppKit
import Foundation
import Darwin

// Explicit metadata fixture; production contains no fixed ID/name mapping.
func fixtureLog(started: Date, logURL: URL? = nil, logLocator: (() -> URL?)? = nil) -> FortnitePresenceLog {
 let experiences=["experience_br":"Battle Royale","experience_brotherbouquet":"Battle Royale First-Person"]
 let playlists=["playlist_nobuildbr_solo":"Zero Build - Solo","playlist_brotherbouquet_nobuild_solo":"Zero Build - Solo"]
 return FortnitePresenceLog(started:started,logURL:logURL,logLocator:logLocator,
  experienceTitle:{experiences[$0]},playlistTitle:{playlists[$0]})
}

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { print("DISCORD_TEST_FAIL=" + message); exit(1) }
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--replay-safe", let epoch = Double(CommandLine.arguments[3]) {
    let log = fixtureLog(started: Date(timeIntervalSince1970: epoch), logURL: URL(fileURLWithPath: CommandLine.arguments[2]))
    for _ in 0..<8 { _ = log.update() }
    var context = log.context; context.pass = .free
    let activity = FortnitePresence.activity(context: context, started: Date(timeIntervalSince1970: epoch))
    print(String(data: try JSONSerialization.data(withJSONObject: activity, options: [.sortedKeys]), encoding: .utf8)!)
    exit(0)
}
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--inspect" {
    guard let pid = Int32(CommandLine.arguments[2]), let app = NSRunningApplication(processIdentifier: pid), let started = app.launchDate else { print("GAME_PROCESS_NOT_FOUND"); exit(1) }
    let log = fixtureLog(started: started)
    print("LAUNCH_EPOCH=\(started.timeIntervalSince1970)")
    print("LOG_DISCOVERED=\(FortnitePresenceLog.locate() != nil)")
    print("LOG_PHASE=" + log.update().rawValue)
    exit(0)
}
let festivalData = Data(#"{"a":{"track":{"sn":"first","tt":"First","an":"Artist A","dn":104,"au":"https://cdn2.unrealengine.com/a.jpg"}},"b":{"track":{"sn":"next","tt":"Next","an":"Artist B","dn":230,"au":"https://cdn2.unrealengine.com/b.jpg"}},"c":{"track":{"sn":"third","tt":"No art","an":"Artist C","au":"https://cdn2.unrealengine.com.example.org/track.jpg"}},"d":{"track":{"sn":"bad","tt":"bad\nlabel","an":"Artist D"}}}"#.utf8)
let festivalRows = FortniteModeNames.festivalTracks(festivalData)!
let festivalState = "LogPilgrimQuickplayStateMachine: Display: (Client -1)Entering Pilgrim Quickplay state EPilgrimQuickplayState::"
let festivalWorld = "LogWorld: Bringing World /SparksLobby/Map/Sparks_EmptyLevel.Sparks_EmptyLevel up for play"
let playingSong = "LogSparksMediaStreamer: [3e07] Playing song "
let stoppingSong = "LogSparksMediaStreamer: [3e7b] Stopping song "
if CommandLine.arguments.count > 2 && CommandLine.arguments[1] == "--client" {
    let connection = DiscordRPC()
    do {
        try connection.connect(path: CommandLine.arguments[2])
        if CommandLine.arguments.last == "--handshake" { print("RPC_READY"); exit(0) }
        try connection.setActivity(pid: getpid(), activity: FortnitePresence.activity(phase: .lobby, started: Date(timeIntervalSince1970: 1_700_000_000)))
        print("RPC_ACTIVITY_ACK")
        if CommandLine.arguments.last == "--festival" {
            for (code,t) in [("first",1700000001),("next",1700000105)] {
                let performance = FortnitePresence.Performance(track:festivalRows[code]!,started:Date(timeIntervalSince1970:Double(t)))
                let card = FortnitePresence.activity(context:.init(phase:.match,performance:performance),started:.distantPast)
                try connection.setActivity(pid:getpid(),activity:card)
            }
        }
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
let state = fixtureLog(started: started)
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
let finderReader = fixtureLog(started:started,logLocator:{ finderLog })
require(finderReader.update() == .lobby && finderReader.context.variantName == "Zero Build - Solo","verified launch container restores mode without metadata")
require(FortnitePresence.activity(context:finderReader.context,started:started)["details"] as? String == "Zero Build - Solo","Finder activity includes mode details")
// A temporarily missing file must retry the same verified launch, not fall back
// to an ambiguous container scan or retain another game's context.
let lateLog = finderRoot.appendingPathComponent("Data/Documents/FortniteGame/Saved/Logs/Late.log")
let lateReader = fixtureLog(started:started,logLocator:{lateLog})
require(lateReader.update() == .playing,"missing verified log stays unknown")
try Data((finderLines.joined(separator:"\n")+"\n").utf8).write(to:lateLog)
Thread.sleep(forTimeInterval:1.05)
require(lateReader.update() == .lobby && lateReader.context.variantName == "Zero Build - Solo","late log discovery retries verified launch")
let tail = fixtureLog(started: started, logURL: logURL)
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
let linkedLog = fixtureLog(started: started, logURL: logURL)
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
let richLog = fixtureLog(started: started)
richLog.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
richLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=2[LinkOptions] MaxPartySize=2[LinkOptions:Squad]"))
richLog.consume(line("LogMatchmaking: [MemberCoordinator:TEST][init_succeeded] GroupMembers=[MCP:1 (PRIVATE_A),MCP:2 (PRIVATE_B)]"))
require(richLog.context.modeName == "Battle Royale" && richLog.context.squadCapacity == 2, "observed lobby mode/capacity")
require(richLog.context.partySize == 2 && richLog.context.partyCapacity == 2, "observed group count, no identifiers retained")
richLog.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_NoBuildBR_Solo]"))
require(richLog.context.variantName == "Zero Build - Solo" && richLog.context.squadCapacity == nil, "selected lobby product preload")
richLog.consume(line("LogStreaming: Loading arbitrary Playlist_DefaultSquad"))
require(richLog.context.variantName == "Zero Build - Solo", "generic asset loading is not selected mode evidence")
richLog.consume(line("LogMatchmaking: [MatchmakingClient:TEST][register] AccountId=[DO_NOT_PUBLISH]"))
require(richLog.phase == .queued, "queue transition")
richLog.consume(line("LogMatchmaking: [MatchmakingClient:TEST][client_match_assigned]"))
require(richLog.phase == .joining, "match found transition")
richLog.consume(line("LogMatchmaking: [FortLinksMatchmaking:TEST][squadfill_source] LinkCode [playlist_nobuildbr_solo]"))
richLog.consume(line("LogFort: PLAYLIST: Playlist Object replicated to client PlaylistName is Playlist_NoBuildBR_Solo (Client Only)"))
richLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=1[LinkOptions] MaxPartySize=1[LinkOptions]"))
richLog.consume(line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play"))
require(richLog.context.variantName == "Zero Build - Solo" && richLog.context.squadCapacity == 1, "actual playlist and observed capacity, not an ID suffix guess")
require(richLog.context.matchStarted != nil, "match timer starts at observed world event")
let matchStart = richLog.context.matchStarted
richLog.consume(line("LogWorld: Bringing World /Vega_Map/Maps/SubMap.SubMap up for play"))
require(richLog.context.matchStarted == matchStart, "streamed subworld does not reset match clock")
var rich = richLog.context; rich.partySize = 1; rich.pass = .free
let freeActivity = FortnitePresence.activity(context: rich, started: started)
let freeAssets = freeActivity["assets"] as! [String: String]
require(freeAssets["small_image"] == "freepass" && freeAssets["small_text"] == "Free Pass", "original free pass badge")
require(freeActivity["details"] as? String == "Battle Royale", "original-style mode line")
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
require(richLog.context.variantName == nil && richLog.context.partyCapacity == nil, "unknown playlist never leaks island code or old mode")
richLog.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
require(richLog.context.matchStarted == nil, "return to lobby resets match timer")

let firstPerson = fixtureLog(started: started)
firstPerson.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_brotherbouquet v1 PlayersPerSquad=1[LinkOptions] MaxPartySize=1[LinkOptions:Squad]"))
require(firstPerson.context.modeName == "Battle Royale First-Person","44.00 first-person has its own mode")
firstPerson.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_BrotherBouquet_NoBuild_Solo]"))
firstPerson.consume(line("LogFort: PLAYLIST: Playlist Object replicated to client PlaylistName is Playlist_BrotherBouquet_NoBuild_Solo (Client Only)"))
require(FortnitePresence.activity(context:firstPerson.context,started:started)["details"] as? String == "Battle Royale First-Person","44.00 first-person playlist retained")
firstPerson.consume(line("LogFort: PLAYLIST: PlaylistName is Unknown_Private_NoBuild_Solo"))
require(firstPerson.context.variantName == nil,"unknown NoBuild strings are not guessed")

let canceledQueue = fixtureLog(started:started)
canceledQueue.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_A][register]"))
require(canceledQueue.phase == .queued,"registered queue entered")
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_A][unregister]"))
require(canceledQueue.phase == .lobby,"unregister cancels queue without another world load")
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_OLD][register]"))
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_NEW][register]"))
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_OLD][unregister]"))
require(canceledQueue.phase == .queued,"old coordinator cancellation does not cancel new queue")
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_NEW][client_match_assigned]"))
canceledQueue.consume(line("LogMatchmaking: [MatchmakingClient:CLIENT_NEW][unregister]"))
require(canceledQueue.phase == .joining,"unregister during assignment is not lobby")
canceledQueue.consume(line("LogMatchmaking: [MemberCoordinator:GROUP][shutdown_await_canceled] BarrierId=[ReadyUp]"))
require(canceledQueue.phase == .lobby,"explicit ready-up cancellation returns lobby")
canceledQueue.consume(line("LogWorld: Bringing World /Vega_Map/Maps/Vega_Terrain.Vega_Terrain up for play"))
canceledQueue.consume(line("LogMatchmaking: [MemberCoordinator:GROUP][shutdown_await_canceled] BarrierId=[ReadyUp]"))
require(canceledQueue.phase == .match,"late ready-up cleanup does not erase a real match")
firstPerson.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_BrotherBouquet_NoBuild_Solo]"))
firstPerson.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=1[LinkOptions] MaxPartySize=1[LinkOptions]"))
require(firstPerson.context.modeName == "Battle Royale","switch from first-person to BR clears first-person mode")
firstPerson.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_NoBuildBR_Solo]"))
firstPerson.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=2[LinkOptions] MaxPartySize=2[LinkOptions]"))
require(firstPerson.context.variantName == "Zero Build - Solo","same BR experience retains explicitly selected Zero Build")
require(!DiscordPollingActivity.options.contains(.idleSystemSleepDisabled),"RPC polling lease permits idle system sleep")
var pollingBegins=0,pollingEnds=0
let polling=DiscordPollingActivity(begin:{_,_ in pollingBegins+=1;return NSObject()},end:{_ in pollingEnds+=1})
polling.start();polling.start();require(pollingBegins==1,"polling activity is not duplicated")
polling.stop();polling.stop();require(pollingEnds==1,"polling activity releases exactly once")
polling.start();polling.stop();require(pollingBegins==2 && pollingEnds==2,"polling activity restart releases token")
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

let publicExperience = Data(#"{"code":"experience_future_987","title":"Future Tournament α"}"#.utf8)
require(FortniteModeNames.experience(publicExperience,code:"EXPERIENCE_FUTURE_987") == "Future Tournament α","arbitrary official metadata code is supported")
require(FortniteModeNames.experience(publicExperience,code:"experience_other") == nil,"response must match requested public code")
require(FortniteModeNames.title("bad\nname") == nil && FortniteModeNames.title(String(repeating:"x",count:129)) == nil,"remote title bounds and control filtering")
require(FortniteModeNames.key("../../account") == nil && FortniteModeNames.key("private@example.com") == nil,"only public identifier syntax")
let publicPlaylists=Data(#"{"status":200,"data":[{"id":"Playlist_Future_987","name":"Entirely New Variant"}]}"#.utf8)
require(FortniteModeNames.playlists(publicPlaylists)?["playlist_future_987"] == "Entirely New Variant","unlisted catalog variant is not limited to known modes")
var dynamicNames=["experience_future_987":"Future Tournament α","experience_other_654":"Different New Game"]
let dynamicLog=FortnitePresenceLog(started:started,experienceTitle:{dynamicNames[$0]})
dynamicLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_future_987 v1"))
require(dynamicLog.context.modeName == "Future Tournament α","runtime title comes from metadata provider")
dynamicLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_other_654 v1"))
dynamicNames["experience_future_987"]="Late response for prior selection";dynamicLog.refreshNames()
require(dynamicLog.context.modeName == "Different New Game","late old result cannot overwrite selected mode")
dynamicNames["experience_other_654"]="Renamed by Publisher";dynamicLog.refreshNames()
require(dynamicLog.context.modeName == "Renamed by Publisher","metadata refresh needs no new game event or code patch")
dynamicLog.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_unresolved_321 v1"))
require(FortnitePresence.activity(context:dynamicLog.context,started:started)["details"] as? String == "Fortnite","missing metadata never reuses old mode or exposes raw code")
let modeCache=temporary.appendingPathComponent("public-mode-cache");try manager.createDirectory(at:modeCache,withIntermediateDirectories:true)
let cacheFile=modeCache.appendingPathComponent("names-v1.json")
let cacheObject:[String:Any] = ["savedAt":Date().timeIntervalSince1970,"experiences":["experience_future_987":"Cached Public Name"],"playlists":["playlist_future_987":"Cached Public Variant"]]
try JSONSerialization.data(withJSONObject:cacheObject).write(to:cacheFile)
let offlineNames=FortniteModeNames(cacheDirectory:modeCache,networkEnabled:false)
require(offlineNames.experienceTitle("experience_future_987") == "Cached Public Name" && offlineNames.playlistTitle("playlist_future_987") == "Cached Public Variant","offline public cache without network or game credentials")
let symlinkCache=temporary.appendingPathComponent("symlink-mode-cache");try manager.createDirectory(at:symlinkCache,withIntermediateDirectories:true)
try manager.createSymbolicLink(at:symlinkCache.appendingPathComponent("names-v1.json"),withDestinationURL:cacheFile)
require(FortniteModeNames(cacheDirectory:symlinkCache,networkEnabled:false).experienceTitle("experience_future_987") == nil,"cache symlinks are not followed")
print("DISCORD_DYNAMIC_MODE_METADATA=PASS")
print("DISCORD_STATE_TESTS=PASS")

do {
    let content = temporary.appendingPathComponent("festival.log")
    try Data().write(to:content)
    let writer = try FileHandle(forWritingTo:content)
    defer { try? writer.close() }
    var catalog = festivalRows
    let reader = FortnitePresenceLog(started:started,logURL:content,festivalTrack:{id in id.flatMap {catalog[$0]}})
    func add(_ body:String, _ offset:TimeInterval = 0) throws {
        try writer.write(contentsOf:Data((line(body,at:started.addingTimeInterval(offset)) + "\n").utf8))
        _ = reader.update()
    }
    func card() -> [String:Any] { FortnitePresence.activity(context:reader.context,started:started) }
    require(catalog.count == 3 && catalog["third"]?.cover == nil && catalog["bad"] == nil,"festival catalog validation")
    let long = FortnitePresence.Track(title:String(repeating:"🎶",count:60),artist:"Artist",cover:nil,seconds:nil)
    require(long.caption.utf8.count <= 128 && long.caption.hasSuffix("…"),"festival caption boundaries")
    try add("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play")
    try add(playingSong+"first")
    require(reader.context.performance == nil,"lobby music is not Festival gameplay")
    try add("LogLoad: LoadMap: /SparksLobby/Map/Sparks_EmptyLevel")
    try add(festivalWorld)
    try add(festivalState+"Pregame")
    try add(playingSong+"first")
    require(reader.phase == .match && reader.inFestival && reader.context.performance == nil,"Festival singular Map and no preview")
    try add(festivalState+"SongGameplay",1)
    try add("LogPilgrimMusicBattle: Client -1 received song to play: first - PilgrimSongMetadata_42",1)
    try add("LogSparksMediaStreamer: [3cb6] Preparing song next",1)
    require(reader.context.performance == nil,"preload does not publish a song")
    try add("LogSparksSongPlayerPlayCoordinator: [3c6b] (Client -1): Starting to play song at time: 62.68",2)
    let original = reader.context.performance
    require(original?.track == catalog["first"],"coordinator starts only confirmed performance")
    try add(playingSong+"first with VUID PRIVATE_TEST_VALUE",3)
    require(reader.context.performance == original,"redundant playback does not reset the clock")
    try add(playingSong+"next",6)
    try add(stoppingSong+"first, from state ESparksStreamerStatus::Streaming",7)
    require(card()["state"] as? String == "Next by Artist B" && card()["details"] as? String == "Playing Festival","new song replaces old song")
    require((card()["assets"] as? [String:String])?["large_image"] == "https://cdn2.unrealengine.com/b.jpg","correct track artwork")
    require(abs(reader.context.performance!.started.timeIntervalSince(original!.started) - 4) < 0.01,"timestamps track playback, not session")
    try add(stoppingSong+"next, from state ESparksStreamerStatus::Streaming",8)
    require(reader.context.performance == nil,"matching stop clears the song")
    try add(playingSong+"first",9)
    require(reader.context.performance!.started > original!.started,"explicit replay resets the timer")
    try add(playingSong+"missing",10)
    require(reader.context.performance == nil && !String(describing:card()).contains("missing"),"unknown song clears art and keeps raw ID local")
    catalog["missing"] = catalog["third"]
    _ = reader.update()
    require(card()["state"] as? String == "No art by Artist C" && (card()["assets"] as? [String:String])?["large_image"] == FortnitePresence.artworkURL,"late lookup and native fallback image")
    try add(festivalState+"Results",11)
    require(reader.context.performance == nil,"results clear the song")
    try add("LogPilgrimMusicBattle: Client -1 received song to play: next - PilgrimSongMetadata_12",12)
    require(reader.context.performance == nil,"next song waits for gameplay")
    try add(festivalState+"SongGameplay",12)
    try add("LogSparksSongPlayerPlayCoordinator: [3c6b] (Client -1): Starting to play song at time: 330.40",13)
    require(reader.context.performance?.track == catalog["next"],"song identified before state transition")
    try add(playingSong+"next",13)
    try add("LogLoad: LoadMap: /Game/Maps/Frontend",14)
    require(!reader.inFestival && reader.context.performance == nil,"travel ends Festival")
    try add("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play",15)
    require(card()["state"] as? String == "In Lobby","lobby restored without a stale song")
    try festivalData.write(to:temporary.appendingPathComponent("festival-v1.json"))
    let offline = FortniteModeNames(cacheDirectory:temporary,networkEnabled:false)
    require(offline.festivalTrack("first") == catalog["first"],"offline festival catalog")
    print("FESTIVAL_ACTIVITY_TESTS=PASS")
}
