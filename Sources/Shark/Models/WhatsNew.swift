import Foundation

/// The What's New sheet shown once after an update. Rewrite all of this before tagging each release
/// (see AGENTS.md, "What's New sheet"): the top 5 highlights as pages, the rest as one list page.
enum WhatsNew {
    static let release = "1.2.0"

    static let pages: [WhatsNewPage] = [
        WhatsNewPage(title: "Pick a Theme",
                     detail: "Midnight, Ocean, See-through, Dracula, Nord and more in Settings › Themes, or design and share your own.",
                     mock: .themes),
        WhatsNewPage(title: "Archives Your Way",
                     detail: "Double-click a ZIP, 7z or RAR to look inside and drag out only what you need. Compress to any format, with a password if you like.",
                     mock: .archives),
        WhatsNewPage(title: "New Ways to View",
                     detail: "Mosaic shows photos whole, Disk Usage shows what fills a folder, and List opens folders in place.",
                     mock: .views),
        WhatsNewPage(title: "Split as You Like",
                     detail: "Split any pane right or down, again and again, from View or the pane's header. The pane you're in glows.",
                     mock: .splits),
        WhatsNewPage(title: "Custom Folder Icons",
                     detail: "Right-click a folder › Customize Icon… for a color and symbol, an emoji or your own image. Finder shows it too.",
                     mock: .folderIcons),
    ]

    /// Smaller user-visible additions, listed on the final page. One short line each.
    static let alsoNew: [String] = [
        "Each folder remembers its own view, sort, icon size and grouping.",
        "Extract Here and Extract to a folder on an archive's right-click menu.",
        "Password-protected archives ask for their password.",
        "Settings › Browsing chooses what double-clicking an archive does.",
        "A .folder-icon.png inside a folder becomes its icon.",
        "Move Tab Left and Move Tab Right in the Tab menu.",
        "Splitting and closing panes is quicker.",
    ] + buildSpecificNew

    /// User-visible fixes, listed on the final page.
    static let fixed: [String] = [
        "Folders with a custom icon show it in every view.",
        "Sidebar clicks land on the right row on macOS 27.",
        "Calculate Size shows its progress in a small window.",
        "Dragging tabs to reorder them works again.",
        "The default view and hidden-files settings apply to new tabs and panes.",
    ] + buildSpecificFixed

    #if Sparkle
    private static let buildSpecificNew = [
        "Add to Sidebar saves a server folder to Servers.",
        "An idle server connection stays open for an hour.",
    ]
    private static let buildSpecificFixed = [
        "Each folder on a server keeps its own row in Servers.",
        "Connect to Server opens in the active pane of a split tab.",
    ]
    #else
    private static let buildSpecificNew = [
        "Empty Trash works without asking Finder.",
    ]
    private static let buildSpecificFixed = [
        "The Trash row points at your real Trash.",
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
    case themes, archives, views, splits, folderIcons
}
