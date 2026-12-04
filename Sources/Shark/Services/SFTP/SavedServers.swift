#if Sparkle
import Foundation
import Observation

/// A server the user connected to, and the folder they asked for (empty = home). Never a credential.
struct SavedServer: Codable, Hashable, Identifiable {
    var server: SFTPServer
    var path: String
    var id: SFTPServer { server }

    /// What the Connect to Server field shows for this entry.
    var address: String { SFTPLocation(server: server, path: path).url.absoluteString }
}

/// Servers remembered by Connect to Server, newest first. Only Remove deletes one.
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
        servers.removeAll { $0.server == server }
        servers.insert(SavedServer(server: server, path: path), at: 0)
        save()
    }

    func remove(_ server: SFTPServer) {
        servers.removeAll { $0.server == server }
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(servers), forKey: Self.key)
    }
}
#endif
