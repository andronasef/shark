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
    static func clamp(_ aspect: CGFloat) -> CGFloat {
        aspect.isFinite && aspect > 0 ? min(max(aspect, 0.25), 4) : 1
    }
}

/// Image shapes read from file headers (no decoding), kept for the session. Anything that is not an image is square.
@Observable
@MainActor
final class MosaicAspects {
    static let shared = MosaicAspects()
    private(set) var aspects: [URL: CGFloat] = [:]
    @ObservationIgnored private var requested: Set<URL> = []

    func aspect(for url: URL) -> CGFloat { aspects[url] ?? 1 }

    func load(_ urls: [URL]) {
        let missing = urls.filter { $0.isFileURL && !requested.contains($0) }
        guard !missing.isEmpty else { return }
        requested.formUnion(missing)
        Task {
            let found = await Self.read(missing)
            aspects.merge(found) { _, new in new }
        }
    }

    @concurrent private static func read(_ urls: [URL]) async -> [URL: CGFloat] {
        var found: [URL: CGFloat] = [:]
        for url in urls {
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
