import AppKit
import Foundation

func repairCheck(_ ok:Bool,_ name:String) {print(name+"="+(ok ? "PASS":"FAIL"));if !ok {exit(1)}}
func repairReject(_ name:String,_ body:()throws->Void) {do {try body();repairCheck(false,name)}catch {repairCheck(true,name)}}
struct RepairFault:Error {}
let repairRoot=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let repairRepo=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
let repairFM=FileManager.default
let repairKey=try Data(contentsOf:repairRepo.appendingPathComponent("Assets/UpdatePublicKey.bin"))
let oldLibrary=try Data(contentsOf:repairRoot.appendingPathComponent("Old.dylib"))
let newLibrary=try Data(contentsOf:repairRoot.appendingPathComponent("New.dylib"))
let originalGame=try Data(contentsOf:repairRoot.appendingPathComponent("Game"))
let originalWrapper=try Data(contentsOf:repairRoot.appendingPathComponent("Wrapper"))
let repairEntitlements=repairRoot.appendingPathComponent("entitlements.plist")
try PropertyListSerialization.data(fromPropertyList:["com.apple.security.app-sandbox":true,"com.apple.security.network.client":true,"com.apple.security.network.server":true,"com.apple.security.cs.disable-library-validation":true],format:.xml,options:0).write(to:repairEntitlements)
func repairPlist(_ values:[String:Any],_ url:URL)throws {try PropertyListSerialization.data(fromPropertyList:values,format:.xml,options:0).write(to:url)}
func repairSign(_ url:URL,app:Bool=false)throws {
    var args=["--force","--sign","-","--timestamp=none"]
    if app {args += ["--entitlements",repairEntitlements.path]}
    args.append(url.path)
    try ReleaseUpdater.command("/usr/bin/codesign",args)
}
func repairGame(_ app:URL)->URL {app.appendingPathComponent("Contents/Resources/Fortnite.app")}
func repairSignLayers(_ app:URL)throws {try repairSign(repairGame(app),app:true);try repairSign(app,app:true)}
func repairSnapshot(_ app:URL)throws->[String:String] {
    var result=[String:String]()
    guard let items=repairFM.enumerator(atPath:app.path) else {throw RepairFault()}
    for case let relative as String in items {
        let item=app.appendingPathComponent(relative)
        let v=try item.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
        if v.isRegularFile==true,v.isSymbolicLink != true {result[relative]=ReleaseUpdater.hash(try Data(contentsOf:item))}
    }
    return result
}

