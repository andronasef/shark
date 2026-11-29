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

/// One item per color, the current one checked.
struct TagColorItems: View {
    let tag: FileTag

    var body: some View {
        ForEach(TagColor.all, id: \.index) { color in
            Button { Task { await TagActions.recolor(tag, to: color.index) } } label: {
                Label(L10n.text(color.name), systemImage: color.index == tag.color ? "checkmark.circle.fill" : "circle.fill")
                    .foregroundStyle(FileTag(name: "", color: color.index).swiftUIColor)
            }
        }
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
            Text(L10n.text("Renaming, recoloring or deleting a tag also changes it on every file that has it. Edit › Undo reverses it."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
