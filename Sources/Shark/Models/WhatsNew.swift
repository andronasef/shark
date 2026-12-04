import Foundation

/// The What's New sheet shown once after an update. Rewrite all of this before tagging each release
/// (see AGENTS.md, "What's New sheet"): the top 5 highlights as pages, the rest as one list page.
enum WhatsNew {
    static let release = "1.1.0"

    #if Sparkle
    static let pages: [WhatsNewPage] = [
        WhatsNewPage(title: "Connect to SFTP Servers",
                     detail: "Open a server with your existing SSH keys and settings. Choose Go › Connect to Server and type its address.",
                     mock: .connect),
        WhatsNewPage(title: "Servers Work Like Folders",
                     detail: "Browse, copy, drag, rename and delete on a server, in tabs and split panes.",
                     mock: .serverFolder),
        WhatsNewPage(title: "Edit Server Files Directly",
                     detail: "Open a server file in its app, and every save goes straight back to the server.",
                     mock: .editRemote),
        WhatsNewPage(title: "Servers in the Sidebar",
                     detail: "Saved servers sit in the sidebar with their status. The eject button disconnects.",
                     mock: .serversSidebar),
    ]

    /// Smaller user-visible additions, listed on the final page. One short line each.
    static let alsoNew: [String] = [
        "Passwords and key passphrases can be saved in your Keychain.",
        "The Transfers list shows server copies with Cancel and Retry.",
        "Space previews a server file with Quick Look.",
        "Open in Terminal on a server folder starts an ssh session there.",
    ]

    /// User-visible fixes, listed on the final page.
    static let fixed: [String] = [
        "Check for Updates finds new versions reliably.",
        "Two Folder integration settings now follow the app language.",
    ]
    #else
    // Server support is only in the direct download, so the App Store build lists its fixes only.
    static let pages: [WhatsNewPage] = []
    static let alsoNew: [String] = []
    static let fixed: [String] = [
        "Two Folder integration settings now follow the app language.",
    ]
    #endif
}

struct WhatsNewPage: Identifiable {
    /// Localization keys; the view translates them.
    let title: String
    let detail: String
    let mock: WhatsNewMock
    var id: String { title }
}

/// One small drawn illustration per page, rendered by `WhatsNewMockView`.
enum WhatsNewMock {
    case connect, serverFolder, editRemote, serversSidebar
}
