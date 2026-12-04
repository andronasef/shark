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

    private(set) var states: [SFTPServer: ConnectionState] = [:]

    func state(for server: SFTPServer) -> ConnectionState { states[server] ?? .disconnected(byUser: false) }

    /// A warm master stays `connected` throughout, so only a real (re)connect shows `connecting`.
    func ensureConnected(_ server: SFTPServer) async throws {
        let wasConnected = state(for: server) == .connected
        if await SFTPService.shared.isAlive(server) {
            states[server] = .connected
            return
        }
        states[server] = .connecting
        do {
            try await SFTPService.shared.ensureConnected(server)
            states[server] = .connected
        } catch {
            states[server] = .failed(RemoteFailure.classify(error, server: server, wasConnected: wasConnected))
            throw error
        }
    }
}
#endif
