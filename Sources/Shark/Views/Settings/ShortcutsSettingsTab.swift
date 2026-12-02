import SwiftUI
import AppKit

/// Settings › Shortcuts: every menu command, grouped by menu, with a recorder for its key.
struct ShortcutsSettingsTab: View {
    @State private var store = ShortcutStore.shared
    @State private var recording: MenuCommand?
    /// A recorded key another command already has, waiting for Replace or Cancel.
    @State private var pending: (command: MenuCommand, shortcut: KeyboardShortcut, owner: MenuCommand)?
    @State private var refusal: (command: MenuCommand, message: String)?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            List {
                ForEach(MenuCommand.Menu.allCases, id: \.self) { menu in
                    Section(L10n.text(menu.rawValue)) {
                        ForEach(MenuCommand.allCases.filter { $0.menu == menu }) { command in
                            row(command)
                        }
                    }
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))

            HStack {
                Text(L10n.text("Click a shortcut, then press the new keys. Delete clears it; Escape cancels."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(L10n.text("Restore Defaults")) { stopRecording(); store.resetAll() }
                    .disabled(store.overrides.isEmpty)
            }
        }
        .onDisappear { stopRecording() }
    }

    @ViewBuilder
    private func row(_ command: MenuCommand) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                Text(L10n.text(command.title))
                    .fontWeight(store.isCustomized(command) ? .semibold : .regular)
                Spacer()
                Button { toggleRecording(command) } label: {
                    Text(recording == command ? L10n.text("Type Shortcut…") : (store.label(for: command) ?? L10n.text("None")))
                        .monospacedDigit()
                        .foregroundStyle(store.label(for: command) == nil && recording != command ? .secondary : .primary)
                        .frame(minWidth: 90)
                }
                .buttonStyle(.bordered)
                .tint(recording == command ? .accentColor : nil)
                .accessibilityLabel(L10n.format("Shortcut for %@", L10n.text(command.title)))
                Button { stopRecording(); store.reset(command) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L10n.text("Restore Default"))
                    .accessibilityLabel(L10n.text("Restore Default"))
                    .opacity(store.isCustomized(command) ? 1 : 0)
                    .disabled(!store.isCustomized(command))
            }
            if let pending, pending.command == command {
                HStack(spacing: 6) {
                    Text(L10n.format("%@ is used by “%@”.", ShortcutStore.label(pending.shortcut), L10n.text(pending.owner.title)))
                        .font(.caption).foregroundStyle(.orange)
                    Button(L10n.text("Replace")) {
                        store.set(pending.shortcut, for: command)
                        self.pending = nil
                    }
                    .controlSize(.small)
                    Button(L10n.text("Cancel")) { self.pending = nil }
                        .controlSize(.small)
                }
            } else if let refusal, refusal.command == command {
                Text(refusal.message).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 2)
    }

    private func toggleRecording(_ command: MenuCommand) {
        let wasRecording = recording == command
        stopRecording()
        pending = nil
        refusal = nil
        guard !wasRecording else { return }
        recording = command
        // A local monitor sees the keys before the menu bar, so ⌘W records instead of closing the tab.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { capture(event, for: command) }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }

    private func capture(_ event: NSEvent, for command: MenuCommand) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags.isEmpty, event.keyCode == 53 { stopRecording(); return }  // Escape
        if flags.isEmpty, event.keyCode == 51 || event.keyCode == 117 {  // Delete clears
            stopRecording()
            store.set(nil, for: command)
            return
        }
        guard let shortcut = Self.shortcut(from: event) else { return }
        stopRecording()
        switch store.conflict(for: shortcut, excluding: command) {
        case nil: store.set(shortcut, for: command)
        case .command(let owner): pending = (command, shortcut, owner)
        case .shark: refusal = (command, L10n.format("Shark already uses %@.", ShortcutStore.label(shortcut)))
        case .system: refusal = (command, L10n.format("macOS uses %@.", ShortcutStore.label(shortcut)))
        case .needsModifier: refusal = (command, L10n.text("Add ⌘, ⌥ or ⌃, or use a function key."))
        }
    }

    /// The SwiftUI shortcut for a key press, with the key as typed without Shift or Option.
    static func shortcut(from event: NSEvent) -> KeyboardShortcut? {
        let special: [UInt16: KeyEquivalent] = [
            36: .return, 48: .tab, 49: .space, 51: .delete, 117: .deleteForward, 53: .escape,
            123: .leftArrow, 124: .rightArrow, 125: .downArrow, 126: .upArrow,
            115: .home, 119: .end, 116: .pageUp, 121: .pageDown,
        ]
        let key: KeyEquivalent
        if let named = special[event.keyCode] {
            key = named
        } else if let typed = event.characters(byApplyingModifiers: [])?.lowercased().first
                    ?? event.charactersIgnoringModifiers?.lowercased().first {
            key = KeyEquivalent(typed)
        } else {
            return nil
        }
        var modifiers: EventModifiers = []
        let flags = event.modifierFlags
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        return KeyboardShortcut(key, modifiers: modifiers)
    }
}
