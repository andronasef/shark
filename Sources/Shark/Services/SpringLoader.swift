import AppKit

/// Spring-loaded navigation: hold a drag over a folder, tab or path segment and it opens after
/// the system's spring-loading delay; Space opens it at once. Honours the Finder preferences
/// (`com.apple.springing.enabled` / `.delay`). Leaving the target, or the drag ending, cancels it.
@MainActor
final class SpringLoader {
    static let shared = SpringLoader()

    static var isEnabled: Bool { UserDefaults.standard.object(forKey: "com.apple.springing.enabled") as? Bool ?? true }
    static var delay: TimeInterval { UserDefaults.standard.object(forKey: "com.apple.springing.delay") as? Double ?? 0.5 }

    private var current: AnyHashable?
    private var action: (() -> Void)?
    private var timer: Task<Void, Never>?
    private var monitor: Any?

    /// Call from a drop target's `isTargeted` callback.
    func target(_ targeted: Bool, id: AnyHashable, action: @escaping () -> Void) {
        if targeted {
            guard Self.isEnabled else { return }
            cancel()
            current = id
            self.action = action
            timer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.delay))
                guard !Task.isCancelled else { return }
                self?.fire()
            }
            // Space skips the wait. Returning nil swallows the key so it does not reach a text field.
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp]) { [weak self] event in
                guard let self else { return event }
                if event.type == .leftMouseUp { self.cancel(); return event }
                guard event.keyCode == 49 else { return event }
                self.fire()
                return nil
            }
        } else if current == id {
            cancel()
        }
    }

    func cancel() {
        timer?.cancel()
        timer = nil
        current = nil
        action = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func fire() {
        let run = action
        cancel()
        run?()
    }
}
