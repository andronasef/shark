import SwiftUI

/// Rename, color and delete for one tag: the sidebar row's context menu and the Settings row's menu.
struct TagEditMenu: View {
    let tag: FileTag

    var body: some View {
        Button(L10n.text("Rename…"), systemImage: "pencil") { Task { await TagActions.rename(tag) } }
        Menu(L10n.text("Color"), systemImage: "paintpalette") { TagColorItems(tag: tag) }
        Divider()
        Button(L10n.text("Delete Tag…"), systemImage: "trash", role: .destructive) { Task { await TagActions.delete(tag) } }
    }
}

/// One item per color, the current one checked, then Custom…. Menus draw symbols in one tint, so
/// the swatches are drawn images.
struct TagColorItems: View {
    let tag: FileTag

    var body: some View {
        let custom = TagLibrary.shared.customColor(for: tag.name)
        ForEach(TagColor.all, id: \.index) { color in
            Toggle(isOn: Binding(get: { custom == nil && color.index == tag.color },
                                 set: { _ in Task { await TagActions.recolor(tag, to: color.index) } })) {
                Label { Text(L10n.text(color.name)) } icon: {
                    Image(nsImage: Self.swatch(FileTag(name: "", color: color.index).standardColor))
                }
            }
        }
        Divider()
        Toggle(isOn: Binding(get: { custom != nil }, set: { _ in TagColorPanel.show(for: tag) })) {
            Label { Text(L10n.text("Custom…")) } icon: { Image(nsImage: Self.swatch(custom ?? .clear)) }
        }
    }

    static func swatch(_ color: Color) -> NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            NSColor(color).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            NSColor.tertiaryLabelColor.setStroke()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// Settings › Tags: every tag Shark knows, in sidebar order. Drag to reorder.
struct TagsSettingsTab: View {
    @State private var library = TagLibrary.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            List {
                ForEach(library.tags, id: \.name) { tag in
                    HStack(spacing: 10) {
                        Menu { TagColorItems(tag: tag) } label: {
                            Circle().fill(tag.swiftUIColor).frame(width: 12, height: 12)
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help(L10n.text("Color"))
                        .accessibilityLabel(L10n.format("Color of %@", tag.displayName))
                        Text(tag.displayName)
                        Spacer()
                        Menu { TagEditMenu(tag: tag) } label: { Image(systemName: "ellipsis.circle") }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(L10n.format("Edit %@", tag.displayName))
                    }
                    .padding(.vertical, 2)
                    .contextMenu { TagEditMenu(tag: tag) }
                }
                .onMove { library.move(from: $0, to: $1) }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))

            HStack {
                Button(L10n.text("New Tag…"), systemImage: "plus") { TagActions.newTag() }
                Spacer()
            }
            Text(L10n.text("Renaming, recoloring or deleting a tag also changes it on every file that has it. Edit › Undo reverses it.")
                 + " " + L10n.text("Custom colors show in Shark only; Finder keeps the tag's standard color."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
