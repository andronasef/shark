import SwiftUI

/// One running copy as the UI sees it: the control plus a snapshot refreshed while it runs.
@Observable @MainActor
public final class TransferOperation: Identifiable {
    /// Where the bytes go: a copy on this Mac, or to, from or inside a server.
    enum Kind { case local, upload, download, move }
    enum Phase: Equatable { case running, queued, failed(String) }

    public let id = UUID()
    let control: TransferControl
    let kind: Kind
    var phase: Phase = .running
    var snapshot: TransferControl.Snapshot
    /// A failed row's Retry runs the same job again.
    @ObservationIgnored var retry: (() -> Void)?
    /// Stops the job behind a remote row; local copies stop through `control` alone.
    @ObservationIgnored var onCancel: (() -> Void)?
    @ObservationIgnored private var poll: Task<Void, Never>?

    /// sftp cannot pause, so only copies on this Mac offer it.
    var isPausable: Bool { kind == .local }

    init(control: TransferControl, kind: Kind = .local) {
        self.control = control
        self.kind = kind
        snapshot = control.snapshot
        poll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard let self else { return }
                self.snapshot = self.control.snapshot
            }
        }
    }

    func finish() { poll?.cancel() }
    /// Set by the engine that owns a failed row; removes it.
    @ObservationIgnored var onDismiss: (() -> Void)?
    func dismiss() { onDismiss?() }
    func togglePause() { control.setPaused(!snapshot.isPaused); snapshot = control.snapshot }
    func cancel() { control.cancel(); control.setPaused(false); onCancel?() }

    /// "12 MB of 40 MB · 3 MB/s · 9 s left"; speed and time stay out until there is something true to say.
    var detail: String {
        switch phase {
        case .queued: return L10n.text("Waiting for other transfers")
        case .failed(let reason): return reason
        case .running: break
        }
        if kind == .upload { return L10n.text("Uploading…") }
        let bytes = ByteCountFormatter()
        // The total is measured beside the copy; until it lands there is no "of" to show.
        let known = snapshot.total > 0
        if !known && snapshot.done == 0 { return L10n.text("Preparing…") }
        var parts = [known ? L10n.format("%@ of %@", bytes.string(fromByteCount: snapshot.done), bytes.string(fromByteCount: snapshot.total))
                           : L10n.format("%@ copied", bytes.string(fromByteCount: snapshot.done))]
        if snapshot.isPaused { parts.append(L10n.text("Paused")) } else if snapshot.bytesPerSecond > 0 {
            parts.append(L10n.format("%@/s", bytes.string(fromByteCount: Int64(snapshot.bytesPerSecond))))
            if known, let left = snapshot.secondsRemaining {
                let f = DateComponentsFormatter()
                f.allowedUnits = [.hour, .minute, .second]; f.unitsStyle = .short; f.maximumUnitCount = 1
                parts.append(L10n.format("%@ left", f.string(from: left) ?? ""))
            }
        }
        return parts.joined(separator: " · ")
    }
}

/// Status-bar entry for copies that have run for a moment; clicking opens the operation list.
struct TransferStatusView: View {
    let transfers: [TransferOperation]
    @State private var showingList = false

    var body: some View {
        #if Sparkle
        if let notice = SFTPTransfers.shared.notice {
            // No icon, no sound: a saved edit reached the server and that is all (UI-SPEC section 9).
            Text(notice).font(.system(size: 11)).foregroundColor(.secondary)
        }
        #endif
        // A waiting or failed remote row is news at once; a running copy only after a moment.
        if let first = transfers.first(where: { $0.snapshot.elapsed >= 1 || $0.phase != .running }) {
            Button { showingList.toggle() } label: {
                HStack(spacing: 6) {
                    if case .failed = first.phase {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(.orange)
                    } else if first.phase == .running {
                        ProgressView(value: first.snapshot.total > 0 ? first.snapshot.fraction : nil).progressViewStyle(.linear).frame(width: 70).controlSize(.mini)
                    }
                    Text(first.detail).font(.system(size: 11)).foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.format("Copy in progress: %@", first.detail))
            .popover(isPresented: $showingList) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(transfers) { op in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(op.control.title).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                            if op.phase == .running {
                                ProgressView(value: op.snapshot.total > 0 ? op.snapshot.fraction : nil).progressViewStyle(.linear)
                            }
                            HStack {
                                if case .failed = op.phase {
                                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange)
                                }
                                Text(op.detail).font(.system(size: 11)).foregroundColor(.secondary)
                                Spacer()
                                if case .failed = op.phase {
                                    if let retry = op.retry { Button(L10n.text("Retry")) { retry() } }
                                    Button(L10n.text("Dismiss")) { op.dismiss() }
                                } else {
                                    if op.isPausable {
                                        Button(op.snapshot.isPaused ? L10n.text("Resume") : L10n.text("Pause")) { op.togglePause() }
                                    }
                                    Button(L10n.text("Cancel")) { op.cancel() }
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
                .padding(12).frame(width: 340)
            }
        }
    }
}
