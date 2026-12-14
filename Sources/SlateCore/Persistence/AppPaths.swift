import Foundation

public struct AppPaths: Sendable {
    public let rootDirectory: URL
    public let databaseURL: URL
    public let attachmentsDirectory: URL

    public init(rootDirectory: URL, fileManager: FileManager = .default) throws {
        self.rootDirectory = rootDirectory
        databaseURL = rootDirectory.appendingPathComponent("library.sqlite", isDirectory: false)
        attachmentsDirectory = rootDirectory.appendingPathComponent("Attachments", isDirectory: true)

        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootDirectory.path)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: attachmentsDirectory.path)
    }

    public static func live(fileManager: FileManager = .default) throws -> AppPaths {
        guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw CocoaError(.fileNoSuchFile)
        }
        let root = support.appendingPathComponent(AppBrand.storageFolderName, isDirectory: true)
        return try AppPaths(rootDirectory: root, fileManager: fileManager)
    }

    public static func temporary(fileManager: FileManager = .default) throws -> AppPaths {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("Slate-\(UUID().uuidString)", isDirectory: true)
        return try AppPaths(rootDirectory: root, fileManager: fileManager)
    }

    public func remove(fileManager: FileManager = .default) throws {
        if fileManager.fileExists(atPath: rootDirectory.path) {
            try fileManager.removeItem(at: rootDirectory)
        }
    }
}
