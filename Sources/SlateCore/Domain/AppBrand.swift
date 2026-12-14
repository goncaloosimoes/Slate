import Foundation

/// Central place for product naming. Everything user-facing should read from
/// here so rebranding the app is a one-file change.
public enum AppBrand {
    public static let name = "Slate"
    public static let tagline = "A quieter place to get things done."
    public static let shortDescription = "Tasks, notes and momentum — kept locally on your Mac."
    public static let bundleIdentifier = "dev.slate.app"
    public static let storageFolderName = "Slate"
    public static let defaultAccentName = "Iris"

    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    public static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
