import Foundation

public protocol ProjectRepository: Sendable {
    func fetchAll(includeArchived: Bool) throws -> [Project]
    func fetch(id: UUID) throws -> Project?
    func save(_ project: Project) throws
    func delete(id: UUID) throws
    func count(includeArchived: Bool) throws -> Int
}

public protocol TaskRepository: Sendable {
    func fetchAll() throws -> [TaskItem]
    func fetch(id: UUID) throws -> TaskItem?
    func fetchInbox() throws -> [TaskItem]
    func save(_ task: TaskItem) throws
    func delete(id: UUID) throws
    func counts(on day: Date, calendar: Calendar) throws -> TaskCounts
}

public protocol TaskListRepository: Sendable {
    func fetchAll(projectID: UUID?) throws -> [TaskList]
    func save(_ list: TaskList) throws
    func delete(id: UUID) throws
}

public protocol TagRepository: Sendable {
    func fetchAll() throws -> [Tag]
    func save(_ tag: Tag) throws
    func delete(id: UUID) throws
}

public protocol NoteRepository: Sendable {
    func fetchAll() throws -> [Note]
    func fetch(id: UUID) throws -> Note?
    func fetchInbox() throws -> [Note]
    func save(_ note: Note) throws
    func delete(id: UUID) throws
    func counts() throws -> (total: Int, favorites: Int)
    func noteCountsByFolder() throws -> [UUID: Int]
}

public protocol FolderRepository: Sendable {
    func fetchAll() throws -> [NoteFolder]
    func save(_ folder: NoteFolder) throws
    func delete(id: UUID) throws
    func moveNote(noteID: UUID, to folderID: UUID?) throws
}

public protocol AttachmentRepository: Sendable {
    func fetchAll() throws -> [Attachment]
    func fetch(id: UUID) throws -> Attachment?
    func fetchInbox() throws -> [Attachment]
    func save(_ attachment: Attachment) throws
    func delete(id: UUID) throws
}

public protocol RecurrenceRepository: Sendable {
    func fetchAll() throws -> [RecurrenceRule]
    func fetch(taskID: UUID) throws -> RecurrenceRule?
    func save(_ rule: RecurrenceRule) throws
    func delete(id: UUID) throws
}

public protocol ReminderRepository: Sendable {
    func fetchAll() throws -> [Reminder]
    func fetch(taskID: UUID) throws -> Reminder?
    func fetchPending(before date: Date) throws -> [Reminder]
    func save(_ reminder: Reminder) throws
    func delete(id: UUID) throws
}

public protocol SavedFilterRepository: Sendable {
    func fetchAll() throws -> [SavedFilter]
    func save(_ filter: SavedFilter) throws
    func delete(id: UUID) throws
}

public enum PersistenceMappingError: LocalizedError, Equatable {
    case missingColumn(String)
    case invalidUUID(String)
    case invalidEnum(column: String, value: String)

    public var errorDescription: String? {
        switch self {
        case let .missingColumn(column): "The stored record is missing '\(column)'."
        case let .invalidUUID(column): "The stored record has an invalid UUID in '\(column)'."
        case let .invalidEnum(column, value): "The stored record has an unknown value '\(value)' in '\(column)'."
        }
    }
}

public enum RepositoryValidationError: LocalizedError, Equatable {
    case folderCycle

    public var errorDescription: String? {
        switch self {
        case .folderCycle: "A folder cannot be moved inside itself."
        }
    }
}
