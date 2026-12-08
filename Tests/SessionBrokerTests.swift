import Foundation
import Darwin

func check(_ value: Bool, _ name: String) {
    print(name + "=" + (value ? "PASS" : "FAIL"))
    if !value { exit(1) }
}
let args = CommandLine.arguments
guard args.count == 6 else { exit(64) }
let probe = URL(fileURLWithPath: args[1]), library = args[2], identity = args[3], home = URL(fileURLWithPath: args[4]), other = URL(fileURLWithPath: args[5])
func action(_ name: String, program: URL? = nil, wrongHost: Bool = false) throws {
    let child = Process(), input = Pipe()
    let channel = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
    child.executableURL = program ?? probe
    child.arguments = [name, identity]
    var env = ProcessInfo.processInfo.environment
    env["DYLD_INSERT_LIBRARIES"] = library
    env["FNMAC_SESSION_CHANNEL"] = channel
    env["FNMAC_SESSION_HOST_PID"] = String(getpid() + (wrongHost ? 1 : 0))
    env["FNMAC_SESSION_TEST_WAIT"] = "1"
    child.environment = env; child.standardInput = input
    try child.run()
    let broker = try SessionBroker(home: home, channel: channel, peer: child.processIdentifier)
    defer { broker.stop() }
    // This parent has the right UID but is not the registered client PID.
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    var address = sockaddr_un(); address.sun_family = sa_family_t(AF_UNIX)
    let path = home.appendingPathComponent(".fm-" + channel).path
    withUnsafeMutableBytes(of: &address.sun_path) { raw in
        _ = path.withCString { strlcpy(raw.baseAddress!.assumingMemoryBound(to: CChar.self), $0, raw.count) }
    }
    let result = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    var byte: UInt8 = 0
    check(result == 0 && Darwin.read(fd, &byte, 1) == 0, "UNREGISTERED_PID_REJECTED")
    Darwin.close(fd)
    try input.fileHandleForWriting.write(contentsOf: Data([10]))
    try input.fileHandleForWriting.close()
    child.waitUntilExit()
    check(child.terminationStatus == 0, "BROKER_ACTION_" + name)
}
do {
    if ProcessInfo.processInfo.environment["FNMAC_NATIVE_TEST_MODE"] == "seed" {
        try action("missing"); try action("add")
        print("NATIVE_RELAUNCH_SEED=PASS"); exit(0)
    }
    if ProcessInfo.processInfo.environment["FNMAC_NATIVE_TEST_MODE"] == "resume" {
        try action("read", program: other)
        check(FnMacSessionStoreReadCount() == 1, "NATIVE_RELAUNCH_EXISTING_ENCRYPTED_ENTRY_READ")
        try action("delete", program: other)
        print("NATIVE_RELAUNCH_SESSION_PERSISTENCE=PASS"); exit(0)
    }
    for name in ["missing", "add", "duplicate", "read", "attributes", "combined", "isolated", "protected", "sync", "no-broad-query"] { try action(name) }
    let before = FnMacSessionStoreReadCount()
    try action("burst")
    let actual = FnMacSessionStoreReadCount() - before
    print("REAL_KEYCHAIN_DECRYPTS_FOR_100_READS=\(actual)")
    check(actual <= 1, "REAL_KEYCHAIN_READS_COALESCED")
    try action("read", program: other)
    print("DIFFERENT_CLIENT_SIGNATURE_SAME_SESSION=PASS")
    try action("bridge-unavailable", wrongHost: true)
    for name in ["update", "read-updated", "delete", "missing", "local-add", "local-read", "local-delete", "data-add", "data-read", "read", "duplicate", "delete", "missing"] { try action(name) }
    print("BINARY_AND_STRING_IDENTITIES=PASS")
    print("SESSION_STORAGE_ACROSS_PROCESSES=PASS")
    print("PID_CHECKED_NATIVE_SESSION_BROKER=PASS")
} catch { print("SESSION_BROKER_TEST_ERROR=" + String(describing: type(of: error))); exit(1) }
