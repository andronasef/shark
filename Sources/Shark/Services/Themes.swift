import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A color scheme for Shark's window: sidebar, toolbar, tabs, panes, selection and text.
/// Colors are `#RRGGBB` strings so a theme file stays readable and editable by hand.
public struct SharkTheme: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var isDark: Bool
    public var accent: String
    public var sidebarTop: String
    public var sidebarBottom: String
    public var content: String
    /// Toolbar buttons, tab strip, status bar and path bar.
    public var chrome: String
    public var paneHeader: String
    public var selection: String
    public var text: String
    public var secondaryText: String
    public var separator: String
    /// Every second row in List. Nil is a faint tint of the text color over the content.
    public var alternatingRow: String?
    /// Nil is an opaque window; a value (0.2...1) is how solid the surfaces are over the desktop behind it.
    public var translucency: Double?

    public init(id: String = UUID().uuidString, name: String, isDark: Bool, accent: String, sidebarTop: String,
                sidebarBottom: String, content: String, chrome: String, paneHeader: String, selection: String,
                text: String, secondaryText: String, separator: String, translucency: Double? = nil, alternatingRow: String? = nil) {
        self.id = id; self.name = name; self.isDark = isDark; self.accent = accent
        self.sidebarTop = sidebarTop; self.sidebarBottom = sidebarBottom; self.content = content
        self.chrome = chrome; self.paneHeader = paneHeader; self.selection = selection
        self.text = text; self.secondaryText = secondaryText; self.separator = separator
        self.translucency = translucency; self.alternatingRow = alternatingRow
    }

    /// A missing field (an older or hand-written file) takes Midnight's value instead of failing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = SharkTheme.midnight
        func color(_ key: CodingKeys, _ fallback: String) -> String {
            (try? c.decodeIfPresent(String.self, forKey: key)).flatMap { $0 }.flatMap(Color.normalizedHex) ?? fallback
        }
        id = (try? c.decodeIfPresent(String.self, forKey: .id)).flatMap { $0 } ?? UUID().uuidString
        name = (try? c.decodeIfPresent(String.self, forKey: .name)).flatMap { $0 } ?? L10n.text("Untitled Theme")
        isDark = (try? c.decodeIfPresent(Bool.self, forKey: .isDark)).flatMap { $0 } ?? true
        accent = color(.accent, base.accent)
        sidebarTop = color(.sidebarTop, base.sidebarTop)
        sidebarBottom = color(.sidebarBottom, base.sidebarBottom)
        content = color(.content, base.content)
        chrome = color(.chrome, base.chrome)
        paneHeader = color(.paneHeader, base.paneHeader)
        selection = color(.selection, base.selection)
        text = color(.text, base.text)
        secondaryText = color(.secondaryText, base.secondaryText)
        separator = color(.separator, base.separator)
        alternatingRow = (try? c.decodeIfPresent(String.self, forKey: .alternatingRow)).flatMap { $0 }.flatMap(Color.normalizedHex)
        translucency = (try? c.decodeIfPresent(Double.self, forKey: .translucency)).flatMap { $0 }.map { min(max($0, 0.2), 1) }
    }

    // How much of a color a surface keeps when the window is see-through.
    private var alpha: Double { translucency ?? 1 }

    var accentColor: Color { Color(hex: accent) }
    var contentColor: Color { Color(hex: content).opacity(alpha) }
    /// The stripe color in use; setting it makes it the theme's own.
    var stripe: String {
        get {
            if let alternatingRow { return alternatingRow }
            let base = Self.rgb(content), tint = Self.rgb(text)
            let mixed = zip(base, tint).map { Int(($0 * 0.95 + $1 * 0.05).rounded()) }
            return String(format: "#%02X%02X%02X", mixed[0], mixed[1], mixed[2])
        }
        set { alternatingRow = newValue }
    }
    var alternatingRowColor: Color { Color(hex: stripe).opacity(alpha) }
    private static func rgb(_ hex: String) -> [Double] {
        let v = UInt64(hex.dropFirst(), radix: 16) ?? 0
        return [16, 8, 0].map { Double((v >> $0) & 0xFF) }
    }
    var chromeColor: Color { Color(hex: chrome).opacity(translucency == nil ? 1 : min(1, alpha + 0.15)) }
    var paneHeaderColor: Color { Color(hex: paneHeader).opacity(alpha) }
    var selectionColor: Color { Color(hex: selection) }
    /// White text would be hard to read on this selection color.
    var selectionIsLight: Bool {
        let v = UInt64(selection.dropFirst(), radix: 16) ?? 0
        return 0.299 * Double((v >> 16) & 0xFF) + 0.587 * Double((v >> 8) & 0xFF) + 0.114 * Double(v & 0xFF) > 150
    }
    var textColor: Color { Color(hex: text) }
    var secondaryTextColor: Color { Color(hex: secondaryText) }
    var separatorColor: Color { Color(hex: separator) }
    var sidebarGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: sidebarTop).opacity(alpha), Color(hex: sidebarBottom).opacity(alpha)],
                       startPoint: .top, endPoint: .bottom)
    }
}

