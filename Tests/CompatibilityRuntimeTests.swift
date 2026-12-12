import AppKit
import Foundation

func check(_ ok: Bool, _ name: String) {
    guard ok else { print(name + "=FAIL"); exit(1) }
    print(name + "=PASS")
}
func rejects(_ name: String, _ operation: () throws -> Void) {
    do { try operation(); print(name + "=FAIL"); exit(1) } catch { print(name + "=PASS") }
}
struct TestFault: Error {}
let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let fixture = URL(fileURLWithPath: CommandLine.arguments[2])
let template = root.appendingPathComponent("FnMacInstaller.app/Contents/Resources/Fortnite.app")
let temp = fm.temporaryDirectory.appendingPathComponent("FnMacProfileTransactions-" + UUID().uuidString)
try fm.createDirectory(at: temp, withIntermediateDirectories: false)
defer { try? fm.removeItem(at: temp) }
// The outer bundle re-sign changes its main executable's signature blob.
// Compare executable instructions, and verify the complete signature separately.
func instructions(_ url: URL) throws -> Data {
    let d = try Data(contentsOf: url)
    func word(_ n: Int) -> Int { Int(d[n]) | Int(d[n+1]) << 8 | Int(d[n+2]) << 16 | Int(d[n+3]) << 24 }
    var offset = 32
    for _ in 0..<word(16) {
        if word(offset) == 0x19 {
            let count = word(offset + 64)
            for i in 0..<count {
                let section = offset + 72 + i * 80
                if String(decoding: d[section..<section+16].prefix(while: { $0 != 0 }), as: UTF8.self) == "__text" {
                    let start = word(section + 48), size = word(section + 40)
                    return d.subdata(in: start..<start+size)
                }
            }
        }
        offset += word(offset + 4)
    }
    throw TestFault()
}
func sign(_ url: URL) throws {
    try ReleaseUpdater.command("/usr/bin/codesign", ["--force", "--sign", "-", "--timestamp=none", url.path])
}
func copy(_ from: URL, _ to: URL) throws {
    try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
    try ReleaseUpdater.command("/bin/cp", ["-cR", from.path, to.path])
}
func plist(_ values: [String: Any], _ to: URL) throws {
    try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: to, options: .atomic)
}
func makeOld(_ name: String) throws -> URL {
    let app = temp.appendingPathComponent(name + "/Fortnite.app")
    try copy(template, app)
    let infoURL = app.appendingPathComponent("Contents/Info.plist")
    var info = try ReleaseUpdater.plist(infoURL); info.removeValue(forKey: CompatibilityRuntime.schemaKey);info.removeValue(forKey:"NSMicrophoneUsageDescription")
    try plist(info, infoURL)
    try Data(contentsOf: fixture).write(to: app.appendingPathComponent("Contents/MacOS/Fortnite"), options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.appendingPathComponent("Contents/MacOS/Fortnite").path)
    let game = app.appendingPathComponent("Contents/Resources/Fortnite.app")
    try fm.createDirectory(at: game, withIntermediateDirectories: false)
    try Data(contentsOf: fixture).write(to: game.appendingPathComponent("Probe"))
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: game.appendingPathComponent("Probe").path)
    try AdapterLoader.link(game.appendingPathComponent("Probe"))
    try plist(["CFBundleIdentifier": "com.epicgames.FortniteGame", "CFBundlePackageType": "APPL", "CFBundleExecutable": "Probe", "CFBundleShortVersionString": "44.00"], game.appendingPathComponent("Info.plist"))
    try Data("downloaded-map-fixture".utf8).write(to: game.appendingPathComponent("downloaded-map.fixture"))
    try sign(game); try sign(app)
    return app
}
let schema1 = try makeOld("Schema1")
let schema1Info = schema1.appendingPathComponent("Contents/Info.plist")
var previousInfo = try ReleaseUpdater.plist(schema1Info)
previousInfo[CompatibilityRuntime.schemaKey] = 1
try plist(previousInfo, schema1Info); try sign(schema1)
check(!CompatibilityRuntime.supportsProfiles(schema1), "PROFILE_SCHEMA1_REQUIRES_COMPONENT_UPDATE")
let hotfix=try makeOld("HotfixSchema3")
let hotfixOuter=hotfix.appendingPathComponent("Contents/Info.plist")
var hotfixState=try ReleaseUpdater.plist(hotfixOuter);hotfixState[CompatibilityRuntime.schemaKey]=CompatibilityRuntime.currentSchema
hotfixState["CFBundleVersion"]=String(ReleaseUpdater.build(template)-1);try plist(hotfixState,hotfixOuter)
let hotfixInner=hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Info.plist")
var hotfixFields=try ReleaseUpdater.plist(hotfixInner);hotfixFields["CFBundleShortVersionString"]="44.00.1";try plist(hotfixFields,hotfixInner)
try sign(hotfixInner.deletingLastPathComponent());try sign(hotfix)
check(CompatibilityRuntime.supportsProfiles(hotfix) && CompatibilityRuntime.needsUpdate(hotfix,from:template),"OLD_SCHEMA3_RUNTIME_REFRESH_AVAILABLE")
let hotfixBytes=try Data(contentsOf:hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))
try CompatibilityRuntime.enable(in:hotfix,from:template,supportedGameVersions:["44.00","44.00.1"])
check(!CompatibilityRuntime.needsUpdate(hotfix,from:template),"HOTFIX_RUNTIME_REFRESH_COMPLETED")
check(try Data(contentsOf:hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))==hotfixBytes,"HOTFIX_RUNTIME_REFRESH_PRESERVES_GAME")
// A pending preview keeps its build number. Substitute another signed fixture
// library to model the older window runtime while keeping the game bytes fixed.
let framePath="Contents/Resources/FnMacFrameCompat.dylib"
try Data(contentsOf:template.appendingPathComponent("Contents/Resources/FnMacAudioCompat.dylib"))
    .write(to:hotfix.appendingPathComponent(framePath),options:.atomic)
