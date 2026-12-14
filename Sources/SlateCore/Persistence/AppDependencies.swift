import Foundation

/// Composition root for the data layer. Views and the menu bar only ever see
/// `WorkspaceModel`; repositories remain behind their protocols so storage can
/// evolve (cloud sync, alternative engines) without touching the UI.
public final class AppDependencies: @unchecked Sendable {
    public let paths: AppPaths
    public let database: SQLiteDatabase
    public let projects: any ProjectRepository
    public let tasks: any TaskRepository
    public let taskLists: any TaskListRepository
    public let tags: any TagRepository
    public let notes: any NoteRepository
    public let folders: any FolderRepository
    public let attachments: any AttachmentRepository
    public let recurrences: any RecurrenceRepository
    public let reminders: any ReminderRepository
    public let savedFilters: any SavedFilterRepository
    public let fileStore: any AttachmentFileStore

    private let fileManager: FileManager
    private let cleansUpOnDeinit: Bool

    public init(paths: AppPaths, databasePath: String? = nil, fileManager: FileManager = .default, cleansUpOnDeinit: Bool = false) throws {
        self.paths = paths
        self.fileManager = fileManager
        self.cleansUpOnDeinit = cleansUpOnDeinit

        let database = try SQLiteDatabase(path: databasePath ?? paths.databaseURL.path)
        try SchemaMigrator.migrate(database)
        self.database = database

        projects = SQLiteProjectRepository(database: database)
        tasks = SQLiteTaskRepository(database: database)
        taskLists = SQLiteTaskListRepository(database: database)
        tags = SQLiteTagRepository(database: database)
        notes = SQLiteNoteRepository(database: database)
        folders = SQLiteFolderRepository(database: database)
        attachments = SQLiteAttachmentRepository(database: database)
        recurrences = SQLiteRecurrenceRepository(database: database)
        reminders = SQLiteReminderRepository(database: database)
        savedFilters = SQLiteSavedFilterRepository(database: database)
        fileStore = try FileAttachmentStore(rootURL: paths.attachmentsDirectory, fileManager: fileManager)
    }

    deinit {
        if cleansUpOnDeinit {
            try? paths.remove(fileManager: fileManager)
        }
    }

    public static func live(fileManager: FileManager = .default) throws -> AppDependencies {
        try AppDependencies(paths: try AppPaths.live(fileManager: fileManager), fileManager: fileManager)
    }

    /// Used by tests and the internal snapshot tool. The temporary library is
    /// removed when the dependency container is released.
    public static func ephemeral(fileManager: FileManager = .default) throws -> AppDependencies {
        let paths = try AppPaths.temporary(fileManager: fileManager)
        return try AppDependencies(paths: paths, fileManager: fileManager, cleansUpOnDeinit: true)
    }

    public func shutdown() {
        database.close()
    }

    public func databaseSize() -> Int64 {
        let attributes = try? fileManager.attributesOfItem(atPath: paths.databaseURL.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    public func attachmentStoreSize() -> (bytes: Int64, files: Int) {
        guard let enumerator = fileManager.enumerator(
            at: paths.attachmentsDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return (0, 0) }

        var bytes: Int64 = 0
        var files = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true else { continue }
            bytes += Int64(values.fileSize ?? 0)
            files += 1
        }
        return (bytes, files)
    }
}
