import SwiftUI

public enum SlateFont {
    public static func display(_ size: CGFloat = 26) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    public static let pageTitle = Font.system(size: 20, weight: .semibold)
    public static let sectionTitle = Font.system(size: 13, weight: .semibold)
    public static let body = Font.system(size: 13, weight: .regular)
    public static let bodyMedium = Font.system(size: 13, weight: .medium)
    public static let small = Font.system(size: 12, weight: .regular)
    public static let smallMedium = Font.system(size: 12, weight: .medium)
    public static let caption = Font.system(size: 11, weight: .regular)
    public static let captionMedium = Font.system(size: 11, weight: .medium)
    public static let micro = Font.system(size: 11, weight: .medium)
    public static let nav = Font.system(size: 13, weight: .medium)
    public static let emptyTitle = Font.system(size: 16, weight: .semibold)
    public static let emptyBody = Font.system(size: 13, weight: .regular)
    public static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)
    public static let monoSmall = Font.system(size: 11, weight: .regular, design: .monospaced)
}

public enum SlateSpacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 6
    public static let md: CGFloat = 8
    public static let lg: CGFloat = 12
    public static let xl: CGFloat = 16
    public static let xxl: CGFloat = 20
    public static let xxxl: CGFloat = 24
    public static let huge: CGFloat = 32
    public static let massive: CGFloat = 48
}

public enum SlateRadius {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 6
    public static let md: CGFloat = 8
    public static let lg: CGFloat = 10
    public static let xl: CGFloat = 14
}

public enum SlateLayout {
    public static let sidebarWidth: CGFloat = 240
    public static let sidebarMinWidth: CGFloat = 200
    public static let sidebarMaxWidth: CGFloat = 360
    public static let taskInspectorWidth: CGFloat = 340
    public static let taskInspectorMinWidth: CGFloat = 300
    public static let taskInspectorMaxWidth: CGFloat = 520
    public static let rowHeight: CGFloat = 32
    public static let pageHorizontal: CGFloat = 24
    public static let pageTopInset: CGFloat = 32
    public static let headerControlSize: CGFloat = 28
    public static let minWindowWidth: CGFloat = 900
    public static let minWindowHeight: CGFloat = 600
    public static let settingsWidth: CGFloat = 760
    public static let settingsHeight: CGFloat = 540
}

public enum SlateMotion {
    public static let hover = Animation.easeOut(duration: 0.12)
    public static let selection = Animation.easeOut(duration: 0.16)
    public static let sidebar = Animation.easeInOut(duration: 0.2)
    public static let content = Animation.easeOut(duration: 0.18)
}
