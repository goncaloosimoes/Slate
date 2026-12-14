import Foundation

public enum TaskStatus: String, CaseIterable, Codable, Sendable {
    case todo
    case inProgress
    case done

    public var displayName: String {
        switch self {
        case .todo: "To Do"
        case .inProgress: "In Progress"
        case .done: "Done"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .todo: 0
        case .inProgress: 1
        case .done: 2
        }
    }
}

public enum TaskPriority: String, CaseIterable, Codable, Sendable, Comparable {
    case none
    case low
    case medium
    case high

    public var displayName: String {
        switch self {
        case .none: "No priority"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    /// Higher weight means a more urgent priority. Used for deterministic sorting.
    public var sortWeight: Int {
        switch self {
        case .none: 0
        case .low: 1
        case .medium: 2
        case .high: 3
        }
    }

    public static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.sortWeight < rhs.sortWeight
    }
}

public struct Subtask: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var taskID: UUID
    public var title: String
    public var isDone: Bool
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        title: String,
        isDone: Bool = false,
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.taskID = taskID
        self.title = title
        self.isDone = isDone
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayTitle: String {
        let trimmed = DomainRules.normalizedTitle(title)
        return trimmed.isEmpty ? "Untitled Subtask" : trimmed
    }

    public func validate() throws {
        if DomainRules.normalizedTitle(title).isEmpty {
            throw DomainValidationError.emptyTitle
        }
    }
}

public struct TaskItem: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var details: String
    public var status: TaskStatus
    public var priority: TaskPriority
    public var dueAt: Date?
    public var completedAt: Date?
    public var isInbox: Bool
    public var projectID: UUID?
    public var listID: UUID?
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date
    public var tagIDs: [UUID]
    public var subtasks: [Subtask]

    public init(
        id: UUID = UUID(),
        title: String,
        details: String = "",
        status: TaskStatus = .todo,
        priority: TaskPriority = .none,
        dueAt: Date? = nil,
        completedAt: Date? = nil,
        isInbox: Bool = false,
        projectID: UUID? = nil,
        listID: UUID? = nil,
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        tagIDs: [UUID] = [],
        subtasks: [Subtask] = []
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.status = status
        self.priority = priority
        self.dueAt = dueAt
        self.completedAt = completedAt
        self.isInbox = isInbox
        self.projectID = projectID
        self.listID = listID
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.tagIDs = tagIDs
        self.subtasks = subtasks
    }

    public var displayTitle: String {
        let trimmed = DomainRules.normalizedTitle(title)
        return trimmed.isEmpty ? "Untitled Task" : trimmed
    }

    public var isCompleted: Bool { status == .done }

    public var completedSubtaskCount: Int {
        subtasks.reduce(into: 0) { count, subtask in
            if subtask.isDone { count += 1 }
        }
    }

    public var subtaskProgress: Double {
        guard !subtasks.isEmpty else { return 0 }
        return Double(completedSubtaskCount) / Double(subtasks.count)
    }

    public func isDue(on day: Date, calendar: Calendar = .current) -> Bool {
        guard let dueAt else { return false }
        return calendar.isDate(dueAt, inSameDayAs: day)
    }

    public func isOverdue(on referenceDate: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let dueAt, !isCompleted else { return false }
        return dueAt < calendar.dayInterval(containing: referenceDate).start
    }

    /// Completing a task records the completion timestamp but never touches the
    /// completion state of its subtasks — unfinished work is not silently lost.
    public mutating func markCompleted(at date: Date = .now) {
        status = .done
        completedAt = date
        updatedAt = date
    }

    public mutating func reopen(at date: Date = .now) {
        status = .todo
        completedAt = nil
        updatedAt = date
    }

    public func validate() throws {
        if DomainRules.normalizedTitle(title).isEmpty {
            throw DomainValidationError.emptyTitle
        }
    }
}
