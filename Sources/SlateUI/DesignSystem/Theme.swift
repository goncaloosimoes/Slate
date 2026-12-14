import SwiftUI
import SlateCore

// MARK: - Appearance

public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }
}

public enum AccentChoice: String, CaseIterable, Identifiable, Sendable {
    case iris
    case ocean
    case moss
    case amber
    case rose

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .iris: "Iris"
        case .ocean: "Ocean"
        case .moss: "Moss"
        case .amber: "Amber"
        case .rose: "Rose"
        }
    }

    public func hex(dark: Bool) -> String {
        switch (self, dark) {
        case (.iris, true): "#8B8EFB"
        case (.iris, false): "#5B5FE0"
        case (.ocean, true): "#55B8EA"
        case (.ocean, false): "#0A7EA4"
        case (.moss, true): "#63CE92"
        case (.moss, false): "#16875B"
        case (.amber, true): "#E9B75D"
        case (.amber, false): "#A86D0D"
        case (.rose, true): "#F292A6"
        case (.rose, false): "#C2415A"
        }
    }
}

// MARK: - Palette

public struct SlatePalette {
    public let background: Color
    public let sidebar: Color
    public let surface: Color
    public let raised: Color
    public let hover: Color
    public let border: Color
    public let borderStrong: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textTertiary: Color
    public let textDisabled: Color
    public let success: Color
    public let warning: Color
    public let danger: Color
    public let info: Color
    public let onAccent: Color

    public static let dark = SlatePalette(
        background: Color(hex: "#0B0C0E"),
        sidebar: Color(hex: "#101114"),
        surface: Color(hex: "#15171B"),
        raised: Color(hex: "#1B1E23"),
        hover: Color(hex: "#202329"),
        border: Color(hex: "#24272D"),
        borderStrong: Color(hex: "#30343C"),
        textPrimary: Color(hex: "#ECEFF3"),
        textSecondary: Color(hex: "#969CA7"),
        textTertiary: Color(hex: "#666D79"),
        textDisabled: Color(hex: "#464C55"),
        success: Color(hex: "#4EC98B"),
        warning: Color(hex: "#E6B450"),
        danger: Color(hex: "#F06A63"),
        info: Color(hex: "#65A9F3"),
        onAccent: Color(hex: "#0B0C0E")
    )

    public static let light = SlatePalette(
        background: Color(hex: "#F7F7F9"),
        sidebar: Color(hex: "#EEF0F3"),
        surface: Color(hex: "#FFFFFF"),
        raised: Color(hex: "#F3F4F6"),
        hover: Color(hex: "#E7E9ED"),
        border: Color(hex: "#DFE2E7"),
        borderStrong: Color(hex: "#C9CDD4"),
        textPrimary: Color(hex: "#191B1F"),
        textSecondary: Color(hex: "#616875"),
        textTertiary: Color(hex: "#8B929E"),
        textDisabled: Color(hex: "#B3B8C1"),
        success: Color(hex: "#178A58"),
        warning: Color(hex: "#A66B00"),
        danger: Color(hex: "#C63C35"),
        info: Color(hex: "#0C6DB3"),
        onAccent: Color(hex: "#FFFFFF")
    )
}

// MARK: - Theme

public struct SlateTheme {
    public let appearance: AppearanceMode
    public let isDark: Bool
    public let accentChoice: AccentChoice
    public let palette: SlatePalette
    public let accent: Color

    public init(appearance: AppearanceMode, isDark: Bool, accentChoice: AccentChoice) {
        self.appearance = appearance
        self.isDark = isDark
        self.accentChoice = accentChoice
        palette = isDark ? .dark : .light
        accent = Color(hex: accentChoice.hex(dark: isDark))
    }

    public static func resolve(
        appearance: AppearanceMode,
        system: ColorScheme,
        accent: AccentChoice
    ) -> SlateTheme {
        switch appearance {
        case .dark:
            SlateTheme(appearance: .dark, isDark: true, accentChoice: accent)
        case .light:
            SlateTheme(appearance: .light, isDark: false, accentChoice: accent)
        case .system:
            SlateTheme(appearance: .system, isDark: system == .dark, accentChoice: accent)
        }
    }

    public var accentSoft: Color { accent.opacity(isDark ? 0.16 : 0.11) }
    public var accentFaint: Color { accent.opacity(isDark ? 0.10 : 0.07) }
    public var selectionBorder: Color { accent.opacity(isDark ? 0.24 : 0.18) }
}

private struct SlateThemeKey: EnvironmentKey {
    static let defaultValue = SlateTheme(appearance: .dark, isDark: true, accentChoice: .iris)
}

public extension EnvironmentValues {
    var slateTheme: SlateTheme {
        get { self[SlateThemeKey.self] }
        set { self[SlateThemeKey.self] = newValue }
    }
}

// MARK: - Color helpers

public extension Color {
    init(hex: String) {
        let normalized = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: normalized).scanHexInt64(&value)
        let red, green, blue, alpha: Double
        switch normalized.count {
        case 8:
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255
        default:
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

public extension NSColor {
    convenience init(hex: String) {
        let color = Color(hex: hex)
        self.init(color)
    }
}
