import SwiftUI

public struct SlateCard<Content: View>: View {
    public var padding: CGFloat
    @ViewBuilder public var content: Content

    @Environment(\.slateTheme) private var theme

    public init(padding: CGFloat = SlateSpacing.xl, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .fill(theme.palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
            )
    }
}

public struct SettingsSection<Content: View>: View {
    public var title: String
    public var subtitle: String?
    @ViewBuilder public var content: Content

    @Environment(\.slateTheme) private var theme

    public init(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(SlateFont.sectionTitle)
                    .foregroundStyle(theme.palette.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 0) {
                content
            }
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .fill(theme.palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
            )
        }
    }
}

public struct SettingsRow<Control: View>: View {
    public var title: String
    public var subtitle: String?
    public var systemImage: String?
    public var showsTopDivider: Bool
    @ViewBuilder public var control: Control

    @Environment(\.slateTheme) private var theme

    public init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        showsTopDivider: Bool = false,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.showsTopDivider = showsTopDivider
        self.control = control()
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showsTopDivider {
                Rectangle()
                    .fill(theme.palette.border)
                    .frame(height: 1)
                    .padding(.leading, systemImage == nil ? SlateSpacing.xl : 44)
            }

            HStack(alignment: .center, spacing: SlateSpacing.lg) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.palette.textTertiary)
                        .frame(width: 18, height: 18)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(SlateFont.small)
                            .foregroundStyle(theme.palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: SlateSpacing.lg)
                control
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
            .frame(minHeight: 44)
        }
    }
}
