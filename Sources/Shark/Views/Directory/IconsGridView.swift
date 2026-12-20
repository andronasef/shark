import SwiftUI
import AppKit

@Observable
@MainActor
private final class MarqueeState {
    var rect: CGRect? = nil
    var isDragging = false
    var dragStartPoint: CGPoint? = nil
    var initialSelection: Set<URL> = []
    var itemFrames: [URL: CGRect] = [:]
}

private struct MarqueeBoxView: View {
    let marquee: MarqueeState

    var body: some View {
        if let rect = marquee.rect, rect.width > 2 || rect.height > 2 {
            Rectangle()
                .fill(ThemeStore.shared.accent.opacity(0.18))
                .overlay(
                    Rectangle()
                        .stroke(ThemeStore.shared.accent.opacity(0.65), lineWidth: 1)
                )
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .allowsHitTesting(false)
        }
    }
}

/// Reads one item's selection flag, so a selection change redraws only the cells it touches.
struct SelectionReader<Content: View>: View {
    let flag: SelectionFlag
    @ViewBuilder let content: (Bool) -> Content
    var body: some View { content(flag.isSelected) }
}

private struct ScrollFollower: View {
    let navigationState: NavigationState
    let proxy: ScrollViewProxy
    var body: some View {
        Color.clear.onChange(of: navigationState.scrollToURL) { _, targetURL in
            guard let targetURL else { return }
            proxy.scrollTo(targetURL, anchor: nil)
        }
    }
}

