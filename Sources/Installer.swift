import AppKit
import Darwin
import CryptoKit
import CoreServices
import UniformTypeIdentifiers

struct InstallError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct CommandResult {
    let status: Int32
    let log: String
}

struct Installation {
    let app: URL
    let launcher: URL?
    let folder: URL
    let signature: CommandResult
    let platforms: [String]
}

enum Installer {
    static let fm = FileManager.default

    static func destination() throws -> URL {
        URL(fileURLWithPath: "/Applications", isDirectory: true)
    }

    static func command(_ executable: String, _ arguments: [String], log: URL) throws -> CommandResult {
        try Data().write(to: log)
        let logHandle = try FileHandle(forWritingTo: log)
        defer { try? logHandle.close() }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.standardOutput = logHandle
        task.standardError = logHandle
        try task.run()
        task.waitUntilExit()
        let reader = try FileHandle(forReadingFrom: log)
        defer { try? reader.close() }
        let bytes = try reader.read(upToCount: 4096) ?? Data()
        return CommandResult(status: task.terminationStatus, log: String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func preserveQuarantine(from source: URL, to app: URL) throws {
        let name = "com.apple.quarantine"
        let size = getxattr(source.path, name, nil, 0, 0, 0)
        if size < 0 && errno == ENOATTR { return }
        guard size >= 0, size <= 65536 else { throw InstallError(message: "Could not read the IPA security attributes.") }
        if size == 0 { return }
        var bytes = Data(count: size)
        let copied = bytes.withUnsafeMutableBytes { getxattr(source.path, name, $0.baseAddress, $0.count, 0, 0) }
        guard copied == size, bytes.withUnsafeBytes({ setxattr(app.path, name, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) }) == 0 else {
            throw InstallError(message: "Could not preserve the original file quarantine attribute.")
        }
    }

    static func extract(_ input: URL, to out: URL, patch: Bool = false, replacement: InstallIdentity? = nil, progress: (String) -> Void) throws -> Installation {
        guard input.isFileURL, input.pathExtension.lowercased() == "ipa",
              try input.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw InstallError(message: "Choose a local .ipa file.")
        }

        let header = try FileHandle(forReadingFrom: input)
        let magic = try header.read(upToCount: 4)
        try header.close()
        guard magic == Data([0x50, 0x4b, 0x03, 0x04]) else {
            throw InstallError(message: "This file is not a valid IPA ZIP archive.")
        }

        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let scratch = out.appendingPathComponent(".FnMacInstaller-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: NSNumber(value: 0o700)])
        defer { try? fm.removeItem(at: scratch) }
        let expanded = scratch.appendingPathComponent("Expanded", isDirectory: true)
        try fm.createDirectory(at: expanded, withIntermediateDirectories: false)

        progress("Extracting the IPA…")
        let unpack = try command("/usr/bin/tar", [
            "-xkf", input.path, "--safe-writes", "--no-same-owner", "--no-same-permissions", "--no-acls", "--no-fflags",
            "-C", expanded.path
        ], log: scratch.appendingPathComponent("extraction.log"))
        guard unpack.status == 0 else {
            throw InstallError(message: "Extraction failed (exit code \(unpack.status)).\n\(unpack.log)")
        }

        progress("Checking the app bundle…")
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .linkCountKey]
        let payload = expanded.appendingPathComponent("Payload", isDirectory: true)
        let payloadValues = try? payload.resourceValues(forKeys: Set(keys))
        guard payloadValues?.isDirectory == true, payloadValues?.isSymbolicLink != true else {
            throw InstallError(message: "The IPA does not contain a valid Payload folder.")
        }
        let bundles = try fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: keys)
            .filter { $0.pathExtension.lowercased() == "app" }
        guard bundles.count == 1, let bundle = bundles.first else {
            throw InstallError(message: "Expected exactly one .app inside Payload.")
        }
        let bundleValues = try bundle.resourceValues(forKeys: Set(keys))
        guard bundleValues.isDirectory == true, bundleValues.isSymbolicLink != true else {
            throw InstallError(message: "The IPA app bundle is not a regular directory.")
        }
        if let permission = try? fm.attributesOfItem(atPath: bundle.path)[.posixPermissions] as? NSNumber, permission.intValue & 0o7000 != 0 {
            throw InstallError(message: "The bundle contains unexpected permissions.")
        }
        var enumerationError: Error?
        guard let members = fm.enumerator(at: bundle, includingPropertiesForKeys: keys, errorHandler: { _, error in
            enumerationError = error
            return false
        }) else {
            throw InstallError(message: "Could not inspect the app bundle.")
        }
        for case let member as URL in members {
            let v = try member.resourceValues(forKeys: Set(keys))
            guard v.isSymbolicLink != true,
                  v.isDirectory == true || (v.isRegularFile == true && (v.linkCount ?? 1) == 1) else {
                throw InstallError(message: "The app contains a link or a special file.")
            }
        }
        if let enumerationError { throw enumerationError }

        let plist = bundle.appendingPathComponent("Info.plist")
        guard let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String: Any],
              let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty,
              executable != ".", executable != "..", !executable.contains("/"),
              (try? bundle.appendingPathComponent(executable).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw InstallError(message: "The app does not declare a valid executable.")
        }
        let executableURL = bundle.appendingPathComponent(executable)
        let executableHandle = try FileHandle(forReadingFrom: executableURL)
        let executableMagic = try executableHandle.read(upToCount: 4)
        try executableHandle.close()
        let machOHeaders: Set<Data> = [
            Data([0xcf, 0xfa, 0xed, 0xfe]), Data([0xce, 0xfa, 0xed, 0xfe]),
            Data([0xfe, 0xed, 0xfa, 0xcf]), Data([0xfe, 0xed, 0xfa, 0xce]),
            Data([0xca, 0xfe, 0xba, 0xbe]), Data([0xca, 0xfe, 0xba, 0xbf])
        ]
        guard let executableMagic, machOHeaders.contains(executableMagic),
              let mode = try fm.attributesOfItem(atPath: executableURL.path)[.posixPermissions] as? NSNumber else {
            throw InstallError(message: "The main executable is not a valid Mach-O file.")
        }
        if mode.intValue & 0o100 == 0 {
            try fm.setAttributes([.posixPermissions: NSNumber(value: (mode.intValue & 0o777) | 0o100)],
                                 ofItemAtPath: executableURL.path)
        }

