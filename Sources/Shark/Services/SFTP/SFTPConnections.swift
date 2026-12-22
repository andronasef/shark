#if Sparkle
import AppKit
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
    /// Bumped by each Disconnect, so a connect that was already under way when it came cannot undo it.
    private var disconnects: [SFTPServer: Int] = [:]

    func state(for server: SFTPServer) -> ConnectionState { states[server] ?? .disconnected(byUser: false) }

    /// A server the user has connected to or saved. A drag from another app may only name these (T-23-30).
    func knows(_ server: SFTPServer) -> Bool {
        states[server] != nil || SavedServers.shared.servers.contains { $0.server == server }
    }

    /// A warm master stays `connected` throughout, so only a real (re)connect shows `connecting`.
    func ensureConnected(_ server: SFTPServer) async throws {
        let wasConnected = state(for: server) == .connected
        let generation = disconnects[server, default: 0]
        let alive = await SFTPService.shared.isAlive(server)
        guard disconnects[server, default: 0] == generation else { throw CancellationError() }
        if alive {
            states[server] = .connected
            // Coming back from anything but a live connection is a reconnect: edits waiting for it go now.
            if !wasConnected { RemoteEditCache.shared.retryPending(for: server) }
            return
        }
        states[server] = .connecting
        do {
            try await SFTPService.shared.ensureConnected(server)
            guard disconnects[server, default: 0] == generation else {
                await SFTPService.shared.disconnect(server)
                throw CancellationError()
            }
            states[server] = .connected
            RemoteEditCache.shared.retryPending(for: server)
        } catch {
            guard disconnects[server, default: 0] == generation else { throw CancellationError() }
            let failure = RemoteFailure.classify(error, server: server, wasConnected: wasConnected)
            // A Cancel is the user's own choice, not a server problem the sidebar should flag.
            states[server] = failure == .notConnected ? .disconnected(byUser: false) : .failed(failure)
            throw error
        }
    }

    /// The user chose Disconnect: ssh exits, and panes on this server show Disconnected until they reconnect.
    /// While transfers to the server run it asks first (`confirm`, an alert by default); they are then cancelled,
    /// partial files included, before the connection closes. Returns false when the user said no.
    @discardableResult
    func disconnect(_ server: SFTPServer, confirm: @MainActor (SFTPServer) -> Bool = SFTPConnections.askToDisconnect) async -> Bool {
        if SFTPTransfers.shared.hasRunning(on: server), !confirm(server) { return false }
        disconnects[server, default: 0] += 1
        // Said before anything closes: a cancelled paste reloads its pane, which would otherwise connect again.
        states[server] = .disconnected(byUser: true)
        await SFTPTransfers.shared.cancelAll(on: server)
        await SFTPService.shared.disconnect(server)
        states[server] = .disconnected(byUser: true)
        return true
    }

    /// Quitting: stops every job (each removes its partial items over its connection), then closes every master
    /// and removes the control and askpass sockets, so no authenticated connection outlives Shark.
    func shutDown() async {
        await SFTPTransfers.shared.cancelAll()
        await SFTPService.shared.disconnectAll()
        await SFTPService.shared.removeControlDirectory()
    }

    /// Cancel is the default and Esc; Disconnect is the destructive choice.
    static func askToDisconnect(_ server: SFTPServer) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.format("Disconnect from “%@”?", L10n.literal(server.displayName))
        alert.informativeText = L10n.text("Transfers in progress will be cancelled.")
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Disconnect")).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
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

    /// A pane found the connection dead while listing; the sidebar should say so too. A listing the user's own
    /// Disconnect cut short is not a drop.
    func noteDropped(_ server: SFTPServer) {
        guard state(for: server) != .disconnected(byUser: true) else { return }
        states[server] = .failed(.connectionLost)
    }
}
#endif
