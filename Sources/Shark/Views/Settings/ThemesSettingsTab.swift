import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Themes: every theme as a small live picture of Shark; click one to use it.
struct ThemesSettingsTab: View {
    @State private var store = ThemeStore.shared
    @State private var editing: SharkTheme?

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 170), spacing: 14)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    card(nil)
                    ForEach(store.all) { card($0) }
                }
                .padding(4)
            }
            Divider().padding(.vertical, 8)
            HStack {
                Picker(L10n.text("Folder color:"), selection: $store.folderColorChoice) {
                    Text(L10n.text("Match Accent Color")).tag(ThemeStore.accentFolders)
                    Divider()
                    ForEach(FolderIconService.FolderColor.allCases) { Text(L10n.text($0.displayName)).tag($0.rawValue) }
                }
                .fixedSize()
                if let theme = store.theme, theme.translucency != nil {
                    Text(L10n.text("See-through:"))
                    // A custom theme's slider changes that theme; the built-in ones share one setting.
                    Slider(value: Binding(get: { theme.translucency ?? 0.6 }, set: { value in
                        if store.isCustom(theme) {
                            var edited = theme
                            edited.translucency = value
                            store.save(edited)
                        } else {
                            store.translucency = value
                        }
                    }), in: 0.2...1)
                        .frame(width: 140)
                }
                Spacer()
                Button(L10n.text("Import…")) { importTheme() }
                Button(L10n.text("New Theme…")) { editing = newTheme(from: store.theme ?? .midnight) }
            }
        }
        .sheet(item: $editing) { theme in
            ThemeEditor(theme: theme, isNew: !store.isCustom(theme)) { saved in
                store.save(saved)
                store.themeID = saved.id
            }
        }
    }

    private func card(_ theme: SharkTheme?) -> some View {
        let id = theme?.id ?? ThemeStore.systemID
        let selected = store.themeID == id
        return Button { store.themeID = id } label: {
            VStack(spacing: 6) {
                ThemePreview(theme: theme)
                    .frame(height: 92)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5))
                HStack(spacing: 4) {
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                    Text(theme?.name ?? L10n.text("Shark (System)")).font(.system(size: 11, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let theme {
                if store.isCustom(theme) {
                    Button(L10n.text("Edit…")) { editing = theme }
                }
                Button(L10n.text("Duplicate and Edit…")) { editing = newTheme(from: theme) }
                Button(L10n.text("Export…")) { export(theme) }
                if store.isCustom(theme) {
                    Divider()
                    Button(L10n.text("Delete…"), role: .destructive) { confirmDelete(theme) }
                }
            }
        }
    }

    private func confirmDelete(_ theme: SharkTheme) {
        let alert = NSAlert()
        alert.messageText = L10n.format("Delete the theme “%@”?", theme.name)
        alert.informativeText = L10n.text("This can’t be undone. Export it first to keep a copy.")
        alert.addButton(withTitle: L10n.text("Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.text("Cancel"))
        if alert.runModal() == .alertFirstButtonReturn { store.delete(theme) }
    }

    private func newTheme(from base: SharkTheme) -> SharkTheme {
        var theme = base
        theme.id = UUID().uuidString
        theme.name = L10n.format("%@ Copy", base.name)
        return theme
    }

    private func export(_ theme: SharkTheme) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.sharkTheme]
        panel.nameFieldStringValue = theme.name + ".sharktheme"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.export(theme, to: url) } catch { NSAlert(error: error).runModal() }
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.sharkTheme, .json]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            do { store.themeID = try store.importTheme(from: url).id } catch {
                let alert = NSAlert()
                alert.messageText = L10n.format("“%@” is not a Shark theme.", url.lastPathComponent)
                alert.runModal()
            }
        }
    }
}

/// A small drawing of Shark's window in `theme`'s colors; nil draws the system look.
struct ThemePreview: View {
    let theme: SharkTheme?