extension SharkTheme {
    // From Folia Files' Midnight, Ocean and See-through, sampled from its screenshots.
    static let midnight = SharkTheme(id: "midnight", name: "Midnight", isDark: true, accent: "#4D8DFF",
        sidebarTop: "#3B4078", sidebarBottom: "#2B2E5C", content: "#1E2033", chrome: "#2E3052", paneHeader: "#353651",
        selection: "#4D8DFF", text: "#E6E8F5", secondaryText: "#9094AE", separator: "#3F4466")
    static let ocean = SharkTheme(id: "ocean", name: "Ocean", isDark: false, accent: "#0A8FD6",
        sidebarTop: "#CBE5F9", sidebarBottom: "#B7DAF4", content: "#FAFDFF", chrome: "#E1EFFA", paneHeader: "#EEF5FB",
        selection: "#0A8FD6", text: "#0E2A3D", secondaryText: "#5F7F95", separator: "#D3E3EF")
    static let seeThrough = SharkTheme(id: "see-through", name: "See-through", isDark: true, accent: "#7B93FF",
        sidebarTop: "#4A5577", sidebarBottom: "#3B4366", content: "#485083", chrome: "#5A6B9C", paneHeader: "#5D71AB",
        selection: "#7C86F0", text: "#F2F4FF", secondaryText: "#C1C7E0", separator: "#7A84B0", translucency: 0.6)
    static let seeThroughLight = SharkTheme(id: "see-through-light", name: "See-through Light", isDark: false, accent: "#3A88E2",
        sidebarTop: "#EEF2FA", sidebarBottom: "#E2E8F6", content: "#D8DDF1", chrome: "#E2E9FE", paneHeader: "#C7D1F8",
        selection: "#3A88E2", text: "#1C2140", secondaryText: "#5A6286", separator: "#B9C2E4", translucency: 0.6)

    // Developer classics, from their published palettes.
    static let dracula = SharkTheme(id: "dracula", name: "Dracula", isDark: true, accent: "#BD93F9",
        sidebarTop: "#21222C", sidebarBottom: "#191A21", content: "#282A36", chrome: "#343746", paneHeader: "#44475A",
        selection: "#BD93F9", text: "#F8F8F2", secondaryText: "#A3AAC8", separator: "#44475A")
    static let nord = SharkTheme(id: "nord", name: "Nord", isDark: true, accent: "#88C0D0",
        sidebarTop: "#3B4252", sidebarBottom: "#2E3440", content: "#2E3440", chrome: "#3B4252", paneHeader: "#434C5E",
        selection: "#5E81AC", text: "#ECEFF4", secondaryText: "#A3ABBA", separator: "#4C566A")
    static let catppuccin = SharkTheme(id: "catppuccin-mocha", name: "Catppuccin Mocha", isDark: true, accent: "#CBA6F7",
        sidebarTop: "#181825", sidebarBottom: "#11111B", content: "#1E1E2E", chrome: "#313244", paneHeader: "#313244",
        selection: "#CBA6F7", text: "#CDD6F4", secondaryText: "#A6ADC8", separator: "#45475A")
    static let tokyoNight = SharkTheme(id: "tokyo-night", name: "Tokyo Night", isDark: true, accent: "#7AA2F7",
        sidebarTop: "#16161E", sidebarBottom: "#13131A", content: "#1A1B26", chrome: "#24283B", paneHeader: "#292E42",
        selection: "#7AA2F7", text: "#C0CAF5", secondaryText: "#787C99", separator: "#3B4261")
    static let gruvbox = SharkTheme(id: "gruvbox", name: "Gruvbox", isDark: true, accent: "#FE8019",
        sidebarTop: "#32302F", sidebarBottom: "#1D2021", content: "#282828", chrome: "#3C3836", paneHeader: "#3C3836",
        selection: "#D65D0E", text: "#EBDBB2", secondaryText: "#A89984", separator: "#504945")
    static let solarizedLight = SharkTheme(id: "solarized-light", name: "Solarized Light", isDark: false, accent: "#268BD2",
        sidebarTop: "#EEE8D5", sidebarBottom: "#E6DFC8", content: "#FDF6E3", chrome: "#EEE8D5", paneHeader: "#EEE8D5",
        selection: "#268BD2", text: "#586E75", secondaryText: "#93A1A1", separator: "#DDD6C1")
    static let oneDark = SharkTheme(id: "one-dark", name: "One Dark", isDark: true, accent: "#61AFEF",
        sidebarTop: "#21252B", sidebarBottom: "#1E2227", content: "#282C34", chrome: "#2C313A", paneHeader: "#2C313C",
        selection: "#3E6FA8", text: "#D7DAE0", secondaryText: "#7F848E", separator: "#3E4451")
    static let githubLight = SharkTheme(id: "github-light", name: "GitHub Light", isDark: false, accent: "#0969DA",
        sidebarTop: "#F6F8FA", sidebarBottom: "#EFF2F5", content: "#FFFFFF", chrome: "#F6F8FA", paneHeader: "#F6F8FA",
        selection: "#0969DA", text: "#1F2328", secondaryText: "#656D76", separator: "#D0D7DE")

