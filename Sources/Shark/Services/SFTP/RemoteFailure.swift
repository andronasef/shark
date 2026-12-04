import Foundation

/// Why a remote pane shows a state instead of its folder: one case per UI-SPEC section 6 state.
/// The type exists in every build because `NavigationState` observes it; only the classifier needs ssh.
public enum RemoteFailure: Equatable, Sendable {
    case notConnected
    case signInFailed
    case timeout
    case notFound
    case refused(port: Int)
    case hostKeyChanged(command: String)
    case permissionDenied
    case folderMissing
    case connectionLost
    case unknown(details: [String])
}

#if Sparkle
extension RemoteFailure {
    /// `wasConnected`: the server was connected before this attempt, so a failure now means it dropped.
    /// The text matched is what OpenSSH 10 and sftp print; anything not recognised keeps its last lines for Show Details.
    static func classify(_ error: Error, server: SFTPServer, wasConnected: Bool) -> RemoteFailure {
        if case .cancelledByUser? = error as? SFTPError { return .notConnected }
        let text = Self.text(of: error)
        func has(_ needles: String...) -> Bool { needles.contains { text.contains($0) } }

        // The key was refused before any sign-in, so nothing below can be the real cause.
        if has("REMOTE HOST IDENTIFICATION HAS CHANGED") {
            let name = server.effectivePort == 22 ? server.host : "[\(server.host)]:\(server.effectivePort)"
            return .hostKeyChanged(command: "ssh-keygen -R " + name.shellQuoted)
        }
        if has("Connection closed", "Connection reset", "Broken pipe", "Control socket connect") { return .connectionLost }
        if has("Connection refused") { return wasConnected ? .connectionLost : .refused(port: server.effectivePort) }
        if has("Could not resolve hostname") { return .notFound }
        if has("Operation timed out", "Connection timed out") { return .timeout }
        if has("Permission denied (", "Too many authentication failures") { return .signInFailed }
        if case .batchFailed? = error as? SFTPError {
            if has("Permission denied") { return .permissionDenied }
            if has("not found", "No such file or directory") { return .folderMissing }
        }
        return .unknown(details: Self.lastLines(text))
    }

    /// Everything the tools printed, so one search covers stderr and batch output. stderr comes last: it says why.
    static func text(of error: Error) -> String {
        switch error as? SFTPError {
        case .connectFailed(_, let stderr)?: stderr
        case .batchFailed(_, let output, let stderr)?: output + "\n" + stderr
        default: error.localizedDescription
        }
    }

    /// At most the last 5 non-empty lines: what Show Details may display.
    static func lastLines(_ text: String) -> [String] {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Array(lines.suffix(5))
    }
}
#endif
