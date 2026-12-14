import Foundation

public enum AttachmentKind: String, CaseIterable, Codable, Sendable {
    case image
    case pdf
    case document
    case archive
    case audio
    case video
    case other

    public init(uti: String, fallbackExtension: String?) {
        let normalized = uti.lowercased()
        let fileExtension = fallbackExtension?.lowercased() ?? ""

        if normalized.hasPrefix("public.image") || ["png", "jpg", "jpeg", "heic", "gif", "tiff", "webp"].contains(fileExtension) {
            self = .image
        } else if normalized == "com.adobe.pdf" || fileExtension == "pdf" {
            self = .pdf
        } else if normalized.contains("zip") || normalized.contains("archive") || ["zip", "tar", "gz", "7z"].contains(fileExtension) {
            self = .archive
        } else if normalized.hasPrefix("public.audio") || normalized.hasPrefix("public.mp3") {
            self = .audio
        } else if normalized.hasPrefix("public.movie") || normalized.hasPrefix("public.video") {
            self = .video
        } else if normalized.hasPrefix("public.text")
            || normalized.hasPrefix("public.plain-text")
            || normalized.hasPrefix("public.source-code")
            || normalized.hasPrefix("public.office")
            || normalized.contains("document")
            || ["txt", "md", "markdown", "rtf", "rtfd", "csv", "json", "xml", "html",
                "doc", "docx", "pages", "ppt", "pptx", "key", "xls", "xlsx", "numbers"]
                .contains(fileExtension) {
            self = .document
        } else {
            self = .other
        }
    }
}

/// Metadata for a file stored outside the SQLite database. The database only
/// ever holds a relative path into the application-managed attachment store.
public struct Attachment: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var noteID: UUID?
    public var taskID: UUID?
    public var fileName: String
    public var originalName: String
    public var uti: String
    public var byteSize: Int64
    public var relativePath: String
    public var kind: AttachmentKind
    public var isInbox: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        noteID: UUID? = nil,
        taskID: UUID? = nil,
        fileName: String,
        originalName: String,
        uti: String = "public.data",
        byteSize: Int64 = 0,
        relativePath: String,
        kind: AttachmentKind = .other,
        isInbox: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.noteID = noteID
        self.taskID = taskID
        self.fileName = fileName
        self.originalName = originalName
        self.uti = uti
        self.byteSize = byteSize
        self.relativePath = relativePath
        self.kind = kind
        self.isInbox = isInbox
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(originalName)
        return trimmed.isEmpty ? fileName : trimmed
    }

    public func validate() throws {
        if relativePath.isEmpty || relativePath.hasPrefix("/") || relativePath.contains("..") {
            throw DomainValidationError.invalidAttachmentPath
        }
    }
}
