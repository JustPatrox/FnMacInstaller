import Foundation
import CryptoKit
import Darwin
struct InjectedFailure: Error {}
let fm=FileManager.default
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let source=root.appendingPathComponent("FnMacInstaller.app")
let baseBuild=ReleaseUpdater.build(source),nextBuild=baseBuild+1
let temp=fm.temporaryDirectory.appendingPathComponent("FnMacUpdateTests-"+UUID().uuidString,isDirectory:true)
try fm.createDirectory(at:temp,withIntermediateDirectories:false)
defer {try? fm.removeItem(at:temp)}
func expect(_ condition:Bool,_ name:String){if !condition{FileHandle.standardError.write(Data(("FAIL: "+name+"\n").utf8));exit(1)};print(name+"=PASS")}
func rejects(_ name:String,_ body:()throws->Void){do{try body();expect(false,name)}catch{print(name+"=PASS")}}
func copy(_ src:URL,_ dst:URL)throws{try fm.createDirectory(at:dst.deletingLastPathComponent(),withIntermediateDirectories:true);try fm.copyItem(at:src,to:dst)}
func sign(_ app:URL)throws{try ReleaseUpdater.command("/usr/bin/codesign",["--force","--sign","-","--timestamp=none",app.path])}
func setBuild(_ app:URL,_ value:Int)throws{let p=app.appendingPathComponent("Contents/Info.plist");var d=try ReleaseUpdater.plist(p);d["CFBundleVersion"]=String(value);d["CFBundleShortVersionString"]="1.5.1";try PropertyListSerialization.data(fromPropertyList:d,format:.xml,options:0).write(to:p);try sign(app)}
func zip(_ directory:URL,_ name:String)throws->Data{let out=temp.appendingPathComponent(name);try ReleaseUpdater.command("/usr/bin/ditto",["-c","-k","--keepParent",directory.path,out.path]);return try Data(contentsOf:out)}
func payload(_ data:Data,_ name:String)->UpdatePayload{UpdatePayload(name:name,size:data.count,sha256:ReleaseUpdater.hash(data))}
var privacy:[String:Any]=[:];ReleaseUpdater.prepareGamePrivacy(&privacy)
expect((privacy["NSMicrophoneUsageDescription"] as? String)?.isEmpty == false,"MICROPHONE_DECLARATION_ADDED")
privacy["NSMicrophoneUsageDescription"]="Existing app wording";ReleaseUpdater.prepareGamePrivacy(&privacy)
expect(privacy["NSMicrophoneUsageDescription"] as? String == "Existing app wording","EXISTING_MICROPHONE_DECLARATION_PRESERVED")
privacy["NSMicrophoneUsageDescription"]="  ";ReleaseUpdater.prepareGamePrivacy(&privacy)
expect(privacy["NSMicrophoneUsageDescription"] as? String != "  ","EMPTY_MICROPHONE_DECLARATION_REPAIRED")
let candidate=temp.appendingPathComponent("Candidate/FnMacInstaller.app");try copy(source,candidate);try setBuild(candidate,nextBuild)
let installerBytes=try zip(candidate,"Installer.zip"),installerPayload=payload(installerBytes,"FnMacInstaller-1.5.1.zip")
let compatibility=temp.appendingPathComponent("FnMacCompatibility");try fm.createDirectory(at:compatibility,withIntermediateDirectories:true)
let template=source.appendingPathComponent("Contents/Resources/Fortnite.app")
for name in ["FnMacMemoryCompat.dylib","FnMacFrameCompat.dylib","FnMacAudioCompat.dylib","UpdatePublicKey.bin"]{try copy(template.appendingPathComponent("Contents/Resources/"+name),compatibility.appendingPathComponent(name))}
try copy(template.appendingPathComponent("Contents/MacOS/Fortnite"),compatibility.appendingPathComponent("Fortnite"))
try sign(compatibility.appendingPathComponent("Fortnite"))
try PropertyListSerialization.data(fromPropertyList:["Build":nextBuild,"GameVersion":"44.00"],format:.xml,options:0).write(to:compatibility.appendingPathComponent("Metadata.plist"))
let compatibilityBytes=try zip(compatibility,"Compatibility.zip"),compatibilityPayload=payload(compatibilityBytes,"FnMacCompatibility-1.5.1.zip")
let manifest=UpdateManifest(schema:1,repository:ReleaseUpdater.repository,version:"1.5.1",build:nextBuild,installer:installerPayload,compatibility:compatibilityPayload)
let key=Curve25519.Signing.PrivateKey(),bytes=try JSONEncoder().encode(manifest),signature=try key.signature(for:bytes)
let verified=try ReleaseUpdater.verifyManifest(bytes,signature:signature,key:key.publicKey.rawRepresentation)
expect(verified.build==nextBuild,"SIGNED_MANIFEST")
expect(ReleaseUpdater.automaticCheckInterval==7200,"AUTOMATIC_INTERVAL_TWO_HOURS")
expect(!ReleaseUpdater.shouldCheck(last:10000,now:17199,force:false),"NO_AUTOMATIC_CHECK_BEFORE_TWO_HOURS")
expect(ReleaseUpdater.shouldCheck(last:10000,now:17200,force:false),"AUTOMATIC_CHECK_AT_TWO_HOURS")
expect(ReleaseUpdater.shouldCheck(last:10000,now:10001,force:true),"MANUAL_CHECK_BYPASSES_INTERVAL")
expect(ReleaseUpdater.shouldCheck(last:20000,now:10000,force:false),"CLOCK_ROLLBACK_DOES_NOT_BLOCK_CHECKS")
let checkApp=temp.appendingPathComponent("CheckOnly.app")
try fm.createDirectory(at:checkApp.appendingPathComponent("Contents/Resources"),withIntermediateDirectories:true)
try key.publicKey.rawRepresentation.write(to:checkApp.appendingPathComponent("Contents/Resources/UpdatePublicKey.bin"))
try PropertyListSerialization.data(fromPropertyList:["CFBundleVersion":String(baseBuild)],format:.xml,options:0).write(to:checkApp.appendingPathComponent("Contents/Info.plist"))
let cacheSuite="FnMacIntervalTests-"+UUID().uuidString,cacheKey="GitHubUpdateLastCheck."+ReleaseUpdater.repository
let checkCache=UserDefaults(suiteName:cacheSuite)!
defer{checkCache.removePersistentDomain(forName:cacheSuite)}
var intervalRequests=0
let intervalFetch:(URL,Int)throws->Data={url,_ in intervalRequests+=1;return url.path.hasSuffix(".json") ? bytes:signature}
checkCache.set(10000.0,forKey:cacheKey)
let skipped=try ReleaseUpdater.latest(for:checkApp,cache:checkCache,now:Date(timeIntervalSince1970:17199),fetch:intervalFetch)
expect(skipped==nil && intervalRequests==0,"THROTTLED_CHECK_DOES_NOT_FETCH")
let checked=try ReleaseUpdater.latest(for:checkApp,cache:checkCache,now:Date(timeIntervalSince1970:17200),fetch:intervalFetch)
expect(checked?.manifest.build==nextBuild && intervalRequests==2 && checkCache.double(forKey:cacheKey)==17200,"TWO_HOUR_CHECK_FETCHES_AND_CACHES_VERIFIED_RESULT")
_ = try ReleaseUpdater.latest(for:checkApp,force:true,cache:checkCache,now:Date(timeIntervalSince1970:17201),fetch:intervalFetch)
expect(intervalRequests==4,"FORCED_CHECK_ALWAYS_FETCHES")
rejects("FAILED_CHECK_REPORTED"){_ = try ReleaseUpdater.latest(for:checkApp,force:true,cache:checkCache,now:Date(timeIntervalSince1970:18000),fetch:{_,_ in throw InjectedFailure()})}
expect(checkCache.double(forKey:cacheKey)==17201,"FAILED_CHECK_DOES_NOT_DELAY_RETRY")
rejects("BAD_SIGNATURE_CHECK_REPORTED"){_ = try ReleaseUpdater.latest(for:checkApp,force:true,cache:checkCache,now:Date(timeIntervalSince1970:18000),fetch:{url,_ in url.path.hasSuffix(".json") ? bytes:Data(repeating:0,count:64)})}
expect(checkCache.double(forKey:cacheKey)==17201,"UNVERIFIED_CHECK_NOT_CACHED")
let route=try ReleaseUpdater.release(for:verified)
expect(route.tag_name=="v"+verified.version && route.assets.allSatisfy({$0.browser_download_url.absoluteString.hasPrefix("https://github.com/JustPatrox/FnMacInstaller/releases/download/v"+verified.version+"/")}),"SIGNED_RELEASE_DOWNLOAD_ROUTING")
expect(!ReleaseUpdater.validVersion("../latest") && !ReleaseUpdater.validVersion("1.5.1?x") && ReleaseUpdater.validVersion("1.5.1"),"RELEASE_VERSION_PATH_VALIDATION")
var corrupt=bytes;corrupt[0]^=1
rejects("TAMPERED_MANIFEST"){_ = try ReleaseUpdater.verifyManifest(corrupt,signature:signature,key:key.publicKey.rawRepresentation)}
rejects("WRONG_KEY"){_ = try ReleaseUpdater.verifyManifest(bytes,signature:signature,key:Curve25519.Signing.PrivateKey().publicKey.rawRepresentation)}
let trustedKeys=try ReleaseUpdater.keys(source)
expect(trustedKeys.count==2 && trustedKeys.allSatisfy({$0.count==32}) && trustedKeys[0] != trustedKeys[1],"TWO_TRUSTED_UPDATE_KEYS")
let secondary=Curve25519.Signing.PrivateKey(),secondarySignature=try secondary.signature(for:bytes)
expect(try ReleaseUpdater.verifyManifest(bytes,signature:secondarySignature,keys:[Curve25519.Signing.PrivateKey().publicKey.rawRepresentation,secondary.publicKey.rawRepresentation]).build==nextBuild,"SECONDARY_KEY_ACCEPTED")
expect(try ReleaseUpdater.verifyManifest(bytes,signature:signature,keys:[key.publicKey.rawRepresentation,secondary.publicKey.rawRepresentation]).build==nextBuild,"PRIMARY_KEY_ACCEPTED")
rejects("UNTRUSTED_KEY_REJECTED"){_ = try ReleaseUpdater.verifyManifest(bytes,signature:try Curve25519.Signing.PrivateKey().signature(for:bytes),keys:[key.publicKey.rawRepresentation,secondary.publicKey.rawRepresentation])}
rejects("NO_KEYS_REJECTED"){_ = try ReleaseUpdater.verifyManifest(bytes,signature:signature,keys:[])}
rejects("CORRUPT_PAYLOAD"){try ReleaseUpdater.verifyPayload(Data("corrupt".utf8),expected:installerPayload)}
expect(!ReleaseUpdater.allowed(URL(string:"http://github.com/a")!) && !ReleaseUpdater.allowed(URL(string:"https://example.com/")!),"HTTPS_HOST_PINNING")
expect(try ReleaseUpdater.compatibleGameVersions(["GameVersion":"44.00"]) == Set(["44.00"]),"LEGACY_GAME_VERSION_METADATA")
expect(try ReleaseUpdater.compatibleGameVersions(["GameVersion":"44.00","SupportedGameVersions":["44.00","44.00.1"]]) == Set(["44.00","44.00.1"]),"HOTFIX_GAME_VERSION_METADATA")
for bad:[String:Any] in [["SupportedGameVersions":[]],["SupportedGameVersions":["44.00","44.00"]],["SupportedGameVersions":"44.00.1"],["SupportedGameVersions":["44.00.1\n"]]] {
 rejects("MALFORMED_GAME_VERSION_METADATA"){_ = try ReleaseUpdater.compatibleGameVersions(bad)}
}
let installer=temp.appendingPathComponent("Success/FnMacInstaller.app");try copy(source,installer)
try ReleaseUpdater.applyInstaller(installerBytes,expected:installerPayload,manifest:verified,to:installer)
expect(ReleaseUpdater.build(installer)==nextBuild,"INSTALLER_UPDATE")
rejects("INSTALLER_DOWNGRADE"){try ReleaseUpdater.applyInstaller(installerBytes,expected:installerPayload,manifest:verified,to:installer)}
let rollback=temp.appendingPathComponent("Rollback/FnMacInstaller.app");try copy(source,rollback)
let oldBinary=try Data(contentsOf:rollback.appendingPathComponent("Contents/MacOS/FnMacInstaller"))
rejects("INSTALLER_INJECTED_FAILURE"){try ReleaseUpdater.applyInstaller(installerBytes,expected:installerPayload,manifest:verified,to:rollback,fault:{throw InjectedFailure()})}
let restoredBinary=try Data(contentsOf:rollback.appendingPathComponent("Contents/MacOS/FnMacInstaller"))
expect(ReleaseUpdater.build(rollback)==baseBuild && restoredBinary==oldBinary,"INSTALLER_ROLLBACK")
try ReleaseUpdater.command("/usr/bin/codesign",["--verify","--deep","--strict",rollback.path])
let game=temp.appendingPathComponent("Game/Fortnite.app");try copy(template,game)
let inner=game.appendingPathComponent("Contents/Resources/Fortnite.app");try fm.createDirectory(at:inner,withIntermediateDirectories:true)
try copy(template.appendingPathComponent("Contents/MacOS/Fortnite"),inner.appendingPathComponent("Probe"))
try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"com.epicgames.FortniteGame","CFBundleName":"Fortnite","CFBundleExecutable":"Probe","CFBundlePackageType":"APPL","CFBundleShortVersionString":"44.00"],format:.xml,options:0).write(to:inner.appendingPathComponent("Info.plist"))
try sign(inner);try sign(game)
let originalGame=try Data(contentsOf:inner.appendingPathComponent("Probe"))
let hotfix=temp.appendingPathComponent("Hotfix/Fortnite.app");try copy(game,hotfix)
let hotfixInfo=hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Info.plist")
var hotfixFields=try ReleaseUpdater.plist(hotfixInfo);hotfixFields["CFBundleShortVersionString"]="44.00.1"
try PropertyListSerialization.data(fromPropertyList:hotfixFields,format:.xml,options:0).write(to:hotfixInfo)
try sign(hotfixInfo.deletingLastPathComponent());try sign(hotfix)
let hotfixBefore=try Data(contentsOf:hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))
try PropertyListSerialization.data(fromPropertyList:["Build":nextBuild,"GameVersion":"44.00","SupportedGameVersions":["44.00","44.00.1"]],format:.xml,options:0).write(to:compatibility.appendingPathComponent("Metadata.plist"))
let hotfixBytes=try zip(compatibility,"HotfixCompatibility.zip"),hotfixPayload=payload(hotfixBytes,"HotfixCompatibility.zip")
let hotfixManifest=UpdateManifest(schema:1,repository:ReleaseUpdater.repository,version:"1.5.1",build:nextBuild,installer:installerPayload,compatibility:hotfixPayload)
let unsupported=temp.appendingPathComponent("Untested/Fortnite.app");try copy(hotfix,unsupported)
let unsupportedInfo=unsupported.appendingPathComponent("Contents/Resources/Fortnite.app/Info.plist")
var untested=try ReleaseUpdater.plist(unsupportedInfo);untested["CFBundleShortVersionString"]="99.99.1"
try PropertyListSerialization.data(fromPropertyList:untested,format:.xml,options:0).write(to:unsupportedInfo)
try sign(unsupportedInfo.deletingLastPathComponent());try sign(unsupported)
let unchanged=try Data(contentsOf:unsupported.appendingPathComponent("Contents/MacOS/Fortnite"))
rejects("UNDECLARED_GAME_UPDATE_REJECTED"){try ReleaseUpdater.applyCompatibility(hotfixBytes,expected:hotfixPayload,manifest:hotfixManifest,to:unsupported)}
expect(try Data(contentsOf:unsupported.appendingPathComponent("Contents/MacOS/Fortnite"))==unchanged,"UNDECLARED_GAME_LEFT_UNCHANGED")
try ReleaseUpdater.applyCompatibility(hotfixBytes,expected:hotfixPayload,manifest:hotfixManifest,to:hotfix)
let hotfixGame=try Data(contentsOf:hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))
expect(ReleaseUpdater.build(hotfix)==nextBuild && hotfixGame==hotfixBefore,"HOTFIX_COMPATIBILITY_UPDATE_PRESERVES_GAME")
let gameRollback=temp.appendingPathComponent("GameRollback/Fortnite.app");try copy(game,gameRollback)
try ReleaseUpdater.applyCompatibility(compatibilityBytes,expected:compatibilityPayload,manifest:verified,to:game)
expect((try ReleaseUpdater.plist(game.appendingPathComponent("Contents/Info.plist")))["NSMicrophoneUsageDescription"] as? String != nil,"RUNTIME_UPDATE_MICROPHONE_DECLARATION_PRESENT")
let preservedGame=try Data(contentsOf:game.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))
expect(ReleaseUpdater.build(game)==nextBuild && preservedGame==originalGame,"COMPATIBILITY_UPDATE_PRESERVES_GAME")
rejects("COMPATIBILITY_INJECTED_FAILURE"){try ReleaseUpdater.applyCompatibility(compatibilityBytes,expected:compatibilityPayload,manifest:verified,to:gameRollback,fault:{throw InjectedFailure()})}
expect(ReleaseUpdater.build(gameRollback)==baseBuild,"COMPATIBILITY_ROLLBACK")
try ReleaseUpdater.command("/usr/bin/codesign",["--verify","--deep","--strict",gameRollback.path])
let runtimeKeys=try ReleaseUpdater.keys(gameRollback)
let runtimeFixture=temp.appendingPathComponent("RuntimeManual/Fortnite.app");try copy(gameRollback,runtimeFixture)
var runtimeLookupCalls=0
let runtimeLookup:(URL,Bool)throws->VerifiedUpdate?={target,force in
 runtimeLookupCalls+=1;expect(force && target.resolvingSymlinksInPath().path==runtimeFixture.resolvingSymlinksInPath().path,"RUNTIME_MANUAL_CHECK_FORCED_SELECTED_TARGET")
 return VerifiedUpdate(manifest:verified,release:route,publicKeys:runtimeKeys)
}
let runtimeSeal=try Data(contentsOf:runtimeFixture.appendingPathComponent("Contents/_CodeSignature/CodeResources"))
let runtimePlan=try InstalledRuntimeUpdate.check(runtimeFixture,trustedKeys:runtimeKeys,lookup:runtimeLookup)
expect(runtimeLookupCalls==1 && runtimePlan.update?.manifest.build==nextBuild,"RUNTIME_MANUAL_CHECK_FINDS_UPDATE")
expect(try Data(contentsOf:runtimeFixture.appendingPathComponent("Contents/_CodeSignature/CodeResources"))==runtimeSeal,"RUNTIME_CHECK_IS_READ_ONLY")
var runtimeFetches=0
let runtimeFetch:(VerifiedUpdate)throws->(Data,UpdatePayload)={_ in runtimeFetches+=1;return(compatibilityBytes,compatibilityPayload)}
rejects("RUNNING_GAME_REFUSES_RUNTIME_APPLY"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:runtimeFetch,ensureClosed:{_ in throw InjectedFailure()})}
expect(runtimeFetches==0 && ReleaseUpdater.build(runtimeFixture)==baseBuild,"RUNNING_GAME_NOT_CLOSED_OR_MODIFIED")
rejects("RUNTIME_WRONG_PAYLOAD_REJECTED"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:{_ in(installerBytes,installerPayload)})}
rejects("RUNTIME_CORRUPT_BYTES_REJECTED"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:{_ in(Data("bad".utf8),compatibilityPayload)})}
rejects("RUNTIME_INJECTED_REPLACEMENT_FAILURE"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:runtimeFetch,fault:{throw InjectedFailure()})}
expect(try Data(contentsOf:runtimeFixture.appendingPathComponent("Contents/_CodeSignature/CodeResources"))==runtimeSeal,"RUNTIME_FAILED_APPLY_ROLLS_BACK_EXACTLY")
var closedChecks=0
rejects("GAME_OPENED_DURING_DOWNLOAD_REJECTED"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:runtimeFetch,ensureClosed:{_ in closedChecks+=1;if closedChecks>1 {throw InjectedFailure()}})}
expect(ReleaseUpdater.build(runtimeFixture)==baseBuild,"RUNTIME_RACE_PRESERVES_INSTALLED_APP")
let runtimeBackup=try InstalledRuntimeUpdate.apply(runtimePlan,fetch:runtimeFetch)
expect(ReleaseUpdater.build(runtimeFixture)==nextBuild && runtimeBackup.deletingLastPathComponent().pathExtension=="noindex","RUNTIME_UPDATE_APPLIED_WITH_BACKUP")
expect(try Data(contentsOf:runtimeBackup.appendingPathComponent("Contents/_CodeSignature/CodeResources"))==runtimeSeal,"RUNTIME_BACKUP_ORIGINAL_SEAL_PRESERVED")
expect(try Data(contentsOf:runtimeFixture.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))==originalGame,"MANUAL_RUNTIME_UPDATE_PRESERVES_GAME_BINARY")
let currentRuntime=try InstalledRuntimeUpdate.check(runtimeFixture,trustedKeys:runtimeKeys,lookup:{_,force in expect(force,"UP_TO_DATE_RUNTIME_CHECK_FORCED");return nil})
expect(currentRuntime.update==nil,"RUNTIME_UP_TO_DATE_REPORTED")
rejects("RUNTIME_STALE_PLAN_REJECTED"){_ = try InstalledRuntimeUpdate.apply(runtimePlan,fetch:runtimeFetch)}
let foreignRuntime=temp.appendingPathComponent("ForeignRuntime/Fortnite.app");try copy(gameRollback,foreignRuntime)
try Data(repeating:7,count:32).write(to:foreignRuntime.appendingPathComponent("Contents/Resources/UpdatePublicKey.bin"));try sign(foreignRuntime)
rejects("RUNTIME_FOREIGN_KEY_REJECTED_BEFORE_LOOKUP"){_ = try InstalledRuntimeUpdate.check(foreignRuntime,trustedKeys:runtimeKeys,lookup:{_,_ in expect(false,"FOREIGN_KEY_SHOULD_NOT_FETCH");return nil})}
let descriptor=try ReleaseUpdater.acquireLock(gameRollback)
rejects("CONCURRENT_UPDATE_LOCK"){let second=try ReleaseUpdater.acquireLock(gameRollback);Darwin.close(second)}
flock(descriptor,LOCK_UN);Darwin.close(descriptor)
let bypassBytes=Data("bypass-dylib".utf8),bypassDigest=ReleaseUpdater.hash(bypassBytes)
expect(BypassDownload.digest(bypassDigest+"  FnMacBypass-V44.12.0.dylib\n")==bypassDigest && BypassDownload.digest(bypassDigest.uppercased())==bypassDigest,"BYPASS_DIGEST_PARSED")
expect(BypassDownload.digest("abc")==nil && BypassDownload.digest("")==nil && BypassDownload.digest(String(repeating:"g",count:64))==nil,"BYPASS_DIGEST_INVALID_REJECTED")
expect(BypassDownload.matches(bypassBytes,digest:bypassDigest),"BYPASS_VALID_SHA_ACCEPTED")
expect(!BypassDownload.matches(Data("tampered".utf8),digest:bypassDigest) && !BypassDownload.matches(Data(),digest:ReleaseUpdater.hash(Data())),"BYPASS_SHA_MISMATCH_REJECTED")
expect(BypassDownload.version=="44.12.0" && BypassDownload.dylibURL.absoluteString=="https://github.com/AlexGRDev/FnMacInstaller/releases/download/bypass-V44.12.0/FnMacBypass-V44.12.0.dylib" && BypassDownload.checksumURL.absoluteString==BypassDownload.dylibURL.absoluteString+".sha256" && ReleaseUpdater.allowed(BypassDownload.dylibURL) && ReleaseUpdater.allowed(BypassDownload.checksumURL),"BYPASS_DIRECT_HTTPS_URL")
print("ALL_UPDATE_TESTS_PASSED")
