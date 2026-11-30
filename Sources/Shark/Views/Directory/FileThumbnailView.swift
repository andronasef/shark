import SwiftUI
import AppKit

/// Gallery uses bounded thumbnail decoding instead of showing only a type symbol.
struct FileThumbnailView: View {
    let item: FileItem
    let size: CGFloat
    @Environment(\.displayScale) private var displayScale
    @State private var thumbnail: NSImage?
    @State private var thumbnailURL: URL?

    private var requestSize: CGFloat { ThumbnailService.requestDimension(size) }
    private var isScrolling: Bool { ScrollActivity.shared.isScrolling }

    var body: some View {
        Group {
            if let thumbnail, item.showsThumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFit()
            } else {
                FileItemIconView(item: item, size: size)
            }
        }
        .frame(width: size, height: size)
        .cloudBadge(item, size: size)
        .task(id: item.thumbnailTaskID(requestSize: requestSize, scale: displayScale, isScrolling: isScrolling)) {
            if thumbnailURL != item.url { thumbnail = nil }
            guard item.showsThumbnail else { thumbnail = nil; return }
            // A loaded preview stays; new cells keep their icon until scrolling stops.
            guard !isScrolling else { return }
            let image = await ThumbnailService.shared.thumbnail(for: item.url, size: CGSize(width: requestSize, height: requestSize), scale: displayScale)
            guard !Task.isCancelled else { return }
            thumbnail = image
            thumbnailURL = item.url
        }
    }
}

extension FileItem {
    /// Changes when the preview must be requested again: another file or version, size, scale or scroll state.
    struct ThumbnailTaskID: Hashable {
        let url: URL
        let dateModified: Date
        let fileSize: Int64
        let isDirectory: Bool
        let requestSize: CGFloat
        let scale: CGFloat
        let isScrolling: Bool
    }

    func thumbnailTaskID(requestSize: CGFloat, scale: CGFloat, isScrolling: Bool) -> ThumbnailTaskID {
        ThumbnailTaskID(url: url, dateModified: dateModified, fileSize: fileSize, isDirectory: isDirectory,
                        requestSize: requestSize, scale: scale, isScrolling: isScrolling)
    }
}
