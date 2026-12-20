import SwiftUI

/// Whole pictures in justified rows, edge to edge, nothing cropped. The zoom slider sets the row height.
struct MosaicView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let onActivate: (FileItem) -> Void
    let contextMenuBuilder: (FileItem) -> AnyView
    @State private var clicks = DoubleClickTracker()
    private let shapes = MosaicAspects.shared
    private let spacing: CGFloat = 4

    init(navigationState: NavigationState, onActivate: @escaping (FileItem) -> Void, @ViewBuilder contextMenu: @escaping (FileItem) -> some View) {
        self.navigationState = navigationState
        self.onActivate = onActivate
        self.contextMenuBuilder = { item in AnyView(DeferredMenu { contextMenu(item) }) }
    }

    var body: some View {
        let items = navigationState.filteredAndSortedItems
        let aspects = items.map { MosaicLayout.clamp($0.showsThumbnail ? shapes.aspect(for: $0.url) : 1) }
        GeometryReader { geo in
            let rows = MosaicLayout.rows(aspects: aspects, width: geo.size.width - 2 * spacing,
                                         targetHeight: navigationState.iconSize * 1.5, spacing: spacing)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: spacing) {
                    ForEach(rows, id: \.items) { row in
                        HStack(spacing: spacing) {
                            ForEach(row.items, id: \.self) { index in
                                tile(items[index], size: CGSize(width: aspects[index] * row.height, height: row.height))
                            }
                        }
                    }
                }
                .padding(spacing)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { navigationState.selectedItemIDs.removeAll() }
            }
        }
        .task(id: items.count) { shapes.load(items.filter(\.showsThumbnail).map(\.url)) }
    }

    private func tile(_ item: FileItem, size: CGSize) -> some View {
        let isSelected = navigationState.selectedItemIDs.contains(item.id)
        return FileThumbnailView(item: item, size: max(size.width, size.height))
            .frame(width: size.width, height: size.height)
            .clipped()
            .background(Color.secondary.opacity(0.08))
            .overlay {
                if isSelected {
                    Rectangle().strokeBorder(Color.accentColor, lineWidth: 3)
                    Color.accentColor.opacity(0.12)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if !item.showsThumbnail {
                    Text(item.name)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
            .help(item.name)
            .fileDragSource(item: item, navigationState: navigationState)
            .fileDropDestination { droppedURLs, _ in
                guard item.isNavigableDirectory else { return false }
                return navigationState.acceptDrop(droppedURLs, into: item.url)
            } isTargeted: { targeted in
                guard item.isNavigableDirectory else { return }
                SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
            }
            .opacity(navigationState.isCut(item) ? 0.45 : 1)
            .onTapGesture {
                if clicks.isDoubleClick(on: item.url) { onActivate(item); return }
                navigationState.click(item, command: NSEvent.clickModifiers.contains(.command), shift: NSEvent.clickModifiers.contains(.shift))
            }
            .onRightClickSelect {
                if !navigationState.selectedItemIDs.contains(item.id) { navigationState.selectedItemIDs = [item.id] }
            }
            .onMiddleClick {
                if item.isNavigableDirectory { workspace?.open(item.url, from: navigationState, newTab: true) }
            }
            .contextMenu { contextMenuBuilder(item) }
            .fileHoverPreview(item, isRenaming: false)
            .fileItemAccessibility(item, isSelected: isSelected) { onActivate(item) }
    }
}
