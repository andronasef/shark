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
        case .themes: themes
        case .archives: archives
        case .views: views
        case .splits: splits
        case .folderIcons: folderIcons
        }
    }

    private var themes: some View {
        HStack(spacing: 16) {
            themeCard("Midnight", sidebar: "3A3F72", content: "1E2033", accent: "4D8DFF", selected: true)
            themeCard("Ocean", sidebar: "CFE6F8", content: "FAFDFF", accent: "0A8FD6")
            themeCard("Dracula", sidebar: "21222C", content: "282A36", accent: "BD93F9")
        }
    }

    private func themeCard(_ name: String, sidebar: String, content: String, accent: String, selected: Bool = false) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                Color(hex: sidebar).frame(width: 34)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<4, id: \.self) { row in
                        Capsule().fill(row == 1 ? Color(hex: accent) : Color.gray.opacity(0.35)).frame(width: row == 1 ? 56 : 48, height: 6)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(hex: content))
            }
            .frame(width: 130, height: 90)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 2.5 : 1))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Color.accentColor).padding(4)
                }
            }
            Text(verbatim: name).font(.system(size: 11, weight: selected ? .semibold : .regular))
        }
    }

    private var archives: some View {
        VStack(spacing: 14) {
            MockWindow(width: 300) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: "archivebox.fill").foregroundStyle(.brown)
                        Text(verbatim: "Trip.zip").font(.system(size: 11, weight: .semibold))
                    }
                    Divider()
                    MockFileRow(symbol: "folder.fill", name: "Day 1", trailing: "--")
                    MockFileRow(symbol: "photo", name: "beach.jpg", trailing: "3.2 MB")
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.2)))
                    MockFileRow(symbol: "doc.text", name: "notes.txt", trailing: "2 KB")
                }
            }
            HStack(spacing: 6) {
                MockPill(title: "ZIP", selected: true)
                MockPill(title: "7z")
                MockPill(title: "tar.gz")
                MockPill(title: "tar.xz")
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private var views: some View {
        HStack(alignment: .top, spacing: 14) {
            viewCard(L10n.text("Mosaic")) {
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        MiniPhoto(style: .sunset).frame(width: 58)
                        MiniPhoto(style: .day)
                    }
                    HStack(spacing: 3) {
                        MiniPhoto(style: .beach)
                        MiniPhoto(style: .night).frame(width: 36)
                        MiniPhoto(style: .forest)
                    }
                    HStack(spacing: 3) {
                        MiniPhoto(style: .forest).frame(width: 40)
                        MiniPhoto(style: .sunset)
                        MiniPhoto(style: .day).frame(width: 30)
                    }
                }
            }
            viewCard(L10n.text("Disk Usage")) {
                HStack(spacing: 2) {
                    usageTile("46%", hex: "4F7DF3").frame(width: 58)
                    VStack(spacing: 2) {
                        usageTile("24%", hex: "8B6CF0")
                        HStack(spacing: 2) {
                            usageTile("18%", hex: "2FB5A3")
                            usageTile("12%", hex: "F0A23B")
                        }
                    }
                }
            }
            viewCard(L10n.text("List")) {
                VStack(alignment: .leading, spacing: 7) {
                    treeRow("Photos", depth: 0, open: true)
                    treeRow("2025", depth: 1, open: false)
                    treeRow("beach.jpg", depth: 1, open: nil)
                    treeRow("Music", depth: 0, open: false)
                }
            }
        }
    }

    /// The same window size for all three, so the views compare side by side.
    private func viewCard(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 6) {
            MockWindow(width: 150) {
                content().frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 96, alignment: .topLeading)
            }
            Text(title).font(.system(size: 11))
        }
    }

    private func usageTile(_ percent: String, hex: String) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color(hex: hex).gradient)
            .overlay(alignment: .topLeading) {
                Text(verbatim: percent).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white).padding(4)
            }
    }

    private func treeRow(_ name: String, depth: Int, open: Bool?) -> some View {
        HStack(spacing: 3) {
            Spacer().frame(width: CGFloat(depth) * 10)
            Image(systemName: "chevron.right")
                .font(.system(size: 7, weight: .semibold))
                .rotationEffect(.degrees(open == true ? 90 : 0))
                .opacity(open == nil ? 0 : 1)
                .frame(width: 8)
            Image(systemName: open == nil ? "photo" : "folder.fill").font(.system(size: 9)).foregroundStyle(Color.accentColor)
            Text(verbatim: name).font(.system(size: 9)).lineLimit(1)
        }
    }

    private var splits: some View {
        MockWindow(width: 360) {
            HStack(spacing: 6) {
                pane(active: true)
                VStack(spacing: 6) {
                    pane(active: false)
                    pane(active: false)
                }
            }
            .frame(height: 140)
        }
    }

    private func pane(active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Circle().fill(active ? Color.accentColor : Color.secondary.opacity(0.4)).frame(width: 5, height: 5)
                Capsule().fill(.quaternary).frame(width: 40, height: 5)
                Spacer()
                Image(systemName: "rectangle.split.2x1").font(.system(size: 8)).foregroundStyle(.secondary)
                Image(systemName: "xmark").font(.system(size: 7)).foregroundStyle(.secondary)
            }
            .padding(5)
            .background(active ? Color.accentColor.opacity(0.14) : Color.clear)
            VStack(alignment: .leading, spacing: 5) {
                MockBar(fraction: 0.7)
                MockBar(fraction: 0.5)
                MockBar(fraction: 0.6)
            }
            .padding(.horizontal, 6)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(active ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: active ? 2 : 0.5))
        .shadow(color: active ? Color.accentColor.opacity(0.55) : .clear, radius: 6)
    }

    private var folderIcons: some View {
        HStack(spacing: 22) {
            folder("Ideas", tint: .orange) { Image(systemName: "lightbulb.fill") }
            folder("Music", tint: .purple) { Image(systemName: "music.note") }
            folder("Photos", tint: .green) { Image(systemName: "camera.fill") }
            folder("Shark", tint: .blue) { Text(verbatim: "🦈") }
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
}

/// A tiny landscape photo: sky, sun and hills, so a mock reads as pictures without shipping real ones.
private struct MiniPhoto: View {
    enum Style { case sunset, day, night, beach, forest }
    let style: Style

    private var colors: (sky: [String], sun: String, hill: String) {
        switch style {
        case .sunset: (["F6B26B", "E8677C"], "FFE08A", "7A4E8C")
        case .day: (["7FC4F5", "CDE9FB"], "FFFFFF", "5DAE6B")
        case .night: (["1D2B53", "3B4A80"], "F2EFD0", "141C38")
        case .beach: (["6FD3E8", "BDEEF5"], "FFF3B0", "E9CF95")
        case .forest: (["B5E3C7", "E6F5EA"], "FFFFFF", "2F7D57")
        }
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: colors.sky.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(hex: colors.sun)).frame(width: h * 0.3).position(x: w * 0.74, y: h * 0.3)
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: w * 0.3, y: h * 0.5))
                    p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.75))
                    p.addLine(to: CGPoint(x: w * 0.8, y: h * 0.55))
                    p.addLine(to: CGPoint(x: w, y: h * 0.8))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                }
                .fill(Color(hex: colors.hill))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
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
