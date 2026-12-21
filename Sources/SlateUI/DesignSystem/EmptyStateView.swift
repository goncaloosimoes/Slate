import SwiftUI

public struct EmptyStateView: View {
    public var systemImage: String
    public var title: String
    public var message: String
    public var actionTitle: String?
    public var action: (() -> Void)?
    public var usesSlateGlyph: Bool

    @Environment(\.slateTheme) private var theme

    public init(
        systemImage: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil,
        usesSlateGlyph: Bool = false
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
        self.usesSlateGlyph = usesSlateGlyph
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .fill(theme.palette.surface)
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
                if usesSlateGlyph {
                    SlateGlyph(size: 32)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(theme.accent)
                }
            }
            .frame(width: 54, height: 54)

            Text(title)
                .font(SlateFont.emptyTitle)
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, SlateSpacing.xxl)

            Text(message)
                .font(SlateFont.emptyBody)
                .foregroundStyle(theme.palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2.5)
                .frame(maxWidth: 360)
                .padding(.top, SlateSpacing.sm)

            if let actionTitle, let action {
                SlateButton(actionTitle, kind: .secondary, isSmall: true, action: action)
                    .padding(.top, SlateSpacing.xl)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 26)
        .accessibilityElement(children: .contain)
    }
}
