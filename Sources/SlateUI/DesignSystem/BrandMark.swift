import SwiftUI

/// Layered strata form the Slate mark. The mark is intentionally simple so it
/// still reads at 16pt in the sidebar and at 1024pt as an app icon.
public struct BrandMark: View {
    public var size: CGFloat

    public init(size: CGFloat = 24) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(accent)

            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: max(0.5, size * 0.015))

            VStack(alignment: .leading, spacing: size * 0.09) {
                Capsule().fill(.white.opacity(0.96)).frame(width: size * 0.48, height: size * 0.085)
                Capsule().fill(.white.opacity(0.62)).frame(width: size * 0.34, height: size * 0.085)
                Capsule().fill(.white.opacity(0.34)).frame(width: size * 0.21, height: size * 0.085)
            }
            .frame(width: size * 0.48, alignment: .leading)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @Environment(\.slateTheme) private var theme
    private var accent: Color { theme.accent }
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