    var body: some View {
        let sidebar = theme.map { AnyShapeStyle($0.sidebarGradient) } ?? AnyShapeStyle(.ultraThinMaterial)
        let content = theme.map { Color(hex: $0.content) } ?? Color(nsColor: .controlBackgroundColor)
        let stripe = theme.map { Color(hex: $0.stripe) } ?? .clear
        let chrome = theme.map { Color(hex: $0.chrome) } ?? Color(nsColor: .windowBackgroundColor)
        let text = theme?.textColor ?? .primary
        let secondary = theme?.secondaryTextColor ?? .secondary
        let selection = theme?.selectionColor ?? .accentColor
        let accent = theme?.accentColor ?? .accentColor
        // The same text the window puts on this selection: dark on a light one.
        let onSelection = theme?.selectionIsLight == true ? Color.black.opacity(0.85) : Color.white
        GeometryReader { proxy in
            let sidebarWidth = proxy.size.width * 0.3
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 3) {
                        ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 5, height: 5) }
                    }
                    .padding(.bottom, 3)
                    ForEach(0..<4, id: \.self) { index in
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 1).fill(accent).frame(width: 6, height: 6)
                            Capsule().fill(secondary.opacity(0.7)).frame(width: sidebarWidth * (index == 1 ? 0.45 : 0.55), height: 3)
                        }
                    }
                    Spacer()
                }
                .padding(7)
                .frame(width: sidebarWidth, alignment: .leading)
                .frame(maxHeight: .infinity)
                .background(sidebar)
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Capsule().fill(text.opacity(0.75)).frame(width: 26, height: 4)
                        Spacer()
                        Capsule().fill(accent).frame(width: 14, height: 7)
                    }
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(chrome)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(0..<4, id: \.self) { index in
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 1.5).fill(index == 0 ? accent.opacity(0.8) : secondary.opacity(0.5))
                                    .frame(width: 7, height: 7)
                                Capsule().fill(index == 1 ? onSelection : text.opacity(0.7)).frame(width: index == 2 ? 40 : 56, height: 3)
                                Spacer()
                                Capsule().fill(index == 1 ? onSelection.opacity(0.8) : secondary.opacity(0.6)).frame(width: 14, height: 3)
                            }
                            .padding(.horizontal, 4).padding(.vertical, 2.5)
                            .background(RoundedRectangle(cornerRadius: 3).fill(index == 1 ? selection : index == 3 ? stripe : .clear))
                        }
                        Spacer()
                    }
                    .padding(5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(content)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
    }
}

/// Designs a theme: name, light or dark, every color, see-through; the preview follows each change.
private struct ThemeEditor: View {
    @State var theme: SharkTheme
    let isNew: Bool
    let onSave: (SharkTheme) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let colors: [(String, WritableKeyPath<SharkTheme, String>)] = [
        ("Accent", \.accent), ("Selection", \.selection), ("Sidebar top", \.sidebarTop),
        ("Sidebar bottom", \.sidebarBottom), ("Content", \.content), ("Alternate rows", \.stripe), ("Toolbar and bars", \.chrome),
        ("Pane header", \.paneHeader), ("Text", \.text), ("Secondary text", \.secondaryText), ("Lines", \.separator)
    ]

    var body: some View {
        VStack(spacing: 14) {
            Text(isNew ? L10n.text("New Theme") : L10n.text("Edit Theme")).font(.headline)
            HStack(alignment: .top, spacing: 18) {
                Form {
                    TextField(L10n.text("Name:"), text: $theme.name)
                    Picker(L10n.text("Mode:"), selection: $theme.isDark) {
                        Text(L10n.text("Light")).tag(false)
                        Text(L10n.text("Dark")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    ForEach(Self.colors, id: \.0) { title, keyPath in
                        ColorPicker(L10n.text(title), selection: Binding(
                            get: { Color(hex: theme[keyPath: keyPath]) },
                            set: { theme[keyPath: keyPath] = $0.hexString }
                        ), supportsOpacity: false)
                    }
                    Toggle(L10n.text("See-through window"), isOn: Binding(
                        get: { theme.translucency != nil },
                        set: { theme.translucency = $0 ? 0.6 : nil }
                    ))
                    if let value = theme.translucency {
                        Slider(value: Binding(get: { value }, set: { theme.translucency = $0 }), in: 0.2...1) {
                            Text(L10n.text("Solidity:"))
                        }
                    }
                }
                .frame(width: 300)
                VStack {
                    ThemePreview(theme: theme).frame(width: 280, height: 180)
                    Text(L10n.text("Preview")).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Save")) {
                    if theme.name.trimmingCharacters(in: .whitespaces).isEmpty { theme.name = L10n.text("Untitled Theme") }
                    onSave(theme)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640)
    }
}
