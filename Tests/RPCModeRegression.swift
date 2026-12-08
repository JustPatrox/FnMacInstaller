import Foundation
import Darwin

// Explicit metadata fixture; production contains no fixed ID/name mapping.
func fixtureLog(started: Date, logURL: URL? = nil, logLocator: (() -> URL?)? = nil) -> FortnitePresenceLog {
 let experiences=["experience_br":"Battle Royale","experience_brotherbouquet":"Battle Royale First-Person"]
 let playlists=["playlist_nobuildbr_solo":"Zero Build - Solo","playlist_brotherbouquet_nobuild_solo":"Zero Build - Solo"]
 return FortnitePresenceLog(started:started,logURL:logURL,logLocator:logLocator,
  experienceTitle:{experiences[$0]},playlistTitle:{playlists[$0]})
}
let fm=FileManager.default
let root=fm.temporaryDirectory.appendingPathComponent("FnMacRPCMode-"+UUID().uuidString)
try fm.createDirectory(at:root,withIntermediateDirectories:true)
let started=Date().addingTimeInterval(-2)
let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.timeZone=TimeZone(secondsFromGMT:0);formatter.dateFormat="yyyy.MM.dd-HH.mm.ss:SSS"
func line(_ s:String)->String{"["+formatter.string(from:Date())+"][001]"+s+"\n"}
let log=root.appendingPathComponent("UUID/Data/Documents/FortniteGame/Saved/Logs/FortniteGame.log")
try fm.createDirectory(at:log.deletingLastPathComponent(),withIntermediateDirectories:true)
let lobby=line("LogWorld: Bringing World /Game/Maps/Frontend.Frontend up for play")
try Data((lobby+line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_NoBuildBR_Solo]")).utf8).write(to:log)
#if FIXED_RPC
let reader=fixtureLog(started:started,logLocator:{log})
#else
let legacy=FortnitePresenceLog.locate(containers:root)
let reader=fixtureLog(started:started,logURL:legacy ?? root.appendingPathComponent("not-discovered.log"))
#endif
_ = reader.update()
let found=reader.context.variantName == "Zero Build - Solo" && FortnitePresence.activity(context:reader.context,started:started)["details"] as? String == "Zero Build - Solo"
print("VERIFIED_CONTAINER_MODE="+(found ? "PASS":"FAIL"))
try Data((lobby+line("LogFortPreloadManager: OnPreloadStarted Product.BR [Playlist_BrotherBouquet_NoBuild_Solo]")).utf8).write(to:log)
let current=fixtureLog(started:started,logURL:log);_ = current.update()
let recognized=current.context.variantName == "Zero Build - Solo" && current.context.squadCapacity == nil
print("CURRENT_FIRST_PERSON_PLAYLIST="+(recognized ? "PASS":"FAIL"))
try fm.removeItem(at:root)
exit(found && recognized ? 0:1)
