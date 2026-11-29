import SwiftUI
import AppKit

public struct DetailsTableView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let onActivate: (FileItem) -> Void
    @State private var lastClickedURL: URL? = nil
    @State private var lastClickTime: TimeInterval = 0
    let contextMenuBuilder: (FileItem) -> AnyView

    public init(
        navigationState: NavigationState,
        onActivate: @escaping (FileItem) -> Void,
        @ViewBuilder contextMenu: @escaping (FileItem) -> some View
    ) {
        self.navigationState = navigationState
        self.onActivate = onActivate
        self.contextMenuBuilder = { item in AnyView(DeferredMenu { contextMenu(item) }) }
    }

    @SceneStorage("detailsColumns") private var columnCustomization = TableColumnCustomization<FileItem>()

    public var body: some View {
        Table(
            of: FileItem.self,
            selection: $navigationState.selectedItemIDs,
            sortOrder: Binding(
                get: { [keyPathComparator] },
                set: { newOrder in
                    handleSortChange(newOrder)
                }
            ),
            columnCustomization: $columnCustomization
        ) {
            TableColumn("Name", value: \.name) { item in
                HoverReveal { hovering in
                    HStack(spacing: 8) {
                        FileItemIconView(item: item, size: 18)
                            .frame(width: 18, height: 18)
                            .cloudBadge(item, size: 18)

                        if navigationState.renamingItemURL == item.url {
                            InlineRenameField(
                                initialName: item.name,
                                onCommit: { newName in
                                    Task { await navigationState.commitRename(url: item.url, newName: newName) }
                                },
                                onCancel: {
                                    navigationState.cancelRenaming()
                                }
                            )
                            .frame(height: 20)
                        } else {
                            Text(item.name)
                                .lineLimit(1)
                            // The Tags column shows the same dots; drawing both repeats them in one row.
                            if columnCustomization[visibility: "tags"] != .visible {
                                TagDots(tags: item.tags)
                            }
                        }

                        SubfolderTip(item: item, isHovering: hovering, size: 20) { targetURL, inNewTab in
                            if inNewTab, let workspace {
                                workspace.open(targetURL, from: navigationState, newTab: true)
                            } else {
                                navigationState.navigateTo(targetURL)
                            }
                        }
                    }
                }
                .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
                .contentShape(Rectangle())
                .fileDragSource(item: item, navigationState: navigationState)
                .dropDestination(for: URL.self) { droppedURLs, _ in
                    guard item.isNavigableDirectory else { return false }
                    let modifiers = NSEvent.modifierFlags
                    Task { await navigationState.drop(droppedURLs, into: item.url, modifiers: modifiers) }
                    return true
                } isTargeted: { targeted in
                    guard item.isNavigableDirectory else { return }
                    SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
                }
                .onTapGesture {
                    let now = Date().timeIntervalSince1970
                    if lastClickedURL == item.url && (now - lastClickTime < 0.4) {
                        lastClickedURL = nil
                        lastClickTime = 0
                        onActivate(item)
                        return
                    }
                    lastClickedURL = item.url
                    lastClickTime = now
                    navigationState.click(
                        item,
                        command: NSEvent.clickModifiers.contains(.command),
                        shift: NSEvent.clickModifiers.contains(.shift)
                    )
                }
                .onMiddleClick {
                    if item.isNavigableDirectory {
                        workspace?.open(item.url, from: navigationState, newTab: true)
                    }
                }
                .fileHoverPreview(item, isRenaming: navigationState.renamingItemURL == item.url)
            }
            .width(min: 200, ideal: 320)

            TableColumn("Size", value: \.fileSize) { item in
                Group {
                    if item.isDirectory {
                        if let size = FolderSizeCalculator.shared.size(for: item.url) {
                            Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        } else if FolderSizeCalculator.shared.isCalculating(url: item.url) {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Text("--")
                        }
                    } else {
                        Text(item.formattedSize)
                    }
                }
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.secondary)
                .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 80, ideal: 100)

            TableColumn("Date Modified", value: \.dateModified) { item in
                Text(item.formattedDateModified)
                    .foregroundColor(.secondary)
                    .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 130, ideal: 160)

            TableColumn("Kind", value: \.kindDescription) { item in
                Text(item.kindDescription)
                    .foregroundColor(.secondary)
                    .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 120, ideal: 150)

            TableColumn(L10n.text("Tags"), value: \.tagsSortKey) { item in
                TagDots(tags: item.tags)
            }
            .width(min: 60, ideal: 90)
            .customizationID("tags")
            .defaultVisibility(.hidden)
        } rows: {
            if navigationState.itemGroups.isEmpty {
                ForEach(navigationState.filteredAndSortedItems) { item in
                    TableRow(item).contextMenu { contextMenuBuilder(item) }
                }
            } else {
                ForEach(navigationState.itemGroups) { group in
                    Section(L10n.text(group.title)) {
                        ForEach(group.items) { item in
                            TableRow(item).contextMenu { contextMenuBuilder(item) }
                        }
                    }
                }
            }
        }
        .onTableMarginDoubleClick { navigationState.goUp() }
        .overlay(TableScrollSynchronizer(targetURL: navigationState.scrollToURL, items: navigationState.filteredAndSortedItems, groups: navigationState.itemGroups))
    }

    private var keyPathComparator: KeyPathComparator<FileItem> {
        let order: SortOrder = navigationState.sortAscending ? .forward : .reverse
        switch navigationState.sortField {
        case .name:
            return KeyPathComparator(\FileItem.name, order: order)
        case .size:
            return KeyPathComparator(\FileItem.fileSize, order: order)
        case .dateModified:
            return KeyPathComparator(\FileItem.dateModified, order: order)
        case .kind:
            return KeyPathComparator(\FileItem.kindDescription, order: order)
        case .permissions:
            return KeyPathComparator(\FileItem.posixPermissions, order: order)
        case .tags:
            return KeyPathComparator(\FileItem.tagsSortKey, order: order)
        }
    }

    private func handleSortChange(_ newOrder: [KeyPathComparator<FileItem>]) {
        guard let primary = newOrder.first else { return }
        var field = navigationState.sortField

        if primary.keyPath == \FileItem.name {
            field = .name
        } else if primary.keyPath == \FileItem.fileSize {
            field = .size
        } else if primary.keyPath == \FileItem.dateModified {
            field = .dateModified
        } else if primary.keyPath == \FileItem.kindDescription {
            field = .kind
        } else if primary.keyPath == \FileItem.tagsSortKey {
            field = .tags
        } else if primary.keyPath == \FileItem.posixPermissions {
            field = .permissions
        }
        navigationState.setSort(field: field, ascending: primary.order == .forward)
    }
}