func repairText(_ url:URL)throws->Data {
    let d=try Data(contentsOf:url)
    func w(_ n:Int)throws->Int {Int(try AdapterLoader.word(d,n))}
    var at=32
    for _ in 0..<(try w(16)) {
        if try w(at)==0x19 {
            for index in 0..<(try w(at+64)) {
                let section=at+72+index*80
                if String(decoding:d[section..<section+16].prefix(while:{$0 != 0}),as:UTF8.self)=="__text" {
                    let offset=try w(section+48),size=try w(section+40)
                    return Data(d[offset..<offset+size])
                }
            }
        }
        at += try w(at+4)
    }
    throw RepairFault()
}
func repairEntitlementsOf(_ app:URL)throws->[String:Bool] {
    let text=try ReleaseUpdater.command("/usr/bin/codesign",["--display","--entitlements",":-",app.path])
    guard let start=text.range(of:"<?xml"),let end=text.range(of:"</plist>"),start.lowerBound<end.upperBound,
          let bytes=String(text[start.lowerBound..<end.upperBound]).data(using:.utf8),
          let result=try PropertyListSerialization.propertyList(from:bytes,format:nil) as? [String:Bool] else {throw RepairFault()}
    return result
}
func repairFixture(_ name:String,identifier:String="local.fnmacinstaller.fortnite",key:Data?=nil)throws->URL {
    let parent=repairRoot.appendingPathComponent(name,isDirectory:true)
    let app=parent.appendingPathComponent("Fortnite.app",isDirectory:true),game=repairGame(app)
    try repairFM.createDirectory(at:app.appendingPathComponent("Contents/MacOS"),withIntermediateDirectories:true)
    try repairFM.createDirectory(at:game.appendingPathComponent("Frameworks/FnMacOptional"),withIntermediateDirectories:true)
    try originalWrapper.write(to:app.appendingPathComponent("Contents/MacOS/Fortnite"))
    try repairPlist(["CFBundleIdentifier":identifier,"CFBundleExecutable":"Fortnite","CFBundlePackageType":"APPL","CFBundleVersion":"47","CFBundleShortVersionString":"2.1.0"],app.appendingPathComponent("Contents/Info.plist"))
    try (key ?? repairKey).write(to:app.appendingPathComponent("Contents/Resources/UpdatePublicKey.bin"))
    try Data("outer resource fixture".utf8).write(to:app.appendingPathComponent("Contents/Resources/Keep.bin"))
    for name in ["FnMacMemoryCompat.dylib","FnMacFrameCompat.dylib","FnMacAudioCompat.dylib"] {
        let path=app.appendingPathComponent("Contents/Resources/"+name)
        try oldLibrary.write(to:path);try repairSign(path)
    }
    try originalGame.write(to:game.appendingPathComponent("Game"))
    try AdapterLoader.link(game.appendingPathComponent("Game"))
    try repairPlist(["CFBundleIdentifier":"com.epicgames.FortniteGame","CFBundleExecutable":"Game","CFBundlePackageType":"APPL","CFBundleShortVersionString":"44.00.1","CFBundleSupportedPlatforms":["MacOSX"]],game.appendingPathComponent("Info.plist"))
    try Data("embedded asset fixture".utf8).write(to:game.appendingPathComponent("Keep.bin"))
    let base=game.appendingPathComponent("Frameworks/"+Compatibility.bypassLinkedName)
    try oldLibrary.write(to:base);try repairSign(base)
    let extra=game.appendingPathComponent("Frameworks/FnMacOptional/UserExtra.dylib")
    try oldLibrary.write(to:extra);try repairSign(extra)
    try repairSignLayers(app)
    try InstalledGameRepair.verify(app)
    return app
}
var fetchCount=0
func repairedPayload()throws->Compatibility.DownloadedBypass {
    fetchCount+=1
    return try Compatibility.downloadBypass {url,limit in
        if url==BypassDownload.checksumURL {return Data(ReleaseUpdater.hash(newLibrary).utf8)}
        if url==BypassDownload.dylibURL {return newLibrary}
        throw RepairFault()
    }
}
let dataOutside=repairRoot.appendingPathComponent("Containers/Data/Documents/KeepGameData.bin")
try repairFM.createDirectory(at:dataOutside.deletingLastPathComponent(),withIntermediateDirectories:true)
try Data("maps and session fixture outside app".utf8).write(to:dataOutside)
let outsideBytes=try Data(contentsOf:dataOutside)
let success=try repairFixture("Success")
let before=try repairSnapshot(success)
let gameText=try repairText(repairGame(success).appendingPathComponent("Game"))
let wrapperText=try repairText(success.appendingPathComponent("Contents/MacOS/Fortnite"))
let outerEntitlements=try repairEntitlementsOf(success),innerEntitlements=try repairEntitlementsOf(repairGame(success))
let result=try InstalledGameRepair.repair(success,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:repairedPayload)
repairCheck(fetchCount==1 && result.app==success && result.version==BypassDownload.version && result.sourceSHA256==ReleaseUpdater.hash(newLibrary),"REPAIR_WITHOUT_IPA_RECEIPT")
repairCheck(result.backup.deletingLastPathComponent().pathExtension=="noindex" && result.backup.lastPathComponent=="Previous.app","PREVIOUS_APP_BACKUP_NOINDEX")
let backupSnapshot=try repairSnapshot(result.backup)
if backupSnapshot != before {for path in Set(before.keys).union(backupSnapshot.keys).sorted() where before[path] != backupSnapshot[path] {print("BACKUP_DIFFERENCE",path,before[path] ?? "MISSING",backupSnapshot[path] ?? "MISSING")}}
repairCheck(backupSnapshot==before,"RETAINED_BACKUP_BYTE_EXACT")
try InstalledGameRepair.verify(result.backup)
repairCheck(true,"RETAINED_BACKUP_DEEP_STRICT_SIGNATURE")
let newBase=repairGame(success).appendingPathComponent("Frameworks/"+Compatibility.bypassLinkedName)
repairCheck(try repairText(newBase)==repairText(repairRoot.appendingPathComponent("New.dylib")),"INSTALLED_BASE_LIBRARY_UPDATED")
repairCheck(try repairText(repairGame(success).appendingPathComponent("Game"))==gameText && repairText(success.appendingPathComponent("Contents/MacOS/Fortnite"))==wrapperText,"GAME_AND_WRAPPER_TEXT_UNCHANGED")
let after=try repairSnapshot(success)
let excluded:Set<String>=["Contents/_CodeSignature/CodeResources","Contents/MacOS/Fortnite","Contents/Resources/Fortnite.app/_CodeSignature/CodeResources","Contents/Resources/Fortnite.app/Game","Contents/Resources/Fortnite.app/Frameworks/"+Compatibility.bypassLinkedName]
repairCheck(before.filter{!excluded.contains($0.key)}==after.filter{!excluded.contains($0.key)},"INFO_EXTRAS_ADAPTERS_RESOURCES_PRESERVED")
repairCheck(try repairEntitlementsOf(success)==outerEntitlements && repairEntitlementsOf(repairGame(success))==innerEntitlements,"ENTITLEMENTS_PRESERVED_BOTH_LAYERS")
try InstalledGameRepair.verify(success)
repairCheck(true,"REPAIRED_APP_DEEP_STRICT_SIGNATURE")
repairCheck(try Data(contentsOf:dataOutside)==outsideBytes,"GAME_DATA_OUTSIDE_APPLICATION_PRESERVED")
let wrong=try repairFixture("WrongKey",key:Data(repeating:7,count:32))
let foreign=try repairFixture("Foreign",identifier:"foreign.fixture")
let link=repairRoot.appendingPathComponent("Linked.app")
try repairFM.createSymbolicLink(at:link,withDestinationURL:success)
for (app,name) in [(wrong,"WRONG_KEY"),(foreign,"FOREIGN_APPLICATION"),(link,"SYMLINK_APPLICATION")] {
    let calls=fetchCount
    repairReject(name+"_REJECTED_BEFORE_DOWNLOAD") {_ = try InstalledGameRepair.repair(app,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:repairedPayload)}
    repairCheck(fetchCount==calls,name+"_NO_NETWORK")
}
let failed=try repairFixture("FailedFetch")
let failedBefore=try repairSnapshot(failed)
repairReject("FETCH_FAILURE_LEAVES_ORIGINAL") {_ = try InstalledGameRepair.repair(failed,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:{throw RepairFault()})}
repairCheck(try repairSnapshot(failed)==failedBefore,"FETCH_FAILURE_ORIGINAL_BYTE_EXACT")
try InstalledGameRepair.verify(failed)
repairCheck(true,"FETCH_FAILURE_ORIGINAL_SIGNATURE")
let fault=try repairFixture("Fault")
let faultBefore=try repairSnapshot(fault)
repairReject("COMMIT_FAULT_ROLLS_BACK") {_ = try InstalledGameRepair.repair(fault,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:repairedPayload,fault:{throw RepairFault()})}
repairCheck(try repairSnapshot(fault)==faultBefore,"COMMIT_FAULT_ORIGINAL_BYTE_EXACT")
try InstalledGameRepair.verify(fault)
repairCheck(true,"COMMIT_FAULT_ORIGINAL_SIGNATURE")
let stale=try repairFixture("Stale")
let staleBefore=try repairSnapshot(stale)
repairReject("STALE_TARGET_IDENTITY_REJECTED") {
    _ = try InstalledGameRepair.repair(stale,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:{
        let previous=stale.deletingLastPathComponent().appendingPathComponent("Moved.app")
        try repairFM.moveItem(at:stale,to:previous)
        try ReleaseUpdater.command("/bin/cp",["-cR",previous.path,stale.path])
        return try repairedPayload()
    })
}
repairCheck(try repairSnapshot(stale)==staleBefore,"STALE_TARGET_BYTE_EXACT_PRESERVED")
try InstalledGameRepair.verify(stale)
repairCheck(true,"STALE_TARGET_SIGNATURE_PRESERVED")
let race=try repairFixture("PrecommitRace")
var racedSnapshot=[String:String](),raced=false
repairReject("VALIDLY_RESIGNED_PRECOMMIT_RACE_REJECTED") {
    _ = try InstalledGameRepair.repair(race,trustedKey:repairKey,supportedVersions:["44.00.1"],fetch:repairedPayload,progress:{message in
        if message=="Replacing the application and keeping a backup…" {
            try! Data("external user change".utf8).write(to:repairGame(race).appendingPathComponent("Keep.bin"))
            try! repairSignLayers(race)
            racedSnapshot=try! repairSnapshot(race);raced=true
        }
    })
}
repairCheck(try raced && repairSnapshot(race)==racedSnapshot,"PRECOMMIT_RACE_EXTERNAL_CHANGE_PRESERVED")
try InstalledGameRepair.verify(race)
repairCheck(true,"PRECOMMIT_RACE_SIGNATURE_PRESERVED")
for app in [failed,fault,stale,race] {
    let names=try repairFM.contentsOfDirectory(atPath:app.deletingLastPathComponent().path)
    repairCheck(!names.contains{$0.hasPrefix(".FnMacRepair-") || $0.hasPrefix(".FnMacPrevious-")},"FAILED_REPAIR_STAGING_AND_BACKUP_CLEANED_"+app.deletingLastPathComponent().lastPathComponent)
}
repairCheck(try Data(contentsOf:dataOutside)==outsideBytes,"ALL_FAILURES_PRESERVE_EXTERNAL_GAME_DATA")
repairCheck(try Data(contentsOf:repairRoot.appendingPathComponent("Old.dylib"))==oldLibrary && Data(contentsOf:repairRoot.appendingPathComponent("New.dylib"))==newLibrary && Data(contentsOf:repairRoot.appendingPathComponent("Game"))==originalGame && Data(contentsOf:repairRoot.appendingPathComponent("Wrapper"))==originalWrapper,"ALL_ORIGINAL_FIXTURE_HASHES_UNCHANGED")
print("ALL_INSTALLED_GAME_REPAIR_TESTS_PASSED")
