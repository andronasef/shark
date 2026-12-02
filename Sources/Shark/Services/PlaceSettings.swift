import Foundation

/// The default sidebar places. All default to shown; Settings › Browsing turns each one off.
enum PlaceSetting: String, CaseIterable {
    case recents, applications, desktop, documents, downloads, iCloudDrive, network

    var key: String { "places.\(rawValue)" }

    var isShown: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    var title: String {
        switch self {
        case .recents: L10n.text("Recents")
        case .applications: "Applications"
        case .desktop: "Desktop"
        case .documents: "Documents"
        case .downloads: "Downloads"
        case .iCloudDrive: "iCloud Drive"
        case .network: L10n.text("Network")
        }
    }

    /// The place a favorite points at, if it is one of the default folders.
    static func forFavorite(_ url: URL) -> PlaceSetting? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let path = url.standardizedFileURL.path
        if path == "/Applications" { return .applications }
        for (name, place) in [("Desktop", PlaceSetting.desktop), ("Documents", .documents), ("Downloads", .downloads)]
        where path == home.appendingPathComponent(name).standardizedFileURL.path { return place }
        return nil
    }
}
