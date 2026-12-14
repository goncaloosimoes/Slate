import Foundation
import UniformTypeIdentifiers

public struct StoredAttachment: Equatable, Sendable {
    public var fileName: String
    public var originalName: String
    public var uti: String
    public var byteSize: Int64
    public var relativePath: String
    public var kind: AttachmentKind

    public init(
        fileName: String,
        originalName: String,
        uti: String,
        byteSize: Int64,
        relativePath: String,
        kind: AttachmentKind
    ) {
        self.fileName = fileName
        self.originalName = originalName
        self.uti = uti
        self.byteSize = byteSize
        self.relativePath = relativePath
        self.kind = kind
    }
}

public enum AttachmentStoreError: LocalizedError {
    case unreadableSource
    case invalidRelativePath
    case copyFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableSource: "The file could not be read."
        case .invalidRelativePath: "The attachment path is invalid."
        case let .copyFailed(message): "The file could not be copied: \(message)"
        }
    }
}

public protocol AttachmentFileStore: Sendable {
    var rootURL: URL { get }
    func importFile(from sourceURL: URL) throws -> StoredAttachment
    func importData(_ data: Data, originalName: String, uti: String?) throws -> StoredAttachment
    func read(relativePath: String) throws -> Data
    func fileURL(forRelativePath relativePath: String) throws -> URL
    func remove(relativePath: String) throws
    func exists(relativePath: String) -> Bool
    func stashForUndo(relativePath: String) throws -> String?
    func restoreFromUndo(stashName: String, toRelativePath relativePath: String) throws
    func purgeUndoStash(stashName: String)
}

/// Copies imported files into an application-managed directory. Only relative
/// paths are stored in the database, keeping large binary content out of it and
/// making future sync of metadata feasible.
public final class FileAttachmentStore: AttachmentFileStore, @unchecked Sendable {
    public let rootURL: URL
    private let fileManager: FileManager

    public init(rootURL: URL, fileManager: FileManager = .default) throws {
        self.rootURL = rootURL
        self.fileManager = fileManager
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    public func importFile(from sourceURL: URL) throws -> StoredAttachment {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let values = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .nameKey, .isRegularFileKey])
        guard values.isRegularFile != false else { throw AttachmentStoreError.unreadableSource }

        let originalName = values.name ?? sourceURL.lastPathComponent
        let rawExtension = sourceURL.pathExtension
        let probedUTI = try? sourceURL.resourceValues(forKeys: [.typeIdentifierKey]).typeIdentifier
        let uti = probedUTI
            ?? UTType(filenameExtension: rawExtension)?.identifier
            ?? "public.data"
        let kind = AttachmentKind(uti: uti, fallbackExtension: rawExtension)
        let byteSize = Int64(values.fileSize ?? 0)

        let containerName = UUID().uuidString
        let containerURL = rootURL.appendingPathComponent(containerName, isDirectory: true)
        try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true)

        let safeName = Self.sanitizedFileName(originalName)
        let destination = containerURL.appendingPathComponent(safeName, isDirectory: false)
        do {
            try fileManager.copyItem(at: sourceURL, to: destination)
        } catch {
            try? fileManager.removeItem(at: containerURL)
            throw AttachmentStoreError.copyFailed(error.localizedDescription)
        }

        return StoredAttachment(
            fileName: safeName,
            originalName: originalName,
            uti: uti,
            byteSize: byteSize,
            relativePath: "\(containerName)/\(safeName)",
            kind: kind
        )
    }

    public func importData(_ data: Data, originalName: String, uti: String?) throws -> StoredAttachment {
        let rawExtension = (originalName as NSString).pathExtension
        let resolvedUTI = uti
            ?? UTType(filenameExtension: rawExtension)?.identifier
            ?? "public.data"
        let kind = AttachmentKind(uti: resolvedUTI, fallbackExtension: rawExtension)

        let containerName = UUID().uuidString
        let containerURL = rootURL.appendingPathComponent(containerName, isDirectory: true)
        try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true)

        let safeName = Self.sanitizedFileName(originalName)
        let destination = containerURL.appendingPathComponent(safeName, isDirectory: false)
        do {
            try data.write(to: destination, options: .atomic)
        } catch {
            try? fileManager.removeItem(at: containerURL)
            throw AttachmentStoreError.copyFailed(error.localizedDescription)
        }

        return StoredAttachment(
            fileName: safeName,
            originalName: originalName,
            uti: resolvedUTI,
            byteSize: Int64(data.count),
            relativePath: "\(containerName)/\(safeName)",
            kind: kind
        )
    }

    public func read(relativePath: String) throws -> Data {
        try Data(contentsOf: fileURL(forRelativePath: relativePath))
    }

    public func fileURL(forRelativePath relativePath: String) throws -> URL {
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !relativePath.split(separator: "/").contains("..") else {
            throw AttachmentStoreError.invalidRelativePath
        }
        let candidate = rootURL.appendingPathComponent(relativePath).standardizedFileURL
        let root = rootURL.standardizedFileURL
        guard candidate.path.hasPrefix(root.path + "/") else {
            throw AttachmentStoreError.invalidRelativePath
        }
        return candidate
    }

    public func remove(relativePath: String) throws {
        let url = try fileURL(forRelativePath: relativePath)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
        let container = url.deletingLastPathComponent()
        if (try? fileManager.contentsOfDirectory(atPath: container.path).isEmpty) == true {
            try? fileManager.removeItem(at: container)
        }
    }

    public func exists(relativePath: String) -> Bool {
        guard let url = try? fileURL(forRelativePath: relativePath) else { return false }
        return fileManager.fileExists(atPath: url.path)
    }

    public func stashForUndo(relativePath: String) throws -> String? {
        let source = try fileURL(forRelativePath: relativePath)
        guard fileManager.fileExists(atPath: source.path) else { return nil }
        let trashDir = rootURL.appendingPathComponent(".undo-trash", isDirectory: true)
        try fileManager.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let stashName = "\(UUID().uuidString)-\(source.lastPathComponent)"
        let destination = trashDir.appendingPathComponent(stashName, isDirectory: false)
        try fileManager.moveItem(at: source, to: destination)
        let container = source.deletingLastPathComponent()
        if (try? fileManager.contentsOfDirectory(atPath: container.path).isEmpty) == true {
            try? fileManager.removeItem(at: container)
        }
        return stashName
    }

    public func restoreFromUndo(stashName: String, toRelativePath relativePath: String) throws {
        let destination = try fileURL(forRelativePath: relativePath)
        let trashFile = rootURL.appendingPathComponent(".undo-trash", isDirectory: true)
            .appendingPathComponent(stashName, isDirectory: false)
        guard fileManager.fileExists(atPath: trashFile.path) else { return }
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: trashFile, to: destination)
    }

    public func purgeUndoStash(stashName: String) {
        let trashFile = rootURL.appendingPathComponent(".undo-trash", isDirectory: true)
            .appendingPathComponent(stashName, isDirectory: false)
        try? fileManager.removeItem(at: trashFile)
    }

    private static func sanitizedFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        var cleaned = name
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { cleaned = "Attachment" }
        if cleaned.hasPrefix(".") { cleaned = "_" + cleaned.dropFirst() }
        return String(cleaned.prefix(180))
    }
}
