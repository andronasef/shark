#if Sparkle
import Foundation
import XCTest
@testable import Shark

/// A user-level `sshd` on a random loopback port with its own host key, authorized key and known_hosts,
/// all in a temp folder. It runs as the current user: no sudo, and Remote Login stays off. Nothing here
/// reads or writes the real `~/.ssh`.
final class ThrowawaySSHD: @unchecked Sendable {
    let folder: URL
    let port: Int
    private var process: Process
    private let lock = NSLock()
    private var stopped = false

    /// The folder the tests fill; the server sees it at the same absolute path.
    var root: URL { folder.appendingPathComponent("served") }
    var server: SFTPServer { SFTPServer(user: NSUserName(), host: "127.0.0.1", port: port) }
    var knownHostsURL: URL { folder.appendingPathComponent("known_hosts") }
    var clientKey: URL { folder.appendingPathComponent("client_key") }

    /// Options that keep ssh away from the developer's config, keys and known_hosts.
    var clientOptions: [String] {
        ["-F", "/dev/null", "-o", "IdentitiesOnly=yes", "-o", "IdentityFile=\(clientKey.path)",
         "-o", "UserKnownHostsFile=\(knownHostsURL.path)"]
    }

    /// `SHA256:...` of the server's host key, as ssh shows it in the trust prompt.
    var hostKeyFingerprint: String {
        let p = Process()
        let out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-keygen")
        p.arguments = ["-lf", folder.appendingPathComponent("host_key.pub").path]
        p.standardOutput = out
        try? p.run()
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        p.waitUntilExit()
        return text.split(separator: " ").first { $0.hasPrefix("SHA256:") }.map(String.init) ?? ""
    }

    /// Makes known_hosts claim a different key for this server, as if the server's key had changed.
    func poisonKnownHosts() throws {
        let other = folder.appendingPathComponent("other_key")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-keygen")
        p.arguments = ["-q", "-t", "ed25519", "-N", "", "-f", other.path]
        try p.run()
        p.waitUntilExit()
        let pub = try String(contentsOf: folder.appendingPathComponent("other_key.pub"), encoding: .utf8)
        let keyFields = pub.split(separator: " ").prefix(2).joined(separator: " ")
        try "[127.0.0.1]:\(port) \(keyFields)\n".write(to: knownHostsURL, atomically: true, encoding: .utf8)
    }

    static func start(seedKnownHosts: Bool = true, clientKeyPassphrase: String? = nil) throws -> ThrowawaySSHD {
        guard FileManager.default.isExecutableFile(atPath: "/usr/sbin/sshd") else {
            throw XCTSkip("/usr/sbin/sshd is not available")
        }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("sk-sshd-\(UUID().uuidString.prefix(8))")
        try fm.createDirectory(at: folder.appendingPathComponent("served"), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        func keygen(_ name: String, passphrase: String = "") throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-keygen")
            p.arguments = ["-q", "-t", "ed25519", "-N", passphrase, "-f", folder.appendingPathComponent(name).path]
            try p.run()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw XCTSkip("ssh-keygen failed") }
        }
        try keygen("host_key")
        try keygen("client_key", passphrase: clientKeyPassphrase ?? "")
        let clientPub = try String(contentsOf: folder.appendingPathComponent("client_key.pub"), encoding: .utf8)
        try clientPub.write(to: folder.appendingPathComponent("authorized_keys"), atomically: true, encoding: .utf8)

        let port = try freePort()
        let config = """
        Port \(port)
        ListenAddress 127.0.0.1
        HostKey \(folder.path)/host_key
        AuthorizedKeysFile \(folder.path)/authorized_keys
        PidFile \(folder.path)/sshd.pid
        UsePAM no
        StrictModes no
        PasswordAuthentication no
        Subsystem sftp internal-sftp
        """
        try config.write(to: folder.appendingPathComponent("sshd_config"), atomically: true, encoding: .utf8)

        if seedKnownHosts {
            let pub = try String(contentsOf: folder.appendingPathComponent("host_key.pub"), encoding: .utf8)
            let keyFields = pub.split(separator: " ").prefix(2).joined(separator: " ")
            try "[127.0.0.1]:\(port) \(keyFields)\n".write(to: folder.appendingPathComponent("known_hosts"),
                                                           atomically: true, encoding: .utf8)
        }

        let process = try launch(in: folder)
        let fixture = ThrowawaySSHD(folder: folder, port: port, process: process)

        try fixture.waitUntilListening()
        return fixture
    }

    /// Starts sshd on the folder's config. It appends to the log, so a restart keeps the earlier lines.
    private static func launch(in folder: URL) throws -> Process {
        let log = folder.appendingPathComponent("sshd.log")
        if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: log)
        try handle.seekToEnd()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/sshd")
        process.arguments = ["-D", "-e", "-f", folder.appendingPathComponent("sshd_config").path]
        process.standardError = handle
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        return process
    }

    private func waitUntilListening() throws {
        let deadline = Date().addingTimeInterval(5)
        while !Self.canConnect(port: port) {
            if Date() > deadline || !process.isRunning {
                let log = folder.appendingPathComponent("sshd.log")
                let tail = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
                stop()
                throw NSError(domain: "ThrowawaySSHD", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "sshd did not accept connections: \(tail.suffix(400))"])
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    /// The listener goes away and the folder stays, as if the server went offline. Connections already open are untouched.
    func stopListening() {
        lock.lock()
        defer { lock.unlock() }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
    }

    /// Brings the server back on the same port with the same keys.
    func restart() throws {
        stopListening()
        lock.lock()
        process = try Self.launch(in: folder)
        lock.unlock()
        try waitUntilListening()
    }

    private init(folder: URL, port: Int, process: Process) {
        self.folder = folder
        self.port = port
        self.process = process
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { return }
        stopped = true
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        try? FileManager.default.removeItem(at: folder)
    }

    deinit { stop() }

    // MARK: Sockets

    /// Binds port 0 on loopback and gives the port back; a tiny race, fine for a test.
    private static func freePort() throws -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = 0
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { throw XCTSkip("could not bind a loopback port") }
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let got = withUnsafeMutablePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) }
        }
        guard got == 0 else { throw XCTSkip("could not read the loopback port") }
        return Int(UInt16(bigEndian: addr.sin_port))
    }

    private static func canConnect(port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = UInt16(port).bigEndian
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        return result == 0
    }
}
#endif
