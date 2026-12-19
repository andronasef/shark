#if Sparkle
import Foundation

enum SFTPError: Error, Equatable {
    case invalidLocation
    case unsafePath
    case connectFailed(status: Int32, stderr: String)
    case batchFailed(status: Int32, output: String, stderr: String)
    /// The user answered Cancel on a sign-in or host key sheet, or cancelled the connect.
    case cancelledByUser
}

/// Turns a remote path into one safe argument of an sftp batch line.
enum SFTPBatch {
    /// A newline, carriage return or NUL would end the batch line and start another command.
    static func quote(_ path: String) throws -> String {
        guard !path.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\u{0}" }) else { throw SFTPError.unsafePath }
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"" + escaped + "\""
    }
}

/// Runs the system `ssh` and `sftp` against servers: one ControlMaster per server, and every
/// operation an `sftp -b -` batch over it. ssh reads `~/.ssh/config`, the agent and known_hosts itself.
actor SFTPService {
    static let shared = SFTPService()

    /// Test seam: the fixture's `-F`, key and known_hosts options. Production leaves it empty.
    private(set) var extraOptions: [String] = []
    private var controlDirectory: String?
    private var connecting: [SFTPServer: Task<Void, Error>] = [:]
    /// Servers whose master this service started (or found alive in its own control folder).
    private var masters: Set<SFTPServer> = []

    /// Answers ssh's prompts. Without one the master runs in BatchMode, so ssh never reaches for a terminal.
    private(set) var askpassHandler: (any AskpassHandling)?
    /// The binary ssh runs as SSH_ASKPASS: Shark itself. Tests point it at the built helper.
    private(set) var askpassExecutable: String = Bundle.main.executablePath ?? ""
    private var askpassServer: AskpassServer?

    func setExtraOptions(_ options: [String]) { extraOptions = options }

    /// Test seam: sftp's `-l` (Kbit/s) for every batch, so a transfer lasts long enough to cancel. Production leaves it nil.
    private var bandwidthLimit: Int?
    func setBandwidthLimit(_ kbitPerSecond: Int?) { bandwidthLimit = kbitPerSecond }

    func setAskpassHandler(_ handler: (any AskpassHandling)?) {
        askpassHandler = handler
        askpassServer?.stop()
        askpassServer = nil
    }

    func setAskpassExecutable(_ path: String) { askpassExecutable = path }

    func wasCancelled(attempt: String) -> Bool { askpassServer?.wasCancelled(attempt: attempt) ?? false }

    /// Stops a connect that is still waiting on ssh (or on the user's sign-in); its callers get `cancelledByUser`.
    func cancelConnect(_ server: SFTPServer) { connecting[server]?.cancel() }

    private func askpassListener(for handler: any AskpassHandling) throws -> AskpassServer {
        if let askpassServer { return askpassServer }
        let server = try AskpassServer(path: try makeControlDirectory() + "/ap.sock", handler: handler)
        askpassServer = server
        return server
    }

    /// 32 random bytes as hex, fresh for every connect attempt.
    private static func newToken() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    // MARK: Control socket

    private func makeControlDirectory() throws -> String {
        if let controlDirectory { return controlDirectory }
        let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let name = "sk-" + String((0..<6).map { _ in letters.randomElement()! })
        let path = SFTPControlPath.userTempDirectory() + "/" + name
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        controlDirectory = path
        return path
    }

    /// Quit and tests: drop the control folder once every master is gone.
    func removeControlDirectory() {
        askpassServer?.stop()
        askpassServer = nil
        if let controlDirectory { try? FileManager.default.removeItem(atPath: controlDirectory) }
        controlDirectory = nil
    }

    func controlPath(for server: SFTPServer) throws -> String {
        let path = SFTPControlPath.path(for: server, in: try makeControlDirectory())
        precondition(path.utf8.count <= SFTPControlPath.maxLength, "ControlPath too long for a Unix socket")
        return path
    }

    // MARK: Connection

    /// Starts the master when none is alive. Callers for one server share one attempt, so one server
    /// gets one master and one prompt.
    func ensureConnected(_ server: SFTPServer) async throws {
        if let running = connecting[server] { return try await running.value }
        let attempt = Task { try await self.connect(server) }
        connecting[server] = attempt
        defer { connecting[server] = nil }
        try await attempt.value
    }

    /// The master's ssh arguments. It idles for an hour, so leaving a server and coming back needs no new
    /// sign-in; quit and Disconnect still close it at once.
    static func masterArguments(server: SFTPServer, controlPath: String, extraOptions: [String]) -> [String] {
        var args = ["-fNM", "-o", "ControlPath=\(controlPath)", "-o", "ControlPersist=1h", "-o", "ConnectTimeout=15",
                    "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=3",
                    "-o", "StrictHostKeyChecking=ask"]
        args += extraOptions
        if let port = server.port { args += ["-p", String(port)] }
        args += ["--", server.destination]
        return args
    }

    private func connect(_ server: SFTPServer) async throws {
        let path = try controlPath(for: server)
        if await isAlive(server) { masters.insert(server); return }
        var args = Self.masterArguments(server: server, controlPath: path, extraOptions: extraOptions)

        // These variables belong to this one ssh child, never to Shark's own environment.
        var environment: [String: String]?
        var registration: (listener: AskpassServer, token: String, attempt: String)?
        if let handler = askpassHandler {
            let listener = try askpassListener(for: handler)
            let token = Self.newToken()
            let attempt = UUID().uuidString
            listener.register(token: token, attempt: attempt, server: server)
            registration = (listener, token, attempt)
            environment = ["SSH_ASKPASS": askpassExecutable, "SSH_ASKPASS_REQUIRE": "force",
                           "SHARK_ASKPASS_SOCKET": listener.path, "SHARK_ASKPASS_TOKEN": token,
                           "SHARK_ASKPASS_SERVER": server.askpassLabel,
                           "SHARK_ASKPASS_ATTEMPT": attempt]
        } else {
            args += ["-o", "BatchMode=yes"]
        }

        let output = try scratchFile()
        defer { try? FileManager.default.removeItem(at: output.url) }
        let status: Int32
        do {
            status = try await ProcessRunner.run("/usr/bin/ssh", args, standardOutput: .nullDevice,
                                                 standardError: output.handle, environment: environment)
        } catch {
            if let registration { await finishAttempt(registration, server: server, succeeded: false) }
            // Only `cancelConnect` cancels this task, and ProcessRunner has already signalled ssh.
            throw error is CancellationError ? SFTPError.cancelledByUser : error
        }
        if let registration { await finishAttempt(registration, server: server, succeeded: status == 0) }
        if status != 0 {
            // A Cancel on a sheet makes ssh fail like any rejected login; the broker knows which it was.
            if let registration, registration.listener.wasCancelled(attempt: registration.attempt) {
                throw SFTPError.cancelledByUser
            }
            throw SFTPError.connectFailed(status: status, stderr: output.read())
        }
        masters.insert(server)
    }

    /// The token dies with its attempt, and the handler hears how it ended.
    private func finishAttempt(_ registration: (listener: AskpassServer, token: String, attempt: String),
                               server: SFTPServer, succeeded: Bool) async {
        registration.listener.unregister(token: registration.token)
        await askpassHandler?.finish(attempt: registration.attempt, server: server, succeeded: succeeded)
    }

    func isAlive(_ server: SFTPServer) async -> Bool {
        guard let path = try? controlPath(for: server) else { return false }
        let args = ["-O", "check", "-o", "ControlPath=\(path)"] + extraOptions + ["--", server.destination]
        let status = try? await ProcessRunner.run("/usr/bin/ssh", args, standardOutput: .nullDevice,
                                                  standardError: .nullDevice)
        return status == 0
    }

    func disconnect(_ server: SFTPServer) async {
        guard let path = try? controlPath(for: server) else { return }
        let args = ["-O", "exit", "-o", "ControlPath=\(path)"] + extraOptions + ["--", server.destination]
        _ = try? await ProcessRunner.run("/usr/bin/ssh", args, standardOutput: .nullDevice, standardError: .nullDevice)
        masters.remove(server)
    }

    /// Quit closes every master this process started, whichever path started it (a pane, or a batch on its
    /// own), so no authenticated connection outlives Shark by the persist hour.
    func disconnectAll() async {
        for server in masters { await disconnect(server) }
    }

    // MARK: Batches

    /// Runs sftp commands over the server's master, starting or restarting it first. Returns stdout.
    func runBatch(_ lines: [String], on server: SFTPServer) async throws -> String {
        try await ensureConnected(server)
        var args = ["-b", "-", "-o", "ControlPath=\(try controlPath(for: server))", "-o", "ControlMaster=no",
                    "-o", "BatchMode=yes"]
        args += extraOptions
        if let bandwidthLimit { args += ["-l", String(bandwidthLimit)] }
        if let port = server.port { args += ["-P", String(port)] }
        args += ["--", server.destination]
        // Pipes would block on a large listing, so both streams go to files.
        let out = try scratchFile()
        let err = try scratchFile()
        defer {
            try? FileManager.default.removeItem(at: out.url)
            try? FileManager.default.removeItem(at: err.url)
        }
        // Without a UTF-8 locale sftp prints non-ASCII names as octal escapes.
        let status = try await ProcessRunner.run("/usr/bin/sftp", args, standardOutput: out.handle,
                                                 standardError: err.handle,
                                                 environment: ["LC_ALL": "en_US.UTF-8"],
                                                 standardInput: Data((lines.joined(separator: "\n") + "\n").utf8))
        let output = out.read()
        if status != 0 { throw SFTPError.batchFailed(status: status, output: output, stderr: err.read()) }
        return output
    }

    /// The user's home folder, as the server sees it.
    func homePath(_ server: SFTPServer) async throws -> String {
        let output = try await runBatch(["pwd"], on: server)
        guard let path = Self.workingDirectories(in: output).first else { throw SFTPError.invalidLocation }
        return path
    }

    /// Whether the path is a folder, following links on the server. sftp has no `stat`, so this tries a
    /// best-effort `cd` (the leading "-" keeps the batch going when it fails) and sees if the directory moved.
    func isDirectory(_ location: SFTPLocation) async throws -> Bool {
        let output = try await runBatch(["pwd", "-cd " + (try SFTPBatch.quote(location.path)), "pwd"], on: location.server)
        let dirs = Self.workingDirectories(in: output)
        guard dirs.count == 2 else { return false }
        return dirs[0] != dirs[1] || dirs[0] == location.path
    }

    /// The file a link leads to, as the server lists it (sftp's `ls -l` follows a link it is given), named
    /// like the link. Nil for a link to a folder, a dangling link, or a server that cannot be reached.
    func linkTarget(_ location: SFTPLocation) async -> FileItem? {
        let name = (location.path as NSString).lastPathComponent
        guard let parent = location.parent, (try? await isDirectory(location)) == false,
              let quoted = try? SFTPBatch.quote(location.path),
              let output = try? await runBatch(["ls -l " + quoted], on: location.server) else { return nil }
        let items = LsParser.parse(output, in: parent, showHidden: true)
        guard items.count == 1, let item = items.first, item.name == name, !item.isSymlink, !item.isDirectory else { return nil }
        return item
    }

    /// The paths printed by `pwd` ("Remote working directory: /path"), in order.
    private static func workingDirectories(in output: String) -> [String] {
        let marker = "Remote working directory: "
        return output.split(whereSeparator: \.isNewline).compactMap { line in
            line.hasPrefix(marker) ? String(line.dropFirst(marker.count)) : nil
        }
    }

    /// Lists a folder. The home location (no path) is resolved on the server first.
    func list(_ url: URL, showHidden: Bool) async throws -> [FileItem] {
        guard var location = SFTPLocation(url: url) else { throw SFTPError.invalidLocation }
        if location.isHome { location.path = try await homePath(location.server) }
        let output = try await runBatch(["ls -la " + (try SFTPBatch.quote(location.path))], on: location.server)
        return LsParser.parse(output, in: location, showHidden: showHidden)
    }

    // MARK: Transfers

    /// Copies a Mac file or folder to the exact server path `remote` (which must not exist yet, or sftp
    /// would put the item inside it). `-r` takes folders, `-p` keeps modes and modified times.
    func upload(_ local: URL, to remote: SFTPLocation) async throws {
        _ = try await runBatch(["put -r -p " + (try SFTPBatch.quote(local.path)) + " " + (try SFTPBatch.quote(remote.path))],
                               on: remote.server)
    }

    /// Writes a Mac file over the server file `remote` without ever leaving it partial: the bytes go to a hidden
    /// sibling that posix-rename puts in place only once whole. A failed or stopped upload removes the sibling.
    /// ponytail: the rename makes a new file, so the server copy ends up owned by the login user; write in place
    /// if editing other users' group-writable files ever matters.
    func replaceFile(_ remote: SFTPLocation, with local: URL) async throws {
        guard let temp = remote.partialSibling else { throw SFTPError.invalidLocation }
        do {
            try await upload(local, to: temp)
            try await rename(temp, to: remote, replacing: true)
        } catch {
            // A stopped task cannot run sftp, so the cleanup runs detached.
            await Task.detached { try? await SFTPService.shared.remove(temp, isDirectory: false) }.value
            throw error
        }
    }

    /// Copies a server file or folder to the exact Mac path `local` (which must not exist yet).
    func download(_ remote: SFTPLocation, to local: URL) async throws {
        _ = try await runBatch(["get -r -p " + (try SFTPBatch.quote(remote.path)) + " " + (try SFTPBatch.quote(local.path))],
                               on: remote.server)
    }

    /// Moves or renames on one server. OpenSSH's `rename` is posix-rename, which silently replaces an existing
    /// file, so unless `replacing` the target's folder is listed first and a taken name throws `alreadyExists`.
    /// ponytail: the listing and the rename are two round trips, so a file created in between is still replaced;
    /// `ln` then `rm` would close that gap for files, add it if that window ever matters.
    func rename(_ from: SFTPLocation, to: SFTPLocation, replacing: Bool = false) async throws {
        if !replacing, let parent = to.parent {
            let name = (to.path as NSString).lastPathComponent
            if try await list(parent.url, showHidden: true).contains(where: { $0.name == name }) {
                throw FileOperationError.alreadyExists(name)
            }
        }
        _ = try await runBatch(["rename " + (try SFTPBatch.quote(from.path)) + " " + (try SFTPBatch.quote(to.path))],
                               on: from.server)
    }

    /// Makes one folder. It fails, and changes nothing, when the name is already taken.
    func makeDirectory(_ location: SFTPLocation) async throws {
        _ = try await runBatch(["mkdir " + (try SFTPBatch.quote(location.path))], on: location.server)
    }

    /// Deletes for good: the server has no Trash. A folder is walked depth first and emptied in one batch.
    /// Links are never followed: the parser lists them as non-folders, so they are always `rm`'d.
    func remove(_ location: SFTPLocation, isDirectory: Bool) async throws {
        var lines: [String] = []
        try await removalLines(for: location, isDirectory: isDirectory, into: &lines)
        _ = try await runBatch(lines, on: location.server)
    }

    private func removalLines(for location: SFTPLocation, isDirectory: Bool, into lines: inout [String]) async throws {
        let quoted = try SFTPBatch.quote(location.path)
        guard isDirectory else { return lines.append("rm " + quoted) }
        for child in try await list(location.url, showHidden: true) {
            guard let childLocation = SFTPLocation(url: child.url) else { continue }
            try await removalLines(for: childLocation, isDirectory: child.isDirectory && !child.isSymlink, into: &lines)
        }
        lines.append("rmdir " + quoted)
    }

    /// A private folder on this Mac for a copy from one server to another (or to itself). The caller removes it.
    func makeRelayDirectory() throws -> URL {
        let url = URL(fileURLWithPath: try makeControlDirectory()).appendingPathComponent("relay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return url
    }

    // MARK: Terminal

    /// What the remote shell runs for Open in Terminal. The path is untrusted, so it goes through the one
    /// tested `shellQuoted`. `$SHELL` stays unquoted on purpose: the remote shell expands it.
    static func remoteShellCommand(for location: SFTPLocation) -> String {
        location.isHome ? "exec $SHELL -l" : "cd " + location.path.shellQuoted + "; exec $SHELL -l"
    }

    /// The ssh argv for a terminal in this folder, over the server's open master (no second login).
    /// No BatchMode: if the master died, ssh falls back to an ordinary login in the terminal itself.
    func terminalArguments(for location: SFTPLocation) throws -> [String] {
        var args = ["-t", "-o", "ControlPath=\(try controlPath(for: location.server))", "-o", "ControlMaster=no"]
        args += extraOptions
        if let port = location.server.port, port != 22 { args += ["-p", String(port)] }
        args += ["--", location.server.destination, Self.remoteShellCommand(for: location)]
        return args
    }

    // MARK: Scratch files

    /// A file in the private control folder, for output that must not sit in a Pipe: the forked
    /// master inherits its stderr, so a Pipe would never reach end of file.
    private func scratchFile() throws -> ScratchFile {
        let url = URL(fileURLWithPath: try makeControlDirectory()).appendingPathComponent("io-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw SFTPError.connectFailed(status: -1, stderr: "Could not create a scratch file")
        }
        return ScratchFile(url: url, handle: try FileHandle(forWritingTo: url))
    }
}

private struct ScratchFile {
    let url: URL
    let handle: FileHandle

    func read() -> String {
        try? handle.close()
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
#endif