    static let builtIns: [SharkTheme] = [midnight, ocean, seeThrough, seeThroughLight, dracula, nord, catppuccin,
                                         tokyoNight, gruvbox, solarizedLight, oneDark, githubLight]
}

extension UTType {
    /// A theme file, JSON inside.
    static let sharkTheme = UTType(exportedAs: "org.shark.theme", conformingTo: .json)
}

/// The current theme and the user's own themes (`Application Support/Shark/themes.json`).
/// The "Shark" theme (no id) leaves every surface to the system, as before themes existed.
@MainActor @Observable
public final class ThemeStore {
    public static let shared = ThemeStore()
    static let systemID = "system"

    private(set) var custom: [SharkTheme]
    var themeID: String {
        didSet {
            defaults.set(themeID, forKey: "themeID")
            apply()
        }
    }
    /// The user's see-through setting for the built-in see-through themes; a custom theme keeps its own.
    var translucency: Double? {
        didSet { defaults.set(translucency, forKey: "themeTranslucency") }
    }
    /// The color of folders without a custom icon: a bundled color's name, or `accentFolders` to follow the
    /// theme's accent (the Mac's accent color without a theme).
    var folderColorChoice: String {
        didSet {
            defaults.set(folderColorChoice, forKey: "folderColor")
            updateFolderColor()
        }
    }
    static let accentFolders = "accent"
    /// The bundled folder color to draw, resolved once so folder cells don't work it out each time.
    private(set) var folderColor: FolderIconService.FolderColor = .blue
    @ObservationIgnored private var accentObserver: NSObjectProtocol?
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let defaults: UserDefaults

