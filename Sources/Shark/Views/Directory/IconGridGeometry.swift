import CoreGraphics

/// Cell sizes and estimated cell frames for the icon grid, used to marquee-select cells that are not rendered yet.
///
/// `IconsGridView` takes its sizes from here, so the layout and the estimate cannot drift apart. Row
/// height assumes names that wrap to two lines, so an unrendered row of one-line names can sit up to 14pt
/// per row off. Rendered rows are decided by their exact frames, so this only affects rows that are not
/// on screen.
///
/// A grouped grid is one lazy grid with a full-width header per group, so every group starts on a new row
/// and its last row can be partly empty. `groups` is the item count of each group, in display order;
/// empty means one flat grid.
enum IconGridGeometry {
    static let gridPadding: CGFloat = 20
    static let columnSpacing: CGFloat = 20
    static let rowSpacing: CGFloat = 24
    /// Height of a group header. The grid leaves `rowSpacing` below it.
    static let headerHeight: CGFloat = 18

    /// Narrowest grid column.
    static func columnMin(iconSize: CGFloat) -> CGFloat { max(iconSize + 28, 96) }
    /// A cell is centered in its column, so it may be a little wider than the column minimum.
    static func cellWidth(iconSize: CGFloat) -> CGFloat { max(iconSize + 28, 104) }
    static func cellHeight(iconSize: CGFloat) -> CGFloat { iconSize + 38 }

    /// One run of cells: the items from `start`, and the y of its first row.
    private struct Section { let start: Int; let count: Int; let top: CGFloat }

    private static func sections(itemCount: Int, columns: Int, iconSize: CGFloat, groups: [Int]) -> [Section] {
        guard !groups.isEmpty else { return [Section(start: 0, count: itemCount, top: gridPadding)] }
        let rowStride = cellHeight(iconSize: iconSize) + rowSpacing
        var result: [Section] = []
        var start = 0
        var y = gridPadding
        for count in groups {
            y += headerHeight + rowSpacing
            result.append(Section(start: start, count: count, top: y))
            y += CGFloat((count + columns - 1) / columns) * rowStride
            start += count
        }
        return result
    }

    /// Column layout shared by every cell of one grid width.
    private struct Columns {
        let count: Int
        let width: CGFloat
        let leading: CGFloat

        init(columns: Int, iconSize: CGFloat, containerWidth: CGFloat) {
            count = max(1, columns)
            let cols = CGFloat(count)
            let cellMin = IconGridGeometry.columnMin(iconSize: iconSize)
            let avail = max(0, containerWidth - 2 * gridPadding)
            let share = (avail - (cols - 1) * columnSpacing) / cols
            width = max(cellMin, min(cellMin + 32, share))
            let block = cols * width + (cols - 1) * columnSpacing
            leading = gridPadding + max(0, (avail - block) / 2)
        }

        func frame(local: Int, top: CGFloat, iconSize: CGFloat) -> CGRect {
            let itemWidth = IconGridGeometry.cellWidth(iconSize: iconSize)
            let itemHeight = IconGridGeometry.cellHeight(iconSize: iconSize)
            return CGRect(
                x: leading + CGFloat(local % count) * (width + columnSpacing) + (width - itemWidth) / 2,
                y: top + CGFloat(local / count) * (itemHeight + rowSpacing),
                width: itemWidth,
                height: itemHeight)
        }
    }

    static func frame(
        ofIndex index: Int, columns: Int, iconSize: CGFloat, containerWidth: CGFloat, groups: [Int] = []
    ) -> CGRect {
        let layout = Columns(columns: columns, iconSize: iconSize, containerWidth: containerWidth)
        let section = sections(itemCount: index + 1, columns: layout.count, iconSize: iconSize, groups: groups)
            .last { $0.start <= index } ?? Section(start: 0, count: index + 1, top: gridPadding)
        return layout.frame(local: index - section.start, top: section.top, iconSize: iconSize)
    }

    /// Indices of the cells whose frames intersect `rect`, ascending.
    static func indices(
        intersecting rect: CGRect, itemCount: Int, columns: Int, iconSize: CGFloat, containerWidth: CGFloat,
        groups: [Int] = []
    ) -> [Int] {
        guard itemCount > 0, columns > 0 else { return [] }
        let layout = Columns(columns: columns, iconSize: iconSize, containerWidth: containerWidth)
        let stride = cellHeight(iconSize: iconSize) + rowSpacing
        var result: [Int] = []
        for section in sections(itemCount: itemCount, columns: columns, iconSize: iconSize, groups: groups)
        where section.count > 0 {
            let lastRow = CGFloat((section.count - 1) / columns)
            // Clamp in CGFloat first: a huge or negative rect must not trap on Int conversion.
            let first = min(max(((rect.minY - section.top) / stride).rounded(.down), 0), lastRow)
            let last = min(max(((rect.maxY - section.top) / stride).rounded(.down), 0), lastRow)
            guard first <= last else { continue }
            for row in Int(first)...Int(last) {
                for col in 0..<columns {
                    let local = row * columns + col
                    guard local < section.count else { break }
                    if rect.intersects(layout.frame(local: local, top: section.top, iconSize: iconSize)) {
                        result.append(section.start + local)
                    }
                }
            }
        }
        return result
    }
}
