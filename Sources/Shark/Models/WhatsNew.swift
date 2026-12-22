import Foundation

/// The What's New sheet shown once after an update. Rewrite all of this before tagging each release
/// (see AGENTS.md, "What's New sheet"): the top 5 highlights as pages, the rest as one list page.
enum WhatsNew {
    static let release = "1.2.1"

    static let pages: [WhatsNewPage] = [
        WhatsNewPage(title: "Folder Icons, Your Way",
                     detail: "Any folder color, thousands of symbols to search, and your own text or picture, sized and placed as you like.",
                     mock: .folderIcons),
        WhatsNewPage(title: "Eject in One Click",
                     detail: "Disks and disk images have an eject button in the sidebar, and their files leave the window with them.",
                     mock: .eject),
        WhatsNewPage(title: "Look Inside Apps",
                     detail: "Right-click any app or bundle and choose Show Package Contents to browse it like a folder.",
                     mock: .packageContents),
        WhatsNewPage(title: "Copy Anything Finder Can",
                     detail: "Locked or read-only folders and virtual machines now copy to other disks instead of failing.",
                     mock: .copy),
        WhatsNewPage(title: "Sidebar on macOS 27",
                     detail: "Recents no longer hides behind the window buttons.",
                     mock: .sidebar),
    ]

    /// Smaller user-visible additions, listed on the final page. One short line each.
    static let alsoNew: [String] = [
        "Right-click a column heading in List to hide or show Size, Date Modified and Kind.",
        "Every second row in List has a soft tint, and themes can pick its color.",
        "Settings › Themes › Folder color recolors all folders, or matches your accent color.",
        "Export a folder icon as an .icns file.",
    ]

    /// User-visible fixes, listed on the final page.
    static let fixed: [String] = [
        "Double-clicking in List opens the item from anywhere on its row.",
        "A double click is no longer missed while Shark is busy.",
    ] + buildSpecificFixed

    #if Sparkle
    private static let buildSpecificFixed = [
        "Disconnecting from a server stays disconnected.",
    ]
    #else
    private static let buildSpecificFixed: [String] = []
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
    case folderIcons, eject, packageContents, copy, sidebar
}
