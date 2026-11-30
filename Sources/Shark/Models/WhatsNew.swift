import Foundation

/// The What's New sheet shown once after an update. Rewrite all of this before tagging each release
/// (see AGENTS.md, "What's New sheet"): the top 5 highlights as pages, the rest as one list page.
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

    /// Smaller user-visible additions, listed on the final page. One short line each.
    static let alsoNew: [String] = [
        "Recents lists the last 100 files and folders you used.",
        "Save a search as a Smart Folder in the sidebar.",
        "Group files by Kind or Date Modified.",
        "Right-click empty space for View, Sort By and Group By.",
        "Make Alias and Make Symbolic Link from the right-click menu.",
        "Quick Actions rotate and convert images or make a PDF.",
        "The Inspector edits comments, locks files and changes the app that opens them.",
        "Connect to Server (⇧⌘K) and Print (⌘P).",
    ]

    /// User-visible fixes, listed on the final page.
    static let fixed: [String] = [
        "Large copies start at once instead of waiting at Zero KB.",
        "Aliases show their target’s icon and open folders inside Shark.",
        "The sidebar highlights the row under the pointer again.",
        "Changing Appearance updates every window at once.",
        "Slow folders, like a full Trash, show that they are loading.",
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
