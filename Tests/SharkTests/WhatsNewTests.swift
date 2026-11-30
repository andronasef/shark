import XCTest
@testable import Shark

@MainActor
final class WhatsNewTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "WhatsNewTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testNewUserSeesWelcomeOnlyAndNeverThisReleasesWhatsNew() {
        let d = defaults()
        let first = OnboardingState(defaults: d, whatsNewRelease: "2.0")
        first.presentIfNeeded()
        XCTAssertTrue(first.isPresented)
        XCTAssertFalse(first.isWhatsNewPresented)

        let relaunch = OnboardingState(defaults: d, whatsNewRelease: "2.0")
        relaunch.presentIfNeeded()
        XCTAssertFalse(relaunch.isPresented)
        XCTAssertFalse(relaunch.isWhatsNewPresented)
    }

    func testUpdatedUserSeesWhatsNewOncePerRelease() {
        let d = defaults()
        d.set(true, forKey: "hasSeenWelcomeToShark") // a user from before What's New existed

        let updated = OnboardingState(defaults: d, whatsNewRelease: "2.0")
        updated.presentIfNeeded()
        XCTAssertFalse(updated.isPresented)
        XCTAssertTrue(updated.isWhatsNewPresented)

        let again = OnboardingState(defaults: d, whatsNewRelease: "2.0")
        again.presentIfNeeded()
        XCTAssertFalse(again.isWhatsNewPresented)

        let next = OnboardingState(defaults: d, whatsNewRelease: "2.1")
        next.presentIfNeeded()
        XCTAssertTrue(next.isWhatsNewPresented)
    }

    func testCurrentReleaseHasPages() {
        XCTAssertFalse(WhatsNew.pages.isEmpty)
        XCTAssertLessThanOrEqual(WhatsNew.pages.count, 5)
        XCTAssertEqual(Set(WhatsNew.pages.map(\.id)).count, WhatsNew.pages.count)
        for line in WhatsNew.alsoNew + WhatsNew.fixed {
            XCTAssertNotEqual(L10n.text(line, language: .ar), line, "untranslated: \(line)")
        }
    }
}