        if patch {
            try Compatibility.patchKnownBuild(bundle)
            progress("Applying compatibility fixes and local signing…")
            try Compatibility.prepare(bundle, scratch: scratch)
        }
        let signature = try command("/usr/bin/codesign", ["--verify", "--deep", "--strict", bundle.path], log: scratch.appendingPathComponent("signature.log"))
        if patch && signature.status != 0 {
            throw InstallError(message: "The prepared copy failed signature verification.\n" + signature.log)
        }
        try preserveQuarantine(from: input, to: bundle)
        let prepared = scratch.appendingPathComponent("Ready", isDirectory: true)
        try fm.createDirectory(at: prepared, withIntermediateDirectories: false)
        let stagedApp: URL
        if patch {
            stagedApp = try makeSingleApp(from: bundle, in: prepared, scratch: scratch)
            try preserveQuarantine(from: input, to: stagedApp)
        } else {
            stagedApp = prepared.appendingPathComponent(bundle.lastPathComponent, isDirectory: true)
            try fm.moveItem(at: bundle, to: stagedApp)
        }
        var finalApp: URL
        if patch {
            finalApp = out.appendingPathComponent("Fortnite.app", isDirectory:true)
            try InstallTransaction.commit(stagedApp,to:finalApp,approved:replacement) { target in
                let check = try command("/usr/bin/codesign",["--verify","--deep","--strict",target.path],log:scratch.appendingPathComponent("installed-signature.log"))
                guard check.status == 0 else { throw InstallError(message:"The installed copy failed verification. " + check.log) }
            }
        } else {
            var suffix = 1
            let stem = stagedApp.deletingPathExtension().lastPathComponent
            while true {
                let name = suffix == 1 ? stagedApp.lastPathComponent : "\(stem) (\(suffix)).app"
                finalApp = out.appendingPathComponent(name,isDirectory:true)
                if !fm.fileExists(atPath:finalApp.path) && (try? fm.destinationOfSymbolicLink(atPath:finalApp.path)) == nil {
                    do { try fm.moveItem(at:stagedApp,to:finalApp);break }
                    catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileWriteFileExistsError {}
                }
                suffix += 1
                if suffix > 999 { throw InstallError(message:"Too many applications with the same name in the selected output folder.") }
            }
        }
        if patch { LSRegisterURL(finalApp as CFURL, true) }
        return Installation(app: finalApp, launcher: nil, folder: out, signature: signature,
                            platforms: patch ? ["MacOSX"] : (info["CFBundleSupportedPlatforms"] as? [String] ?? []))
    }

    static func makeSingleApp(from game: URL, in folder: URL, scratch: URL) throws -> URL {
        guard let resources = Bundle.main.resourceURL else { throw InstallError(message: "Installer resources are missing.") }
        let template = resources.appendingPathComponent("Fortnite.app")
        guard fm.fileExists(atPath: template.path) else { throw InstallError(message: "The bundled application template is missing. Re-extract the installer ZIP.") }
        let app = folder.appendingPathComponent("Fortnite.app")
        try fm.copyItem(at: template, to: app)
        let embedded = app.appendingPathComponent("Contents/Resources/Fortnite.app")
        try fm.moveItem(at: game, to: embedded)
        // The copied game keeps its verified local signature and original bundle ID.
        // Only the new containing application is signed here; no signing of the source IPA.
        let signed = try command("/usr/bin/codesign", ["--force", "--sign", "-", "--timestamp=none", app.path],
                                 log: scratch.appendingPathComponent("single-app-sign.log"))
        guard signed.status == 0 else { throw InstallError(message: "Application signing failed: " + signed.log) }
        let verified = try command("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path],
                                   log: scratch.appendingPathComponent("single-app-verify.log"))
        guard verified.status == 0 else { throw InstallError(message: "Application verification failed: " + verified.log) }
        try ("Open Fortnite.app directly from Finder or search for Fortnite in Spotlight.\n" +
             "The game, compatibility adapters and startup component are all inside that one app.\n" +
             "You can move Fortnite.app as a unit. There is no separate PlayFn / Play Fortnite app.\n" +
             "Local ad-hoc signing requires no Apple ID. This is still a sideloaded installation.\n" +
             "Microphone / voice chat are not enabled by the playback audio fix.\n")
            .write(to: folder.appendingPathComponent("READ ME.txt"), atomically: true, encoding: .utf8)
        return app
    }

}

