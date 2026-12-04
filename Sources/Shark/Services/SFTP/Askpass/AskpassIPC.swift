#if Sparkle
import Foundation

/// One ssh prompt, as the helper reports it. `token` proves the helper was started by a live connect attempt.
struct AskpassRequest: Codable, Sendable {
    var token: String
    var server: String
    var attempt: String
    var prompt: String
}

struct AskpassReply: Codable, Sendable {
    var reply: String?
    var cancel: Bool

    static let cancelled = AskpassReply(reply: nil, cancel: true)
}

extension SFTPServer {
    /// `user@host:port`: names the server in askpass requests and Keychain accounts.
    var askpassLabel: String { "\(destination):\(effectivePort)" }
}

/// Answers prompts for the connect attempts the service starts. The broker is the production one.
protocol AskpassHandling: Sendable {
    func answer(_ request: AskpassRequest) async -> AskpassReply
    /// The attempt's ssh process has exited; `succeeded` is whether the connection came up.
    func finish(attempt: String, server: SFTPServer, succeeded: Bool) async
}

/// The app side of the askpass channel: an AF_UNIX stream socket in the per-launch 0700 folder. Each
/// connection carries one JSON line from the helper and gets one JSON line back. A connection must
/// come from this user and carry the token of a live connect attempt; anything else is cancelled.
final class AskpassServer: @unchecked Sendable {
    static let maxRequestBytes = 64 * 1024
    private static let readTimeoutSeconds = 10

    let path: String
    private let handler: any AskpassHandling
    private let queue = DispatchQueue(label: "app.shark.askpass")
    private let lock = NSLock()
    private var live: [String: (attempt: String, server: SFTPServer)] = [:]
    private var cancelled: Set<String> = []
    private var source: DispatchSourceRead?

    init(path: String, handler: any AskpassHandling) throws {
        self.path = path
        self.handler = handler
        try listen()
    }

    // MARK: Attempts

    func register(token: String, attempt: String, server: SFTPServer) {
        lock.lock()
        live[token] = (attempt, server)
        lock.unlock()
    }

    func unregister(token: String) {
        lock.lock()
        live[token] = nil
        lock.unlock()
    }

    /// Whether the handler answered a prompt of this attempt with Cancel, so a user cancel is not guessed from stderr.
    func wasCancelled(attempt: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled.contains(attempt)
    }

    private func markCancelled(_ attempt: String) {
        lock.lock()
        cancelled.insert(attempt)
        lock.unlock()
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    /// Compares every live token, so the time taken does not say how much of a guess matched.
    private func lookup(_ token: String) -> (attempt: String, server: SFTPServer)? {
        lock.lock()
        defer { lock.unlock() }
        var found: (attempt: String, server: SFTPServer)?
        for (candidate, value) in live where Self.constantTimeEqual(candidate, token) { found = value }
        return found
    }

    static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        var difference = x.count ^ y.count
        for index in 0..<x.count { difference |= Int(x[index] ^ (index < y.count ? y[index] : 0)) }
        return difference == 0
    }

    // MARK: Socket

    private func listen() throws {
        guard var address = Self.address(for: path) else { throw SFTPError.connectFailed(status: -1, stderr: "Askpass socket path too long") }
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SFTPError.connectFailed(status: -1, stderr: "Could not create the askpass socket") }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0 else {
            close(fd)
            throw SFTPError.connectFailed(status: -1, stderr: "Could not listen on the askpass socket")
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            while true {
                let client = accept(fd, nil, nil)
                if client < 0 { return }
                self?.serve(client)
            }
        }
        let socketPath = path
        source.setCancelHandler {
            close(fd)
            unlink(socketPath)
        }
        self.source = source
        source.resume()
    }

    fileprivate static func address(for path: String) -> sockaddr_un? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8CString)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count <= capacity else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            bytes.withUnsafeBytes { destination.copyMemory(from: $0) }
        }
        return address
    }

    private func serve(_ client: Int32) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            // accept() hands down the listener's O_NONBLOCK on macOS; a read before the helper writes would
            // then fail with EAGAIN. Blocking, the read waits for the request, up to SO_RCVTIMEO.
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
            var noSigPipe: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            var timeout = timeval(tv_sec: Self.readTimeoutSeconds, tv_usec: 0)
            setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

            guard Self.peerIsCurrentUser(client), let line = Self.readLine(from: client, limit: Self.maxRequestBytes),
                  let request = try? JSONDecoder().decode(AskpassRequest.self, from: line),
                  let registered = lookup(request.token) else {
                Self.write(.cancelled, to: client)
                close(client)
                return
            }
            // The registered attempt and server are authoritative; what the helper claims is ignored.
            let verified = AskpassRequest(token: request.token, server: registered.server.askpassLabel,
                                          attempt: registered.attempt, prompt: request.prompt)
            Task {
                let reply = await handler.answer(verified)
                if reply.cancel { markCancelled(registered.attempt) }
                Self.write(reply, to: client)
                close(client)
            }
        }
    }

    private static func peerIsCurrentUser(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid()
    }

    fileprivate static func readLine(from fd: Int32, limit: Int) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count <= limit {
            let count = read(fd, &buffer, buffer.count)
            if count <= 0 { return nil }
            data.append(contentsOf: buffer[0..<count])
            if let newline = data.firstIndex(of: 0x0A) { return data.prefix(upTo: newline) }
        }
        return nil
    }

    fileprivate static func write(_ reply: AskpassReply, to fd: Int32) {
        guard var data = try? JSONEncoder().encode(reply) else { return }
        data.append(0x0A)
        data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let written = Darwin.write(fd, raw.baseAddress! + offset, raw.count - offset)
                if written <= 0 { return }
                offset += written
            }
        }
    }
}

/// The helper side: ssh started this binary as SSH_ASKPASS. It forwards argv[1] to the app, prints the
/// answer on stdout and exits 0, or exits 1 to cancel the prompt. It never logs the prompt or the reply.
enum AskpassHelper {
    static func run(arguments: [String], environment: [String: String]) -> Int32 {
        guard arguments.count > 1, let socketPath = environment["SHARK_ASKPASS_SOCKET"],
              let token = environment["SHARK_ASKPASS_TOKEN"] else { return 1 }
        let request = AskpassRequest(token: token, server: environment["SHARK_ASKPASS_SERVER"] ?? "",
                                     attempt: environment["SHARK_ASKPASS_ATTEMPT"] ?? "", prompt: arguments[1])
        guard var address = AskpassServer.address(for: socketPath), var payload = try? JSONEncoder().encode(request) else { return 1 }
        payload.append(0x0A)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return 1 }
        defer { close(fd) }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { return 1 }
        let sent = payload.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!, $0.count) }
        guard sent == payload.count,
              let line = AskpassServer.readLine(from: fd, limit: AskpassServer.maxRequestBytes),
              let reply = try? JSONDecoder().decode(AskpassReply.self, from: line),
              !reply.cancel, let text = reply.reply else { return 1 }
        FileHandle.standardOutput.write(Data((text + "\n").utf8))
        return 0
    }
}
#endif
