import Foundation
import Darwin

struct TestFailure: Error {}
let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("FnMacInstallTests-"+UUID().uuidString+".noindex")
try fm.createDirectory(at:root,withIntermediateDirectories:true)
defer { try? fm.removeItem(at:root) }
func expect(_ value: Bool, _ name: String) { if !value { fatalError(name) }; print(name+"=PASS") }
func rejects(_ name: String, _ body: () throws -> Void) {
    do { try body();fatalError(name+" unexpectedly succeeded") } catch { print(name+"=PASS") }
}
func fixture(_ name: String, _ value: String) throws -> URL {
    let url=root.appendingPathComponent(name)
    try fm.createDirectory(at:url.appendingPathComponent("Contents"),withIntermediateDirectories:true)
    try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacinstaller.fortnite"],format:.xml,options:0).write(to:url.appendingPathComponent("Contents/Info.plist"))
    try Data(value.utf8).write(to:url.appendingPathComponent("marker"));return url
}
func marker(_ url: URL) throws -> String { try String(contentsOf:url.appendingPathComponent("marker"),encoding:.utf8) }
let target=root.appendingPathComponent("Fortnite.app")
let first=try fixture("First.app","first")
try InstallTransaction.commit(first,to:target,approved:nil,verify:{_ in})
expect(try marker(target)=="first","INITIAL_INSTALL")
let second=try fixture("Second.app","second")
rejects("REPLACEMENT_REQUIRES_APPROVAL") { try InstallTransaction.commit(second,to:target,approved:nil,verify:{_ in}) }
let id=try InstallTransaction.existing(at:target)
try InstallTransaction.commit(second,to:target,approved:id,verify:{expect(try marker($0)=="second","VERIFIES_NEW_DESTINATION")})
expect(try marker(target)=="second" && !fm.fileExists(atPath:root.appendingPathComponent("Fortnite (2).app").path),"SAME_PATH_REPLACEMENT")
let preserved=try InstallTransaction.existing(at:target)
let third=try fixture("Third.app","third")
rejects("BACKUP_FAILURE_ROLLBACK") { try InstallTransaction.commit(third,to:target,approved:preserved,verify:{_ in},fault:{throw TestFailure()}) }
expect(try marker(target)=="second" && InstallTransaction.existing(at:target)==preserved,"PREVIOUS_INODE_RESTORED")
rejects("VERIFICATION_FAILURE_ROLLBACK") { try InstallTransaction.commit(third,to:target,approved:preserved,verify:{_ in throw TestFailure()}) }
expect(try marker(target)=="second","PREVIOUS_CONTENT_RESTORED")
expect(try fm.contentsOfDirectory(atPath:root.path).allSatisfy{!$0.hasPrefix(".FnMacPrevious-")},"NO_SUCCESS_OR_ROLLBACK_BACKUP_LEAK")
let fourth=try fixture("Fourth.app","fourth")
try fm.moveItem(at:target,to:root.appendingPathComponent("Changed.app"))
_ = try fixture("Fortnite.app","outside-change")
rejects("STALE_APPROVAL_REJECTED") { try InstallTransaction.commit(fourth,to:target,approved:preserved,verify:{_ in}) }
expect(try marker(target)=="outside-change","OUTSIDE_CHANGE_PRESERVED")
let link=root.appendingPathComponent("Link.app")
try fm.createSymbolicLink(at:link,withDestinationURL:target)
rejects("LINK_DESTINATION_REJECTED") {_ = try InstallTransaction.existing(at:link)}
let foreign=root.appendingPathComponent("Foreign.app");try fm.createDirectory(at:foreign,withIntermediateDirectories:true)
rejects("UNRELATED_FOLDER_REJECTED") {_ = try InstallTransaction.existing(at:foreign)}

func macho(_ name: String, boundary: UInt32 = 1024, dirtyPadding: Bool = false) throws -> URL {
    var d=Data(count:4096)
    let nameBytes=Data("/usr/lib/libSystem.B.dylib".utf8)+Data([0])
    let commandSize=(24+nameBytes.count+7) & ~7
    for (at,n) in [(0,UInt32(0xfeedfacf)),(4,0x100000c),(8,0),(12,2),(16,2),(20,UInt32(152+commandSize)),(32,0x19),(36,152),(96,1),(152,boundary),(184,0xc),(188,UInt32(commandSize)),(192,24)] { AdapterLoader.put(n,&d,at) }
    d.replaceSubrange(208..<208+nameBytes.count,with:nameBytes)
    if dirtyPadding { d[184+commandSize]=1 }
    d[Int(boundary)]=0x7e
    let u=root.appendingPathComponent(name);try d.write(to:u);return u
}
let executable=try macho("Thin")
let original=try Data(contentsOf:executable)
expect(!AdapterLoader.isLinked(executable),"UNLINKED_HEADER_DETECTED")
try AdapterLoader.link(executable)
let linked=try Data(contentsOf:executable)
expect(AdapterLoader.isLinked(executable),"THREE_DEPENDENCIES_LINKED")
let oldNames=try AdapterLoader.dependencies(AdapterLoader.commands(original))
let newNames=try AdapterLoader.dependencies(AdapterLoader.commands(linked))
expect(Array(newNames.prefix(oldNames.count))==oldNames,"EXISTING_DEPENDENCY_ORDINALS_PRESERVED")
expect(original[1024...]==linked[1024...],"NON_HEADER_BYTES_UNCHANGED")
try AdapterLoader.link(executable)
expect(try Data(contentsOf:executable)==linked,"LINKING_IS_IDEMPOTENT")
let small=try macho("Small",boundary:192)
let smallBefore=try Data(contentsOf:small)
rejects("INSUFFICIENT_PADDING_REJECTED") {try AdapterLoader.link(small)}
expect(try Data(contentsOf:small)==smallBefore,"FAILED_LINK_LEAVES_INPUT_UNCHANGED")
let dirty=try macho("Dirty",dirtyPadding:true)
rejects("NONZERO_PADDING_REJECTED") {try AdapterLoader.link(dirty)}
print("ALL_INSTALL_AND_LOADER_TESTS_PASSED")
