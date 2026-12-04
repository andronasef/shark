#if Sparkle
import Foundation
import Observation

/// Moves files between this Mac and servers for paste and drop: the rows shown in Transfers, and the work behind them.
@MainActor
@Observable
final class SFTPTransfers {
    static let shared = SFTPTransfers()

    /// Rows for remote transfers, shown next to the pane's own copies.
    private(set) var operations: [TransferOperation] = []

    /// Pastes `urls` into the server folder `directory`. Local items upload.
    func run(_ urls: [URL], to directory: URL, mode: TransferMode, resolve: @escaping CollisionHandler) async -> TransferResult {
        var result = TransferResult()
        guard let destination = SFTPLocation(url: directory), urls.allSatisfy(\.isFileURL) else {
            result.error = SFTPError.invalidLocation
            return result
        }
        let host = destination.server.displayName
        let title = urls.count == 1
            ? L10n.format("Uploading “%@” to %@", L10n.literal(urls[0].lastPathComponent), host)
            : L10n.format("Uploading %d items to %@", urls.count, host)
        let operation = TransferOperation(control: TransferControl(title: title), kind: .upload)
        operations.append(operation)
        do {
            for url in urls {
                try await SFTPService.shared.upload(url, to: destination.appending(url.lastPathComponent))
            }
        } catch {
            result.error = error
        }
        operation.finish()
        remove(operation, after: 1.5)
        return result
    }

    private func remove(_ operation: TransferOperation, after seconds: Double) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            self?.operations.removeAll { $0.id == operation.id }
        }
    }
}
#endif
