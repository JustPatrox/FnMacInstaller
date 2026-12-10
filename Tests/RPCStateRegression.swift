import Foundation
import Darwin

// Explicit metadata fixture; production contains no fixed ID/name mapping.
func fixtureLog(started: Date, logURL: URL? = nil, logLocator: (() -> URL?)? = nil) -> FortnitePresenceLog {
 let experiences=["experience_br":"Battle Royale","experience_brotherbouquet":"Battle Royale First-Person"]
 let playlists=["playlist_nobuildbr_solo":"Zero Build - Solo","playlist_brotherbouquet_nobuild_solo":"Zero Build - Solo"]
 return FortnitePresenceLog(started:started,logURL:logURL,logLocator:logLocator,
  experienceTitle:{experiences[$0]},playlistTitle:{playlists[$0]})
}
let now=Date(),started=now.addingTimeInterval(-2)
let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=TimeZone(secondsFromGMT:0);f.dateFormat="yyyy.MM.dd-HH.mm.ss:SSS"
func line(_ s:String)->String{"["+f.string(from:now)+"][001]"+s}
let state=fixtureLog(started:started)
state.consume(line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play"))
state.consume(line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_BrotherBouquet_NoBuild_Solo]"))
let named=FortnitePresence.activity(context:state.context,started:started)["details"] as? String == "Zero Build - Solo"
print("DYNAMIC_PLAYLIST_METADATA_TITLE="+(named ? "PASS":"FAIL"))
state.consume(line("LogMatchmaking: [MatchmakingClient:CURRENT][register]"))
state.consume(line("LogMatchmaking: [MatchmakingClient:CURRENT][unregister]"))
let canceled=state.phase == .lobby
print("CANCEL_QUEUE_RETURNS_LOBBY="+(canceled ? "PASS":"FAIL"))
state.consume(line("LogFortMatchSettings: LogClientMatchSettings: link experience_br v18 PlayersPerSquad=1[LinkOptions] MaxPartySize=1[LinkOptions]"))
let switched=state.context.modeName == "Battle Royale"
print("SWITCHED_MODE_REPLACES_PREVIOUS="+(switched ? "PASS":"FAIL"))
// Split a real transition across two polls, then hide a valid-looking suffix
// inside a long, unrelated line crossing the reader's 256 KiB chunk boundary.
let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer {try? FileManager.default.removeItem(at:url)}
let lobbyLine=Data((line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play")+"\n").utf8)
let matchLine=Data((line("LogWorld: Bringing World /Game/Maps/A.A up for play")+"\n").utf8)
let probe=fixtureLog(started:started,logURL:url)
try Data(lobbyLine.prefix(29)).write(to:url)
_ = probe.update()
let handle=try FileHandle(forWritingTo:url);try handle.seekToEnd()
try handle.write(contentsOf:lobbyLine.dropFirst(29));_ = probe.update()
let splitOK=probe.phase == .lobby
try handle.write(contentsOf:Data(repeating:65,count:262144))
try handle.write(contentsOf:matchLine);_ = probe.update()
let ignoredSuffix=probe.phase == .lobby
try handle.write(contentsOf:matchLine);try handle.close()
_ = probe.update()
let nextOK=probe.phase == .match
print("SPLIT_LINE_AND_LONG_LINE_RESYNC="+(splitOK && ignoredSuffix && nextOK ? "PASS":"FAIL"))
exit(named && canceled && switched && splitOK && ignoredSuffix && nextOK ? 0:1)
