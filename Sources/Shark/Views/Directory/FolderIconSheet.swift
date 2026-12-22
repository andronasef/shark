import AppKit
import SwiftUI

/// The items a sheet (Customize Icon…, Compress…) acts on.
struct URLSheetTargets: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// Picks a color and a symbol, emoji, text or image for one or more folders. Writes it the way Finder's
/// Get Info does (so Finder shows it too) or as a hidden `.folder-icon.png` inside the folder, or removes both.
struct FolderIconSheet: View {
    let targets: URLSheetTargets
    let onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss

    private enum BadgeKind: Hashable { case none, symbol, emoji, text, image }

    @State private var color: FolderIconService.FolderColor = .blue
    /// Any other folder color; nil uses `color`.
    @State private var customColor: Color?
    @State private var kind: BadgeKind = .symbol
    @State private var symbol = "star.fill"
    @State private var emoji = "🚀"
    @State private var text = "A"
    /// A font family; empty is the system font.
    @State private var font = ""
    @State private var image: NSImage?
    /// Off, the image is the whole icon instead of a badge on the folder.
    @State private var imageOnFolder = true
    @State private var style = FolderIconService.BadgeStyle()
    /// Saves a hidden `.folder-icon.png` inside the folder instead of the Finder icon.
    @State private var saveHidden = false
    @State private var failed: [URL] = []

    /// A short, general set; the common kinds of folder people mark.
    static let symbols = [
        "star.fill", "heart.fill", "bookmark.fill", "flag.fill", "bolt.fill", "flame.fill",
        "briefcase.fill", "doc.text.fill", "book.fill", "graduationcap.fill", "pencil", "paintbrush.fill",
        "photo.fill", "camera.fill", "film.fill", "music.note", "mic.fill", "gamecontroller.fill",
        "chevron.left.forwardslash.chevron.right", "terminal.fill", "hammer.fill", "wrench.and.screwdriver.fill", "cpu.fill", "server.rack",
        "cloud.fill", "arrow.down.circle.fill", "tray.full.fill", "archivebox.fill", "lock.fill", "key.fill",
        "person.fill", "person.2.fill", "house.fill", "cart.fill", "creditcard.fill", "dollarsign.circle.fill",
        "airplane", "car.fill", "leaf.fill", "pawprint.fill", "globe", "calendar",
    ]

    private var badge: FolderIconService.Badge {
        switch kind {
        case .none: return .none
        case .symbol: return .symbol(symbol)
        case .emoji: return emoji.isEmpty ? .none : .emoji(String(emoji.prefix(1)))
        case .text:
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? .none : .text(text, font: font.isEmpty ? nil : font)
        case .image: return image.map { .image($0) } ?? .none
        }
    }

    private var replacesFolder: Bool { kind == .image && !imageOnFolder }

    /// The icon Apply writes: a Shark folder with its badge, or the chosen image as is.
    private var icon: NSImage? {
        if kind == .image, image == nil { return nil }
        return replacesFolder ? image
            : FolderIconService.shared.composedIcon(color: color, tint: customColor.map { NSColor($0) }, badge: badge, style: style)
    }

    private var hasCustomIcon: Bool { targets.urls.contains { FileSystemService.customIconDate($0) != nil } }

