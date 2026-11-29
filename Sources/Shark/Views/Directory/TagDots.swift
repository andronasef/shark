import SwiftUI

/// Finder-style colored dots for an item's tags: at most three, then "+N". Reads as one accessible element.
struct TagDots: View {
    let tags: [FileTag]
    var size: CGFloat = 7   // DESIGN.md: 7 pt circles
    static let limit = 3

    static func label(_ tags: [FileTag]) -> String {
        L10n.format("Tags: %@", tags.map(\.displayName).joined(separator: ", "))
    }

    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: -size * 0.3) {
                ForEach(Array(tags.prefix(Self.limit).enumerated()), id: \.offset) { _, tag in
                    Circle().fill(tag.swiftUIColor)
                        .frame(width: size, height: size)
                        .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1))
                }
                if tags.count > Self.limit {
                    Text("+\(tags.count - Self.limit)")
                        .font(.system(size: size, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.leading, size * 0.5)
                }
            }
            .help(tags.map(\.displayName).joined(separator: ", "))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.label(tags))
        }
    }
}