try sign(hotfix)
check(CompatibilityRuntime.needsUpdate(hotfix,from:template),"SAME_BUILD_FRAME_DIFFERENCE_DETECTED")
try CompatibilityRuntime.enable(in:hotfix,from:template,supportedGameVersions:["44.00","44.00.1"])
check(!CompatibilityRuntime.needsUpdate(hotfix,from:template),"SAME_BUILD_NO_REPEAT_AFTER_APPLY")
var privacyInfo=try ReleaseUpdater.plist(hotfixOuter);privacyInfo.removeValue(forKey:"NSMicrophoneUsageDescription");try plist(privacyInfo,hotfixOuter);try sign(hotfix)
check(CompatibilityRuntime.needsUpdate(hotfix,from:template),"SAME_BUILD_MISSING_MICROPHONE_METADATA_DETECTED")
try CompatibilityRuntime.enable(in:hotfix,from:template,supportedGameVersions:["44.00","44.00.1"])
check((try ReleaseUpdater.plist(hotfixOuter))["NSMicrophoneUsageDescription"] as? String != nil,"EXISTING_RUNTIME_MICROPHONE_METADATA_REPAIRED")
check(!CompatibilityRuntime.needsUpdate(hotfix,from:template),"PRIVACY_REPAIR_NOT_REPEATED")

check(try Data(contentsOf:hotfix.appendingPathComponent(framePath)) == Data(contentsOf:template.appendingPathComponent(framePath)),"SAME_BUILD_FRAME_MATCHES_TEMPLATE")
check(try Data(contentsOf:hotfix.appendingPathComponent("Contents/Resources/Fortnite.app/Probe"))==hotfixBytes,"SAME_BUILD_GAME_UNCHANGED")
let memoryPath="Contents/Resources/FnMacMemoryCompat.dylib"
try Data(contentsOf:template.appendingPathComponent("Contents/Resources/FnMacAudioCompat.dylib"))
    .write(to:hotfix.appendingPathComponent(memoryPath),options:.atomic)
