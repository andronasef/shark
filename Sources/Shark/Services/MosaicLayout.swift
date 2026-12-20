import CoreGraphics
import Foundation
import ImageIO
import Observation

/// Justified rows: items keep their shape and each full row is scaled to fill the width exactly.
enum MosaicLayout {
    struct Row: Equatable {
        let items: Range<Int>
        let height: CGFloat
    }

    /// Rows for items with these aspect ratios (width / height), near `targetHeight` tall. The last row keeps the target height.
    static func rows(aspects: [CGFloat], width: CGFloat, targetHeight: CGFloat, spacing: CGFloat) -> [Row] {
        guard width > 0, targetHeight > 0 else { return [] }
        var rows: [Row] = []
        var start = 0
        var sum: CGFloat = 0
        for index in aspects.indices {
            sum += clamp(aspects[index])
            let gaps = spacing * CGFloat(index - start)
            if sum * targetHeight + gaps >= width {
                rows.append(Row(items: start..<index + 1, height: (width - gaps) / sum))
                start = index + 1
                sum = 0
            }
        }
        if start < aspects.count { rows.append(Row(items: start..<aspects.count, height: targetHeight)) }
        return rows
    }

    /// Very wide panoramas or tall strips would take a row alone or shrink to a sliver, so the shape is capped.
    /// Up or Down from item `index`: the item in the row above or below at about the same place across.
    /// Stays put at the first or last row.
    static func verticalTarget(from index: Int, down: Bool, rows: [Range<Int>]) -> Int {
        guard let row = rows.firstIndex(where: { $0.contains(index) }) else { return index }
        let next = down ? row + 1 : row - 1
        guard rows.indices.contains(next) else { return index }
        let across = (CGFloat(index - rows[row].lowerBound) + 0.5) / CGFloat(rows[row].count)
        let target = rows[next]
        // The item under that spot, the earlier one when it falls on a boundary.
        let slot = Int((across * CGFloat(target.count)).rounded(.up)) - 1
        return target.lowerBound + min(target.count - 1, max(0, slot))
    }

    static func clamp(_ aspect: CGFloat) -> CGFloat {
        aspect.isFinite && aspect > 0 ? min(max(aspect, 0.25), 4) : 1
    }
}

/// Image shapes read from file headers (no decoding). A changed file is read again; anything not read is square.
@Observable
@MainActor
final class MosaicAspects {
    static let shared = MosaicAspects()
    private(set) var aspects: [URL: CGFloat] = [:]
    /// The modification date each shape was read at, including files that had none to read.
    @ObservationIgnored private var readAt: [URL: Date] = [:]
    @ObservationIgnored private let capacity = 20_000

    func aspect(for url: URL) -> CGFloat { aspects[url] ?? 1 }

    /// Reads the shapes not known yet for these modification dates, in chunks so pictures take shape as it
    /// goes. Stops when the calling task is cancelled (the folder or view changed).
    func load(_ files: [(url: URL, modified: Date)]) async {
        let missing = files.filter { $0.url.isFileURL && readAt[$0.url] != $0.modified }
        guard !missing.isEmpty else { return }
        // ponytail: forgets everything past the cap rather than tracking use; a session rarely gets near it.
        if readAt.count + missing.count > capacity { aspects.removeAll(); readAt.removeAll() }
        for start in stride(from: 0, to: missing.count, by: 200) {
            guard !Task.isCancelled else { return }
            let chunk = Array(missing[start..<min(start + 200, missing.count)])
            let found = await Self.read(chunk.map(\.url))
            for file in chunk {
                readAt[file.url] = file.modified
                aspects[file.url] = found[file.url]
            }
        }
    }

    @concurrent private static func read(_ urls: [URL]) async -> [URL: CGFloat] {
        var found: [URL: CGFloat] = [:]
        for url in urls {
            guard !Task.isCancelled else { break }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? CGFloat, let h = props[kCGImagePropertyPixelHeight] as? CGFloat,
                  w > 0, h > 0 else { continue }
            // EXIF orientations 5 to 8 are rotated a quarter turn, so width and height swap.
            let rotated = ((props[kCGImagePropertyOrientation] as? Int) ?? 1) >= 5
            found[url] = rotated ? h / w : w / h
        }
        return found
    }
}
