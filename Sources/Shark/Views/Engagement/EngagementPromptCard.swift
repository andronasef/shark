import AppKit
import CoreText
import SwiftUI

/// The rate and share asks, written as a short signed note from the developer rather than a
/// celebration banner: photo, a plain request, a handwritten signature and the full name.
public struct EngagementPromptCard: View {
    public let prompt: EngagementPromptType
    public let onPrimaryAction: () -> Void
    public let onSnooze: () -> Void
    public let onDismiss: () -> Void

    public init(
        prompt: EngagementPromptType,
        onPrimaryAction: @escaping () -> Void,
        onSnooze: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.prompt = prompt
        self.onPrimaryAction = onPrimaryAction
        self.onSnooze = onSnooze
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                photo
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 18, height: 18)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.text("Don't ask again"))
                .accessibilityLabel(L10n.text("Don't ask again"))
            }

            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
                .padding(.top, 12)

            // A Latin signature in every language, like a real one.
            Text(verbatim: "Andrew")
                .font(.custom(Self.signatureFont, size: 34))
                .foregroundStyle(.primary)
                .environment(\.layoutDirection, .leftToRight)
                .padding(.top, 6)
                .accessibilityHidden(true)
            Text(verbatim: "Andrew Nasef")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Spacer()
                Button(L10n.text("Maybe Later"), action: onSnooze)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
                Button(action: onPrimaryAction) {
                    Label(primaryActionTitle, systemImage: primaryIconName)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 14)
        }
        .padding(16)
        .frame(width: 340)
        .liquidGlassCard(cornerRadius: 14, material: .popover)
    }

    private var photo: some View {
        Group {
            if let image = Self.developerPhoto {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private static let developerPhoto: NSImage? = Bundle.module.url(forResource: "developer", withExtension: "jpg")
        .flatMap(NSImage.init(contentsOf:))

    /// Registers the bundled signature font (Herr Von Muellerhoff, OFL) once and returns its name.
    private static let signatureFont: String = {
        if let url = Bundle.module.url(forResource: "HerrVonMuellerhoff-Regular", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return "HerrVonMuellerhoff-Regular"
    }()

    private var title: String {
        switch prompt {
        case .rateAppStore: L10n.text("A note from Andrew")
        case .shareWithFriends: L10n.text("One small favor?")
        }
    }

    private var message: String {
        switch prompt {
        case .rateAppStore:
            L10n.text("Hi! I'm Andrew, and I build Shark on my own. A quick rating on the Mac App Store helps more people find it and keeps me going. Thank you for using it!")
        case .shareWithFriends:
            L10n.text("I build Shark on my own, with no ad budget. Most people find it because a friend sent it to them. Know someone who'd like it? Sending it their way helps more than you think.")
        }
    }

    private var primaryActionTitle: String {
        switch prompt {
        case .rateAppStore: L10n.text("Rate on App Store")
        case .shareWithFriends: L10n.text("Share with Friends")
        }
    }

    private var primaryIconName: String {
        switch prompt {
        case .rateAppStore: "arrow.up.forward.app"
        case .shareWithFriends: "square.and.arrow.up"
        }
    }
}
