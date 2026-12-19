import SwiftUI
import UniformTypeIdentifiers

#if Sparkle
import AppKit

extension UTType {
    /// A server item dragged inside Shark. Finder and other apps never see it: they take the file promise.
    static let sharkRemoteItem = UTType(exportedAs: "org.shark.remote-item")
}

/// What `org.shark.remote-item` carries: the item's canonical sftp URL.
enum RemoteItemPayload {
    private struct Wire: Codable { var url: String }

    static func encode(_ location: SFTPLocation) -> Data {
        (try? JSONEncoder().encode(Wire(url: location.url.absoluteString))) ?? Data()
    }

    /// Nil unless the data is a well-formed sftp item. Says nothing about whether the server is trusted.
    static func location(from data: Data) -> SFTPLocation? {
        guard let wire = try? JSONDecoder().decode(Wire.self, from: data), let url = URL(string: wire.url) else { return nil }
        return SFTPLocation(url: url)
    }
}

#endif

/// One dropped item: a file URL from anywhere, an item dragged out of an archive window (extracted first),
/// or, in the direct download, a server item dragged inside Shark.
struct DroppedURL: Transferable {
    let url: URL

    struct UnknownServer: Error {}

    static var transferRepresentation: some TransferRepresentation {
#if Sparkle
        // In-app server items first, so they are read before the URL form.
        DataRepresentation(contentType: .sharkRemoteItem, exporting: { item in
            guard let location = SFTPLocation(url: item.url) else { throw UnknownServer() }
            return RemoteItemPayload.encode(location)
        }, importing: { data in
            // Another app can put this type on a drag too. Only a server the user already has can be named,
            // so a crafted drag cannot make Shark connect anywhere (T-23-30).
            guard let location = RemoteItemPayload.location(from: data) else { throw UnknownServer() }
            return try await accepting(location.url)
        })
#endif
        DataRepresentation(importedContentType: .sharkArchiveEntry) { data in
            DroppedURL(url: try await ArchiveDragPayload.extracted(from: data))
        }
        // A plain sftp:// link from a browser or chat app gets the same check.
        ProxyRepresentation(exporting: { $0.url }, importing: { try await accepting($0) })
    }

    /// A file URL as it is; a server URL only when it parses and names a server the user already has.
    static func accepting(_ url: URL) async throws -> DroppedURL {
#if Sparkle
        guard url.scheme?.lowercased() == "sftp" else { return DroppedURL(url: url) }
        guard let location = SFTPLocation(url: url),
              await MainActor.run(body: { SFTPConnections.shared.knows(location.server) }) else { throw UnknownServer() }
        return DroppedURL(url: location.url)
#else
        guard url.scheme?.lowercased() != "sftp" else { throw UnknownServer() }
        return DroppedURL(url: url)
#endif
    }
}

#if Sparkle
/// A server item offered to any drop: Finder and other apps take a file promise and ask Shark to write it
/// (the download runs then), while Shark's own panes read `org.shark.remote-item`. It adds no public.url:
/// Finder would make a link file from that instead of using the promise (RESEARCH A6).
final class RemoteFilePromiseProvider: NSFilePromiseProvider {
    private var location: SFTPLocation?
    /// NSFilePromiseProvider.delegate is weak, so the provider owns its delegate.
    private var promiseDelegate: RemoteFilePromiseDelegate?

    /// A convenience init, because NSFilePromiseProvider's own designated init calls `init()` on the subclass.
    convenience init(location: SFTPLocation, isDirectory: Bool) {
        let delegate = RemoteFilePromiseDelegate(location: location, isDirectory: isDirectory)
        let type: UTType = isDirectory ? .folder : UTType(filenameExtension: (location.path as NSString).pathExtension) ?? .data
        self.init(fileType: type.identifier, delegate: delegate)
        self.location = location
        promiseDelegate = delegate
    }

    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + [NSPasteboard.PasteboardType(UTType.sharkRemoteItem.identifier)]
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        if type.rawValue == UTType.sharkRemoteItem.identifier, let location { return RemoteItemPayload.encode(location) }
        return super.pasteboardPropertyList(forType: type)
    }
}

/// Names the promised file and writes it when the receiver asks.
final class RemoteFilePromiseDelegate: NSObject, NSFilePromiseProviderDelegate, @unchecked Sendable {
    private let location: SFTPLocation
    private let isDirectory: Bool
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(location: SFTPLocation, isDirectory: Bool) {
        self.location = location
        self.isDirectory = isDirectory
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        (location.path as NSString).lastPathComponent
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { queue }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
                             completionHandler: @escaping @Sendable (Error?) -> Void) {
        let location = location, isDirectory = isDirectory
        Task { @MainActor in
            do {
                try await SFTPTransfers.shared.fulfilPromise(location, isDirectory: isDirectory, to: url)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }
}
#endif

extension View {
    /// A drop site for files, items dragged out of an archive window and, in the direct download, server items dragged inside Shark.
    func fileDropDestination(action: @escaping ([URL], CGPoint) -> Bool,
                             isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
        dropDestination(for: DroppedURL.self, action: { items, point in action(items.map(\.url), point) }, isTargeted: isTargeted)
    }
}
