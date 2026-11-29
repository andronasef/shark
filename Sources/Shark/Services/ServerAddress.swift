import Foundation

/// Parses a Connect to Server address and keeps recent servers. Connecting is macOS's job:
/// Shark only validates the address and hands it to NSWorkspace; there is no protocol stack here.
enum ServerAddress {
    static let schemes = ["smb", "afp", "nfs"]

    enum Failure: Error, Equatable {
        case empty, unsupportedScheme, missingHost
        var message: String {
            switch self {
            case .empty: L10n.text("Enter a server address, such as smb://server/share.")
            case .unsupportedScheme: L10n.text("Use an smb://, afp:// or nfs:// address.")
            case .missingHost: L10n.text("The address needs a server name.")
            }
        }
    }

    static func parse(_ input: String) -> Result<URL, Failure> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), schemes.contains(scheme) else {
            return .failure(.unsupportedScheme)
        }
        guard let host = url.host, !host.isEmpty else { return .failure(.missingHost) }
        return .success(url)
    }

    /// The address with any user name or password removed, safe to store.
    static func withoutCredentials(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.user = nil
        parts.password = nil
        return parts.url ?? url
    }
}

enum RecentServers {
    static let key = "recentServers"
    static let limit = 10

    static var all: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    /// Remembers a server (without credentials), newest first.
    static func remember(_ url: URL, in defaults: UserDefaults = .standard) {
        let text = ServerAddress.withoutCredentials(url).absoluteString
        var list = (defaults.stringArray(forKey: key) ?? []).filter { $0 != text }
        list.insert(text, at: 0)
        defaults.set(Array(list.prefix(limit)), forKey: key)
    }

    static func remove(_ text: String) {
        UserDefaults.standard.set(all.filter { $0 != text }, forKey: key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
