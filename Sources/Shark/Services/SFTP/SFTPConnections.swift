#if Sparkle
import Foundation
import Observation

/// What the UI knows about each server's connection. Panes and the sidebar read this; the work is
/// done by `SFTPService`.
@MainActor
@Observable
final class SFTPConnections {
    static let shared = SFTPConnections()

    enum ConnectionState: Equatable {
        case disconnected(byUser: Bool)
        case connecting
        case connected
        case failed(RemoteFailure)
    }

    var states: [SFTPServer: ConnectionState] = [:]

    func state(for server: SFTPServer) -> ConnectionState { states[server] ?? .disconnected(byUser: false) }

    /// A server the user has connected to or saved. A drag from another app may only name these (T-23-30).
    func knows(_ server: SFTPServer) -> Bool {
        states[server] != nil || SavedServers.shared.servers.contains { $0.server == server }
    }

    /// A warm master stays `connected` throughout, so only a real (re)connect shows `connecting`.
    func ensureConnected(_ server: SFTPServer) async throws {
        let wasConnected = state(for: server) == .connected
        if await SFTPService.shared.isAlive(server) {
            states[server] = .connected
            // Coming back from anything but a live connection is a reconnect: edits waiting for it go now.
            if !wasConnected { RemoteEditCache.shared.retryPending(for: server) }
            return
        }
        states[server] = .connecting
        do {
            try await SFTPService.shared.ensureConnected(server)
            states[server] = .connected
            RemoteEditCache.shared.retryPending(for: server)
        } catch {
            let failure = RemoteFailure.classify(error, server: server, wasConnected: wasConnected)
            // A Cancel is the user's own choice, not a server problem the sidebar should flag.
            states[server] = failure == .notConnected ? .disconnected(byUser: false) : .failed(failure)
            throw error
        }
    }

    /// The user chose Disconnect: ssh exits, and panes on this server show Disconnected until they reconnect.
    func disconnect(_ server: SFTPServer) async {
        await SFTPService.shared.disconnect(server)
        states[server] = .disconnected(byUser: true)
    }

    /// The Cancel button of the Connecting state.
    func cancel(_ server: SFTPServer) async {
        states[server] = .disconnected(byUser: false)
        await SFTPService.shared.cancelConnect(server)
    }

    /// A pane's Reconnect is a new request: it overrides an earlier Disconnect.
    func allowReconnect(_ server: SFTPServer) {
        if state(for: server) == .disconnected(byUser: true) { states[server] = .disconnected(byUser: false) }
    }

    /// A pane found the connection dead while listing; the sidebar should say so too.
    func noteDropped(_ server: SFTPServer) { states[server] = .failed(.connectionLost) }
}
#endif