    var body: some View {
        let icon = icon
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 12) {
                    Group {
                        if let icon {
                            Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
                        } else {
                            Image(systemName: "photo").font(.system(size: 48)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 160, height: 160)
                    .accessibilityHidden(true)
                    VStack(spacing: 2) {
                        Text(L10n.text("Customize Folder Icon")).font(.headline)
                        Text(targets.urls.count == 1
                             ? FileManager.default.displayName(atPath: targets.urls[0].path)
                             : L10n.format("%d items", targets.urls.count))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    if kind != .none, !replacesFolder { styleControls }
                }
                .frame(width: 190)
                VStack(alignment: .leading, spacing: 12) {
                    // Dimmed, not hidden: the switch below must not move away from the pointer that clicked it.
                    colorRow.disabled(replacesFolder).opacity(replacesFolder ? 0.35 : 1)
                    Picker("", selection: $kind) {
                        Text(L10n.text("Symbol")).tag(BadgeKind.symbol)
                        Text(L10n.text("Emoji")).tag(BadgeKind.emoji)
                        Text(L10n.text("Text")).tag(BadgeKind.text)
                        Text(L10n.text("Image")).tag(BadgeKind.image)
                        Text(L10n.text("None")).tag(BadgeKind.none)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    badgeEditor
                    Spacer(minLength: 0)
                }
                .frame(width: 420)
            }
            // One height for every kind of badge, so the sheet does not jump between them.
            .frame(height: 372, alignment: .top)

            Picker(L10n.text("Save As"), selection: $saveHidden) {
                Text(L10n.text("Folder Icon")).tag(false)
                Text(FolderIconService.hiddenIconName).tag(true)
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            Text(saveHidden
                 ? L10n.text("A hidden image inside the folder. It goes wherever the folder goes, including Git and sync, but only Shark shows it.")
                 : L10n.text("The folder's own icon, shown in Finder and other apps too."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            if !failed.isEmpty {
                Text(L10n.format("Could not change the icon of %@.", L10n.literal(failed.map(\.lastPathComponent).joined(separator: ", "))))
                    .font(.caption).foregroundStyle(.red)
            }

            HStack {
                if hasCustomIcon {
                    Button(L10n.text("Reset to Default")) { finish(FolderIconService.shared.resetIcon(on: targets.urls)) }
                }
                Button(L10n.text("Export…")) { export() }
                    .disabled(icon == nil)
                    .help(L10n.text("Save this icon as an .icns file"))
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Apply")) { apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(icon == nil)
            }
        }
        .frame(width: 630)
        .padding(20)
        .onDisappear { if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() } }
    }

    private var colorRow: some View {
        HStack(spacing: 6) {
            ForEach(FolderIconService.FolderColor.allCases) { option in
                let isSelected = customColor == nil && color == option
                Button {
                    color = option
                    customColor = nil
                } label: {
                    Group {
                        if let swatch = FolderIconService.shared.folderIcon(color: option) {
                            Image(nsImage: swatch).resizable()
                        } else {
                            Image(systemName: "folder.fill")
                        }
                    }
                    .frame(width: 28, height: 28)
                    .padding(3)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Color.accentColor.opacity(0.25) : .clear))
                }
                .buttonStyle(.plain)
                .help(L10n.text(option.displayName))
                .accessibilityLabel(L10n.text(option.displayName))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
            ColorPicker(L10n.text("Other folder color"), selection: Binding(
                get: { customColor ?? Color(red: 0.1, green: 0.7, blue: 0.7) },
                set: { customColor = $0 }
            ), supportsOpacity: false)
            .labelsHidden()
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 6).fill(customColor != nil ? Color.accentColor.opacity(0.25) : .clear))
            .help(L10n.text("Other folder color"))
        }
    }

    @ViewBuilder private var badgeEditor: some View {
        switch kind {
        case .symbol:
            SymbolPicker(selection: $symbol)
        case .emoji:
            HStack {
                TextField(L10n.text("Emoji"), text: $emoji)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                Button(L10n.text("Emoji & Symbols")) { NSApp.orderFrontCharacterPalette(nil) }
            }
        case .text:
            TextField(L10n.text("Text"), text: $text)
                .textFieldStyle(.roundedBorder)
            Picker(L10n.text("Font:"), selection: $font) {
                Text(L10n.text("System Font")).tag("")
                Divider()
                ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { Text(verbatim: $0).tag($0) }
            }
        case .image:
            HStack {
                Button(L10n.text("Choose Image…")) { chooseImage() }
                Button(L10n.text("Paste Image")) { pasteImage() }
            }
            Toggle(L10n.text("Put the image on the folder"), isOn: $imageOnFolder)
        case .none:
            EmptyView()
        }
    }

