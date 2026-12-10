import Foundation
import CryptoKit
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let key=Curve25519.Signing.PrivateKey()
let other=Curve25519.Signing.PrivateKey()
let known=String(repeating:"a",count:64),fresh=String(repeating:"b",count:64)
let bundled=["44.00":Set([known])]
let cache=root.appendingPathComponent("cache/list.plist")
func check(_ ok:Bool,_ name:String) {print(name+"="+(ok ? "PASS":"FAIL"));if !ok {exit(1)}}
func encode(_ revision:Int,_ builds:[String:[String]])->Data {try! JSONEncoder().encode(TestedIPAManifest(schema:1,revision:revision,builds:builds))}
func signature(_ bytes:Data)->Data {try! key.signature(for:bytes)}
let first=encode(1,["44.00":[known],"44.00.1":[fresh]])
let second=encode(2,["44.00.1":[fresh]])
var calls=[URL]()
let registry=TestedIPARegistry(bundled:bundled)
let valid:(URL,Int)throws->Data={url,limit in calls.append(url);let data=url.path.hasSuffix(".json") ? first:signature(first);check(data.count<=limit,"TRANSPORT_LIMIT");return data}
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,fetch:valid)
check(registry.snapshot["44.00.1"]?.contains(fresh)==true,"SIGNED_NEW_HASH_ACCEPTED_WITHOUT_APP_UPDATE")
check(registry.snapshot["44.00"]?.contains(fresh) != true,"EXACT_VERSION_HASH_PAIR")
check(calls.count==2 && calls[1].path.hasSuffix("/signatures/1.sig"),"REVISION_PINNED_SIGNATURE_URL")
check(FileManager.default.fileExists(atPath:cache.path),"SIGNED_CACHE_WRITTEN")
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,fetch:valid)
check(calls.count==2,"REFRESH_THROTTLED")
let offline=TestedIPARegistry(bundled:bundled)
_ = offline.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,fetch:{_,_ in throw NSError(domain:"offline",code:1)})
check(offline.snapshot==registry.snapshot,"OFFLINE_CACHE_REVERIFIED_AND_USED")
let untrusted=TestedIPARegistry(bundled:bundled)
_ = untrusted.refresh(keys:[other.publicKey.rawRepresentation],cache:cache,fetch:valid)
check(untrusted.snapshot==bundled,"WRONG_KEY_CACHE_AND_NETWORK_REJECTED")
let corrupted=first+Data([32])
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,force:true,fetch:{u,_ in u.path.hasSuffix(".json") ? corrupted:signature(first)})
check(registry.currentRevision==1,"TAMPERED_MANIFEST_REJECTED_LAST_GOOD_RETAINED")
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,force:true,fetch:{u,_ in u.path.hasSuffix(".json") ? second:signature(second)})
check(registry.currentRevision==2 && registry.snapshot["44.00"]==nil,"SIGNED_REVOCATION_REPLACES_NOT_UNIONS")
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,force:true,fetch:valid)
check(registry.currentRevision==2 && registry.snapshot["44.00"]==nil,"REVISION_ROLLBACK_REJECTED")
let reused=encode(2,["44.00":[known]])
_ = registry.refresh(keys:[key.publicKey.rawRepresentation],cache:cache,force:true,fetch:{u,_ in u.path.hasSuffix(".json") ? reused:signature(reused)})
check(registry.snapshot["44.00"]==nil,"REVISION_REUSE_REJECTED")
for (name,bytes) in [("SHORT_HASH",encode(3,["44.00":["123"]])),("UPPERCASE_HASH",encode(3,["44.00":[fresh.uppercased()]])),("BAD_VERSION",encode(3,["44/00":[fresh]])),("DUPLICATE_HASH",encode(3,["44.00":[fresh,fresh]])),("EMPTY_LIST",encode(3,[:])),("NEGATIVE_REVISION",encode(-1,["44.00":[fresh]])),("TOO_LARGE",Data(repeating:32,count:128*1024+1))] {
 do {_ = try TestedIPARegistry.verify(bytes,signature:signature(bytes),keys:[key.publicKey.rawRepresentation]);check(false,name)}catch {check(true,name)}
}
let noKeys=TestedIPARegistry(bundled:bundled)
_ = noKeys.refresh(keys:[],cache:nil,fetch:{_,_ in check(false,"NO_KEYS_NO_NETWORK");return Data()})
check(noKeys.snapshot==bundled,"MISSING_KEYS_FAIL_CLOSED")
let seed=root.appendingPathComponent("seed");try FileManager.default.createDirectory(at:seed.appendingPathComponent("signatures"),withIntermediateDirectories:true)
try first.write(to:seed.appendingPathComponent("registry.json"));try signature(first).write(to:seed.appendingPathComponent("signatures/1.sig"))
let seeded=TestedIPARegistry(bundled:bundled)
_ = seeded.refresh(keys:[key.publicKey.rawRepresentation],cache:nil,bundledDirectory:seed,fetch:{_,_ in throw NSError(domain:"offline",code:1)})
check(seeded.snapshot["44.00.1"]==Set([fresh]),"SIGNED_BUNDLED_SEED_WORKS_OFFLINE")
print("ALL_TESTED_IPA_REGISTRY_TESTS_PASSED")