// Loader metadata only: no gameplay, integrity, authentication, or machine-security patches.
enum Compatibility {
    static let fm = FileManager.default
    static func fail(_ message: String) -> InstallError { InstallError(message: message) }
    static func patchKnownBuild(_ app: URL) throws {
        let plist = app.appendingPathComponent("Info.plist")
        guard let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String == "com.epicgames.FortniteGame",
              info["CFBundleShortVersionString"] as? String == "44.00",
              let name = info["CFBundleExecutable"] as? String else {
            throw fail("Unsupported IPA. This installer targets the tested Fortnite 44.00 KBM build only.")
        }
        let executable = app.appendingPathComponent(name)
        let handle = try FileHandle(forReadingFrom: executable)
        defer { try? handle.close() }
        var digest = SHA256()
        while let data = try handle.read(upToCount: 1024*1024), !data.isEmpty { digest.update(data: data) }
        let hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
        guard SupportedBuilds.accepts(hash) else {
            throw fail("Unsupported executable SHA-256: " + hash + "\nUse a tested Fortnite 44.00 KBM IPA (original or corrected), not an already prepared app.")
        }
        let old = "RequiredEntitlements".data(using: .utf16LittleEndian)! + Data([0,0])
        let new = "OptionalEntitlements".data(using: .utf16LittleEndian)! + Data([0,0])
        var binary = try Data(contentsOf: executable)
        let offset = 0x0d0b1f26
        guard binary.count >= offset+old.count, binary[offset..<offset+old.count] == old,
              binary.range(of: old)?.lowerBound == offset,
              binary.range(of: old, in: (offset+old.count)..<binary.count) == nil else {
            throw fail("The expected memory-configuration constant does not match. No patch was applied.")
        }
        binary.replaceSubrange(offset..<offset+old.count, with: new)
        try binary.write(to: executable, options: .atomic)
    }
    static func u32(_ b: Data, _ n: Int, big: Bool = false) throws -> UInt32 {
        guard n >= 0, n <= b.count - 4 else { throw fail("Truncated Mach-O header.") }
        let bytes = Array(b[n..<n+4])
        return big ? bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            : bytes.reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }
    static func put(_ value: UInt32, in b: inout Data, at offset: Int) {
        b.replaceSubrange(offset..<offset+4, with: (0..<4).map { UInt8((value >> ($0*8)) & 255) })
    }
    static func headerIsMachO(_ b: Data) -> Bool {
        guard b.count >= 4 else { return false }
        return [Data([0xcf,0xfa,0xed,0xfe]), Data([0xca,0xfe,0xba,0xbe]),
                Data([0xca,0xfe,0xba,0xbf])].contains(Data(b.prefix(4)))
    }
    static func thin(_ original: Data) throws -> Data {
        let magic = try u32(original, 0, big: true)
        if magic != 0xcafebabe && magic != 0xcafebabf { return original }
        let count = Int(try u32(original, 4, big: true))
        guard count > 0, count <= 32, magic == 0xcafebabe else {
            throw fail("Unsupported universal executable format.")
        }
        for i in 0..<count {
            let at = 8 + i*20
            let cpu = try u32(original, at, big: true)
            let sub = try u32(original, at+4, big: true)
            let offset = Int(try u32(original, at+8, big: true))
            let size = Int(try u32(original, at+12, big: true))
            guard offset >= 8 + count*20, size >= 32, offset <= original.count,
                  size <= original.count-offset else { throw fail("Invalid universal slice.") }
            if cpu == 0x100000c && (sub & 0xffffff) == 0 {
                return Data(original[offset..<offset+size])
            }
        }
        throw fail("The executable has no generic ARM64 slice.")
    }
    static func retarget(_ url: URL) throws -> String {
        let original = try Data(contentsOf: url, options: .mappedIfSafe)
        var binary = try thin(original)
        guard try u32(binary, 0) == 0xfeedfacf, try u32(binary,4) == 0x100000c,
              try u32(binary,8) & 0xffffff == 0 else { throw fail("Expected a generic ARM64 Mach-O: " + url.lastPathComponent) }
        let count = Int(try u32(binary,16)), commandBytes = Int(try u32(binary,20))
        guard count > 0, count <= 8192, commandBytes <= binary.count-32,
              commandBytes < 1024*1024 else { throw fail("Invalid load-command table.") }
        var offset = 32
        var commands: [Data] = []
        var changes = [String]()
        var foundVersion = false
        for _ in 0..<count {
            let kind = try u32(binary, offset), size = Int(try u32(binary, offset+4))
            guard size >= 8, size % 8 == 0, offset <= 32+commandBytes-size else {
                throw fail("Invalid load command.")
            }
            var command = Data(binary[offset..<offset+size])
            if kind == 0x21 || kind == 0x2c {
                guard size >= 20, try u32(command,16) == 0 else {
                    throw fail("The binary is encrypted; no changes were made.")
                }
            }
            if kind == 0x32 {
                guard size >= 24 else { throw fail("Incomplete LC_BUILD_VERSION.") }
                let platform = try u32(command,8)
                guard [1,2,6].contains(platform) else { throw fail("Unsupported Mach-O platform.") }
                foundVersion = true
                if platform == 2 {
                    put(6, in: &command, at: 8)
                    put(0x000d0100, in: &command, at: 12)
                    changes.append("LC_BUILD_VERSION.platform 2→6; minos→13.1; SDK preserved")
                }
            }
            if kind == 0x25 { // LC_VERSION_MIN_IPHONEOS
                guard size == 16 else { throw fail("Invalid legacy iOS version command.") }
                var replacement = Data(count: 24)
                put(0x32, in: &replacement, at: 0)
                put(24, in: &replacement, at: 4)
                put(6, in: &replacement, at: 8)
                put(0x000d0100, in: &replacement, at: 12)
                put(try u32(command,12), in: &replacement, at: 16)
                command = replacement
                foundVersion = true
                changes.append("LC_VERSION_MIN_IPHONEOS→LC_BUILD_VERSION Mac Catalyst 13.1")
            }
            if kind == 0x24 { foundVersion = true } // Already native macOS
            if [0xc,0x80000018,0x8000001f,0x80000023].contains(kind) {
                let nameOffset = Int(try u32(command,8))
                guard nameOffset >= 24, nameOffset < command.count,
                      let zero = command[nameOffset...].firstIndex(of: 0) else { throw fail("Invalid library name.") }
                let name = String(decoding: command[nameOffset..<zero], as: UTF8.self)
                if name == "@rpath/libswiftUIKit.dylib" {
                    throw fail("This IPA needs an additional Swift UIKit library fix that this installer does not apply.")
                }
            }
            commands.append(command)
            offset += size
        }
        guard offset == 32+commandBytes, foundVersion else { throw fail("Missing or inconsistent platform metadata.") }
        let newCommands = commands.reduce(into: Data()) { $0.append($1) }
        if newCommands.count > commandBytes {
            let growth = newCommands.count-commandBytes, start = 32+commandBytes
            guard growth <= binary.count-start,
                  binary[start..<start+growth].allSatisfy({ $0 == 0 }) else {
                throw fail("Insufficient header padding; the original binary was left unchanged.")
            }
        }
        let occupied = max(commandBytes,newCommands.count)
        binary.replaceSubrange(32..<32+occupied, with: newCommands + Data(count: occupied-newCommands.count))
        put(UInt32(newCommands.count), in: &binary, at: 20)
        try binary.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: url.path)
        if binary.count != original.count { changes.append("ARM64 slice selected from universal binary") }
        return changes.isEmpty ? "Platform already compatible; local signature renewed" : changes.joined(separator: "; ")
    }

    static func prepare(_ app: URL, scratch: URL) throws {
        guard let iterator = fm.enumerator(at: app, includingPropertiesForKeys: [.isRegularFileKey]) else {
            throw fail("Could not enumerate the bundle.")
        }
        var binaries = [URL]()
        var bundles = [URL]()
        var report = ["FnMacInstaller 1.6.8 — compatibility preparation", "Original IPA preserved. This copy uses local ad-hoc signing without an Apple ID.", "Compatibility adapters: memory estimate, landscape window, playback audio and UDP socket binding."]
        for case let item as URL in iterator {
            if ["app","appex","framework"].contains(item.pathExtension) { bundles.append(item) }
            guard (try item.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { continue }
            let handle = try FileHandle(forReadingFrom: item)
            let head = try handle.read(upToCount: 4) ?? Data()
            try handle.close()
            if headerIsMachO(head) { binaries.append(item) }
        }
        guard !binaries.isEmpty else { throw fail("The IPA contains no recognized binaries.") }
        report.append("Verified known 44.00 KBM executable SHA-256 (original or corrected IPA). UTF-16 RequiredEntitlements → OptionalEntitlements at 0x0d0b1f26.")
        for binary in binaries {
            report.append(binary.path.replacingOccurrences(of: app.path+"/", with: "") + ": " + (try retarget(binary)))
        }
        let mainInfo = try PropertyListSerialization.propertyList(from: Data(contentsOf: app.appendingPathComponent("Info.plist")), format: nil) as? [String:Any]
        guard let mainName = mainInfo?["CFBundleExecutable"] as? String else { throw fail("Missing main executable.") }
        try AdapterLoader.link(app.appendingPathComponent(mainName))
        report.append("Compatibility adapters linked as ordinary executable dependencies; DYLD_INSERT_LIBRARIES is not required.")
        for bundle in bundles + [app] {
            let plist = bundle.appendingPathComponent("Info.plist")
            if fm.fileExists(atPath: plist.path) {
                guard var info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String:Any] else {
                    throw fail("Invalid Info.plist: " + bundle.lastPathComponent)
                }
                info["CFBundleSupportedPlatforms"] = ["MacOSX"]
                info["LSMinimumSystemVersion"] = "13.1"
                info["LSRequiresIPhoneOS"] = false
                info.removeValue(forKey: "UIRequiredDeviceCapabilities")
                if bundle == app {
                    info["CFBundleName"] = "Fortnite"
                    info["CFBundleDisplayName"] = "Fortnite"
                    if let resources = Bundle.main.resourceURL {
                        let icon = resources.appendingPathComponent("Fortnite.app/Contents/Resources/Fortnite.icns")
                        if fm.fileExists(atPath: icon.path) {
                            let installedIcon = app.appendingPathComponent("Fortnite.icns")
                            if fm.fileExists(atPath: installedIcon.path) { try fm.removeItem(at: installedIcon) }
                            try fm.copyItem(at: icon, to: installedIcon)
                            info["CFBundleIconFile"] = "Fortnite"
                        }
                    }
                    let landscape = ["UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
                    for key in ["UISupportedInterfaceOrientations", "UISupportedInterfaceOrientations~ipad", "UISupportedInterfaceOrientations~iphone"] { info[key] = landscape }
                    info["UIDeviceFamily"] = [2]
                }
                try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist, options: .atomic)
            }
            // The original profile stays in the source IPA, never reused with a local identity.
            let profile = bundle.appendingPathComponent("embedded.mobileprovision")
            if fm.fileExists(atPath: profile.path) { try fm.removeItem(at: profile) }
        }
        let entitlementFile = scratch.appendingPathComponent("local-entitlements.plist")
        let entitlements: [String:Bool] = [
            "com.apple.security.app-sandbox": true,
            "com.apple.security.network.client": true,
            "com.apple.security.network.server": true
        ]
        try PropertyListSerialization.data(fromPropertyList: entitlements, format: .xml, options: 0)
            .write(to: entitlementFile)
        func sign(_ path: URL, main: Bool = false) throws {
            var args = ["--force","--sign","-","--timestamp=none"]
            if main { args += ["--entitlements",entitlementFile.path] }
            args.append(path.path)
            let result = try Installer.command("/usr/bin/codesign",args,log: scratch.appendingPathComponent("signing.log"))
            guard result.status == 0 else { throw fail("Local signing failed for " + path.lastPathComponent + ":\n" + result.log) }
        }
        for binary in binaries { try sign(binary) }
        for bundle in bundles.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) { try sign(bundle) }
        report.append("Local entitlements: sandbox, network.client and network.server. No restricted iOS memory entitlements are added.")
        report.append("No ARM64 instructions, gameplay controls or global macOS settings were changed.")
        report.append("Reference: https://github.com/isacucho/FnMacAssistant/blob/main/FnMacAssistant/Services/PatchManager.swift")
        report.append("This installer does not generate provisioning profiles. Audio is playback-only; microphone and voice chat are not enabled.")
        try report.joined(separator: "\n").write(to: app.appendingPathComponent("FnMacInstaller-REPORT.txt"), atomically: true, encoding: .utf8)
        try sign(app, main: true)
    }
}