try sign(hotfix)
check(CompatibilityRuntime.needsUpdate(hotfix,from:template),"SAME_BUILD_SESSION_DIFFERENCE_DETECTED")
try CompatibilityRuntime.enable(in:hotfix,from:template,supportedGameVersions:["44.00","44.00.1"])
check(!CompatibilityRuntime.needsUpdate(hotfix,from:template),"SAME_BUILD_SESSION_REFRESH_COMPLETED")
let app = try makeOld("Success")
check(!CompatibilityRuntime.supportsProfiles(app), "PROFILE_OLD_RUNTIME_DETECTED")
let gamePath = "Contents/Resources/Fortnite.app/Probe", mapPath = "Contents/Resources/Fortnite.app/downloaded-map.fixture"
let beforeGame = try Data(contentsOf: app.appendingPathComponent(gamePath))
let beforeMap = try Data(contentsOf: app.appendingPathComponent(mapPath))
let rollback = try makeOld("Rollback")
let beforeBootstrap = try Data(contentsOf: rollback.appendingPathComponent("Contents/MacOS/Fortnite"))
let beforeInfo = try Data(contentsOf: rollback.appendingPathComponent("Contents/Info.plist"))
try CompatibilityRuntime.enable(in: app, from: template)
check(CompatibilityRuntime.supportsProfiles(app), "PROFILE_COMPONENT_UPDATE_ENABLED")
check(try Data(contentsOf: app.appendingPathComponent(gamePath)) == beforeGame, "PROFILE_GAME_BINARY_UNCHANGED")
check(try Data(contentsOf: app.appendingPathComponent(mapPath)) == beforeMap, "PROFILE_DOWNLOADS_UNCHANGED")
check(try instructions(app.appendingPathComponent("Contents/MacOS/Fortnite")) == instructions(template.appendingPathComponent("Contents/MacOS/Fortnite")), "PROFILE_COHERENT_BOOTSTRAP_INSTALLED")
for path in CompatibilityRuntime.componentPaths where path != "Contents/MacOS/Fortnite" {
    check(try Data(contentsOf: app.appendingPathComponent(path)) == Data(contentsOf: template.appendingPathComponent(path)), "PROFILE_COMPONENT_MATCH_" + URL(fileURLWithPath: path).lastPathComponent)
}
rejects("PROFILE_SWAP_FAULT_REJECTED") { try CompatibilityRuntime.enable(in: rollback, from: template, fault: { throw TestFault() }) }
check(!CompatibilityRuntime.supportsProfiles(rollback), "PROFILE_ROLLBACK_OLD_CAPABILITY")
check(try Data(contentsOf: rollback.appendingPathComponent("Contents/MacOS/Fortnite")) == beforeBootstrap, "PROFILE_ROLLBACK_BOOTSTRAP")
check(try Data(contentsOf: rollback.appendingPathComponent("Contents/Info.plist")) == beforeInfo, "PROFILE_ROLLBACK_INFO")
try ReleaseUpdater.command("/usr/bin/codesign", ["--verify", "--deep", "--strict", rollback.path])
var newer = try ReleaseUpdater.plist(rollback.appendingPathComponent("Contents/Info.plist"))
newer["CFBundleVersion"] = String(ReleaseUpdater.build(template) + 1)
try plist(newer, rollback.appendingPathComponent("Contents/Info.plist")); try sign(rollback)
rejects("PROFILE_NO_DOWNGRADE_NEWER_RUNTIME") { try CompatibilityRuntime.enable(in: rollback, from: template) }
let foreign = try makeOld("ForeignKey")
try Data(repeating: 1, count: 32).write(to: foreign.appendingPathComponent("Contents/Resources/UpdatePublicKey.bin"), options: .atomic)
try sign(foreign)
rejects("PROFILE_FOREIGN_KEY_REJECTED") { try CompatibilityRuntime.enable(in: foreign, from: template) }
// A normal signed-update application replaces components, not profile preferences.
let suite = "FnMacProfileUpdate-" + UUID().uuidString
let store = UserDefaults(suiteName: suite)!
defer { store.removePersistentDomain(forName: suite) }
FnMacCompatibilityProfile.select(.legacy164, in: store)
let package = temp.appendingPathComponent("FnMacCompatibility")
try fm.createDirectory(at: package, withIntermediateDirectories: false)
for path in CompatibilityRuntime.componentPaths {
    try copy(template.appendingPathComponent(path), package.appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent))
}
try copy(template.appendingPathComponent("Contents/Resources/UpdatePublicKey.bin"), package.appendingPathComponent("UpdatePublicKey.bin"))
// Release packaging re-signs this copied executable as standalone code before
// the destination bundle is assembled and signed again.
try sign(package.appendingPathComponent("Fortnite"))
let nextBuild = ReleaseUpdater.build(app) + 1
try plist(["Build": nextBuild, "GameVersion": "44.00", "CompatibilityProfilesSchema": CompatibilityRuntime.currentSchema], package.appendingPathComponent("Metadata.plist"))
let zip = temp.appendingPathComponent("Runtime.zip")
try ReleaseUpdater.command("/usr/bin/ditto", ["-c", "-k", "--keepParent", package.path, zip.path])
let data = try Data(contentsOf: zip)
let payload = UpdatePayload(name: "Runtime.zip", size: data.count, sha256: ReleaseUpdater.hash(data))
let manifest = UpdateManifest(schema: 1, repository: ReleaseUpdater.repository, version: "1.6.9", build: nextBuild, installer: payload, compatibility: payload)
try ReleaseUpdater.applyCompatibility(data, expected: payload, manifest: manifest, to: app)
check(CompatibilityRuntime.supportsProfiles(app), "PROFILE_CAPABILITY_SURVIVES_UPDATE")
check(FnMacCompatibilityProfile.selected(in: UserDefaults(suiteName: suite)!) == .legacy164, "PROFILE_CHOICE_SURVIVES_UPDATE")
check(try Data(contentsOf: app.appendingPathComponent(gamePath)) == beforeGame, "PROFILE_UPDATE_GAME_PRESERVED")
let link = temp.appendingPathComponent("Linked.app")
try fm.createSymbolicLink(at: link, withDestinationURL: app)
rejects("PROFILE_SYMLINK_TARGET_REJECTED") { try CompatibilityRuntime.enable(in: link, from: template) }
print("PROFILE_TRANSACTION_TESTS=PASS")