public struct IconsGridView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let onActivate: (FileItem) -> Void
    let contextMenuBuilder: (FileItem) -> AnyView

    // Rubberband marquee selection state
    @State private var marqueeState = MarqueeState()

    // Track click timestamp and target for double-click detection
    @State private var clicks = DoubleClickTracker()

    public init(
        navigationState: NavigationState,
        onActivate: @escaping (FileItem) -> Void,
        @ViewBuilder contextMenu: @escaping (FileItem) -> some View
    ) {
        self.navigationState = navigationState
        self.onActivate = onActivate
        self.contextMenuBuilder = { item in AnyView(DeferredMenu { contextMenu(item) }) }
    }

    /// One lazy grid for the whole folder. Grouped folders add a full-width header per group, so SwiftUI
    /// knows every item ID (`scrollTo` can reach any cell) and the marquee geometry can model the rows.
    @ViewBuilder
    private func gridContent(iconSize currentIconSize: CGFloat) -> some View {
        let cellMinWidth = IconGridGeometry.columnMin(iconSize: currentIconSize)
        let columns = [GridItem(.adaptive(minimum: cellMinWidth, maximum: cellMinWidth + 32), spacing: IconGridGeometry.columnSpacing)]
        LazyVGrid(columns: columns, spacing: IconGridGeometry.rowSpacing) {
            if navigationState.itemGroups.isEmpty {
                ForEach(navigationState.filteredAndSortedItems) { item in cell(item, iconSize: currentIconSize) }
            } else {
                ForEach(navigationState.itemGroups) { group in
                    Section {
                        ForEach(group.items) { item in cell(item, iconSize: currentIconSize) }
                    } header: {
                        Text(L10n.text(group.title))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: IconGridGeometry.headerHeight, maxHeight: IconGridGeometry.headerHeight, alignment: .leading)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
        }
        .overlayPreferenceValue(RenameLabelAnchorKey.self, alignment: .topLeading) { anchor in
            renameEditor(at: anchor, iconSize: currentIconSize)
        }
    }

    /// The rename editor, drawn over the whole grid at the renaming cell's label so taller names cover the row below.
    @ViewBuilder
    private func renameEditor(at anchor: Anchor<CGRect>?, iconSize: CGFloat) -> some View {
        if let anchor, let url = navigationState.renamingItemURL,
           let item = navigationState.filteredAndSortedItems.first(where: { $0.url == url }) {
            GeometryReader { proxy in
                let label = proxy[anchor]
                let width = IconGridGeometry.cellWidth(iconSize: iconSize) - 4
                WrappingRenameField(
                    initialName: item.name,
                    width: width,
                    onCommit: { newName in Task { await navigationState.commitRename(url: url, newName: newName) } },
                    onCancel: { navigationState.cancelRenaming() }
                )
                .id(url)
                .offset(x: label.midX - width / 2, y: label.minY)
            }
        }
    }

    @ViewBuilder
    private func cell(_ item: FileItem, iconSize currentIconSize: CGFloat) -> some View {
        SelectionReader(flag: navigationState.selectionFlag(for: item.id)) { isSelected in
            selectableCell(item, iconSize: currentIconSize, isSelected: isSelected)
        }
    }

    @ViewBuilder
    private func selectableCell(_ item: FileItem, iconSize currentIconSize: CGFloat, isSelected: Bool) -> some View {
        IconGridItemView(
            item: item,
            iconSize: currentIconSize,
            isSelected: isSelected,
            isRenaming: navigationState.renamingItemURL == item.url,
            onSubfolderNavigate: { targetURL, inNewTab in
                if inNewTab, let workspace {
                    workspace.open(targetURL, from: navigationState, newTab: true)
                } else {
                    navigationState.navigateTo(targetURL)
                }
            }
        )
        .equatable()
        .id(item.url)
        .background {
            // Frames are only needed during a marquee drag; reporting them on every
            // scroll frame merged a URL-keyed dictionary across all visible cells.
            if marqueeState.isDragging {
                GeometryReader { itemGeo in
                    Color.clear
                        .preference(
                            key: ItemFramePreferenceKey.self,
                            value: [item.url: itemGeo.frame(in: .named("IconGridCoordinateSpace"))]
                        )
                }
            }
        }
        .contentShape(Rectangle())
        .fileDragSource(item: item, navigationState: navigationState)
        .fileDropDestination { droppedURLs, _ in
            guard item.isNavigableDirectory else { return false }
            return navigationState.acceptDrop(droppedURLs, into: item.url)
        } isTargeted: { targeted in
            guard item.isNavigableDirectory else { return }
            SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
        }
        .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
        .onTapGesture {
            handleItemTap(item)
        }
        .onRightClickSelect {
            if !navigationState.selectedItemIDs.contains(item.id) {
                navigationState.selectedItemIDs = [item.id]
            }
        }
        .onMiddleClick {
            if item.isNavigableDirectory {
                workspace?.open(item.url, from: navigationState, newTab: true)
            }
        }
        .contextMenu {
            contextMenuBuilder(item)
        }
        .fileHoverPreview(item, isRenaming: navigationState.renamingItemURL == item.url)
        .fileItemAccessibility(item, isSelected: isSelected, isRenaming: navigationState.renamingItemURL == item.url) {
            onActivate(item)
        }
        .zIndex(navigationState.renamingItemURL == item.url ? 1 : 0)
    }

    public var body: some View {
        GeometryReader { containerGeo in
            ScrollViewReader { scrollProxy in
                ScrollView {
                    gridContent(iconSize: navigationState.iconSize)
                        .padding(IconGridGeometry.gridPadding)
                        // One measured child: a ZStack around the lazy grid sized all items twice per scroll frame.
                        .frame(maxWidth: .infinity, minHeight: containerGeo.size.height, alignment: .topLeading)
                        .background { canvasBackground(containerWidth: containerGeo.size.width) }
                }
                // Finder Rubberband Marquee Drag Selection Rectangle
                .overlay(alignment: .topLeading) { MarqueeBoxView(marquee: marqueeState) }
                .coordinateSpace(name: "IconGridCoordinateSpace")
                .onPreferenceChange(ItemFramePreferenceKey.self) { frames in
                    marqueeState.itemFrames = frames
                }
                .onAppear {
                    updateGridColumnCount(width: containerGeo.size.width)
                }
                .onChange(of: containerGeo.size.width) {
                    updateGridColumnCount(width: containerGeo.size.width)
                }
                .onChange(of: navigationState.iconSize) {
                    updateGridColumnCount(width: containerGeo.size.width)
                }
                // A separate view reads scrollToURL, so a click that sets it doesn't redraw the grid.
                .background { ScrollFollower(navigationState: navigationState, proxy: scrollProxy) }
                .background {
                    GridScrollSynchronizer(
                        isDragging: marqueeState.isDragging,
                        onAutoScrollTick: { currentDocPoint in
                            handleAutoScrollMarquee(currentDocPoint: currentDocPoint, containerWidth: containerGeo.size.width)
                        },
                        onDragEnded: {
                            marqueeState.dragStartPoint = nil
                            marqueeState.rect = nil
                            marqueeState.isDragging = false
                            marqueeState.initialSelection = []
                        }
                    )
                }
            }
        }
        .enableInjection()
    }

    /// Empty background for canvas drag and canvas click.
    private func canvasBackground(containerWidth: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            // One single-click gesture that reads the click count: a separate double-tap gesture made
            // SwiftUI hold every single click for the double-click interval, so deselecting lagged.
            .onTapGesture {
                if NSApp.currentEvent?.clickCount == 2 {
                    if MouseSetting.marginDoubleClickUp.isEnabled { navigationState.goUp() }
                    return
                }
                let isShiftOrCmd = !NSEvent.clickModifiers.isDisjoint(with: [.shift, .command])
                if !isShiftOrCmd {
                    navigationState.selectedItemIDs.removeAll()
                }
                // Ending editing saves the rename, as clicking away does in Finder; removing the editor
                // first would discard what was typed.
                NSApp.keyWindow?.makeFirstResponder(nil)
                navigationState.cancelRenaming()
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("IconGridCoordinateSpace"))
                    .onChanged { value in
                        if marqueeState.dragStartPoint == nil {
                            marqueeState.dragStartPoint = value.startLocation
                            marqueeState.isDragging = true
                            let isShiftOrCmd = !NSEvent.clickModifiers.isDisjoint(with: [.shift, .command])
                            marqueeState.initialSelection = isShiftOrCmd ? navigationState.selectedItemIDs : []
                        }
                        let start = marqueeState.dragStartPoint ?? value.startLocation
                        let current = value.location
                        let rect = CGRect(
                            x: min(start.x, current.x),
                            y: min(start.y, current.y),
                            width: abs(current.x - start.x),
                            height: abs(current.y - start.y)
                        )
                        guard marqueeState.rect != rect else { return }
                        marqueeState.rect = rect
                        updateMarqueeSelection(rect: rect, containerWidth: containerWidth)
                    }
                    .onEnded { _ in
                        marqueeState.dragStartPoint = nil
                        marqueeState.rect = nil
                        marqueeState.isDragging = false
                        marqueeState.initialSelection = []
                    }
            )
    }

    private func updateGridColumnCount(width: CGFloat) {
        let cellMinWidth = IconGridGeometry.columnMin(iconSize: navigationState.iconSize)
        let availableWidth = max(0, width - 2 * IconGridGeometry.gridPadding)
        let spacing = IconGridGeometry.columnSpacing
        let cols = max(1, Int((availableWidth + spacing) / (cellMinWidth + spacing)))
        if navigationState.gridColumnCount != cols { navigationState.gridColumnCount = cols }
    }

    private func handleItemTap(_ item: FileItem) {
        if clicks.isDoubleClick(on: item.url) {
            // Immediate folder / file open on double-click
            onActivate(item)
            return
        }

        navigationState.click(
            item,
            command: NSEvent.clickModifiers.contains(.command),
            shift: NSEvent.clickModifiers.contains(.shift)
        )
    }

    private func handleAutoScrollMarquee(currentDocPoint: CGPoint, containerWidth: CGFloat) {
        guard marqueeState.isDragging, let start = marqueeState.dragStartPoint else { return }
        let rect = CGRect(
            x: min(start.x, currentDocPoint.x),
            y: min(start.y, currentDocPoint.y),
            width: abs(currentDocPoint.x - start.x),
            height: abs(currentDocPoint.y - start.y)
        )
        guard marqueeState.rect != rect else { return }
        marqueeState.rect = rect
        updateMarqueeSelection(rect: rect, containerWidth: containerWidth)
    }

    private func updateMarqueeSelection(rect: CGRect, containerWidth: CGFloat) {
        let items = navigationState.filteredAndSortedItems
        guard !items.isEmpty else { return }

        var activeDragSelection = Set<URL>()

        // 1. Estimated cell frames for items that are not rendered (rendered items use exact frames in step 2)
        for idx in IconGridGeometry.indices(
            intersecting: rect,
            itemCount: items.count,
            columns: max(1, navigationState.gridColumnCount),
            iconSize: navigationState.iconSize,
            containerWidth: containerWidth,
            groups: navigationState.itemGroups.map { $0.items.count }
        ) where marqueeState.itemFrames[items[idx].url] == nil {
            activeDragSelection.insert(items[idx].id)
        }

        // 2. Exact frame matching for currently rendered items
        for (url, frame) in marqueeState.itemFrames {
            if rect.intersects(frame) {
                activeDragSelection.insert(url)
            }
        }

        var resultSelection = marqueeState.initialSelection
        for url in activeDragSelection {
            resultSelection.insert(url)
        }

        // Deselect items that were added in this drag session but left the marquee box
        let previouslyAdded = navigationState.selectedItemIDs.subtracting(marqueeState.initialSelection)
        let deselected = previouslyAdded.subtracting(activeDragSelection)
        resultSelection.subtract(deselected)

        if resultSelection != navigationState.selectedItemIDs {
            navigationState.selectedItemIDs = resultSelection
        }
    }
}

