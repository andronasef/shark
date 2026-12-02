import AppKit
import SwiftUI

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    private let pages = WhatsNew.pages

    /// Highlight pages, then one "Also in This Update" list page when there is anything to list.
    private var pageCount: Int { pages.count + (WhatsNew.alsoNew.isEmpty && WhatsNew.fixed.isEmpty ? 0 : 1) }
    private var isLast: Bool { index == pageCount - 1 }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text(L10n.text("What’s New in Shark"))
                    .font(.system(size: 26, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.format("Version %@", WhatsNew.release))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 28)

            if index < pages.count {
                highlight(pages[index])
            } else {
                alsoInThisUpdate
            }

            Spacer(minLength: 12)
            Divider()
            HStack(spacing: 12) {
                if index > 0 {
                    Button(L10n.text("Back")) { index -= 1 }
                }
                HStack(spacing: 6) {
                    ForEach(0..<pageCount, id: \.self) { i in
                        Circle()
                            .fill(i == index ? Color.accentColor : Color.secondary.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(L10n.format("Page %d of %d", index + 1, pageCount))
                Spacer()
                if !isLast {
                    Button(L10n.text("Skip")) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                Button(isLast ? L10n.text("Got It") : L10n.text("Next")) {
                    if isLast { dismiss() } else { index += 1 }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(20)
        }
        .frame(width: 580, height: 560)
    }

    @ViewBuilder private func highlight(_ page: WhatsNewPage) -> some View {
        WhatsNewMockView(mock: page.mock)
            .frame(maxWidth: .infinity)
            .frame(height: 230)
            .background(RoundedRectangle(cornerRadius: 14).fill(.quaternary.opacity(0.5)))
            .padding(.horizontal, 32)
            .padding(.top, 22)
            .accessibilityHidden(true)

        VStack(spacing: 8) {
            Text(L10n.text(page.title))
                .font(.title2.weight(.semibold))
            Text(L10n.text(page.detail))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 48)
        .padding(.top, 20)
    }

    private var alsoInThisUpdate: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L10n.text("Also in This Update"))
                    .font(.title2.weight(.semibold))
                listSection(L10n.text("New"), symbol: "plus.circle.fill", tint: .accentColor, items: WhatsNew.alsoNew)
                listSection(L10n.text("Fixed"), symbol: "checkmark.circle.fill", tint: .green, items: WhatsNew.fixed)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.vertical, 20)
        }
    }

    @ViewBuilder private func listSection(_ title: String, symbol: String, tint: Color, items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
                        Text(L10n.text(item)).font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Simplified drawings of the real UI. Placeholder bars stand in for text that doesn't matter.
struct WhatsNewMockView: View {
    let mock: WhatsNewMock

    var body: some View {
        switch mock {
        case .speed: speed
        case .shortcuts: shortcuts
        case .rename: rename
        case .copyError: copyError
        case .terminal: terminal
        }
    }

    private var speed: some View {
        MockWindow(width: 360) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(["IMG_0001.heic", "IMG_0002.heic", "IMG_0003.heic", "IMG_0004.heic"].enumerated()), id: \.offset) { index, name in
                    MockFileRow(symbol: "photo", name: name)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(index == 1 || index == 2 ? Color.accentColor.opacity(0.2) : .clear))
                }
                Divider()
                HStack {
                    Text(L10n.format("%d items", 50_000)).font(.system(size: 10)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private var shortcuts: some View {
        MockWindow(width: 340) {
            VStack(spacing: 8) {
                shortcutRow(L10n.text("New Tab"), key: "⌘T")
                shortcutRow(L10n.text("New Folder"), key: L10n.text("Type Shortcut…"), recording: true)
                shortcutRow(L10n.text("Rename"), key: "F2")
                HStack {
                    Spacer()
                    MockButton(title: L10n.text("Restore Defaults"))
                }
            }
        }
    }

    private func shortcutRow(_ title: String, key: String, recording: Bool = false) -> some View {
        HStack {
            Text(title).font(.system(size: 11))
            Spacer()
            Text(verbatim: key)
                .font(.system(size: 11).monospacedDigit())
                .frame(minWidth: 90)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(recording ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15)))
        }
    }

    private var rename: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.text.fill").font(.system(size: 44)).foregroundStyle(Color.accentColor)
            HStack(spacing: 0) {
                Text(verbatim: "Quarterly ")
                Text(verbatim: "Report").background(Color.accentColor.opacity(0.3))
                Text(verbatim: ".pdf")
            }
            .font(.system(size: 12))
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 4).fill(.background))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, lineWidth: 1.5))
        }
    }

    private var copyError: some View {
        MockWindow(width: 340) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 28)).foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "“Report.pdf”").font(.system(size: 12, weight: .semibold))
                    ForEach([1.0, 0.7], id: \.self) { MockBar(fraction: $0) }
                    HStack {
                        Spacer()
                        MockButton(title: L10n.text("OK"), prominent: true)
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private var terminal: some View {
        HStack(spacing: 14) {
            terminalDrawer.environment(\.colorScheme, .light)
            terminalDrawer.environment(\.colorScheme, .dark)
        }
    }

    private var terminalDrawer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "terminal")
                Text(L10n.text("Terminal")).fontWeight(.semibold)
                Spacer()
            }
            .font(.system(size: 10))
            .foregroundStyle(Color(nsColor: .textColor))
            .padding(6)
            Divider()
            Text(verbatim: "~ % ls\nDesktop  Documents")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color(nsColor: .textColor))
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 170)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
    }
}

// MARK: - Mock pieces, shared by every release's illustrations

private struct MockWindow<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.8)).frame(width: 8, height: 8) }
            }
            content
        }
        .padding(12)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 10).fill(.background))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
    }
}

private struct MockBar: View {
    let fraction: CGFloat
    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(.quaternary).frame(width: proxy.size.width * fraction)
        }
        .frame(height: 6)
    }
}

private struct MockButton: View {
    let title: String
    var prominent = false
    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 5).fill(prominent ? Color.accentColor : Color.secondary.opacity(0.2)))
    }
}

private struct MockPill: View {
    let title: String
    var selected = false
    var body: some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(selected ? Color.white : Color.secondary)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.15)))
    }
}

private struct MockFileRow: View {
    let symbol: String
    let name: String
    var trailing: String? = nil
    var dots: [Color] = []

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 16)
            Text(verbatim: name).font(.system(size: 11)).lineLimit(1)
            ForEach(dots.indices, id: \.self) { Circle().fill(dots[$0]).frame(width: 8, height: 8) }
            Spacer(minLength: 4)
            if let trailing { Text(verbatim: trailing).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}
