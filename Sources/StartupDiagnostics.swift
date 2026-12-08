import Foundation
import Darwin

// Bounded lifecycle/status diagnostics only. Never record paths, account identities or data.
enum StartupDiagnostics {
    private static let lock = NSLock()
    static func record(_ event: String) {
        lock.lock(); defer { lock.unlock() }
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FnMacInstaller")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let path = directory.appendingPathComponent("Startup.log").path
        let fd = Darwin.open(path, O_WRONLY|O_CREAT|O_APPEND|O_NOFOLLOW|O_CLOEXEC, 0o600)
        guard fd >= 0 else { return }; defer { Darwin.close(fd) }
        var metadata = stat()
        guard fstat(fd, &metadata) == 0, (metadata.st_mode & S_IFMT) == S_IFREG else { return }
        if metadata.st_size > 64 * 1024 { _ = ftruncate(fd, 0) }
        let line = String(format: "%.3f PID=%d ", Date().timeIntervalSince1970, getpid()) + event + "\n"
        line.withCString { _ = Darwin.write(fd, $0, strlen($0)) }
    }
}
