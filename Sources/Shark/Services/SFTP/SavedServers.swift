#if Sparkle
import Foundation
import Observation

/// A server folder the user connected to (empty path = home). One entry per server folder. Never a credential.
struct SavedServer: Codable, Hashable, Identifiable {
    var server: SFTPServer
    var path: String
    var id: SFTPLocation { SFTPLocation(server: server, path: path) }

    /// What the Connect to Server field shows for this entry.
    var address: String { SFTPLocation(server: server, path: path).url.absoluteString }
}

/// Server folders remembered by Connect to Server and Add to Sidebar: one row per folder, newest first.
/// Only Remove deletes one.
@MainActor @Observable
final class SavedServers {
    static let shared = SavedServers()
    static let key = "savedSFTPServers"

    private(set) var servers: [SavedServer]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        servers = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([SavedServer].self, from: $0) } ?? []
    }

    func remember(_ server: SFTPServer, path: String) {
        let location = SFTPLocation(server: server, path: path)
        servers.removeAll { $0.id == location }
        servers.insert(SavedServer(server: server, path: location.path), at: 0)
        save()
    }

    func remove(_ entry: SavedServer) {
        servers.removeAll { $0.id == entry.id }
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(servers), forKey: Self.key)
    }
}
#endif
