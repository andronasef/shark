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
        case .folderIcons: folderIcons
        case .eject: eject
        case .packageContents: packageContents
        case .copy: copy
        case .sidebar: sidebar
        }
    }

    private var folderIcons: some View {
        VStack(spacing: 18) {
            HStack(spacing: 22) {
                folder("Ideas", tint: .orange) { Image(systemName: "lightbulb.fill") }
                folder("Work", tint: .teal) { Text(verbatim: "2026").font(.system(size: 17, weight: .bold, design: .rounded)) }
                folder("Garden", tint: .pink) { Image(systemName: "leaf.fill").font(.system(size: 14)).offset(x: 16, y: 9) }
                folder("Shark", tint: .blue) { Text(verbatim: "🦈") }
            }
            HStack(spacing: 8) {
                ForEach([Color.red, .orange, .yellow, .green, .teal, .blue, .purple, .brown], id: \.self) {
                    Circle().fill($0.gradient).frame(width: 14, height: 14)
                }
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center)).frame(width: 14, height: 14)
            }
        }
    }

    private func folder(_ name: String, tint: Color, @ViewBuilder badge: () -> some View) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.system(size: 58))
                .foregroundStyle(tint.gradient)
                .overlay { badge().font(.system(size: 20)).foregroundStyle(.white.opacity(0.9)).offset(y: 4) }
            Text(verbatim: name).font(.system(size: 11))
        }
    }

    private var eject: some View {
        MockWindow(width: 260) {
            VStack(alignment: .leading, spacing: 9) {
                MockFileRow(symbol: "internaldrive", name: "Macintosh HD")
                ejectRow("externaldrive", "Backup", highlighted: true)
                ejectRow("opticaldiscdrive", "Installer")
            }
        }
    }

    private func ejectRow(_ symbol: String, _ name: String, highlighted: Bool = false) -> some View {
        HStack(spacing: 0) {
            MockFileRow(symbol: symbol, name: name)
            Image(systemName: "eject").font(.system(size: 11, weight: .medium)).foregroundStyle(highlighted ? Color.accentColor : .secondary)
        }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(highlighted ? 0.15 : 0)).padding(.horizontal, -6))
    }

    private var packageContents: some View {
        HStack(spacing: 14) {
            VStack(spacing: 10) {
                Image(systemName: "app.fill").font(.system(size: 52)).foregroundStyle(Color.accentColor.gradient)
                MockButton(title: L10n.text("Show Package Contents"), prominent: true)
            }
            Image(systemName: "arrow.forward").foregroundStyle(.secondary)
            MockWindow(width: 200) {
                VStack(alignment: .leading, spacing: 8) {
                    MockFileRow(symbol: "folder.fill", name: "Contents")
                    MockFileRow(symbol: "folder.fill", name: "MacOS").padding(.leading, 14)
                    MockFileRow(symbol: "folder.fill", name: "Resources").padding(.leading, 14)
                    MockFileRow(symbol: "doc.text", name: "Info.plist").padding(.leading, 14)
                }
            }
        }
    }

    private var copy: some View {
        HStack(spacing: 14) {
            MockWindow(width: 190) {
                VStack(alignment: .leading, spacing: 9) {
                    MockFileRow(symbol: "lock.fill", name: "Contracts")
                    MockFileRow(symbol: "desktopcomputer", name: "Windows 11")
                    MockFileRow(symbol: "eye", name: "Archive")
                }
            }
            Image(systemName: "arrow.forward").foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.secondary)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.white, .green).offset(x: 8, y: 6)
                    }
                Text(verbatim: "Backup").font(.system(size: 11))
            }
            .frame(width: 100)
        }
    }

    private var sidebar: some View {
        MockWindow(width: 330) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 9) {
                    MockFileRow(symbol: "clock", name: L10n.text("Recents"))
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.15)).padding(.horizontal, -6))
                    MockFileRow(symbol: "menubar.dock.rectangle", name: L10n.text("Desktop"))
                    MockFileRow(symbol: "doc", name: L10n.text("Documents"))
                    MockFileRow(symbol: "arrow.down.circle", name: L10n.text("Downloads"))
                }
                .frame(width: 130)
                Divider()
                VStack(alignment: .leading, spacing: 14) {
                    MockBar(fraction: 0.8)
                    MockBar(fraction: 0.55)
                    MockBar(fraction: 0.7)
                    MockBar(fraction: 0.45)
                }
                .padding(.top, 8)
            }
            .frame(height: 112)
        }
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
