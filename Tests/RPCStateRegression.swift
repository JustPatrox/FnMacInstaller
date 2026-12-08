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
exit(named && canceled && switched ? 0:1)
