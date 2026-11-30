import Foundation
import Observation

@Observable
@MainActor
final class OnboardingState {
    var isPresented = false
    var isWhatsNewPresented = false
    private let defaults: UserDefaults
    private let whatsNewRelease: String
    private static let presentedKey = "hasSeenWelcomeToShark"
    private static let whatsNewKey = "whatsNewSeenRelease"

    init(defaults: UserDefaults = .standard, whatsNewRelease: String = WhatsNew.release) {
        self.defaults = defaults
        self.whatsNewRelease = whatsNewRelease
    }

    /// First launch shows the welcome; a launch after an update shows What's New once per release.
    func presentIfNeeded() {
        // Remember presentation so Skip, Escape, and closing the window all respect the dismissal.
        let lastWhatsNew = defaults.string(forKey: Self.whatsNewKey)
        defaults.set(whatsNewRelease, forKey: Self.whatsNewKey)
        if !defaults.bool(forKey: Self.presentedKey) {
            // A new user gets the welcome; this release's What's New would only repeat it.
            defaults.set(true, forKey: Self.presentedKey)
            show()
        } else if lastWhatsNew != whatsNewRelease {
            showWhatsNew()
        }
    }

    func show() {
        isPresented = true
    }

    func showWhatsNew() {
        isWhatsNewPresented = true
    }

    /// Debug menu: the next launch acts like the first one after an update.
    func forgetWhatsNew() {
        defaults.removeObject(forKey: Self.whatsNewKey)
    }
}