    init(fileURL: URL = URL.applicationSupportDirectory.appending(path: "Shark/themes.json"), defaults: UserDefaults = .standard) {
        self.fileURL = fileURL
        self.defaults = defaults
        custom = []
        if let data = try? Data(contentsOf: fileURL) {
            // One damaged theme is skipped; a file that isn't a list at all is kept aside, not overwritten later.
            if let list = try? JSONDecoder().decode([Lenient<SharkTheme>].self, from: data) {
                custom = list.compactMap(\.value)
            } else {
                FileManager.default.setAsideUnreadable(fileURL)
            }
        }
        themeID = defaults.string(forKey: "themeID") ?? Self.systemID
        translucency = defaults.object(forKey: "themeTranslucency") as? Double
        folderColorChoice = defaults.string(forKey: "folderColor") ?? FolderIconService.FolderColor.blue.rawValue
        updateFolderColor()
        // The Mac's accent color changed in System Settings.
        accentObserver = NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFolderColor() }
        }
    }

    isolated deinit { accentObserver.map(NotificationCenter.default.removeObserver) }

    private func updateFolderColor() {
        let color = FolderIconService.FolderColor(rawValue: folderColorChoice)
            ?? (folderColorChoice == Self.accentFolders ? .nearest(to: theme.map { NSColor($0.accentColor) } ?? .controlAccentColor) : .blue)
        if color != folderColor { folderColor = color }
    }

    var all: [SharkTheme] { SharkTheme.builtIns + custom }
    /// Nil for the system look.
    var theme: SharkTheme? {
        guard var theme = all.first(where: { $0.id == themeID }) else { return nil }
        if theme.translucency != nil, !isCustom(theme), let translucency { theme.translucency = translucency }
        return theme
    }
    func isCustom(_ theme: SharkTheme) -> Bool { custom.contains { $0.id == theme.id } }

    /// The accent every themed surface uses: the theme's, or the system accent.
    var accent: Color { theme?.accentColor ?? .accentColor }
    var selection: Color { theme?.selectionColor ?? .accentColor }
    /// Text on the selection fill: dark on a light selection (Dracula's purple, Nord's frost), else white.
    var selectedText: Color {
        theme?.selectionIsLight == true ? Color.black.opacity(0.85) : .white
    }

    /// Adds or replaces a custom theme and saves.
    func save(_ theme: SharkTheme) {
        if let index = custom.firstIndex(where: { $0.id == theme.id }) { custom[index] = theme } else { custom.append(theme) }
        persist()
        if theme.id == themeID { apply() }
    }

    func delete(_ theme: SharkTheme) {
        custom.removeAll { $0.id == theme.id }
        persist()
        if themeID == theme.id { themeID = Self.systemID }
    }

    /// A theme read from a file always gets a new id, so importing twice never overwrites anything.
    @discardableResult
    func importTheme(from url: URL) throws -> SharkTheme {
        // Read on the main thread, so a huge file picked by mistake is refused before it is loaded.
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= 1_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let data = try Data(contentsOf: url)
        // Any JSON object would otherwise decode as Midnight under a new name: it has to carry a theme color.
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let colorKeys: Set<String> = ["accent", "sidebarTop", "sidebarBottom", "content", "chrome", "paneHeader",
                                      "selection", "text", "secondaryText", "separator", "alternatingRow"]
        guard !colorKeys.isDisjoint(with: object.keys) else { throw CocoaError(.fileReadCorruptFile) }
        var theme = try JSONDecoder().decode(SharkTheme.self, from: data)
        theme.id = UUID().uuidString
        save(theme)
        return theme
    }

    func export(_ theme: SharkTheme, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(theme).write(to: url, options: .atomic)
    }

    private func persist() {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(custom).write(to: fileURL, options: .atomic)
    }

    /// Light or dark follows the theme; the System theme keeps the Appearance setting.
    func apply() {
        SharkSettings.shared.applyAppearance()
        updateFolderColor()
    }
}

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    static func hexValid(_ hex: String) -> Bool { normalizedHex(hex) != nil }

    /// "#RRGGBB" in capitals from "#rrggbb" or "rrggbb"; nil for anything else.
    static func normalizedHex(_ hex: String) -> String? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + digits.uppercased()
    }

    /// `#RRGGBB` in sRGB, for saving a color the user picked.
    var hexString: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int((color.redComponent * 255).rounded()),
                      Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
    }
}

/// Makes the window see-through when the theme asks for it, and opaque again otherwise.
struct ThemeWindowConfigurator: NSViewRepresentable {
    let translucent: Bool
    /// The theme's chrome color, painted behind the toolbar and tab strip; nil keeps the system background.
    let chrome: Color?

    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = !translucent
            window.backgroundColor = translucent ? .clear : chrome.map { NSColor($0) } ?? .windowBackgroundColor
        }
    }
}

/// A bar (status bar, path bar) on the theme's chrome color, or on the system material.
private struct ThemedBarBackground: ViewModifier {
    let material: NSVisualEffectView.Material
    func body(content: Content) -> some View {
        if let theme = ThemeStore.shared.theme {
            content.background(theme.chromeColor)
        } else {
            content.liquidGlassBackground(material: material)
        }
    }
}

/// The root of a window: theme accent and text, see-through backdrop.
private struct ThemedWindow: ViewModifier {
    func body(content: Content) -> some View {
        let theme = ThemeStore.shared.theme
        let translucent = theme?.translucency != nil
        content
            .tint(theme?.accentColor)
            .foregroundStyle(theme.map { AnyShapeStyle($0.textColor) } ?? AnyShapeStyle(.primary),
                             theme.map { AnyShapeStyle($0.secondaryTextColor) } ?? AnyShapeStyle(.secondary))
            .background {
                if translucent {
                    VisualEffectBlur(material: .underWindowBackground, blendingMode: .behindWindow).ignoresSafeArea()
                } else if let theme {
                    theme.chromeColor.ignoresSafeArea()
                }
            }
            .background(ThemeWindowConfigurator(translucent: translucent, chrome: theme?.chromeColor))
    }
}

extension View {
    func themedBar(material: NSVisualEffectView.Material = .headerView) -> some View {
        modifier(ThemedBarBackground(material: material))
    }

    func themedWindow() -> some View { modifier(ThemedWindow()) }

    /// The theme's content color behind a listing; nothing for the system look.
    func themedContent() -> some View {
        background(ThemeStore.shared.theme?.contentColor ?? .clear)
    }
}