private struct RenameLabelAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct ItemFramePreferenceKey: PreferenceKey {
    static let defaultValue: [URL: CGRect] = [:]
    static func reduce(value: inout [URL: CGRect], nextValue: () -> [URL: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct IconGridItemView: View {
    let item: FileItem
    let iconSize: CGFloat
    let isSelected: Bool
    let isRenaming: Bool
    let onSubfolderNavigate: (URL, Bool) -> Void

    @State private var thumbnail: NSImage? = nil
    @Environment(\.displayScale) private var displayScale
    @State private var isHovering = false

    private var requestSize: CGFloat { ThumbnailService.requestDimension(iconSize) }
    private var isScrolling: Bool { ScrollActivity.shared.isScrolling }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let thumb = thumbnail, item.showsThumbnail {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                        .cornerRadius(4)
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                } else {
                    FileItemIconView(item: item, size: iconSize)
                        .frame(width: iconSize, height: iconSize)
                }
            }
            .frame(width: iconSize, height: iconSize)
            .cloudBadge(item, size: iconSize)

            // The editor floats over the label slot so the cell keeps its normal height.
            Text(item.name)
                .font(.system(size: 11, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? AnyShapeStyle(ThemeStore.shared.selectedText) : AnyShapeStyle(.primary))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isSelected ? ThemeStore.shared.selection : Color.clear)
                )
                .opacity(isRenaming ? 0 : 1)
                .overlay(alignment: .bottom) { TagDots(tags: item.tags).offset(y: 8) }
                // The grid draws the editor (see `renameEditor`): a lazy grid ignores zIndex, so an editor
                // inside the cell went under the next row's icons.
                .anchorPreference(key: RenameLabelAnchorKey.self, value: .bounds) { isRenaming ? $0 : nil }
        }
        .frame(width: IconGridGeometry.cellWidth(iconSize: iconSize))
        .contentShape(Rectangle())
        .overlay(alignment: .topTrailing) {
            SubfolderTip(item: item, isHovering: isHovering, size: 26, onNavigate: onSubfolderNavigate)
                .padding(2)
        }
        // After the overlay, so the arrow is inside the hovered view. Before it, the arrow was a
        // sibling on top: reaching it ended the cell's hover, hid the arrow, restarted the hover,
        // and the arrow flickered.
        .onHover { isHovering = $0 }
        .task(id: item.thumbnailTaskID(requestSize: requestSize, scale: displayScale, isScrolling: isScrolling)) {
            if item.showsThumbnail {
                // A loaded preview stays; new cells keep their icon until scrolling stops.
                guard !isScrolling else { return }
                let image = await ThumbnailService.shared.thumbnail(for: item.url, size: CGSize(width: requestSize, height: requestSize), scale: displayScale)
                guard !Task.isCancelled else { return }
                thumbnail = image
            } else {
                thumbnail = nil
            }
        }
    }
}

