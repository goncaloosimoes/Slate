import Foundation

public struct DayCompletionPoint: Identifiable, Equatable, Sendable {
    public var date: Date
    public var count: Int
    public var label: String

    public var id: Date { date }

    public init(date: Date, count: Int, label: String) {
        self.date = date
        self.count = count
        self.label = label
    }
}

public struct PriorityBreakdown: Identifiable, Equatable, Sendable {
    public var priority: TaskPriority
    public var openCount: Int
    public var doneCount: Int

    public var id: TaskPriority { priority }
    public var totalCount: Int { openCount + doneCount }

    public init(priority: TaskPriority, openCount: Int, doneCount: Int) {
        self.priority = priority
        self.openCount = openCount
        self.doneCount = doneCount
    }
}

public struct ProjectBreakdown: Identifiable, Equatable, Sendable {
    public var projectID: UUID?
    public var name: String
    public var accentHex: String
    public var openCount: Int
    public var doneCount: Int

    public var id: String { projectID?.uuidString ?? "unassigned" }
    public var totalCount: Int { openCount + doneCount }
    public var progress: ProjectProgress { ProjectProgress(total: totalCount, completed: doneCount) }

    public init(projectID: UUID?, name: String, accentHex: String, openCount: Int, doneCount: Int) {
        self.projectID = projectID
        self.name = name
        self.accentHex = accentHex
        self.openCount = openCount
        self.doneCount = doneCount
    }
}

public struct WorkspaceStatistics: Equatable, Sendable {
    public var totalTasks: Int
    public var openTasks: Int
    public var inProgressTasks: Int
    public var completedTasks: Int
    public var completedToday: Int
    public var completedThisWeek: Int
    public var overdueTasks: Int
    public var currentStreakDays: Int
    public var totalNotes: Int
    public var favoriteNotes: Int
    public var totalWords: Int
    public var dailyCompletions: [DayCompletionPoint]
    public var priorityBreakdown: [PriorityBreakdown]
    public var projectBreakdown: [ProjectBreakdown]

    public var completionRate: Double {
        guard totalTasks > 0 else { return 0 }
        return Double(completedTasks) / Double(totalTasks)
    }

    public var hasAnyActivity: Bool {
        totalTasks > 0 || totalNotes > 0
    }
}

public struct WorkspaceSearchResults: Equatable, Sendable {
    public var tasks: [TaskItem]
    public var notes: [Note]
    public var projects: [Project]
    public var tags: [Tag]

    public var isEmpty: Bool {
        tasks.isEmpty && notes.isEmpty && projects.isEmpty && tags.isEmpty
    }
}

public protocol ReminderScheduling: Sendable {
    func authorizationStatus() async -> ReminderPermissionStatus
    func requestAuthorization() async -> Bool
    func schedule(reminder: Reminder, taskTitle: String)
    func cancel(notificationIdentifier: String)
    func syncPending(_ items: [(reminder: Reminder, taskTitle: String)])
    func sendTestNotification()
}

public struct NoOpReminderScheduler: ReminderScheduling {
    public init() {}
    public func authorizationStatus() async -> ReminderPermissionStatus { .notDetermined }
    public func requestAuthorization() async -> Bool { false }
    public func schedule(reminder: Reminder, taskTitle: String) {}
    public func cancel(notificationIdentifier: String) {}
    public func syncPending(_ items: [(reminder: Reminder, taskTitle: String)]) {}
    public func sendTestNotification() {}
}
