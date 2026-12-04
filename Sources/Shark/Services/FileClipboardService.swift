import Foundation
import AppKit
import Observation

public enum ClipboardMode: Sendable, Codable {
    case cut
    case copy
}

@Observable
@MainActor
public final class FileClipboardService {
    public static let shared = FileClipboardService()

    private static let cutMarkerType = NSPasteboard.PasteboardType("org.shark.clipboard.cut")

    public private(set) var items: Set<URL> = []
    public private(set) var mode: ClipboardMode = .copy
    /// The system pasteboard's change count right after remote items were copied. Remote items stay on this
    /// internal clipboard only (never written to the pasteboard), so another copy anywhere ends them.
    private var remoteChangeCount: Int?

    public init() {}

    public func cut(_ urls: [URL]) { set(urls, mode: .cut) }

    public func copy(_ urls: [URL]) { set(urls, mode: .copy) }

    private func set(_ urls: [URL], mode: ClipboardMode) {
        let normalized = urls.map { $0.isFileURL ? $0.standardizedFileURL : $0 }
        self.items = Set(normalized)
        self.mode = mode
        if normalized.contains(where: { !$0.isFileURL }) {
            NSPasteboard.general.clearContents()
            remoteChangeCount = NSPasteboard.general.changeCount
        } else {
            remoteChangeCount = nil
            syncToSystemPasteboard(urls: normalized, isCut: mode == .cut)
        }
    }

    /// The user copied something else since the remote items were copied.
    private var remoteItemsExpired: Bool {
        guard let remoteChangeCount else { return false }
        return remoteChangeCount != NSPasteboard.general.changeCount
    }

    public func isCut(_ url: URL) -> Bool {
        guard mode == .cut, !remoteItemsExpired else { return false }
        return items.contains(url.isFileURL ? url.standardizedFileURL : url)
    }

    public func clear() {
        items.removeAll()
        mode = .copy
        remoteChangeCount = nil
        NSPasteboard.general.clearContents()
    }

    public var hasItemsToPaste: Bool {
        if !items.isEmpty, !remoteItemsExpired { return true }
        return readSystemPasteboardURLs() != nil
    }

    /// Reads URLs from either internal state or system pasteboard
    public func getPasteableURLs() -> (urls: [URL], mode: ClipboardMode)? {
        if remoteItemsExpired { items.removeAll(); remoteChangeCount = nil }
        if !items.isEmpty {
            return (Array(items), mode)
        }
        if let systemURLs = readSystemPasteboardURLs() {
            let isCut = NSPasteboard.general.types?.contains(Self.cutMarkerType) == true
            return (systemURLs, isCut ? .cut : .copy)
        }
        return nil
    }

    private func syncToSystemPasteboard(urls: [URL], isCut: Bool) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        if isCut {
            pb.setData(Data([1]), forType: Self.cutMarkerType)
        }
    }

    private func readSystemPasteboardURLs() -> [URL]? {
        let pb = NSPasteboard.general
        guard let classes = [NSURL.self] as? [AnyClass],
              let urls = pb.readObjects(forClasses: classes, options: nil) as? [URL],
              !urls.isEmpty else {
            return nil
        }
        return urls
    }
}