extension IconGridItemView: @preconcurrency Equatable {
    // The whole item: tags live in an xattr and iCloud state changes without touching size or mtime,
    // so comparing only those left stale tag dots and cloud badges on screen.
    static func == (lhs: IconGridItemView, rhs: IconGridItemView) -> Bool {
        lhs.item == rhs.item &&
        lhs.iconSize == rhs.iconSize &&
        lhs.isSelected == rhs.isSelected &&
        lhs.isRenaming == rhs.isRenaming
    }
}

private struct GridScrollSynchronizer: NSViewRepresentable {
    let isDragging: Bool
    let onAutoScrollTick: (CGPoint) -> Void
    let onDragEnded: () -> Void

    func makeNSView(context: Context) -> GridScrollNSView {
        GridScrollNSView()
    }

    func updateNSView(_ nsView: GridScrollNSView, context: Context) {
        nsView.isDragging = isDragging
        nsView.onAutoScrollTick = onAutoScrollTick
        nsView.onDragEnded = onDragEnded

        if isDragging {
            nsView.startAutoScrollIfNeeded()
        } else {
            nsView.stopAutoScroll()
        }
    }

    static func dismantleNSView(_ nsView: GridScrollNSView, coordinator: ()) {
        nsView.stopAutoScroll()
    }
}