private struct TableScrollSynchronizer: NSViewRepresentable {
    let targetURL: URL?
    let items: [FileItem]
    let groups: [ItemGroup]

    func makeNSView(context: Context) -> TableScrollNSView {
        TableScrollNSView()
    }

    func updateNSView(_ nsView: TableScrollNSView, context: Context) {
        guard let targetURL,
              let index = items.firstIndex(where: { $0.url == targetURL }) else { return }
        // Each group adds one header row above its items in the table.
        var row = index
        if !groups.isEmpty {
            var remaining = index
            row = 0
            for group in groups {
                row += 1
                if remaining < group.items.count { row += remaining; break }
                remaining -= group.items.count
                row += group.items.count
            }
        }
        nsView.scrollToRow(row)
    }
}

private final class TableScrollNSView: NSView {
    /// The last row scrolled to, so a redraw does not fight the user scrolling away.
    private var lastScrolledRow: Int?

    func scrollToRow(_ row: Int) {
        guard row != lastScrolledRow else { return }
        lastScrolledRow = row
        DispatchQueue.main.async { [weak self] in
            guard let table = self?.adjacentTableView(),
                  row >= 0, row < table.numberOfRows else { return }
            table.scrollRowToVisible(row)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// SwiftUI hosts this overlay beside the table, not inside it, so search the nearest ancestor that contains one.
    private func adjacentTableView() -> NSTableView? {
        var ancestor = superview
        while let current = ancestor {
            if let table = current.firstDescendant(ofType: NSTableView.self) { return table }
            ancestor = current.superview
        }
        return nil
    }
}

private extension NSView {
    func firstDescendant<T: NSView>(ofType type: T.Type) -> T? {
        for sub in subviews {
            if let match = sub as? T ?? sub.firstDescendant(ofType: type) { return match }
        }
        return nil
    }
}
