import Foundation
import Darwin
import Security

// Private, per-launch AF_UNIX endpoint inside the game's existing sandbox container.
// Only the exact kernel-reported game PID + current UID can use this endpoint.
final class SessionBroker {
    static var diagnostic: (String) -> Void = { _ in }
    private let mutex = NSLock()
    private var descriptor: Int32 = -1
    private var peer: pid_t = 0
    private var cancelled = false
    private let path: String
    private static let maximum = 600 * 1024
    let channel: String

    static func containerHome(identifier: String) -> URL? {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers")
        let entries = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])) ?? []
        var readable = 0, directories = 0, errors: [String:Int] = [:]
        let matches = entries.filter { url in
            do {
                let attrs = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard attrs.isDirectory == true, attrs.isSymbolicLink != true else { return false }
                directories += 1
                let bytes = try Data(contentsOf: url.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))
                guard bytes.count <= 1_048_576, let plist = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String:Any] else { return false }
                readable += 1
                return plist["MCMMetadataIdentifier"] as? String == identifier
            } catch { let e = error as NSError; errors[e.domain + ":" + String(e.code),default:0] += 1; return false }
        }
        diagnostic("CONTAINER_SCAN entries=\(entries.count) dirs=\(directories) readable=\(readable) matches=\(matches.count) errors=\(errors)")
        return matches.count == 1 ? matches[0].appendingPathComponent("Data") : nil
    }
    init(home: URL, channel: String, peer: pid_t) throws {
        FnMacSessionStorePrepare()
        guard channel.count == 12, channel.allSatisfy({ $0.isHexDigit }), peer > 0 else { throw SessionError.invalidEndpoint }
        self.channel = channel
        self.path = home.appendingPathComponent(".fm-" + channel).path
        self.peer = peer
        var address = sockaddr_un()
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { throw SessionError.invalidEndpoint }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SessionError.socketFailure }
        var keep = false
        defer { if !keep { Darwin.close(fd) } }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            _ = path.withCString { strlcpy(raw.baseAddress!.assumingMemoryBound(to: CChar.self), $0, raw.count) }
        }
        // Bind with a restrictive umask-independent permission, inside a private container.
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { throw SessionError.socketFailure }
        guard chmod(path, 0o600) == 0, listen(fd, 4) == 0 else { unlink(path); throw SessionError.socketFailure }
        self.descriptor = fd; keep = true
        DispatchQueue.global(qos: .utility).async { [weak self] in self?.serve(fd) }
    }
    deinit { stop() }
    enum SessionError: Error { case invalidEndpoint, socketFailure }
    func stop() {
        mutex.lock(); cancelled = true
        let fd = descriptor; descriptor = -1
        mutex.unlock()
        if fd >= 0 { shutdown(fd, SHUT_RDWR); Darwin.close(fd); unlink(path) }
    }
    private func authorized(_ fd: Int32) -> Bool {
        var uid: uid_t = 0, gid: gid_t = 0, pid: pid_t = 0
        var length = socklen_t(MemoryLayout<pid_t>.size)
        mutex.lock(); let expected = peer; mutex.unlock()
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid() &&
            getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0 && pid == expected
    }
    private static func read(_ fd: Int32, count: Int) -> Data? {
        guard count > 0, count <= maximum else { return nil }
        var data = Data(count: count)
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            var offset = 0
            while offset < count {
                let n = Darwin.read(fd, raw.baseAddress!.advanced(by: offset), count-offset)
                if n < 0 && errno == EINTR { continue }
                if n <= 0 { return false }; offset += n
            }; return true
        }
        return ok ? data : nil
    }
    private static func write(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            var offset = 0
            while offset < data.count {
                let n = Darwin.write(fd, raw.baseAddress!.advanced(by: offset), data.count-offset)
                if n < 0 && errno == EINTR { continue }
                if n <= 0 { return false }; offset += n
            }; return true
        }
    }
    private func serve(_ listener: Int32) {
        while true {
            mutex.lock(); let active = !cancelled && descriptor == listener; mutex.unlock()
            guard active else { return }
            let fd = accept(listener, nil, nil)
            if fd < 0 { if errno == EINTR { continue }; return }
            autoreleasepool {
                defer { Darwin.close(fd) }
                guard authorized(fd) else { return }
                var timeout = timeval(tv_sec: 4, tv_usec: 0), yes: Int32 = 1
                _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
                _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
                _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
                guard let header = Self.read(fd, count: 4) else { return }
                let count = header.reduce(0) { ($0 << 8) | Int($1) }
                guard let request = Self.read(fd, count: count) else { return }
                mutex.lock(); let stop = cancelled; mutex.unlock()
                guard !stop else { return }
                // Access runs in this native process, not inside the modified Catalyst game.
                let reply = FnMacSessionStoreRequest(request)
                guard reply.count <= Self.maximum else { return }
                var size = UInt32(reply.count).bigEndian
                let prefix = withUnsafeBytes(of: &size) { Data($0) }
                _ = Self.write(fd, prefix) && Self.write(fd, reply)
            }
        }
    }
}
