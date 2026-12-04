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
    static func classify(_ error: Error, server: SFTPServer, wasConnected: Bool) -> RemoteFailure {
        let text = Self.text(of: error)
        if text.contains("Connection refused") {
            return wasConnected ? .connectionLost : .refused(port: server.effectivePort)
        }
        return .unknown(details: Self.lastLines(text))
    }

    /// Everything the tools printed, so one search covers stderr and batch output.
    static func text(of error: Error) -> String {
        switch error as? SFTPError {
        case .connectFailed(_, let stderr)?: stderr
        case .batchFailed(_, let output, let stderr)?: stderr + "\n" + output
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
