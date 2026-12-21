import SwiftUI

public struct SlateTextInput: View {
    @Binding private var text: String
    private let placeholder: String
    private let systemImage: String?
    private let onSubmit: (() -> Void)?

    @Environment(\.slateTheme) private var theme
    @FocusState private var isFocused: Bool

    public init(
        _ placeholder: String,
        text: Binding<String>,
        systemImage: String? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        _text = text
        self.systemImage = systemImage
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: SlateSpacing.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.palette.textTertiary)
            }

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(SlateFont.body)
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isFocused)
                .onSubmit { onSubmit?() }

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.palette.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(isFocused ? theme.accent.opacity(0.7) : theme.palette.border, lineWidth: 1)
        )
        .animation(SlateMotion.hover, value: isFocused)
    }
}

public struct SlateSearchField: View {
    @Binding private var text: String
    private let placeholder: String
    private let showsShortcut: Bool

    @Environment(\.slateTheme) private var theme
    @FocusState private var isFocused: Bool

    public init(
        _ placeholder: String = "Search",
        text: Binding<String>,
        showsShortcut: Bool = true
    ) {
        self.placeholder = placeholder
        self.showsShortcut = showsShortcut
        _text = text
    }

    public var body: some View {
        HStack(spacing: SlateSpacing.md) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.palette.textTertiary)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(SlateFont.body)
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.palette.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            } else if showsShortcut {
                Text("⌘K")
                    .font(SlateFont.micro)
                    .foregroundStyle(theme.palette.textDisabled)
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(isFocused ? theme.accent.opacity(0.7) : theme.palette.border, lineWidth: 1)
        )
        .animation(SlateMotion.hover, value: isFocused)
    }
}
