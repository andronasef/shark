import AppKit
import SwiftUI

/// The AirDrop mark used in the sidebar, drawn to fit any square.
struct AirDropGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for radius in [9.0, 6.0, 3.0] {
            for degree in stride(from: 130.0, through: 410.0, by: 5) {
                let angle = degree * .pi / 180
                let point = CGPoint(x: 11 + radius * cos(angle), y: 10 + radius * sin(angle))
                if degree == 130 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        path.move(to: CGPoint(x: 11, y: 11))
        path.addLine(to: CGPoint(x: 5, y: 21))
        path.addLine(to: CGPoint(x: 17, y: 21))
        path.closeSubpath()
        let scale = min(rect.width, rect.height) / 22
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }
}

/// Who may send to this Mac, as set in the AirDrop window. nil when macOS doesn't say.
enum AirDropReceiving {
    static func label(forMode mode: String?) -> String? {
        switch mode {
        case "Off": L10n.text("No One")
        case "Contacts Only": L10n.text("Contacts Only")
        case "Everyone": L10n.text("Everyone")
        default: nil
        }
    }

    static var current: String? {
        label(forMode: CFPreferencesCopyAppValue("DiscoverableMode" as CFString, "com.apple.sharingd" as CFString) as? String)
    }
}

/// The AirDrop place: send files without leaving Shark, like Finder's AirDrop window.
/// macOS offers apps no list of nearby devices, so the receiver is picked in the system AirDrop sheet.
struct AirDropPane: View {
    @Bindable var navigationState: NavigationState
    @State private var isTargeted = false
    @State private var receiving = AirDropReceiving.current

    var body: some View {
        let selection = navigationState.airDropCandidates
        let tint = isTargeted ? Color.accentColor : Color.secondary
        VStack(spacing: 16) {
            VStack(spacing: 12) {
                AirDropGlyph()
                    .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tint)
                    .frame(width: 72, height: 72)
                Text(L10n.text("AirDrop"))
                    .font(.title2.weight(.semibold))
                Text(L10n.text("Drop files here to send them to a nearby iPhone, iPad or Mac."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: 460, minHeight: 220)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor.opacity(isTargeted ? 0.08 : 0)))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .foregroundStyle(tint.opacity(isTargeted ? 1 : 0.4))
            )
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .dropDestination(for: URL.self) { urls, _ in
                guard SystemFileActions.canAirDrop(urls) else { return false }
                SystemFileActions.airDrop(urls)
                return true
            } isTargeted: { isTargeted = $0 }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L10n.text("AirDrop drop area"))

            HStack(spacing: 8) {
                if SystemFileActions.canAirDrop(selection) {
                    Button(selection.count == 1
                           ? L10n.format("Send “%@”", L10n.literal(selection[0].lastPathComponent))
                           : L10n.format("Send %d Selected Items", selection.count)) {
                        SystemFileActions.airDrop(selection)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button(L10n.text("Choose Files…")) { SystemFileActions.chooseFilesToAirDrop() }
            }

            HStack(spacing: 6) {
                if let receiving {
                    Text(L10n.format("Allow me to be discovered by: %@", receiving))
                        .foregroundStyle(.secondary)
                }
                Button(L10n.text("Open AirDrop Window")) { SystemFileActions.openAirDropWindow() }
                    .buttonStyle(.link)
            }
            .font(.caption)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The setting can change in the AirDrop window while Shark is in the background.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            receiving = AirDropReceiving.current
        }
    }
}