    private var styleControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            if kind == .symbol || kind == .text {
                ColorPicker(L10n.text("Color"), selection: Binding(
                    get: { style.color.map { Color(nsColor: $0) } ?? .black },
                    set: { style.color = NSColor($0) }
                ), supportsOpacity: false)
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                slider("Size", $style.scale, 0.4...1.8)
                slider("Opacity", $style.opacity, 0.1...1)
                slider("Horizontal", $style.x, -0.3...0.3)
                slider("Vertical", $style.y, -0.3...0.3)
            }
            Button(L10n.text("Reset Badge")) { style = FolderIconService.BadgeStyle() }
                .disabled(style == FolderIconService.BadgeStyle())
        }
        .font(.callout)
        .controlSize(.small)
    }

    private func slider(_ title: String, _ value: Binding<CGFloat>, _ range: ClosedRange<CGFloat>) -> some View {
        GridRow {
            Text(L10n.text(title))
            Slider(value: value, in: range).accessibilityLabel(L10n.text(title))
        }
    }

    private func apply() {
        guard let icon else { return }
        let service = FolderIconService.shared
        // One kind at a time: the hidden image would hide a new Finder icon, and an old Finder icon would
        // leave an `Icon\r` file in a Git folder that now carries its icon as an image. The other kind goes only
        // once the new icon is written, so a folder that refuses keeps the icon it had.
        let urls = targets.urls
        let refused = saveHidden ? service.setHiddenIcon(icon, on: urls) : service.setCustomIcon(icon, on: urls)
        let written = urls.filter { !refused.contains($0) }
        if saveHidden { service.setCustomIcon(nil, on: written) } else { service.trashHiddenIcon(on: written) }
        finish(refused)
    }

    private func finish(_ refused: [URL]) {
        failed = refused
        onChanged()
        if refused.isEmpty { dismiss() }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let picked = NSImage(contentsOf: url) else { return }
        image = picked
    }

    private func pasteImage() {
        guard let pasted = NSImage(pasteboard: .general) else { return NSSound.beep() }
        image = pasted
    }

    private func export() {
        guard let icon, let data = FolderIconService.shared.icns(icon) else { return NSSound.beep() }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.icns]
        panel.nameFieldStringValue = targets.urls[0].lastPathComponent + ".icns"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url, options: .atomic) } catch { NSAlert(error: error).runModal() }
    }
}

/// Shark's short set of symbols, or every symbol macOS has, by category or search.
private struct SymbolPicker: View {
    @Binding var selection: String
    @State private var query = ""
    /// "" is Shark's short set, "all" everything, or one of Apple's category keys.
    @State private var category = ""

    private var names: [String] {
        let library = SymbolLibrary.shared
        let hasQuery = !query.trimmingCharacters(in: .whitespaces).isEmpty
        if library.names.isEmpty { return FolderIconSheet.symbols.filter { !hasQuery || $0.contains(query.lowercased()) } }
        // Searching the short set would find next to nothing, so a search there covers every symbol.
        if category.isEmpty { return hasQuery ? library.search(query) : FolderIconSheet.symbols }
        return library.search(query, category: category == "all" ? nil : category)
    }

    var body: some View {
        let names = names
        HStack {
            TextField(L10n.text("Search Symbols"), text: $query).textFieldStyle(.roundedBorder)
            if !SymbolLibrary.shared.names.isEmpty {
                Picker("", selection: $category) {
                    Text(L10n.text("Suggested")).tag("")
                    Text(L10n.text("All Symbols")).tag("all")
                    Divider()
                    ForEach(SymbolLibrary.categoryTitles, id: \.key) { Text(L10n.text($0.title)).tag($0.key) }
                }
                .labelsHidden()
                .accessibilityLabel(L10n.text("Category"))
                .fixedSize()
            }
        }
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 11), alignment: .leading, spacing: 6) {
                ForEach(names, id: \.self) { name in
                    Button { selection = name } label: {
                        Image(systemName: name)
                            .font(.system(size: 14))
                            .frame(width: 30, height: 30)
                            .background(RoundedRectangle(cornerRadius: 6).fill(selection == name ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help(name)
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(selection == name ? .isSelected : [])
                }
            }
        }
        .overlay {
            if names.isEmpty { Text(L10n.text("No symbols found")).foregroundStyle(.secondary) }
        }
        // A new list starts at its top.
        .id(category + "\n" + query)
    }
}
