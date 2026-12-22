import SwiftUI
import AppKit

public struct DetailsTableView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let onActivate: (FileItem) -> Void
    @State private var arrowClicks = ArrowClicks()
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
                        treeDisclosure(item)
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
                .fileDropDestination { droppedURLs, _ in
                    guard item.isNavigableDirectory else { return false }
                    return navigationState.acceptDrop(droppedURLs, into: item.url)
                } isTargeted: { targeted in
                    guard item.isNavigableDirectory else { return }
                    SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
                }
                .onTapGesture {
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
            // Without an ID its width alone isn't kept, so it would shrink each time the table is rebuilt.
            .customizationID("name")
            .disabledCustomizationBehavior([.visibility, .reorder])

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
                .foregroundStyle(.secondary)
                .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 80, ideal: 100)
            .customizationID("size")

            TableColumn("Date Modified", value: \.dateModified) { item in
                Text(item.formattedDateModified)
                    .foregroundStyle(.secondary)
                    .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 130, ideal: 160)
            .customizationID("dateModified")

            TableColumn("Kind", value: \.kindDescription) { item in
                Text(item.kindDescription)
                    .foregroundStyle(.secondary)
                    .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
            }
            .width(min: 120, ideal: 150)
            .customizationID("kind")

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
        .onTableDoubleClick(margin: { navigationState.goUp() }, row: openRow)
        .scrollContentBackground(ThemeStore.shared.theme == nil ? .automatic : .hidden)
        // The table draws its own stripes even with its background hidden.
        .alternatingRowBackgrounds(ThemeStore.shared.theme == nil ? .automatic : .disabled)
        .background {
            if let theme = ThemeStore.shared.theme { ThemedTableStripes(color: NSColor(theme.alternatingRowColor)) }
        }
        .overlay(TableScrollSynchronizer(index: navigationState.scrollToURL.flatMap(navigationState.visibleIndex(of:)), groups: navigationState.itemGroups))
    }

    /// A double click on a table row opens its item. Quick clicks on a folder's arrow keep toggling it,
    /// and a double click in a rename box selects a word.
    private func openRow(_ row: Int) -> Bool {
        guard navigationState.renamingItemURL == nil,
              ProcessInfo.processInfo.systemUptime - arrowClicks.last > NSEvent.doubleClickInterval,
              let index = ItemGroup.itemIndex(atTableRow: row, groups: navigationState.itemGroups),
              navigationState.filteredAndSortedItems.indices.contains(index) else { return false }
        onActivate(navigationState.filteredAndSortedItems[index])
        return true
    }

    /// Indent by depth, then a chevron that opens the folder in place (a spacer for files).
    private func treeDisclosure(_ item: FileItem) -> some View {
        let open = navigationState.expandedFolders.contains(item.url)
        return HStack(spacing: 0) {
            Spacer().frame(width: CGFloat(navigationState.treeDepths[item.url] ?? 0) * 16)
            // Search, tag and Recents results are a flat list: nothing opens in place there.
            if item.isNavigableDirectory, !navigationState.isShowingSearchResults {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: 14, height: 18)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        arrowClicks.last = DoubleClickTracker.eventTime
                        Task { await navigationState.toggleExpanded(item) }
                    }
                    .accessibilityLabel(open ? L10n.text("Collapse") : L10n.text("Expand"))
                    .accessibilityAddTraits(.isButton)
            } else {
                Spacer().frame(width: 14)
            }
        }
        .padding(.trailing, -4)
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

/// When a folder's arrow was last clicked. A class, so noting it doesn't redraw the table.
private final class ArrowClicks {
    var last: TimeInterval = 0
}

/// Each group adds one header row above its items in the table.
extension ItemGroup {
    static func tableRow(ofItem index: Int, groups: [ItemGroup]) -> Int {
        var remaining = index
        for (headers, group) in groups.enumerated() {
            if remaining < group.items.count { return index + headers + 1 }
            remaining -= group.items.count
        }
        return index + groups.count
    }

    /// Nil for a group's header row.
    static func itemIndex(atTableRow row: Int, groups: [ItemGroup]) -> Int? {
        var remaining = row
        for (headers, group) in groups.enumerated() {
            if remaining == 0 { return nil }
            if remaining <= group.items.count { return row - headers - 1 }
            remaining -= group.items.count + 1
        }
        return groups.isEmpty ? row : nil
    }
}

private struct TableScrollSynchronizer: NSViewRepresentable {
    let index: Int?
    let groups: [ItemGroup]

    func makeNSView(context: Context) -> TableScrollNSView {
        TableScrollNSView()
    }

    func updateNSView(_ nsView: TableScrollNSView, context: Context) {
        guard let index else { return }
        nsView.scrollToRow(ItemGroup.tableRow(ofItem: index, groups: groups))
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
}

extension NSView {
    /// SwiftUI hosts a table's overlay or background beside it, not inside it, so search the nearest ancestor that contains one.
    func adjacentTableView() -> NSTableView? {
        var ancestor = superview
        while let current = ancestor {
            if let table = current.firstDescendant(ofType: NSTableView.self) { return table }
            ancestor = current.superview
        }
        return nil
    }

    fileprivate func firstDescendant<T: NSView>(ofType type: T.Type) -> T? {
        for sub in subviews {
            if let match = sub as? T ?? sub.firstDescendant(ofType: type) { return match }
        }
        return nil
    }
}
