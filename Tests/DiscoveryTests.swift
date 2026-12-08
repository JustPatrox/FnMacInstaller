import Foundation
import Darwin
func check(_ ok: Bool,_ label: String) { print(label + "=" + (ok ? "PASS" : "FAIL")); if !ok { exit(1) } }
let fm = FileManager.default
let uuid = UUID().uuidString
let identifier = "local.fnmacinstaller.discoveryfixture." + uuid
let container = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers/" + uuid)
let home = container.appendingPathComponent("Data")
let metadata = container.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")
try fm.createDirectory(at:home,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
defer { try? fm.removeItem(at:container) }
check(!fm.fileExists(atPath:metadata.path),"FIXTURE_METADATA_UNAVAILABLE")
let channel = String(UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased().prefix(12))
let child = Process(), pipe = Pipe()
child.executableURL = URL(fileURLWithPath:CommandLine.arguments[1]);child.arguments = [home.path]
var env = ProcessInfo.processInfo.environment;env["FNMAC_SESSION_CHANNEL"] = channel
child.environment = env;child.standardInput = pipe
try child.run()
var discovered: URL?
let deadline = Date().addingTimeInterval(3)
repeat {
    discovered = FnMacSessionDiscoverHome(channel,child.processIdentifier)
    if discovered == nil { usleep(10000) }
} while discovered == nil && Date() < deadline
#if BASELINE
let actual = SessionBroker.containerHome(identifier:identifier)
#else
let actual = discovered
#endif
let result = actual?.standardizedFileURL == home.standardizedFileURL
print("HOME_DISCOVERY_WITHOUT_METADATA=" + (result ? "PASS" : "FAIL"))
check(FnMacSessionDiscoverHome("bad",child.processIdentifier) == nil,"INVALID_CHANNEL_REJECTED")
check(FnMacSessionDiscoverHome(channel,child.processIdentifier+1) == nil,"WRONG_PROCESS_ANNOUNCEMENT_REJECTED")
if discovered != nil {
    try fm.removeItem(at:home)
    try fm.createSymbolicLink(at:home,withDestinationURL:fm.temporaryDirectory)
    check(FnMacSessionDiscoverHome(channel,child.processIdentifier) == nil,"SYMLINK_HOME_REJECTED")
    try fm.removeItem(at:home)
}
try pipe.fileHandleForWriting.write(contentsOf:Data([10]));try pipe.fileHandleForWriting.close();child.waitUntilExit()
check(child.terminationStatus == 0,"RENDEZVOUS_CHILD_EXITED")
try fm.removeItem(at:container)
exit(result ? 0 : 1)
