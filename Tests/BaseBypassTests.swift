import AppKit
import Foundation

if CommandLine.arguments.contains("--network-download-only") {
    do {
        let payload=try Compatibility.downloadBypass()
        print("BASE_DOWNLOAD_VERSION="+payload.version)
        print("BASE_DOWNLOAD_NAME="+payload.name)
        print("BASE_DOWNLOAD_SHA256="+payload.sha256)
        print("BASE_DOWNLOAD_BYTES=\(payload.data.count)")
        print("BASE_DOWNLOAD_ONLY=PASS; NOT_INSTALLED_OR_EXECUTED")
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}
func baseCheck(_ value:Bool,_ name:String) {print(name+"="+(value ? "PASS":"FAIL"));if !value {exit(1)}}
func baseReject(_ name:String,_ body:()throws->Void) {do {try body();baseCheck(false,name)}catch {baseCheck(true,name)}}
let testRoot=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let fm=FileManager.default
let fixtureURL=testRoot.appendingPathComponent("Fixture.dylib")
let gameURL=testRoot.appendingPathComponent("Game")
let fixture=try Data(contentsOf:fixtureURL)
let game=try Data(contentsOf:gameURL)
let fixtureHash=ReleaseUpdater.hash(fixture),gameHash=ReleaseUpdater.hash(game)
let checksum=Data((fixtureHash+"  "+BypassDownload.name+"\n").utf8)
var requests=[(URL,Int)]()
let verified=try Compatibility.downloadBypass {url,limit in
    requests.append((url,limit))
    if url==BypassDownload.checksumURL {return checksum}
    if url==BypassDownload.dylibURL {return fixture}
    throw InstallError(message:"Unexpected fixture URL")
}
baseCheck(requests.count==2 && requests[0].0==BypassDownload.checksumURL && requests[1].0==BypassDownload.dylibURL,"FIXED_CHECKSUM_THEN_PAYLOAD_URLS")
baseCheck(requests[0].1==1024 && requests[1].1==64*1024*1024,"BOUNDED_CHECKSUM_AND_PAYLOAD_LIMITS")
baseCheck(requests.allSatisfy{$0.0.host=="github.com"} && !requests.contains{$0.0.host=="api.github.com"},"NO_RELEASE_API_LOOKUP")
baseCheck(verified.data==fixture && verified.sha256==fixtureHash && verified.name==BypassDownload.name && verified.version==BypassDownload.version,"VERIFIED_DOWNLOAD_RECEIPT")
baseReject("CHECKSUM_NETWORK_FAILURE_STOPS") {_ = try Compatibility.downloadBypass {_,_ in throw InstallError(message:"offline")}}
var payloadNetworkCalls=0
baseReject("PAYLOAD_NETWORK_FAILURE_STOPS") {
    _ = try Compatibility.downloadBypass {url,_ in
        payloadNetworkCalls+=1
        if url==BypassDownload.checksumURL {return checksum}
        throw InstallError(message:"offline")
    }
}
baseCheck(payloadNetworkCalls==2,"PAYLOAD_NETWORK_FAILURE_REQUEST_COUNT")
var invalidChecksumCalls=0
baseReject("INVALID_CHECKSUM_STOPS_BEFORE_PAYLOAD") {
    _ = try Compatibility.downloadBypass {_,_ in invalidChecksumCalls+=1;return Data("not-a-sha256".utf8)}
}
baseCheck(invalidChecksumCalls==1,"INVALID_CHECKSUM_NO_PAYLOAD_REQUEST")
baseReject("OVERSIZE_CHECKSUM_REJECTED") {_ = try Compatibility.downloadBypass {_,_ in Data(repeating:0x61,count:1025)}}
baseReject("SHA_MISMATCH_REJECTED") {_ = try Compatibility.downloadBypass {url,_ in url==BypassDownload.checksumURL ? Data(String(repeating:"0",count:64).utf8) : fixture}}
func rejectPayload(_ bytes:Data,_ name:String) {
    let sha=Data(ReleaseUpdater.hash(bytes).utf8)
    baseReject(name) {_ = try Compatibility.downloadBypass {url,_ in url==BypassDownload.checksumURL ? sha : bytes}}
}
rejectPayload(Data(fixture.prefix(40)),"MATCHING_HASH_TRUNCATED_DYLIB_REJECTED")
var wrongType=fixture;AdapterLoader.put(2,&wrongType,12)
rejectPayload(wrongType,"MATCHING_HASH_EXECUTABLE_REJECTED")
var wrongArch=fixture;AdapterLoader.put(0x1000007,&wrongArch,4)
rejectPayload(wrongArch,"MATCHING_HASH_WRONG_ARCH_REJECTED")
rejectPayload(Data(repeating:0,count:Compatibility.bypassMaximumSize+1),"OVERSIZE_PAYLOAD_REJECTED")
func fakeApp(_ name:String)throws->URL {
    let app=testRoot.appendingPathComponent(name,isDirectory:true)
    try fm.createDirectory(at:app,withIntermediateDirectories:true)
    try game.write(to:app.appendingPathComponent("Game"))
    try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacfixture.base","CFBundleExecutable":"Game","CFBundlePackageType":"APPL","CFBundleName":"Fixture"],format:.xml,options:0).write(to:app.appendingPathComponent("Info.plist"))
    return app
}
func oldBase(_ app:URL)throws->URL {
    let frameworks=app.appendingPathComponent("Frameworks",isDirectory:true)
    try fm.createDirectory(at:frameworks,withIntermediateDirectories:true)
    let target=frameworks.appendingPathComponent(Compatibility.bypassLinkedName)
    try Data("old-base-fixture".utf8).write(to:target)
    return target
}
func fetchFixture(_ url:URL,_ limit:Int)throws->Data {
    if url==BypassDownload.checksumURL {return checksum}
    if url==BypassDownload.dylibURL {return fixture}
    throw InstallError(message:"Unexpected fixture URL")
}
let staged=try fakeApp("Separate.app")
let alias=try oldBase(staged)
let extraFolder=alias.deletingLastPathComponent()
let stale=extraFolder.appendingPathComponent("FnMacBypass-V44.10.2.dylib")
let duplicate=extraFolder.appendingPathComponent(BypassDownload.name)
let unrelated=extraFolder.appendingPathComponent("Keep.dylib")
let previousVersion=extraFolder.appendingPathComponent("FnMacBypass-V44.12.0.dylib")
for file in [stale,duplicate,unrelated,previousVersion] { try fixture.write(to:file) }
try Compatibility.installBypass(verified,into:staged)
baseCheck(!fm.fileExists(atPath:previousVersion.path),"PREVIOUS_VERSION_REMOVED")
baseCheck(!fm.fileExists(atPath:stale.path) && !fm.fileExists(atPath:duplicate.path),"EXTRA_COPIES_REMOVED")
baseCheck(try Data(contentsOf:unrelated)==fixture,"UNRELATED_LIBRARY_PRESERVED")
try fixture.write(to:stale)
try (fixture+Data(stale.lastPathComponent.utf8)).write(to:unrelated)
try Data("previous".utf8).write(to:alias)
try Compatibility.installBypass(verified,into:staged)
baseCheck(try Data(contentsOf:stale)==fixture,"REFERENCED_LIBRARY_PRESERVED")
baseCheck(try Data(contentsOf:alias)==fixture,"REFERENCE_DOES_NOT_BLOCK_INSTALL")
baseCheck(try Data(contentsOf:unrelated)==fixture+Data(stale.lastPathComponent.utf8),"REFERENCING_COMPONENT_UNCHANGED")
try fm.removeItem(at:stale)
try fm.createSymbolicLink(at:stale,withDestinationURL:unrelated)
baseReject("EXTRA_SYMLINK_REJECTED") {try Compatibility.installBypass(verified,into:staged)}
try fm.removeItem(at:stale)
try fm.removeItem(at:unrelated)
baseCheck(try Data(contentsOf:alias)==fixture,"BASE_INSTALLED_TO_LINKED_ALIAS")
let staleName="FnMacBypass-V44.10.2.dylib"
let machSource=testRoot.appendingPathComponent("reference.c")
try Data("int reference_value(void) { return 3; }\n".utf8).write(to:machSource)
func buildMachO(_ name:String,_ arguments:[String])throws->URL {
    let output=testRoot.appendingPathComponent(name)
    let result=try Installer.command("/usr/bin/xcrun",["clang","-dynamiclib","-mmacosx-version-min=13.1"]+arguments+[machSource.path,"-o",output.path],log:testRoot.appendingPathComponent(name+".log"))
    guard result.status==0 else {throw InstallError(message:"Could not build \(name)")}
    return output
}
let staleStub=try buildMachO("StaleStub.dylib",["-arch","arm64","-arch","x86_64","-install_name","@rpath/"+staleName])
let weakThin=try buildMachO("WeakThin.dylib",["-arch","arm64","-Wl,-weak_library,"+staleStub.path])
let weakFat=try buildMachO("WeakFat.dylib",["-arch","arm64","-arch","x86_64","-Wl,-weak_library,"+staleStub.path])
let strongRef=try buildMachO("StrongRef.dylib",["-arch","arm64",staleStub.path])
let weakThinData=try Data(contentsOf:weakThin),weakFatData=try Data(contentsOf:weakFat),strongData=try Data(contentsOf:strongRef)
baseCheck(Compatibility.weakDylibNames(weakThinData)?.contains{$0.name=="@rpath/"+staleName}==true && Compatibility.weakDylibNames(weakFatData)?.filter{$0.name=="@rpath/"+staleName}.count==2,"WEAK_LOAD_COMMANDS_PARSED_THIN_AND_FAT")
baseCheck(Compatibility.weakDylibNames(strongData)?.isEmpty==true && Compatibility.blocksRemoval(strongData,staleName) && !Compatibility.blocksRemoval(weakThinData,staleName) && !Compatibility.blocksRemoval(weakFatData,staleName),"STRONG_LOAD_COMMAND_BLOCKS")
var truncatedWeak=weakThinData;AdapterLoader.put(0xffff_fff0,&truncatedWeak,20)
baseCheck(Compatibility.weakDylibNames(truncatedWeak)==nil && Compatibility.blocksRemoval(truncatedWeak,staleName),"MALFORMED_WEAK_REFERENCE_BLOCKS")
let weakApp=try fakeApp("WeakReference.app")
let weakAlias=try oldBase(weakApp)
let weakStale=weakAlias.deletingLastPathComponent().appendingPathComponent(staleName)
try fixture.write(to:weakStale)
for file in [weakThin,weakFat] { try fm.copyItem(at:file,to:weakAlias.deletingLastPathComponent().appendingPathComponent(file.lastPathComponent)) }
try Compatibility.installBypass(verified,into:weakApp)
let weakAliasData=try Data(contentsOf:weakAlias)
baseCheck(!fm.fileExists(atPath:weakStale.path) && weakAliasData==fixture,"WEAK_ONLY_STALE_LIBRARY_REMOVED")
baseCheck(try Data(contentsOf:weakAlias.deletingLastPathComponent().appendingPathComponent("WeakThin.dylib"))==weakThinData && Data(contentsOf:weakAlias.deletingLastPathComponent().appendingPathComponent("WeakFat.dylib"))==weakFatData,"WEAK_REFERENCING_COMPONENTS_UNCHANGED")
let strongApp=try fakeApp("StrongReference.app")
let strongAlias=try oldBase(strongApp)
let strongStale=strongAlias.deletingLastPathComponent().appendingPathComponent(staleName)
try fixture.write(to:strongStale)
for file in [weakThin,strongRef] { try fm.copyItem(at:file,to:strongAlias.deletingLastPathComponent().appendingPathComponent(file.lastPathComponent)) }
try Compatibility.installBypass(verified,into:strongApp)
baseCheck(try Data(contentsOf:strongStale)==fixture && Data(contentsOf:strongAlias)==fixture,"STRONG_REFERENCE_PRESERVES_STALE_LIBRARY")
baseCheck(!fm.fileExists(atPath:staged.appendingPathComponent("Frameworks/FnMacOptional").path),"BASE_INSTALL_DOES_NOT_CREATE_OPTIONAL_SELECTION")
let entry=try OptionalDylibs.read(fixtureURL)
let optional=try OptionalDylibs.install([entry],into:staged)
baseCheck(optional.paths==["@executable_path/Frameworks/FnMacOptional/Fixture.dylib"],"OPTIONAL_DYLIB_REMAINS_SEPARATE")
baseCheck(try Data(contentsOf:alias)==fixture && Data(contentsOf:staged.appendingPathComponent("Frameworks/FnMacOptional/Fixture.dylib"))==fixture,"BASE_AND_OPTIONAL_FILES_COEXIST")
let failed=try fakeApp("Failed.app")
let failedAlias=try oldBase(failed)
let oldBytes=try Data(contentsOf:failedAlias)
baseReject("PREPARATION_FAILED_FETCH_STOPS") {
    try Compatibility.prepare(failed,scratch:testRoot,optionalDylibs:[entry],bypassFetcher:{url,_ in
        if url==BypassDownload.checksumURL {return checksum}
        throw InstallError(message:"offline")
    })
}
baseCheck(try Data(contentsOf:failedAlias)==oldBytes && Data(contentsOf:failed.appendingPathComponent("Game"))==game,"FAILED_FETCH_PRESERVES_OLD_BASE_AND_GAME")
baseCheck(!fm.fileExists(atPath:failed.appendingPathComponent("Frameworks/FnMacOptional").path),"FAILED_FETCH_NO_OPTIONAL_DIRECTORY")
let outside=testRoot.appendingPathComponent("Outside",isDirectory:true)
try fm.createDirectory(at:outside,withIntermediateDirectories:true)
let outsideFile=outside.appendingPathComponent("Untouched.dylib")
try fixture.write(to:outsideFile)
let frameworksLink=try fakeApp("FrameworksLink.app")
try fm.createSymbolicLink(at:frameworksLink.appendingPathComponent("Frameworks"),withDestinationURL:outside)
baseReject("FRAMEWORKS_SYMLINK_REJECTED") {try Compatibility.installBypass(verified,into:frameworksLink)}
let targetLink=try fakeApp("TargetLink.app")
try fm.createDirectory(at:targetLink.appendingPathComponent("Frameworks"),withIntermediateDirectories:true)
try fm.createSymbolicLink(at:targetLink.appendingPathComponent("Frameworks/"+Compatibility.bypassLinkedName),withDestinationURL:outsideFile)
baseReject("TARGET_SYMLINK_REJECTED") {try Compatibility.installBypass(verified,into:targetLink)}
let hardLink=try fakeApp("HardLink.app")
try fm.createDirectory(at:hardLink.appendingPathComponent("Frameworks"),withIntermediateDirectories:true)
try fm.linkItem(at:outsideFile,to:hardLink.appendingPathComponent("Frameworks/"+Compatibility.bypassLinkedName))
baseReject("TARGET_HARDLINK_REJECTED") {try Compatibility.installBypass(verified,into:hardLink)}
baseCheck(try Data(contentsOf:outsideFile)==fixture,"LINK_TARGET_CONTENT_PRESERVED")
let noExtras=try fakeApp("NoExtras.app")
let noExtrasAlias=try oldBase(noExtras)
var messages=[String](),noExtraCalls=0
try Compatibility.prepare(noExtras,scratch:testRoot,bypassFetcher:{url,limit in noExtraCalls+=1;return try fetchFixture(url,limit)},progress:{messages.append($0)})
baseCheck(noExtraCalls==2 && fm.fileExists(atPath:noExtrasAlias.path),"EMPTY_OPTIONAL_SELECTION_STILL_DOWNLOADS_BASE")
baseCheck(!fm.fileExists(atPath:noExtras.appendingPathComponent("Frameworks/FnMacOptional").path),"EMPTY_OPTIONAL_SELECTION_NO_EXTRA_DIRECTORY")
baseCheck(messages.first=="Downloading and verifying base compatibility library…" && messages.last=="Applying compatibility fixes and local signing…","BASE_DOWNLOAD_INSTALL_PROGRESS")
let result=try Installer.command("/usr/bin/codesign",["--verify","--deep","--strict",noExtras.path],log:testRoot.appendingPathComponent("no-extras-signature.log"))
baseCheck(result.status==0,"NO_EXTRAS_FINAL_DEEP_STRICT_SIGNATURE")
let withExtras=try fakeApp("WithExtras.app")
try Compatibility.prepare(withExtras,scratch:testRoot,optionalDylibs:[entry],bypassFetcher:fetchFixture)
let extraResult=try Installer.command("/usr/bin/codesign",["--verify","--deep","--strict",withExtras.path],log:testRoot.appendingPathComponent("extras-signature.log"))
baseCheck(extraResult.status==0,"WITH_EXTRAS_FINAL_DEEP_STRICT_SIGNATURE")
let dependencies=try AdapterLoader.dependencies(AdapterLoader.commands(Data(contentsOf:withExtras.appendingPathComponent("Game"))))
baseCheck(dependencies.contains("@executable_path/Frameworks/FnMacOptional/Fixture.dylib") && AdapterLoader.paths.allSatisfy(dependencies.contains),"BASE_AND_OPTIONAL_PREPARATION_PRESERVES_ADAPTER_LINKS")
let report=try String(contentsOf:withExtras.appendingPathComponent("FnMacInstaller-REPORT.txt"),encoding:.utf8)
baseCheck(report.contains("Base compatibility library:") && report.contains("Optional dylib:") && report.contains(fixtureHash),"BASE_AND_OPTIONAL_REPORTS_SEPARATE")
baseCheck(try ReleaseUpdater.hash(Data(contentsOf:fixtureURL))==fixtureHash && ReleaseUpdater.hash(Data(contentsOf:gameURL))==gameHash,"ORIGINAL_FIXTURE_HASHES_UNCHANGED")
print("ALL_BASE_BYPASS_TESTS_PASSED")
