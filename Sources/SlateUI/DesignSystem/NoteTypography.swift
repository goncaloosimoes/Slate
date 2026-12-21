import AppKit
import CoreText
import SwiftUI

public enum NoteFontFamily: String, CaseIterable, Identifiable, Sendable {
    case system
    case serif
    case rounded
    case avenir
    case mono

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "System"
        case .serif: "Serif"
        case .rounded: "Rounded"
        case .avenir: "Avenir"
        case .mono: "JetBrains Mono"
        }
    }

    public func nsFont(size: CGFloat) -> NSFont {
        switch self {
        case .system:
            return NSFont.systemFont(ofSize: size, weight: .regular)
        case .serif:
            let base = NSFont.systemFont(ofSize: size, weight: .regular)
            if let descriptor = base.fontDescriptor.withDesign(.serif),
               let font = NSFont(descriptor: descriptor, size: size) {
                return font
            }
            return NSFont(name: "Georgia", size: size) ?? base
        case .rounded:
            let base = NSFont.systemFont(ofSize: size, weight: .regular)
            if let descriptor = base.fontDescriptor.withDesign(.rounded),
               let font = NSFont(descriptor: descriptor, size: size) {
                return font
            }
            return base
        case .avenir:
            return NSFont(name: "Avenir Next", size: size)
                ?? NSFont(name: "Avenir", size: size)
                ?? NSFont.systemFont(ofSize: size, weight: .regular)
        case .mono:
            return NoteTypography.jetBrainsMono(size: size)
        }
    }
}

public enum NoteLineSpacing: String, CaseIterable, Identifiable, Sendable {
    case compact
    case comfortable
    case relaxed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: "Compact"
        case .comfortable: "Comfortable"
        case .relaxed: "Relaxed"
        }
    }

    public var extraPoints: CGFloat {
        switch self {
        case .compact: 2
        case .comfortable: 5
        case .relaxed: 9
        }
    }
}

public enum NoteTypography {
    /// JetBrains Mono is bundled with the app so code blocks look the same on
    /// every Mac. It is registered lazily, before the first font lookup.
    private static let registerBundledFonts: Void = {
        let extensions = ["ttf", "otf"]
        var urls: [URL] = []
        for ext in extensions {
            urls += Bundle.module.urls(forResourcesWithExtension: ext, subdirectory: "Fonts") ?? []
            urls += Bundle.module.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
        }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    private static let jetBrainsCandidates = [
        "JetBrainsMono-Regular",
        "JetBrains Mono",
        "JetBrainsMonoNL-Regular",
        "JetBrainsMonoNerdFontMono-Regular",
        "JetBrainsMonoNerdFont-Regular",
        "JetBrainsMonoNLNerdFontMono-Regular"
    ]

    private static let jetBrainsBoldCandidates = [
        "JetBrainsMono-SemiBold",
        "JetBrainsMono-Bold",
        "JetBrainsMonoNerdFontMono-SemiBold",
        "JetBrainsMonoNerdFontMono-Bold",
        "JetBrainsMonoNerdFont-SemiBold"
    ]

    public static func jetBrainsMono(size: CGFloat, bold: Bool = false) -> NSFont {
        _ = registerBundledFonts
        let candidates = bold ? jetBrainsBoldCandidates : jetBrainsCandidates
        for name in candidates {
            if let font = NSFont(name: name, size: size) {
                return font
            }
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }
}
