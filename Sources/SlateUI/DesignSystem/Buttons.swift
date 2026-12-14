import SwiftUI

public struct SlateIconButton: View {
    public var systemImage: String
    public var help: String
    public var size: CGFloat
    public var isActive: Bool
    public var action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    public init(
        systemImage: String,
        help: String,
        size: CGFloat = SlateLayout.headerControlSize,
        isActive: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.help = help
        self.size = size
        self.isActive = isActive
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(background)
                )
                .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .help(help)
        .accessibilityLabel(help)
    }

    private var iconColor: Color {
        if isActive { return theme.accent }
        return isHovered ? theme.palette.textPrimary : theme.palette.textSecondary
    }

    private var background: Color {
        if isActive { return theme.accentSoft }
        return isHovered ? theme.palette.hover : .clear
    }
}

public enum SlateButtonKind {
    case primary
    case secondary
    case quiet
    case destructive
}

public struct SlateButton: View {
    public var title: String
    public var systemImage: String?
    public var kind: SlateButtonKind
    public var isSmall: Bool
    public var isFullWidth: Bool
    public var action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        kind: SlateButtonKind = .secondary,
        isSmall: Bool = false,
        isFullWidth: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.kind = kind
        self.isSmall = isSmall
        self.isFullWidth = isFullWidth
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: isSmall ? 11 : 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: isSmall ? 12 : 13, weight: .medium))
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, isSmall ? 10 : 12)
            .frame(height: isSmall ? 26 : 30)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .accessibilityLabel(title)
    }

    private var foreground: Color {
        switch kind {
        case .primary: theme.palette.onAccent
        case .secondary: theme.palette.textPrimary
        case .quiet: theme.palette.textSecondary
        case .destructive: theme.palette.danger
        }
    }

    private var background: Color {
        switch kind {
        case .primary:
            isHovered ? theme.accent.opacity(0.88) : theme.accent
        case .secondary:
            isHovered ? theme.palette.hover : theme.palette.raised
        case .quiet:
            isHovered ? theme.palette.hover : .clear
        case .destructive:
            theme.palette.danger.opacity(isHovered ? 0.2 : 0.12)
        }
    }

    private var border: Color {
        switch kind {
        case .primary: .clear
        case .secondary: theme.palette.border
        case .quiet: .clear
        case .destructive: theme.palette.danger.opacity(0.32)
        }
    }
}
