import Foundation

/// iCloud Drive actions through the public FileManager API.
public enum CloudService {
    public static func download(_ urls: [URL]) throws {
        for url in urls { try FileManager.default.startDownloadingUbiquitousItem(at: url) }
    }

    /// Removes the local copy but keeps the item in iCloud.
    public static func removeDownload(_ urls: [URL]) throws {
        for url in urls { try FileManager.default.evictUbiquitousItem(at: url) }
    }

    /// Polls until the item is on this Mac. Throws on an iCloud error, cancellation, or when the
    /// download is still not done after `timeout` (offline or signed out would otherwise wait forever).
    public static func waitUntilDownloaded(_ url: URL, interval: Duration = .milliseconds(400), timeout: Duration = .seconds(300),
                                           state: @Sendable (URL) -> CloudState = { CloudState.read($0).state }) async throws {
        let deadline = ContinuousClock.now + timeout
        while true {
            try Task.checkCancellation()
            switch state(url) {
            case .notCloud, .synced, .uploading: return
            case .error(let message): throw CloudError.failed(message)
            case .cloudOnly, .downloading:
                if ContinuousClock.now >= deadline {
                    throw CloudError.failed(L10n.text("iCloud did not finish the download. Check your connection and try again."))
                }
                try await Task.sleep(for: interval)
            }
        }
    }
}

public enum CloudError: LocalizedError {
    case failed(String)
    public var errorDescription: String? {
        switch self { case .failed(let message): return message }
    }
}
