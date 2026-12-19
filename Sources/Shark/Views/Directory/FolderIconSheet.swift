import AppKit
import SwiftUI

/// The folders a Customize Icon… sheet acts on.
struct FolderIconTargets: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// Picks a color and a symbol or emoji for one or more folders, writes the icon the way Finder's
/// Get Info does (so Finder shows it too), or removes it.
struct FolderIconSheet: View {
    let targets: FolderIconTargets
    let onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss

    private enum BadgeKind: Hashable { case none, symbol, emoji }

    @State private var color: FolderIconService.FolderColor = .blue
    @State private var kind: BadgeKind = .symbol
    @State private var symbol = "star.fill"
    @State private var emoji = "🚀"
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
        }
    }

    private var hasCustomIcon: Bool { targets.urls.contains { FileSystemService.customIconDate($0) != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                if let preview = FolderIconService.shared.composedIcon(color: color, badge: badge) {
                    Image(nsImage: preview).resizable().frame(width: 96, height: 96)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("Customize Folder Icon")).font(.headline)
                    Text(targets.urls.count == 1
                         ? FileManager.default.displayName(atPath: targets.urls[0].path)
                         : L10n.format("%d items", targets.urls.count))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            Text(L10n.text("Color")).font(.subheadline.weight(.semibold))
            HStack(spacing: 6) {
                ForEach(FolderIconService.FolderColor.allCases) { option in
                    Button { color = option } label: {
                        Group {
                            if let swatch = FolderIconService.shared.folderIcon(color: option) {
                                Image(nsImage: swatch).resizable()
                            } else {
                                Image(systemName: "folder.fill")
                            }
                        }
                        .frame(width: 28, height: 28)
                        .padding(3)
                        .background(RoundedRectangle(cornerRadius: 6).fill(color == option ? Color.accentColor.opacity(0.25) : .clear))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text(option.displayName))
                    .accessibilityLabel(L10n.text(option.displayName))
                }
            }

            Picker("", selection: $kind) {
                Text(L10n.text("Symbol")).tag(BadgeKind.symbol)
                Text(L10n.text("Emoji")).tag(BadgeKind.emoji)
                Text(L10n.text("None")).tag(BadgeKind.none)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch kind {
            case .symbol:
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 12), spacing: 6) {
                    ForEach(Self.symbols, id: \.self) { name in
                        Button { symbol = name } label: {
                            Image(systemName: name)
                                .font(.system(size: 14))
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 6).fill(symbol == name ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name)
                    }
                }
            case .emoji:
                HStack {
                    TextField(L10n.text("Emoji"), text: $emoji)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Button(L10n.text("Emoji & Symbols")) { NSApp.orderFrontCharacterPalette(nil) }
                }
            case .none:
                EmptyView()
            }

            if !failed.isEmpty {
                Text(L10n.format("Could not change the icon of %@.", L10n.literal(failed.map(\.lastPathComponent).joined(separator: ", "))))
                    .font(.caption).foregroundStyle(.red)
            }

            HStack {
                if hasCustomIcon {
                    Button(L10n.text("Reset to Default")) { apply(nil) }
                }
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Apply")) { apply(FolderIconService.shared.composedIcon(color: color, badge: badge)) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func apply(_ icon: NSImage?) {
        failed = FolderIconService.shared.setCustomIcon(icon, on: targets.urls)
        onChanged()
        if failed.isEmpty { dismiss() }
    }
}
