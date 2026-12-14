import Foundation

/// Live counts used by the sidebar. Every value is derived from persisted data.
public struct WorkspaceCounts: Equatable, Sendable {
    public var inbox: Int
    public var today: Int
    public var openTasks: Int
    public var completedToday: Int
    public var notes: Int
    public var favoriteNotes: Int
    public var projects: Int
    public var folders: Int

    public init(
        inbox: Int = 0,
        today: Int = 0,
        openTasks: Int = 0,
        completedToday: Int = 0,
        notes: Int = 0,
        favoriteNotes: Int = 0,
        projects: Int = 0,
        folders: Int = 0
    ) {
        self.inbox = inbox
        self.today = today
        self.openTasks = openTasks
        self.completedToday = completedToday
        self.notes = notes
        self.favoriteNotes = favoriteNotes
        self.projects = projects
        self.folders = folders
    }

    public static let zero = WorkspaceCounts()
}

public struct TaskCounts: Equatable, Sendable {
    public var inboxOpen: Int
    public var todayOpen: Int
    public var allOpen: Int
    public var completedToday: Int

    public init(inboxOpen: Int = 0, todayOpen: Int = 0, allOpen: Int = 0, completedToday: Int = 0) {
        self.inboxOpen = inboxOpen
        self.todayOpen = todayOpen
        self.allOpen = allOpen
        self.completedToday = completedToday
    }
}

public struct ProjectProgress: Equatable, Sendable {
    public var total: Int
    public var completed: Int

    public init(total: Int, completed: Int) {
        self.total = total
        self.completed = completed
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }

    public var isComplete: Bool { total > 0 && completed == total }
}