final class DropArea: NSView {
    var receive: ((URL) -> Bool)?
    var enabled = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.borderWidth = 1
        highlight(false)
        registerForDraggedTypes([.fileURL])
        setAccessibilityLabel("Drop one IPA file here")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }

    private func ipa(_ sender: NSDraggingInfo) -> URL? {
        guard enabled, let objects = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                  options: [.urlReadingFileURLsOnly: true]) as? [URL], objects.count == 1,
              let url = objects.first, url.pathExtension.lowercased() == "ipa" else { return nil }
        return url
    }

    private func highlight(_ active: Bool) {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(active ? 0.22 : 0.075).cgColor
        layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(active ? 0.85 : 0.36).cgColor
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let good = ipa(sender) != nil
        highlight(good)
        return good ? .copy : []
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { highlight(false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlight(false)
        guard let file = ipa(sender) else { return false }
        return receive?(file) == true
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let heading = NSTextField(labelWithString: "FnMacInstaller")
    let headerIcon = NSImageView()
    let updateButton = NSButton(title: "Check for Updates…", target: nil, action: nil)
    var checkingUpdates = false
    let subtitle = NSTextField(labelWithString: "Prepare a Mac copy with local signing. No Apple ID required.")
    let drop = DropArea(frame: .zero)
    let choose = NSButton(title: "Choose IPA…", target: nil, action: nil)
    let optionsButton = NSButton(title: "Options…", target: nil, action: nil)
    var optionsController: OptionsWindowController?
    let status = NSTextField(wrappingLabelWithString: "Destination: /Applications")
    let outputButton = NSButton(title: "Choose Output…", target: nil, action: nil)
    let outputLabel = NSTextField(wrappingLabelWithString: "")
    var outputURL: URL = {
        let legacy = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/FnMacInstaller/Out").path
        if let saved = UserDefaults.standard.string(forKey: "OutputDirectory"), saved.hasPrefix("/"),
           URL(fileURLWithPath: saved).standardizedFileURL.path != legacy {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        return URL(fileURLWithPath: "/Applications", isDirectory: true)
    }()
    let spinner = NSProgressIndicator()
    var window: NSWindow!
    var busy = false
    var pending: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Finder's icon metadata is not sufficient when LaunchServices has cached a
        // generic running-app icon. Assign the real application icon to AppKit too.
        if let iconURL = Bundle.main.url(forResource: "FnMacInstaller", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = icon
            // Draw this application's Dock tile explicitly, without restarting Dock
            // or changing icons / associations belonging to any other application.
            let tile = NSApp.dockTile
            let size = tile.size.width > 0 ? tile.size : NSSize(width: 128, height: 128)
            let iconView = NSImageView(frame: NSRect(origin: .zero, size: size))
            iconView.image = icon
            iconView.imageScaling = .scaleProportionallyUpOrDown
            tile.contentView = iconView
            tile.display()
            if CommandLine.arguments.contains("--presentation-check") {
                func pixels(_ image: NSImage) -> Data? {
                    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                        colorSpaceName: .deviceRGB, bytesPerRow: 256, bitsPerPixel: 32),
                        let bytes = bitmap.bitmapData, let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
                    bytes.initialize(repeating: 0, count: 64*256)
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = context
                    image.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64), from: .zero, operation: .copy, fraction: 1)
                    NSGraphicsContext.restoreGraphicsState()
                    // Compare visible RGBA content, not undefined RGB values under
                    // fully transparent pixels (ICNS and AppKit normalize those differently).
                    let alpha = bitmap.bitmapFormat.contains(.alphaFirst) ? 0 : 3
                    for offset in stride(from: 0, to: 64*256, by: 4) {
                        let a = UInt16(bytes[offset+alpha])
                        for channel in 0..<4 where channel != alpha {
                            bytes[offset+channel] = UInt8((UInt16(bytes[offset+channel])*a+127)/255)
                        }
                    }
                    return Data(bytes: bytes, count: 64*256)
                }
                let expected = pixels(icon)
                let applicationPixels = pixels(NSApp.applicationIconImage)
                var meanError = Double.infinity, alphaError = Double.infinity
                var maximumError = 255
                if let expected, let applicationPixels, expected.count == applicationPixels.count {
                    let errors = zip(expected, applicationPixels).map { abs(Int($0.0)-Int($0.1)) }
                    meanError = Double(errors.reduce(0,+))/Double(errors.count)
                    maximumError = errors.max() ?? 255
                    alphaError = Double(stride(from: 3, to: errors.count, by: 4).reduce(0) { $0 + errors[$1] })/4096.0
                }
                // AppKit applies a color profile to the application icon. The Dock
                // contentView must match the supplied image exactly; the AppKit getter
                // is checked with a small, explicit color-management tolerance.
                let appMatches = meanError <= 8 && maximumError <= 32 && alphaError <= 0.5
                let tileMatches = expected != nil && iconView.image.flatMap(pixels) == expected
                if CommandLine.arguments.count > 2 {
                    let debug = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
                    try? FileManager.default.createDirectory(at: debug, withIntermediateDirectories: true)
                    try? icon.tiffRepresentation?.write(to: debug.appendingPathComponent("Expected.tiff"))
                    try? NSApp.applicationIconImage.tiffRepresentation?.write(to: debug.appendingPathComponent("Runtime.tiff"))
                }
                print(String(format: "APPLICATION_ICON_RGBA_MAE=%.3f MAX=%d ALPHA_MAE=%.3f", meanError, maximumError, alphaError))
                print("INSTALLER_APPLICATION_ICON=" + (appMatches ? "MATCH" : "MISMATCH"))
                print("INSTALLER_DOCK_TILE=" + (tileMatches ? "MATCH" : "MISMATCH"))
                exit(appMatches && tileMatches ? 0 : 2)
            }
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 450),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "FnMacInstaller"
        window.isReleasedWhenClosed = false
        window.center()

        let content = NSView()
        window.contentView = content
        if let logo = Bundle.main.url(forResource: "fnmaclogo", withExtension: "png") { headerIcon.image = NSImage(contentsOf:logo) }
        headerIcon.imageScaling = .scaleProportionallyUpOrDown
        headerIcon.setAccessibilityLabel("FnMacInstaller logo")
        updateButton.target = self
        updateButton.action = #selector(manualUpdateCheck)
        updateButton.bezelStyle = .rounded
        updateButton.font = .systemFont(ofSize:11)
        heading.font = .systemFont(ofSize: 29, weight: .semibold)
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabelColor
        status.maximumNumberOfLines = 2

        let vsyncDisclaimer = NSTextField(wrappingLabelWithString:
            "It is recommended to keep VSync enabled in Fortnite. Turning it off may cause stuttering or unstable FPS.")
        vsyncDisclaimer.font = .systemFont(ofSize: 11)
        vsyncDisclaimer.textColor = .secondaryLabelColor
        vsyncDisclaimer.isSelectable = true
        vsyncDisclaimer.setAccessibilityIdentifier("installer.vsyncDisclaimer")

        let symbol = NSImageView()
        symbol.image = NSImage(systemSymbolName: "shippingbox.fill", accessibilityDescription: "IPA archive")?
            .withSymbolConfiguration(.init(pointSize: 30, weight: .medium))
        symbol.contentTintColor = .controlAccentColor
        let instruction = NSTextField(labelWithString: "Drop your .ipa file here")
        instruction.font = .systemFont(ofSize: 16, weight: .semibold)
        let hint = NSTextField(labelWithString: "Fortnite 44.00 KBM • Apple Silicon • Original IPA preserved")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        let dropContents = NSStackView(views: [symbol, instruction, hint])
        dropContents.orientation = .vertical
        dropContents.alignment = .centerX
        dropContents.spacing = 9
        drop.addSubview(dropContents)

        choose.target = self
        choose.action = #selector(pick)
        choose.bezelStyle = .rounded
        choose.keyEquivalent = "\r"
        optionsButton.target = self
        optionsButton.action = #selector(showOptions)
        optionsButton.bezelStyle = .rounded
        optionsButton.setAccessibilityIdentifier("installer.options")
        let actions = NSStackView(views: [choose, optionsButton])
        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.distribution = .fillEqually
        actions.spacing = 12
        outputButton.target = self
        outputButton.action = #selector(pickOutput)
        outputButton.bezelStyle = .rounded
        outputLabel.stringValue = outputURL.path
        outputLabel.font = .systemFont(ofSize: 11)
        outputLabel.textColor = .secondaryLabelColor
        outputLabel.maximumNumberOfLines = 2
        outputLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.stringValue = "Ready to install."
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        for v in [heading, headerIcon, subtitle, drop, actions, status, spinner, outputButton, outputLabel, updateButton, vsyncDisclaimer] { content.addSubview(v) }
        for v in [heading, headerIcon, subtitle, drop, actions, status, spinner, outputButton, outputLabel, updateButton, vsyncDisclaimer, dropContents] {
            v.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: content.topAnchor, constant: 25),
            headerIcon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant:27),
            headerIcon.topAnchor.constraint(equalTo:content.topAnchor,constant:23),
            headerIcon.widthAnchor.constraint(equalToConstant:56),
            headerIcon.heightAnchor.constraint(equalToConstant:56),
            heading.leadingAnchor.constraint(equalTo: headerIcon.trailingAnchor, constant: 12),
            subtitle.leadingAnchor.constraint(equalTo: heading.leadingAnchor),
            subtitle.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 5),
            drop.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 21),
            drop.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant:27),
            drop.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -27),
            drop.heightAnchor.constraint(equalToConstant: 150),
            dropContents.centerXAnchor.constraint(equalTo: drop.centerXAnchor),
            dropContents.centerYAnchor.constraint(equalTo: drop.centerYAnchor),
            actions.topAnchor.constraint(equalTo: drop.bottomAnchor, constant: 16),
            actions.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            choose.widthAnchor.constraint(greaterThanOrEqualToConstant: 116),
            optionsButton.widthAnchor.constraint(equalTo: choose.widthAnchor),
            outputButton.topAnchor.constraint(equalTo: actions.bottomAnchor, constant: 15),
            outputButton.leadingAnchor.constraint(equalTo: drop.leadingAnchor),
            outputLabel.leadingAnchor.constraint(equalTo: outputButton.trailingAnchor, constant: 12),
            outputLabel.trailingAnchor.constraint(equalTo: drop.trailingAnchor),
            outputLabel.centerYAnchor.constraint(equalTo: outputButton.centerYAnchor),
            status.topAnchor.constraint(equalTo: outputButton.bottomAnchor, constant: 15),
            status.leadingAnchor.constraint(equalTo: drop.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: spinner.leadingAnchor, constant: -8),
            spinner.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: drop.trailingAnchor),
            updateButton.topAnchor.constraint(equalTo:status.bottomAnchor,constant:12),
            updateButton.centerXAnchor.constraint(equalTo:content.centerXAnchor),
            vsyncDisclaimer.topAnchor.constraint(equalTo:updateButton.bottomAnchor,constant:16),
            vsyncDisclaimer.leadingAnchor.constraint(equalTo:drop.leadingAnchor),
            vsyncDisclaimer.trailingAnchor.constraint(equalTo:drop.trailingAnchor),
            vsyncDisclaimer.bottomAnchor.constraint(lessThanOrEqualTo:content.bottomAnchor,constant:-20)
        ])
        drop.receive = { [weak self] url in self?.start(url) ?? false }
        // Validate geometry before showing/activating a window, so a CLI test
        // cannot steal focus from a game that is currently being played.
        if CommandLine.arguments.contains("--ui-layout-check") {
            content.layoutSubtreeIfNeeded()
            let group = actions.convert(actions.bounds, to: content)
            let centered = abs(group.midX - content.bounds.midX) < 1
            let notice = vsyncDisclaimer.convert(vsyncDisclaimer.bounds,to:content)
            let updateFrame = updateButton.convert(updateButton.bounds,to:content)
            let expectedHeight = vsyncDisclaimer.cell?.cellSize(forBounds:NSRect(x:0,y:0,width:notice.width,height:1000)).height ?? 0
            let noticeFits = !vsyncDisclaimer.isHidden && notice.width > 0 && notice.height+1 >= expectedHeight &&
                content.bounds.contains(notice) && notice.maxY <= updateFrame.minY-12
            let originalSize = content.bounds.size == NSSize(width:620,height:450)
            print("INSTALL_ACTIONS_CENTERED=" + (centered ? "PASS" : "FAIL"))
            print("INSTALL_ACTIONS_COUNT=\(actions.arrangedSubviews.count)")
            print("INSTALL_ORIGINAL_WINDOW_SIZE=" + (originalSize ? "PASS" : "FAIL"))
            print("INSTALL_VSYNC_DISCLAIMER=" + (noticeFits ? "PASS" : "FAIL"))
            print("INSTALL_DISCLAIMER_TEXT=" + vsyncDisclaimer.stringValue)
            exit(centered && actions.arrangedSubviews.count == 2 && originalSize && noticeFits ? 0 : 2)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let pending { _ = start(pending); self.pending = nil }
        if CommandLine.arguments.contains("--preview-options") { showOptions() }
        if !CommandLine.arguments.contains("--skip-updates") {
            DispatchQueue.main.asyncAfter(deadline:.now()+2) { self.checkForUpdates(manual:false) }
        }
        if let option = CommandLine.arguments.firstIndex(of: "--preview-completion"), CommandLine.arguments.count > option+1 {
            let folder = URL(fileURLWithPath: CommandLine.arguments[option+1], isDirectory: true)
            finished(Installation(app: folder.appendingPathComponent("Game.app"), launcher: nil, folder: folder,
                                  signature: CommandResult(status: 0, log: ""), platforms: ["MacOSX"]))
        }
    }

    @objc func showOptions() {
        if optionsController == nil { optionsController = OptionsWindowController() }
        optionsController?.showWindow(nil)
        optionsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func manualUpdateCheck() { checkForUpdates(manual:true) }
    func checkForUpdates(manual:Bool) {
        guard !busy && !checkingUpdates else { return }
        checkingUpdates=true;updateButton.isEnabled=false
        DispatchQueue.global(qos:.utility).async {
            let result=Result { try ReleaseUpdater.latest(for:Bundle.main.bundleURL,force:manual) }
            DispatchQueue.main.async {
                self.checkingUpdates=false;self.updateButton.isEnabled=true
                guard !self.busy else { return }
                switch result {
                case .success(let update):
                    if let update { self.offerUpdate(update) }
                    else if manual { self.alert("You're up to date", "No newer signed release is available on GitHub.") }
                case .failure(let error):
                    if manual { self.alert("Update check did not complete",error.localizedDescription) }
                }
            }
        }
    }
    func offerUpdate(_ update:VerifiedUpdate) {
        let dialog=NSAlert();dialog.messageText="FnMacInstaller "+update.manifest.version+" is available"
        dialog.informativeText="Download and install the verified update from JustPatrox/FnMacInstaller?"
        dialog.addButton(withTitle:"Update Now");dialog.addButton(withTitle:"Later")
        dialog.beginSheetModal(for:window) { answer in
            guard answer == .alertFirstButtonReturn && !self.busy else { return }
            self.busy=true;self.choose.isEnabled=false;self.drop.enabled=false;self.outputButton.isEnabled=false;self.updateButton.isEnabled=false
            self.spinner.startAnimation(nil);self.status.stringValue="Downloading and verifying update…"
            let target=Bundle.main.bundleURL
            DispatchQueue.global(qos:.userInitiated).async {
                let result=Result {
                    let (data,payload)=try ReleaseUpdater.payload(update,installer:true)
                    try ReleaseUpdater.applyInstaller(data,expected:payload,manifest:update.manifest,to:target)
                }
                DispatchQueue.main.async {
                    self.busy=false;self.spinner.stopAnimation(nil)
                    switch result {
                    case .success:
                        LSRegisterURL(target as CFURL,true)
                        let helper=Process();helper.executableURL=URL(fileURLWithPath:"/bin/sh")
                        helper.arguments=["-c", #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.1; done; /usr/bin/open "$2""#, "fnmac-relaunch", String(getpid()), target.path]
                        helper.standardOutput=FileHandle.nullDevice;helper.standardError=FileHandle.nullDevice
                        do { try helper.run();NSApp.terminate(nil) }
                        catch { self.status.stringValue="Update installed. Reopen FnMacInstaller." }
                    case .failure(let error):
                        self.choose.isEnabled=true;self.drop.enabled=true;self.outputButton.isEnabled=true;self.updateButton.isEnabled=true
                        self.status.stringValue="Update was not installed."
                        self.alert("Update did not complete",error.localizedDescription)
                    }
                }
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.count == 1, let file = urls.first else { return }
        if window == nil { pending = file } else { _ = start(file) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !busy }

    @objc func pick() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "ipa") ?? .data]
        panel.prompt = "Install"
        panel.beginSheetModal(for: window) { result in
            if result == .OK, let file = panel.url { _ = self.start(file) }
        }
    }

    @objc func pickOutput() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose Output Folder"
        panel.message = "The prepared game and its launcher will be saved here."
        panel.prompt = "Choose Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = outputURL
        panel.beginSheetModal(for: window) { result in
            if result == .OK, let url = panel.url {
                self.outputURL = url.standardizedFileURL
                self.outputLabel.stringValue = self.outputURL.path
                self.outputLabel.toolTip = self.outputURL.path
                UserDefaults.standard.set(self.outputURL.path, forKey: "OutputDirectory")
            }
        }
    }

    func start(_ file: URL) -> Bool {
        guard !busy else { return false }
        let replacement: InstallIdentity?
        do {
            let target = outputURL.appendingPathComponent("Fortnite.app",isDirectory:true)
            replacement = try InstallTransaction.existing(at:target)
            if replacement != nil {
                try InstallTransaction.ensureClosed(target)
                let prompt = NSAlert()
                prompt.messageText = "Replace Fortnite?"
                prompt.informativeText = "An installation already exists at \(target.path). Replace it with the prepared IPA? The existing app is restored if installation fails. Game download folders, preferences and keychain items are not deleted. A changed game signature may require signing in again."
                prompt.addButton(withTitle:"Replace")
                prompt.addButton(withTitle:"Cancel")
                prompt.buttons[0].keyEquivalent = ""
                prompt.buttons[1].keyEquivalent = "\u{1b}"
                guard prompt.runModal() == .alertFirstButtonReturn else { return false }
            }
        } catch { alert("Installation not started",error.localizedDescription);return false }
        busy = true
        choose.isEnabled = false
        outputButton.isEnabled = false
        let selectedOutput = outputURL
        drop.enabled = false
        spinner.startAnimation(nil)
        status.stringValue = "Preparing \(file.lastPathComponent)…"
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try Installer.extract(file, to: selectedOutput, patch: true, replacement:replacement) { message in
                    DispatchQueue.main.async { self.status.stringValue = message }
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                self.drop.enabled = true
                self.choose.isEnabled = true
                self.outputButton.isEnabled = true
                self.spinner.stopAnimation(nil)
                self.window.makeKeyAndOrderFront(nil)
                switch result {
                case .success(let extraction): self.finished(extraction)
                case .failure(let error):
                    self.status.stringValue = "Installation did not complete."
                    self.alert("Installation failed", error.localizedDescription)
                }
            }
        }
        return true
    }

    func finished(_ install: Installation) {
        status.stringValue = "Installed: " + install.app.lastPathComponent
        let a = NSAlert()
        a.messageText = "Installation complete"
        a.informativeText = "Saved to " + install.app.path +
            "\n\nMemory, landscape, playback audio and UDP networking fixes are included. Local signatures verified.\n\nOpen Fortnite.app directly, or search for Fortnite in Spotlight."
        a.addButton(withTitle: "Open")
        a.addButton(withTitle: "Open Folder")
        let done = a.addButton(withTitle: "Done")
        done.keyEquivalent = "\u{1b}"
        a.buttons.first?.keyEquivalent = ""
        a.beginSheetModal(for: window) { choice in
            if choice == .alertFirstButtonReturn {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: install.app, configuration: config) { _, error in
                    if let error { DispatchQueue.main.async { self.alert("Could not open Fortnite", error.localizedDescription) } }
                }
            } else if choice == .alertSecondButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([install.app])
            }
        }
    }

    func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = title
        a.informativeText = message
        a.addButton(withTitle: "OK")
        a.beginSheetModal(for: window)
    }
}

