import Foundation

/// The What's New sheet shown once after an update. Rewrite `release` and `pages` before tagging
/// each release (see AGENTS.md, "What's New"): one page per User Changelog highlight.
enum WhatsNew {
    static let release = "1.0.0-alpha.6"

    static let pages: [WhatsNewPage] = [
        WhatsNewPage(title: "Automatic Updates",
                     detail: "Shark now updates itself. You see what’s new first, and nothing installs until you agree.",
                     mock: .updates),
        WhatsNewPage(title: "Search That Goes Deep",
                     detail: "Search looks in this folder and everything inside it. One click widens it to your whole Mac.",
                     mock: .search),
        WhatsNewPage(title: "Finder Tags",
                     detail: "Your real Finder tags show as colored dots. Create your own, pick any color, and click one to find everything with it.",
                     mock: .tags),
        WhatsNewPage(title: "AirDrop Without Leaving Shark",
                     detail: "Click AirDrop in the sidebar, then drop files on the page or send the ones you selected.",
                     mock: .airDrop),
        WhatsNewPage(title: "Copy Progress & Control",
                     detail: "Long copies show speed and time left. Pause, resume or cancel safely; nothing half-copied is left behind.",
                     mock: .copyProgress),
    ]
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
    case updates, search, tags, airDrop, copyProgress
}