/// Scrolls the grid while a marquee drag is held near its top or bottom edge. Scrolling to a selected
/// item is `ScrollViewReader.scrollTo`, which can reach every cell of the single lazy grid.
private final class GridScrollNSView: NSView {
    var isDragging: Bool = false
    var onAutoScrollTick: ((CGPoint) -> Void)?
    var onDragEnded: (() -> Void)?

    private var autoScrollTimer: Timer?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func startAutoScrollIfNeeded() {
        guard autoScrollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.handleAutoScrollTick()
        }
        RunLoop.main.add(timer, forMode: .common)
        autoScrollTimer = timer
    }

    func stopAutoScroll() {
        autoScrollTimer?.invalidate()
        autoScrollTimer = nil
    }

    private func handleAutoScrollTick() {
        guard isDragging else {
            stopAutoScroll()
            return
        }

        if NSEvent.pressedMouseButtons == 0 {
            stopAutoScroll()
            DispatchQueue.main.async { [weak self] in
                self?.onDragEnded?()
            }
            return
        }

        guard let scrollView = self.findScrollView,
              let window = scrollView.window,
              let clipView = scrollView.contentView as? NSClipView,
              let docView = scrollView.documentView else { return }

        let mouseLocationInWindow = window.mouseLocationOutsideOfEventStream
        let scrollFrameInWindow = scrollView.convert(scrollView.bounds, to: nil)

        // Margin: 50pt from bottom/top edge of scroll view in window space
        let bottomThreshold = scrollFrameInWindow.minY + 50
        let topThreshold = scrollFrameInWindow.maxY - 50

        var scrollDelta: CGFloat = 0

        if mouseLocationInWindow.y < bottomThreshold {
            // Mouse is near bottom edge or below scroll view -> scroll DOWN
            let distance = max(0, bottomThreshold - mouseLocationInWindow.y)
            scrollDelta = min(36.0, max(5.0, distance * 0.5))
        } else if mouseLocationInWindow.y > topThreshold {
            // Mouse is near top edge or above scroll view -> scroll UP
            let distance = max(0, mouseLocationInWindow.y - topThreshold)
            scrollDelta = -min(36.0, max(5.0, distance * 0.5))
        }

        // Pointer moves already reach the marquee as drag events; the tick only matters when it scrolls.
        let maxScroll = max(0, docView.frame.height - clipView.bounds.height)
        var origin = clipView.bounds.origin
        let newY = min(maxScroll, max(0, origin.y + scrollDelta))
        guard scrollDelta != 0, newY != origin.y else { return }
        origin.y = newY
        clipView.scroll(to: origin)
        scrollView.reflectScrolledClipView(clipView)

        let mouseInDoc = docView.convert(mouseLocationInWindow, from: nil)
        DispatchQueue.main.async { [weak self] in
            self?.onAutoScrollTick?(CGPoint(x: mouseInDoc.x, y: mouseInDoc.y))
        }
    }
}

private extension NSView {
    var findScrollView: NSScrollView? {
        if let sv = self.enclosingScrollView { return sv }
        var view: NSView? = self
        while let current = view {
            if let sv = current as? NSScrollView { return sv }
            if let sv = current.enclosingScrollView { return sv }
            view = current.superview
        }
        return nil
    }
}
