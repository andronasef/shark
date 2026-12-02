import Foundation

/// The What's New sheet shown once after an update. Rewrite all of this before tagging each release
/// (see AGENTS.md, "What's New sheet"): the top 5 highlights as pages, the rest as one list page.
enum WhatsNew {
    static let release = "1.0.0-alpha.7"

    static let pages: [WhatsNewPage] = [
        WhatsNewPage(title: "Much Faster Shark",
                     detail: "Huge folders open in seconds. Selecting, drag-selecting and showing the sidebar stay smooth.",
                     mock: .speed),
        WhatsNewPage(title: "Your Own Shortcuts",
                     detail: "Change the key for any menu command in Settings › Shortcuts. Click a shortcut, then press the new keys.",
                     mock: .shortcuts),
        WhatsNewPage(title: "Smoother Renaming",
                     detail: "Arrow keys and mouse selection work inside the rename box, and clicking away saves the new name.",
                     mock: .rename),
        WhatsNewPage(title: "Safer Copying",
                     detail: "If a file can’t be read, the copy stops with an error instead of quietly leaving it out.",
                     mock: .copyError),
        WhatsNewPage(title: "Terminal Matches Your Theme",
                     detail: "The terminal drawer is light in light mode and dark in dark mode, so its header is always readable.",
                     mock: .terminal),
    ]

    /// Smaller user-visible additions, listed on the final page. One short line each.
    static let alsoNew: [String] = [
        "Settings has four tabs instead of six, with each mouse option beside the feature it changes.",
        "About and Feedback links moved to the Help menu.",
    ]

    /// User-visible fixes, listed on the final page.
    static let fixed: [String] = [
        "Clicking empty space in icon view deselects at once.",
        "A long name’s rename box no longer hides under the next row.",
        "Pasting into a folder opened through a symbolic link no longer asks to replace a file with itself.",
        "The command palette shows the right keys for Desktop, Split View and Copy Path.",
        "The gallery filmstrip selects on the first click, without a delay.",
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
    case speed, shortcuts, rename, copyError, terminal
}
