import Foundation
import Darwin

let fm=FileManager.default
let root=fm.temporaryDirectory.appendingPathComponent("FnMacOptionalTests-"+UUID().uuidString)
try fm.createDirectory(at:root,withIntermediateDirectories:true)
defer {try? fm.removeItem(at:root)}
func check(_ ok:Bool,_ name:String) {print(name+"="+(ok ? "PASS":"FAIL"));if !ok {exit(1)}}
func reject(_ name:String,_ body:()throws->Void) {do {try body();check(false,name)}catch {check(true,name)}}
func save(_ bytes:Data,_ name:String)throws->URL {let u=root.appendingPathComponent(name);try bytes.write(to:u);return u}
let originalURL=URL(fileURLWithPath:CommandLine.arguments[1])
let bytes=try Data(contentsOf:originalURL)
let originalHash=ReleaseUpdater.hash(bytes)
try OptionalDylibs.validate(bytes)
check(true,"REAL_ARM64_DYLIB_VALIDATED")
let input=try save(bytes,"Harmless.dylib")
let selected=try OptionalDylibs.read(input)
check(selected.name=="Harmless.dylib" && selected.sha256==originalHash,"LOCAL_SELECTION_SNAPSHOT")
try Data("changed after selection".utf8).write(to:input)
check(selected.data==bytes,"SELECTION_BYTES_IMMUTABLE")
let raw=try save(bytes,"Preserved.dylib")
let preserved=try OptionalDylibs.read(raw)
var fat=Data(count:4096+bytes.count)
func big(_ v:UInt32,_ offset:Int,_ data:inout Data) {AdapterLoader.put(v.byteSwapped,&data,offset)}
for (at,n):(Int,UInt32) in [(0,0xcafebabe),(4,1),(8,0x100000c),(12,0),(16,4096),(20,UInt32(bytes.count)),(24,12)] {big(n,at,&fat)}
fat.replaceSubrange(4096..<fat.count,with:bytes)
try OptionalDylibs.validate(fat)
check(try OptionalDylibs.arm64(fat)==bytes,"UNIVERSAL_ARM64_SLICE")
var bad=bytes
AdapterLoader.put(2,&bad,12)
reject("EXECUTABLE_NOT_DYLIB_REJECTED") {try OptionalDylibs.validate(bad)}
bad=bytes;AdapterLoader.put(0x1000007,&bad,4)
reject("WRONG_ARCH_REJECTED") {try OptionalDylibs.validate(bad)}
reject("TRUNCATED_REJECTED") {try OptionalDylibs.validate(Data(bytes.prefix(40)))}
var minimal=Data(count:56)
for (at,n):(Int,UInt32) in [(0,0xfeedfacf),(4,0x100000c),(8,0),(12,6),(16,1),(20,24),(32,0x32),(36,24),(40,3)] {AdapterLoader.put(n,&minimal,at)}
reject("UNSUPPORTED_PLATFORM_REJECTED") {try OptionalDylibs.validate(minimal)}
AdapterLoader.put(2,&minimal,40)
try OptionalDylibs.validate(minimal)
check(true,"IOS_DYLIB_ACCEPTED_FOR_RETARGET")
AdapterLoader.put(6,&minimal,40)
try OptionalDylibs.validate(minimal)
check(true,"CATALYST_DYLIB_ACCEPTED")
let symlink=root.appendingPathComponent("Link.dylib")
try fm.createSymbolicLink(at:symlink,withDestinationURL:raw)
reject("SYMLINK_REJECTED") {_ = try OptionalDylibs.read(symlink)}
let hard=root.appendingPathComponent("Hard.dylib")
try fm.linkItem(at:raw,to:hard)
reject("HARDLINK_REJECTED") {_ = try OptionalDylibs.read(hard)}
try fm.removeItem(at:hard)
let directory=root.appendingPathComponent("Folder.dylib")
try fm.createDirectory(at:directory,withIntermediateDirectories:false)
reject("DIRECTORY_REJECTED") {_ = try OptionalDylibs.read(directory)}
for (index,name) in [".hidden.dylib","../wrong.dylib","Bad:name.dylib","Bad\\name.dylib","Bad\nname.dylib","wrong.txt"].enumerated() {check(!OptionalDylibs.validName(name),"INVALID_FILENAME_"+String(index))}
let duplicate=OptionalDylib(name:"PRESERVED.DYLIB",source:"Fixture",data:bytes)
reject("CASE_INSENSITIVE_DUPLICATES_REJECTED") {try OptionalDylibs.validateSelection([preserved,duplicate])}
let many=(0..<9).map {OptionalDylib(name:"Test\($0).dylib",source:"Fixture",data:bytes)}
reject("COUNT_LIMIT_REJECTED") {try OptionalDylibs.validateSelection(many)}
let oversize=root.appendingPathComponent("Oversize.dylib")
fm.createFile(atPath:oversize.path,contents:nil)
let h=try FileHandle(forWritingTo:oversize);try h.truncate(atOffset:UInt64(OptionalDylibs.maximumFileSize+1));try h.close()
reject("FILE_SIZE_LIMIT_REJECTED") {_ = try OptionalDylibs.read(oversize)}
var large=minimal;large.append(Data(count:OptionalDylibs.maximumFileSize-minimal.count))
let bigEntries=(0..<3).map {OptionalDylib(name:"Large\($0).dylib",source:"Fixture",data:large)}
reject("TOTAL_SIZE_LIMIT_REJECTED") {try OptionalDylibs.validateSelection(bigEntries)}
let app=root.appendingPathComponent("Game.app")
try fm.createDirectory(at:app,withIntermediateDirectories:true)
let installed=try OptionalDylibs.install([preserved],into:app)
check(installed.paths==["@executable_path/Frameworks/FnMacOptional/Preserved.dylib"],"OPTIONAL_RELATIVE_DEPENDENCY")
check(try Data(contentsOf:app.appendingPathComponent("Frameworks/FnMacOptional/Preserved.dylib"))==bytes,"OPTIONAL_FILE_INSTALLED")
check(try ReleaseUpdater.hash(Data(contentsOf:raw))==originalHash,"SOURCE_HASH_PRESERVED")
check(installed.report.contains{$0.contains(originalHash)},"SOURCE_HASH_IN_REPORT")
reject("EXISTING_OPTIONAL_FOLDER_REJECTED") {_ = try OptionalDylibs.install([preserved],into:app)}
let offline=root.appendingPathComponent("Offline.app")
let empty=try OptionalDylibs.install([],into:offline)
check(empty.paths.isEmpty && !fm.fileExists(atPath:offline.path),"NO_SELECTION_NO_MUTATION")
let uppercaseURL=try save(bytes,"Uppercase.DYLIB")
let uppercase=try OptionalDylibs.read(uppercaseURL)
check(uppercase.name=="Uppercase.DYLIB","UPPERCASE_EXTENSION_SELECTION")
let uppercaseApp=root.appendingPathComponent("Uppercase.app")
try fm.createDirectory(at:uppercaseApp,withIntermediateDirectories:true)
let uppercaseInstall=try OptionalDylibs.install([uppercase],into:uppercaseApp)
check(uppercaseInstall.paths==["@executable_path/Frameworks/FnMacOptional/Uppercase.DYLIB"],"UPPERCASE_EXTENSION_INSTALL")
func macho(_ name:String,boundary:UInt32=2048,dirty:Bool=false)throws->URL {
    var d=Data(count:4096)
    let dep=Data("/usr/lib/libSystem.B.dylib".utf8)+Data([0]),size=(24+dep.count+7) & ~7
    for (at,n):(Int,UInt32) in [(0,0xfeedfacf),(4,0x100000c),(8,0),(12,2),(16,2),(20,UInt32(152+size)),(32,0x19),(36,152),(96,1),(152,boundary),(184,0xc),(188,UInt32(size)),(192,24)] {AdapterLoader.put(n,&d,at)}
    d.replaceSubrange(208..<208+dep.count,with:dep)
    if dirty {d[184+size]=1}
    d[Int(boundary)]=0x7e
    return try save(d,name)
}
let exe=try macho("Executable")
let before=try Data(contentsOf:exe)
let beforeNames=try AdapterLoader.dependencies(AdapterLoader.commands(before))
try AdapterLoader.link(exe,additionalPaths:installed.paths)
let after=try Data(contentsOf:exe),afterNames=try AdapterLoader.dependencies(AdapterLoader.commands(after))
check(afterNames==beforeNames+AdapterLoader.paths+installed.paths,"DEPENDENCY_ORDER_PRESERVED")
check(after[2048...]==before[2048...],"EXECUTABLE_PAYLOAD_UNCHANGED")
try AdapterLoader.link(exe,additionalPaths:installed.paths)
check(try Data(contentsOf:exe)==after,"OPTIONAL_LINK_IDEMPOTENT")
let uppercaseExe=try macho("UppercaseExecutable")
try AdapterLoader.link(uppercaseExe,additionalPaths:uppercaseInstall.paths)
check(try AdapterLoader.dependencies(AdapterLoader.commands(Data(contentsOf:uppercaseExe))).contains(uppercaseInstall.paths[0]),"UPPERCASE_EXTENSION_LINK")
let secondPath="@executable_path/Frameworks/FnMacOptional/Second.dylib"
try AdapterLoader.link(exe,additionalPaths:installed.paths+[secondPath])
check(try AdapterLoader.dependencies(AdapterLoader.commands(Data(contentsOf:exe)))==afterNames+[secondPath],"OPTIONAL_LINK_INCREMENTAL")
let small=try macho("Small",boundary:256)
let smallBefore=try Data(contentsOf:small)
reject("INSUFFICIENT_PADDING_REJECTED") {try AdapterLoader.link(small,additionalPaths:installed.paths)}
check(try Data(contentsOf:small)==smallBefore,"FAILED_LINK_INPUT_UNCHANGED")
let dirty=try macho("Dirty",dirty:true)
reject("DIRTY_PADDING_REJECTED") {try AdapterLoader.link(dirty,additionalPaths:installed.paths)}
reject("PATH_TRAVERSAL_REJECTED") {try AdapterLoader.link(exe,additionalPaths:["@executable_path/Frameworks/../Evil.dylib"])}
reject("DUPLICATE_PATH_REJECTED") {try AdapterLoader.link(exe,additionalPaths:installed.paths+installed.paths)}
check(try ReleaseUpdater.hash(Data(contentsOf:originalURL))==originalHash,"REAL_DYLIB_INPUT_UNCHANGED")
print("ALL_OPTIONAL_DYLIB_TESTS_PASSED")
