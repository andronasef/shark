import SwiftUI

/// One running copy as the UI sees it: the control plus a snapshot refreshed while it runs.
@Observable @MainActor
public final class TransferOperation: Identifiable {
    public let id = UUID()
    let control: TransferControl
    var snapshot: TransferControl.Snapshot
    @ObservationIgnored private var poll: Task<Void, Never>?

    init(control: TransferControl) {
        self.control = control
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
    func togglePause() { control.setPaused(!snapshot.isPaused); snapshot = control.snapshot }
    func cancel() { control.cancel(); control.setPaused(false) }

    /// "12 MB of 40 MB · 3 MB/s · 9 s left"; speed and time stay out until there is something true to say.
    var detail: String {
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
        if let first = transfers.first(where: { $0.snapshot.elapsed >= 1 }) {
            Button { showingList.toggle() } label: {
                HStack(spacing: 6) {
                    ProgressView(value: first.snapshot.total > 0 ? first.snapshot.fraction : nil).progressViewStyle(.linear).frame(width: 70).controlSize(.mini)
                    Text(first.detail).font(.system(size: 11)).foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.format("Copy in progress: %@", first.detail))
            .popover(isPresented: $showingList) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(transfers) { op in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(op.control.title).font(.system(size: 12, weight: .medium))
                            ProgressView(value: op.snapshot.total > 0 ? op.snapshot.fraction : nil).progressViewStyle(.linear)
                            HStack {
                                Text(op.detail).font(.system(size: 11)).foregroundColor(.secondary)
                                Spacer()
                                Button(op.snapshot.isPaused ? L10n.text("Resume") : L10n.text("Pause")) { op.togglePause() }
                                Button(L10n.text("Cancel")) { op.cancel() }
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