if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--check-updates-cli" {
    do {
        if let update=try ReleaseUpdater.latest(for:Bundle.main.bundleURL,force:true) { print("UPDATE_AVAILABLE="+update.manifest.version) }
        else { print("UPDATE_STATUS=UP_TO_DATE") }
        exit(0)
    } catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1) }
}

if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--default-destination" {
    do { print("DEFAULT_OUTPUT=" + (try Installer.destination()).path); exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8)); exit(1) }
}

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--validate-build" {
    do { try Compatibility.patchKnownBuild(URL(fileURLWithPath: CommandLine.arguments[2])); print("SUPPORTED_BUILD_PATCHED"); exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8)); exit(1) }
}

if [4,5].contains(CommandLine.arguments.count) && ["--extract", "--patch"].contains(CommandLine.arguments[1]) {
    do {
        let patch = CommandLine.arguments[1] == "--patch"
        let replace = CommandLine.arguments.count == 5 && CommandLine.arguments[4] == "--replace"
        guard CommandLine.arguments.count == 4 || (patch && replace) else { throw InstallError(message:"Usage: --patch IPA OUTPUT [--replace]") }
        let out = URL(fileURLWithPath:CommandLine.arguments[3],isDirectory:true)
        let target = out.appendingPathComponent("Fortnite.app",isDirectory:true)
        let approval = patch ? try InstallTransaction.existing(at:target) : nil
        guard approval == nil || replace else { throw InstallError(message:"Fortnite.app already exists. Use --replace to confirm replacement.") }
        if approval != nil { try InstallTransaction.ensureClosed(target) }
        let result = try Installer.extract(URL(fileURLWithPath: CommandLine.arguments[2]),
                                           to:out, patch:patch,replacement:replace ? approval : nil,
                                           progress: { print($0) })
        print("Saved: \(result.app.path)")
        print("Platforms: \(result.platforms.joined(separator: ", "))")
        print("Signature verification: \(result.signature.status)")
        if !result.signature.log.isEmpty { print(result.signature.log) }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
