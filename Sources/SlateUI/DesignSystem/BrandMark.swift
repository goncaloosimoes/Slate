import SwiftUI

/// The Slate artwork changes with the appearance so it stays legible on both
/// dark and light surfaces.
public struct BrandMark: View {
    public var size: CGFloat

    public init(size: CGFloat = 24) {
        self.size = size
    }

    public var body: some View {
        Image(iconName, bundle: .module)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(theme.palette.border.opacity(0.6), lineWidth: max(0.5, size * 0.015))
            )
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @Environment(\.slateTheme) private var theme
    private var iconName: String {
        theme.isDark ? "SlateIconDark" : "SlateIconLight"
    }
}

public struct SlateGlyph: View {
    public var size: CGFloat

    public init(size: CGFloat = 24) {
        self.size = size
    }

    public var body: some View {
        Text("S")
            .font(.system(size: size * 0.58, weight: .semibold, design: .rounded))
            .foregroundStyle(theme.accent)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @Environment(\.slateTheme) private var theme
}

public struct ProjectGlyph: View {
    public var symbolName: String
    public var color: Color
    public var size: CGFloat

    public init(symbolName: String, color: Color, size: CGFloat = 20) {
        self.symbolName = symbolName
        self.color = color
        self.size = size
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(color.opacity(0.16))
            .overlay {
                Image(systemName: symbolName)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(color)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
