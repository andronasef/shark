import Foundation
import Testing
import os
@testable import Shark

@MainActor
struct DefaultViewSettingsTests {
    private func suite(_ body: (UserDefaults) async throws -> Void) async rethrows {
        let name = "default-view-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try await body(defaults)
    }

    private let folder = FileManager.default.temporaryDirectory

    @Test func preferredViewModeMapsSettingAndFallsBack() async {
        await suite { d in
            #expect(DefaultViewModeSetting.preferredViewMode(in: d) == .details)
            d.set("Icons (Grid)", forKey: "defaultViewMode")
            #expect(DefaultViewModeSetting.preferredViewMode(in: d) == .grid)
            d.set("Columns (Compact)", forKey: "defaultViewMode")
            #expect(DefaultViewModeSetting.preferredViewMode(in: d) == .compact)
            d.set("Gallery", forKey: "defaultViewMode")
            #expect(DefaultViewModeSetting.preferredViewMode(in: d) == .gallery)
            d.set("nonsense", forKey: "defaultViewMode")
            #expect(DefaultViewModeSetting.preferredViewMode(in: d) == .details)
        }
    }

    @Test func newPaneReadsSettings() async {
        await suite { d in
            let plain = NavigationState(initialURL: folder, readDirectory: { _, _ in [] }, defaults: d)
            #expect(plain.viewMode == .details)
            #expect(plain.showHiddenFiles == false)
            d.set("Gallery", forKey: "defaultViewMode")
            d.set(true, forKey: "showHiddenFilesByDefault")
            let configured = NavigationState(initialURL: folder, readDirectory: { _, _ in [] }, defaults: d)
            #expect(configured.viewMode == .gallery)
            #expect(configured.showHiddenFiles == true)
        }
    }

    @Test(.timeLimit(.minutes(1))) func unloadedPaneStartsNoReadWhenHiddenIsApplied() async throws {
        let reads = OSAllocatedUnfairLock(initialState: 0)
        try await suite { d in
            d.set(true, forKey: "showHiddenFilesByDefault")
            let nav = NavigationState(initialURL: folder, readDirectory: { _, _ in
                reads.withLock { $0 += 1 }
                return []
            }, defaults: d)
            nav.showHiddenFiles = false // what restore does
            try await Task.sleep(for: .milliseconds(100))
            #expect(reads.withLock { $0 } == 0)

            await nav.reloadCurrentDirectory()
            #expect(reads.withLock { $0 } == 1)
            nav.showHiddenFiles = true
            while reads.withLock({ $0 }) < 2 { await Task.yield() }
            #expect(reads.withLock { $0 } == 2)
        }
    }

    private func pane(_ mode: String) -> PaneSnapshot {
        PaneSnapshot(url: folder, viewMode: mode, sortField: "name", sortAscending: true, showHidden: false, iconSize: 80)
    }

    @Test func snapshotFallsBackToSetting() {
        #expect(pane("details").decodedViewMode == .details)
        #expect(pane("bogus").decodedViewMode == DefaultViewModeSetting.preferredViewMode())
    }
}
