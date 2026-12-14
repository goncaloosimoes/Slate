import Foundation

public enum FilterStatusScope: String, CaseIterable, Codable, Sendable {
    case open
    case inProgress
    case done
    case all

    public var displayName: String {
        switch self {
        case .open: "Open"
        case .inProgress: "In Progress"
        case .done: "Completed"
        case .all: "All"
        }
    }
}

public enum FilterDueScope: String, CaseIterable, Codable, Sendable {
    case any
    case overdue
    case today
    case upcoming
    case thisWeek
    case noDate

    public var displayName: String {
        switch self {
        case .any: "Any Date"
        case .overdue: "Overdue"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .thisWeek: "This Week"
        case .noDate: "No Due Date"
        }
    }
}

public struct SavedFilter: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var iconName: String
    public var colorHex: String
    public var statusScope: FilterStatusScope
    public var priority: TaskPriority?
    public var tagID: UUID?
    public var projectID: UUID?
    public var dueScope: FilterDueScope
    public var searchQuery: String
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "line.3.horizontal.decrease.circle",
        colorHex: String = "#8B8EFB",
        statusScope: FilterStatusScope = .open,
        priority: TaskPriority? = nil,
        tagID: UUID? = nil,
        projectID: UUID? = nil,
        dueScope: FilterDueScope = .any,
        searchQuery: String = "",
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.statusScope = statusScope
        self.priority = priority
        self.tagID = tagID
        self.projectID = projectID
        self.dueScope = dueScope
        self.searchQuery = searchQuery
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(name)
        return trimmed.isEmpty ? "Untitled Filter" : trimmed
    }

    /// A compact, human-readable description of the criteria. Used in the
    /// sidebar tooltip and the smart-view page header.
    public var summaryDescription: String {
        var parts: [String] = [statusScope.displayName]
        if let priority { parts.append("\(priority.displayName) priority") }
        if dueScope != .any { parts.append(dueScope.displayName) }
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("“\(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))”")
        }
        return parts.joined(separator: " · ")
    }

    /// True when the filter can be evaluated without additional lookups.
    public var isSimple: Bool {
        tagID == nil && projectID == nil
    }

    public func validate() throws {
        if DomainRules.normalizedName(name).isEmpty {
            throw DomainValidationError.emptyName
        }
    }

    public func matches(
        task: TaskItem,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        switch statusScope {
        case .open:
            if task.isCompleted { return false }
        case .inProgress:
            if task.status != .inProgress { return false }
        case .done:
            if !task.isCompleted { return false }
        case .all:
            break
        }

        if let priority, task.priority != priority {
            return false
        }

        if let tagID, !task.tagIDs.contains(tagID) {
            return false
        }

        if let projectID, task.projectID != projectID {
            return false
        }

        let dayInterval = calendar.dayInterval(containing: referenceDate)
        let weekInterval = calendar.weekInterval(containing: referenceDate)

        switch dueScope {
        case .any:
            break
        case .overdue:
            guard !task.isCompleted, let dueAt = task.dueAt, dueAt < dayInterval.start else { return false }
        case .today:
            guard let dueAt = task.dueAt, calendar.isDate(dueAt, inSameDayAs: referenceDate) else { return false }
        case .upcoming:
            guard !task.isCompleted, let dueAt = task.dueAt, dueAt >= dayInterval.start else { return false }
        case .thisWeek:
            guard let dueAt = task.dueAt, weekInterval.contains(dueAt) else { return false }
        case .noDate:
            if task.dueAt != nil { return false }
        }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let match = task.title.localizedCaseInsensitiveContains(trimmed)
                || task.details.localizedCaseInsensitiveContains(trimmed)
            if !match { return false }
        }

        return true
    }
}

public struct MissedReminderItem: Identifiable, Equatable, Sendable {
    public var task: TaskItem
    public var reminder: Reminder

    public var id: UUID { reminder.id }

    public init(task: TaskItem, reminder: Reminder) {
        self.task = task
        self.reminder = reminder
    }
}

public struct SearchFilterCriteria: Equatable, Sendable {
    public var query: String
    public var status: FilterStatusScope
    public var priority: TaskPriority?
    public var tagID: UUID?
    public var projectID: UUID?
    public var folderID: UUID?
    public var dueScope: FilterDueScope

    public init(
        query: String = "",
        status: FilterStatusScope = .all,
        priority: TaskPriority? = nil,
        tagID: UUID? = nil,
        projectID: UUID? = nil,
        folderID: UUID? = nil,
        dueScope: FilterDueScope = .any
    ) {
        self.query = query
        self.status = status
        self.priority = priority
        self.tagID = tagID
        self.projectID = projectID
        self.folderID = folderID
        self.dueScope = dueScope
    }

    public var hasActiveFilters: Bool {
        status != .all || priority != nil || tagID != nil || projectID != nil || folderID != nil || dueScope != .any
    }
}

public enum RecentItemKind: String, Codable, Sendable {
    case task
    case note
    case project
}

public struct RecentWorkspaceItem: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var kind: RecentItemKind
    public var title: String
    public var subtitle: String
    public var accessedAt: Date

    public init(id: UUID, kind: RecentItemKind, title: String, subtitle: String, accessedAt: Date = .now) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.accessedAt = accessedAt
    }
}
