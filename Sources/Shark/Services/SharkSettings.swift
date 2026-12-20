import SwiftUI
import AppKit

public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system = "System Default"
    case light = "Light"
    case dark = "Dark"

    public var id: String { rawValue }
    public var displayName: String { L10n.text(rawValue) }

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// What double-clicking an archive does.
public enum ArchiveOpenAction: String, CaseIterable, Identifiable, Sendable {
    case window, extractHere, systemApp
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .window: return L10n.text("Show its contents")
        case .extractHere: return L10n.text("Extract Here")
        case .systemApp: return L10n.text("Open with the default app")
        }
    }
}

public enum DefaultStartupLocation: String, CaseIterable, Identifiable, Sendable {
    case home = "Home"
    case desktop = "Desktop"
    case documents = "Documents"
    case downloads = "Downloads"
    case lastSession = "Last Session"

    public var id: String { rawValue }
    public var displayName: String { L10n.text(rawValue) }

    public var url: URL {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .home, .lastSession:
            return homeURL
        case .desktop:
            return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? homeURL
        case .documents:
            return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? homeURL
        case .downloads:
            return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? homeURL
        }
    }
}

public enum DefaultViewModeSetting: String, CaseIterable, Identifiable, Sendable {
    case icons = "Icons (Grid)"
    case list = "Details (List)"
    case compact = "Columns (Compact)"
    case gallery = "Gallery"
    case diskUsage = "Disk Usage"
    case mosaic = "Mosaic"

    public var id: String { rawValue }
    public var displayName: String { L10n.text(rawValue) }

    public var viewMode: ViewMode {
        switch self {
        case .icons: return .grid
        case .list: return .details
        case .compact: return .compact
        case .gallery: return .gallery
        case .diskUsage: return .diskUsage
        case .mosaic: return .mosaic
        }
    }

    /// The view a new pane opens in: the Settings › Browsing choice, or Details when unset or unreadable.
    public nonisolated static func preferredViewMode(in defaults: UserDefaults = .standard) -> ViewMode {
        (defaults.string(forKey: "defaultViewMode").flatMap(DefaultViewModeSetting.init(rawValue:)) ?? .list).viewMode
    }
}

@MainActor
public final class SharkSettings: ObservableObject {
    public static let shared = SharkSettings()

    @AppStorage("appAppearance") public var appAppearance: String = AppAppearance.system.rawValue
    @AppStorage("defaultViewMode") public var defaultViewMode: String = DefaultViewModeSetting.list.rawValue
    @AppStorage("startupLocation") public var startupLocation: String = DefaultStartupLocation.home.rawValue
    @AppStorage("statusBarTipsEnabled") public var statusBarTipsEnabled: Bool = true
    /// Compress opens the options sheet; off, it makes a ZIP right away like Finder.
    @AppStorage("askCompressionOptions") public var askCompressionOptions: Bool = true
    @AppStorage("archiveOpenAction") public var archiveOpenAction: ArchiveOpenAction = .window
    @AppStorage("showHiddenFilesByDefault") public var showHiddenFilesByDefault: Bool = false
    @AppStorage("hoverPreviewEnabled") public var hoverPreviewEnabled: Bool = true
    @AppStorage("hoverPreviewDelayMs") public var hoverPreviewDelayMs: Double = 350.0
    @AppStorage("hoverPreviewRequiresShift") public var hoverPreviewRequiresShift: Bool = false
    @AppStorage("hoverPreviewAutoplay") public var hoverPreviewAutoplay: Bool = true
    @AppStorage("subfolderTipEnabled") public var subfolderTipEnabled: Bool = true
    @AppStorage("openNewTabsAtEnd") public var openNewTabsAtEnd: Bool = true
    @AppStorage("confirmBeforeClosingMultipleTabs") public var confirmBeforeClosingMultipleTabs: Bool = false
    @AppStorage("liquidGlassTranslucency") public var liquidGlassTranslucency: Bool = true
    @AppStorage("isAnalyticsEnabled") public var isAnalyticsEnabled: Bool = true
    @AppStorage("isCrashReportingEnabled") public var isCrashReportingEnabled: Bool = true
    @AppStorage("automaticallyCheckForUpdates") public var automaticallyCheckForUpdates: Bool = true

    public var selectedAppearance: AppAppearance {
        AppAppearance(rawValue: appAppearance) ?? .system
    }

    /// A theme sets light or dark itself; the System theme follows this setting.
    public func applyAppearance() {
        NSApp?.appearance = ThemeStore.shared.theme.map { NSAppearance(named: $0.isDark ? .darkAqua : .aqua) }
            ?? selectedAppearance.nsAppearance
    }

    private init() {}
}
