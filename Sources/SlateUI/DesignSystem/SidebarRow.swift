import SwiftUI

public struct SidebarRow: View {
    public var title: String
    public var systemImage: String
    public var count: Int
    public var isSelected: Bool
    public var action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    public init(
        title: String,
        systemImage: String,
        count: Int = 0,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.count = count
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: systemImage)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSelected ? theme.accent : theme.palette.textTertiary)
                    .frame(width: 16, height: 16)

                Text(title)
                    .font(SlateFont.nav)
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: SlateSpacing.xs)

                if count > 0 {
                    CountBadge(count: count, emphasized: isSelected)
                }
            }
            .padding(.horizontal, SlateSpacing.md)
            .frame(height: SlateLayout.rowHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(backgroundColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier("sidebar.\(title.lowercased().replacingOccurrences(of: " ", with: "-"))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var backgroundColor: Color {
        if isSelected { return theme.accentSoft }
        if isHovered { return theme.palette.hover.opacity(theme.isDark ? 0.7 : 1) }
        return .clear
    }
}

public struct CountBadge: View {
    public var count: Int
    public var emphasized: Bool

    @Environment(\.slateTheme) private var theme

    public init(count: Int, emphasized: Bool = false) {
        self.count = count
        self.emphasized = emphasized
    }

    public var body: some View {
        Text(count > 999 ? "999+" : "\(count)")
            .font(SlateFont.captionMedium)
            .monospacedDigit()
            .foregroundStyle(emphasized ? theme.accent : theme.palette.textTertiary)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 16)
            .background(
                Capsule(style: .continuous)
                    .fill(emphasized ? theme.accent.opacity(theme.isDark ? 0.18 : 0.12) : theme.palette.raised)
            )
            .accessibilityLabel("\(count) items")
    }
}

public struct SidebarSectionLabel: View {
    public var title: String
    public var trailingSymbol: String?
    public var trailingHelp: String?
    public var trailingAction: (() -> Void)?

    @Environment(\.slateTheme) private var theme

    public init(
        _ title: String,
        trailingSymbol: String? = nil,
        trailingHelp: String? = nil,
        trailingAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.trailingSymbol = trailingSymbol
        self.trailingHelp = trailingHelp
        self.trailingAction = trailingAction
    }

    public var body: some View {
        HStack(spacing: SlateSpacing.xs) {
            Text(title.uppercased())
                .font(SlateFont.micro)
                .tracking(0.7)
                .foregroundStyle(theme.palette.textTertiary)
            Spacer(minLength: 0)
            if let trailingSymbol, let trailingAction {
                SlateIconButton(
                    systemImage: trailingSymbol,
                    help: trailingHelp ?? "",
                    size: 20,
                    action: trailingAction
                )
            }
        }
        .padding(.horizontal, SlateSpacing.md)
        .padding(.top, SlateSpacing.xxl)
        .padding(.bottom, SlateSpacing.xs)
        .accessibilityAddTraits(.isHeader)
    }
}
