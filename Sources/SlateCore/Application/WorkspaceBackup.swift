import Foundation

/// A portable snapshot of the whole library. Attachments travel with the
/// archive as base64 data so a backup can be restored on another Mac without
/// leaving orphaned metadata behind.
public struct SlateBackupArchive: Codable, Sendable {
    public static let currentFormatVersion = 2

    public var formatVersion: Int
    public var exportedAt: Date
    public var projects: [Project]
    public var taskLists: [TaskList]
    public var tags: [Tag]
    public var tasks: [TaskItem]
    public var notes: [Note]
    public var folders: [NoteFolder]
    public var recurrences: [RecurrenceRule]
    public var reminders: [Reminder]
    public var savedFilters: [SavedFilter]
    public var attachments: [BackupAttachment]

    public init(
        formatVersion: Int = SlateBackupArchive.currentFormatVersion,
        exportedAt: Date = .now,
        projects: [Project],
        taskLists: [TaskList],
        tags: [Tag],
        tasks: [TaskItem],
        notes: [Note],
        folders: [NoteFolder],
        recurrences: [RecurrenceRule],
        reminders: [Reminder],
        savedFilters: [SavedFilter],
        attachments: [BackupAttachment] = []
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.projects = projects
        self.taskLists = taskLists
        self.tags = tags
        self.tasks = tasks
        self.notes = notes
        self.folders = folders
        self.recurrences = recurrences
        self.reminders = reminders
        self.savedFilters = savedFilters
        self.attachments = attachments
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case exportedAt
        case projects
        case taskLists
        case tags
        case tasks
        case notes
        case folders
        case recurrences
        case reminders
        case savedFilters
        case attachments
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try container.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        exportedAt = try container.decodeIfPresent(Date.self, forKey: .exportedAt) ?? .distantPast
        projects = try container.decodeIfPresent([Project].self, forKey: .projects) ?? []
        taskLists = try container.decodeIfPresent([TaskList].self, forKey: .taskLists) ?? []
        tags = try container.decodeIfPresent([Tag].self, forKey: .tags) ?? []
        tasks = try container.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        notes = try container.decodeIfPresent([Note].self, forKey: .notes) ?? []
        folders = try container.decodeIfPresent([NoteFolder].self, forKey: .folders) ?? []
        recurrences = try container.decodeIfPresent([RecurrenceRule].self, forKey: .recurrences) ?? []
        reminders = try container.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
        savedFilters = try container.decodeIfPresent([SavedFilter].self, forKey: .savedFilters) ?? []
        attachments = try container.decodeIfPresent([BackupAttachment].self, forKey: .attachments) ?? []
    }
}

public struct BackupAttachment: Codable, Sendable {
    public var attachment: Attachment
    public var data: Data?

    public init(attachment: Attachment, data: Data?) {
        self.attachment = attachment
        self.data = data
    }

    public var hasFileData: Bool { data != nil }
}

public enum BackupRestoreMode: String, CaseIterable, Sendable {
    case merge
    case replace

    public var displayName: String {
        switch self {
        case .merge: "Merge with Current Library"
        case .replace: "Replace Current Library"
        }
    }

    public var explanation: String {
        switch self {
        case .merge:
            "Adds everything from the backup. Items with the same identifier are overwritten by the backup copy."
        case .replace:
            "Deletes the current library first, then restores the backup. This cannot be undone."
        }
    }
}

public enum BackupValidationError: LocalizedError {
    case unsupportedFormat(found: Int, supported: Int)
    case emptyArchive

    public var errorDescription: String? {
        switch self {
        case let .unsupportedFormat(found, supported):
            "This backup was created by a newer version of \(AppBrand.name) (format \(found), supported \(supported))."
        case .emptyArchive:
            "The file is not a \(AppBrand.name) backup, or it contains no data."
        }
    }
}

public struct UndoToast: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String

    public init(id: UUID = UUID(), title: String) {
        self.id = id
        self.title = title
    }
}
