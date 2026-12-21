import Foundation
import Observation

public struct LibraryInfo: Sendable {
    public var rootURL: URL
    public var databaseURL: URL
    public var attachmentsURL: URL
    public var databaseBytes: Int64
    public var attachmentBytes: Int64
    public var attachmentCount: Int
}

@MainActor
@Observable
public final class WorkspaceModel {
    public enum LoadState: Equatable {
        case loading
        case ready
        case failed(String)
    }

    public private(set) var state: LoadState = .loading
    public private(set) var projects: [Project] = []
    public private(set) var archivedProjects: [Project] = []
    public private(set) var tasks: [TaskItem] = []
    public private(set) var taskLists: [TaskList] = []
    public private(set) var tags: [Tag] = []
    public private(set) var notes: [Note] = []
    public private(set) var folders: [NoteFolder] = []
    public private(set) var folderTrees: [NoteFolderTree] = []
    public private(set) var attachments: [Attachment] = []
    public private(set) var recurrences: [UUID: RecurrenceRule] = [:]
    public private(set) var reminders: [UUID: Reminder] = [:]
    public private(set) var savedFilters: [SavedFilter] = []
    public private(set) var missedReminders: [MissedReminderItem] = []
    public internal(set) var recentItems: [RecentWorkspaceItem] = []
    public private(set) var counts: WorkspaceCounts = .zero
    public internal(set) var lastUndoToast: UndoToast?
    public internal(set) var reminderPermissionStatus: ReminderPermissionStatus = .notDetermined
    public var lastError: String?

    var undoStack: [UndoRecord] = []

    let dependencies: AppDependencies
    public let calendar: Calendar
    let now: () -> Date
    let reminderScheduler: any ReminderScheduling
    let defaults: UserDefaults
    private var hasLoaded = false

    static let recentItemsKey = "ui.recentItems"

    struct UndoRecord {
        let title: String
        let restore: () throws -> Void
        let cleanup: () -> Void
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var undoActionTitle: String? { undoStack.last?.title }

    public init(
        dependencies: AppDependencies,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        reminderScheduler: any ReminderScheduling = NoOpReminderScheduler(),
        defaults: UserDefaults = .standard
    ) {
        self.dependencies = dependencies
        self.calendar = calendar
        self.now = now
        self.reminderScheduler = reminderScheduler
        self.defaults = defaults
    }

    public var currentDate: Date { now() }

    public var libraryInfo: LibraryInfo {
        let store = dependencies.attachmentStoreSize()
        return LibraryInfo(
            rootURL: dependencies.paths.rootDirectory,
            databaseURL: dependencies.paths.databaseURL,
            attachmentsURL: dependencies.paths.attachmentsDirectory,
            databaseBytes: dependencies.databaseSize(),
            attachmentBytes: store.bytes,
            attachmentCount: store.files
        )
    }

    public func loadIfNeeded() {
        guard !hasLoaded else { return }
        load()
    }

    public func load() {
        state = .loading
        do {
            try refreshFromPersistence()
            hasLoaded = true
            recentItems = loadPersistedRecentItems()
            state = .ready
            Task { @MainActor in
                await refreshReminderPermissionStatus()
                syncPendingReminderNotifications()
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func retry() {
        load()
    }

    /// Recomputes sidebar counts and collections after a mutation.
    public func refresh() {
        guard hasLoaded else { return }
        do {
            try refreshFromPersistence()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func clearError() {
        lastError = nil
    }

    public func findProject(id: UUID) -> Project? {
        projects.first { $0.id == id } ?? archivedProjects.first { $0.id == id }
    }

    public func findTask(id: UUID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    public func findNote(id: UUID) -> Note? {
        notes.first { $0.id == id }
    }

    public func findFolder(id: UUID) -> NoteFolder? {
        folders.first { $0.id == id }
    }

    public func verifyDatabase() -> String {
        do {
            return try dependencies.database.integrityCheck()
        } catch {
            return error.localizedDescription
        }
    }

    public func shutdown() {
        dependencies.shutdown()
    }

    // MARK: - Queries

    public var inboxTasks: [TaskItem] {
        tasks.filter(\.isInbox)
    }

    public var inboxNotes: [Note] {
        notes.filter(\.isInbox)
    }

    public var inboxAttachments: [Attachment] {
        attachments.filter(\.isInbox)
    }

    public var overdueTasks: [TaskItem] {
        let today = now()
        return tasks.filter { !$0.isCompleted && $0.isOverdue(on: today, calendar: calendar) }
            .sorted(by: taskSortComparator)
    }

    public var dueTodayTasks: [TaskItem] {
        let today = now()
        return tasks.filter { !$0.isCompleted && $0.isDue(on: today, calendar: calendar) }
            .sorted(by: taskSortComparator)
    }

    public var completedTodayTasks: [TaskItem] {
        let today = now()
        return tasks.filter { task in
            guard task.isCompleted, let completedAt = task.completedAt else { return false }
            return calendar.isDate(completedAt, inSameDayAs: today)
        }
        .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    public func lists(inProject projectID: UUID) -> [TaskList] {
        taskLists.filter { $0.projectID == projectID }
    }

    public func tasks(inProject projectID: UUID) -> [TaskItem] {
        tasks.filter { $0.projectID == projectID }
    }

    public func tasks(inList listID: UUID) -> [TaskItem] {
        tasks.filter { $0.listID == listID }
    }

    public func notes(inProject projectID: UUID) -> [Note] {
        notes.filter { $0.projectID == projectID }
    }

    public func notes(inFolder folderID: UUID) -> [Note] {
        notes.filter { $0.folderID == folderID }
    }

    public var unfiledNotes: [Note] {
        notes.filter { $0.folderID == nil && !$0.isInbox }
    }

    public var favoriteNotes: [Note] {
        notes.filter(\.isFavorite)
    }

    public func projectProgress(for projectID: UUID) -> ProjectProgress {
        let projectTasks = tasks(inProject: projectID)
        let completed = projectTasks.reduce(into: 0) { if $1.isCompleted { $0 += 1 } }
        return ProjectProgress(total: projectTasks.count, completed: completed)
    }

    public func tags(for task: TaskItem) -> [Tag] {
        let lookup = Set(task.tagIDs)
        return tags.filter { lookup.contains($0.id) }
    }

    public func linkedTasks(for note: Note) -> [TaskItem] {
        let lookup = Set(note.taskIDs)
        return tasks.filter { lookup.contains($0.id) }
    }

    public func linkedNotes(for task: TaskItem) -> [Note] {
        notes.filter { $0.taskIDs.contains(task.id) }
    }

    public func attachments(forNote noteID: UUID) -> [Attachment] {
        attachments.filter { $0.noteID == noteID }
    }

    public func attachments(forTask taskID: UUID) -> [Attachment] {
        attachments.filter { $0.taskID == taskID }
    }

    public func attachmentURL(for attachment: Attachment) -> URL? {
        try? dependencies.fileStore.fileURL(forRelativePath: attachment.relativePath)
    }

    // MARK: - Search & Statistics

    public func search(query: String) -> WorkspaceSearchResults {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return WorkspaceSearchResults(tasks: [], notes: [], projects: [], tags: [])
        }
        let matchingTasks = tasks.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.details.localizedCaseInsensitiveContains(trimmed)
        }
        let matchingNotes = notes.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(trimmed)
                || $0.bodyMarkdown.localizedCaseInsensitiveContains(trimmed)
        }
        let matchingProjects = projects.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.summary.localizedCaseInsensitiveContains(trimmed)
        }
        let matchingTags = tags.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
        }
        return WorkspaceSearchResults(
            tasks: matchingTasks,
            notes: matchingNotes,
            projects: matchingProjects,
            tags: matchingTags
        )
    }

    public func statistics(days: Int = 14) -> WorkspaceStatistics {
        let today = now()
        let todayStart = calendar.startOfDay(for: today)
        let weekInterval = calendar.weekInterval(containing: today)

        let completedTasks = tasks.filter(\.isCompleted)
        let openTasks = tasks.filter { !$0.isCompleted }
        let inProgressTasks = openTasks.filter { $0.status == .inProgress }
        let overdue = openTasks.filter { $0.isOverdue(on: today, calendar: calendar) }

        let completedToday = completedTasks.filter { task in
            guard let completedAt = task.completedAt else { return false }
            return calendar.isDate(completedAt, inSameDayAs: today)
        }.count

        let completedThisWeek = completedTasks.filter { task in
            guard let completedAt = task.completedAt else { return false }
            return weekInterval.contains(completedAt)
        }.count

        var dailyPoints: [DayCompletionPoint] = []
        let dayCount = max(1, days)
        for offset in stride(from: -(dayCount - 1), through: 0, by: 1) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: todayStart) else { continue }
            let interval = calendar.dayInterval(containing: day)
            let count = completedTasks.reduce(into: 0) { total, task in
                if let completedAt = task.completedAt, interval.contains(completedAt) {
                    total += 1
                }
            }
            let label = day.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))
            dailyPoints.append(DayCompletionPoint(date: day, count: count, label: label))
        }

        // Streak: consecutive days ending today (or yesterday if nothing completed yet today)
        var streak = 0
        let completedDays: Set<Date> = Set(completedTasks.compactMap { task in
            task.completedAt.map { calendar.startOfDay(for: $0) }
        })
        var cursor = todayStart
        if !completedDays.contains(cursor),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
           completedDays.contains(yesterday) {
            cursor = yesterday
        }
        while completedDays.contains(cursor) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }

        let priorityOrder: [TaskPriority] = [.high, .medium, .low, .none]
        let priorityBreakdown = priorityOrder.map { priority in
            let matching = tasks.filter { $0.priority == priority }
            let done = matching.filter(\.isCompleted).count
            return PriorityBreakdown(priority: priority, openCount: matching.count - done, doneCount: done)
        }

        var projectBreakdown = projects.map { project in
            let matching = tasks.filter { $0.projectID == project.id }
            let done = matching.filter(\.isCompleted).count
            return ProjectBreakdown(
                projectID: project.id,
                name: project.displayName,
                accentHex: project.accentHex,
                openCount: matching.count - done,
                doneCount: done
            )
        }
        let unassigned = tasks.filter { $0.projectID == nil }
        if !unassigned.isEmpty {
            let done = unassigned.filter(\.isCompleted).count
            projectBreakdown.append(ProjectBreakdown(
                projectID: nil,
                name: "Inbox & General",
                accentHex: "#7A7DF0",
                openCount: unassigned.count - done,
                doneCount: done
            ))
        }

        let totalWords = notes.reduce(into: 0) { $0 += $1.wordCount }

        return WorkspaceStatistics(
            totalTasks: tasks.count,
            openTasks: openTasks.count,
            inProgressTasks: inProgressTasks.count,
            completedTasks: completedTasks.count,
            completedToday: completedToday,
            completedThisWeek: completedThisWeek,
            overdueTasks: overdue.count,
            currentStreakDays: streak,
            totalNotes: notes.count,
            favoriteNotes: notes.filter(\.isFavorite).count,
            totalWords: totalWords,
            dailyCompletions: dailyPoints,
            priorityBreakdown: priorityBreakdown,
            projectBreakdown: projectBreakdown
        )
    }

    // MARK: - Task Mutations

    @discardableResult
    public func createTask(
        title: String,
        details: String = "",
        priority: TaskPriority = .none,
        dueAt: Date? = nil,
        isInbox: Bool = false,
        projectID: UUID? = nil,
        listID: UUID? = nil,
        tagIDs: [UUID] = [],
        recurrenceFrequency: RecurrenceFrequency? = nil,
        recurrenceInterval: Int = 1,
        reminderAt: Date? = nil
    ) -> TaskItem? {
        let timestamp = now()
        let nextOrder = (tasks.map(\.sortOrder).max() ?? 0) + 1
        let task = TaskItem(
            title: DomainRules.normalizedTitle(title),
            details: details,
            status: .todo,
            priority: priority,
            dueAt: dueAt,
            isInbox: isInbox,
            projectID: projectID,
            listID: listID,
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp,
            tagIDs: tagIDs
        )
        return performMutation {
            try dependencies.tasks.save(task)
            if let recurrenceFrequency {
                let rule = RecurrenceRule(
                    taskID: task.id,
                    frequency: recurrenceFrequency,
                    interval: recurrenceInterval,
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
                try dependencies.recurrences.save(rule)
            }
            if let reminderAt {
                let reminder = Reminder(
                    taskID: task.id,
                    remindAt: reminderAt,
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
                try dependencies.reminders.save(reminder)
                reminderScheduler.schedule(reminder: reminder, taskTitle: task.displayTitle)
            }
            try refreshFromPersistence()
            return task
        }
    }

    public func updateTask(_ task: TaskItem) {
        var updated = task
        updated.title = DomainRules.normalizedTitle(updated.title)
        updated.updatedAt = now()
        performMutation {
            try dependencies.tasks.save(updated)
            if let index = tasks.firstIndex(where: { $0.id == updated.id }) {
                let previous = tasks[index]
                tasks[index] = updated
                let affectsCounts = previous.status != updated.status
                    || previous.isInbox != updated.isInbox
                    || previous.dueAt != updated.dueAt
                if affectsCounts {
                    try refreshTaskCountsAndMissedReminders()
                }
            } else {
                try refreshFromPersistence()
            }
        }
    }

    public func setTaskStatus(_ task: TaskItem, status: TaskStatus) {
        if status == .done && !task.isCompleted {
            toggleTaskCompletion(task)
            return
        }
        var updated = task
        let timestamp = now()
        if status == .done {
            updated.markCompleted(at: timestamp)
        } else {
            updated.status = status
            updated.completedAt = nil
            updated.updatedAt = timestamp
        }
        performMutation {
            try dependencies.tasks.save(updated)
            try refreshFromPersistence()
        }
    }

    public func toggleTaskCompletion(_ task: TaskItem) {
        let timestamp = now()
        var updated = task

        if updated.isCompleted {
            updated.reopen(at: timestamp)
            var reminderToReschedule: Reminder?
            if var reminder = reminders[task.id], reminder.remindAt > timestamp {
                reminder.deliveredAt = nil
                reminder.updatedAt = timestamp
                reminderToReschedule = reminder
            }
            performMutation {
                try dependencies.tasks.save(updated)
                if let reminderToReschedule {
                    try dependencies.reminders.save(reminderToReschedule)
                    reminderScheduler.schedule(
                        reminder: reminderToReschedule,
                        taskTitle: updated.displayTitle
                    )
                }
                try refreshFromPersistence()
            }
            return
        }

        updated.markCompleted(at: timestamp)
        let existingRule = recurrences[task.id]
        let existingReminder = reminders[task.id]

        performMutation {
            try dependencies.tasks.save(updated)

            if let existingReminder {
                reminderScheduler.cancel(notificationIdentifier: existingReminder.notificationIdentifier)
                var delivered = existingReminder
                delivered.deliveredAt = timestamp
                delivered.updatedAt = timestamp
                try dependencies.reminders.save(delivered)
            }

            if let rule = existingRule {
                let remainingOccurrences = rule.occurrenceCount.map { $0 - 1 }
                let canContinue = remainingOccurrences.map { $0 >= 1 } ?? true
                let baseDate = task.dueAt ?? timestamp

                if canContinue, let nextDue = rule.nextDate(after: baseDate, calendar: calendar) {
                    let nextTaskID = UUID()
                    let nextSubtasks = task.subtasks.map { sub in
                        Subtask(
                            taskID: nextTaskID,
                            title: sub.title,
                            isDone: false,
                            sortOrder: sub.sortOrder,
                            createdAt: timestamp,
                            updatedAt: timestamp
                        )
                    }
                    let nextTask = TaskItem(
                        id: nextTaskID,
                        title: task.title,
                        details: task.details,
                        status: .todo,
                        priority: task.priority,
                        dueAt: nextDue,
                        completedAt: nil,
                        isInbox: task.isInbox,
                        projectID: task.projectID,
                        listID: task.listID,
                        sortOrder: task.sortOrder,
                        createdAt: timestamp,
                        updatedAt: timestamp,
                        tagIDs: task.tagIDs,
                        subtasks: nextSubtasks
                    )
                    try dependencies.tasks.save(nextTask)

                    // Transfer the recurrence rule to the newly spawned task so the
                    // completed occurrence does not spawn duplicates if toggled again.
                    try dependencies.recurrences.delete(id: rule.id)
                    let nextRule = RecurrenceRule(
                        taskID: nextTaskID,
                        frequency: rule.frequency,
                        interval: rule.interval,
                        weekdays: rule.weekdays,
                        endAt: rule.endAt,
                        occurrenceCount: remainingOccurrences,
                        createdAt: timestamp,
                        updatedAt: timestamp
                    )
                    try dependencies.recurrences.save(nextRule)
                }
            }

            try refreshFromPersistence()
        }
    }

    public func moveTask(_ task: TaskItem, toProject projectID: UUID?, listID: UUID?, isInbox: Bool) {
        var updated = task
        updated.projectID = projectID
        updated.listID = listID
        updated.isInbox = isInbox
        updated.updatedAt = now()
        performMutation {
            try dependencies.tasks.save(updated)
            try refreshFromPersistence()
        }
    }

    public func rescheduleOverdueTasksToToday() {
        let today = now()
        let overdue = overdueTasks
        guard !overdue.isEmpty else { return }

        let endOfDay = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: today) ?? today
        performMutation {
            for var task in overdue {
                task.dueAt = endOfDay
                task.updatedAt = today
                try dependencies.tasks.save(task)
            }
            try refreshFromPersistence()
        }
    }

    public func deleteTask(_ task: TaskItem) {
        let taskAttachments = attachments(forTask: task.id)
        let recurrence = recurrences[task.id]
        let reminder = reminders[task.id]
        let linkedNoteIDs = notes.filter { $0.taskIDs.contains(task.id) }.map(\.id)

        performMutation {
            var stashed: [(Attachment, String)] = []
            for attachment in taskAttachments {
                if let stashName = try dependencies.fileStore.stashForUndo(relativePath: attachment.relativePath) {
                    stashed.append((attachment, stashName))
                }
            }
            if let reminder {
                reminderScheduler.cancel(notificationIdentifier: reminder.notificationIdentifier)
            }
            try dependencies.tasks.delete(id: task.id)
            pushUndo(title: "Delete \"\(task.displayTitle)\"") { [self] in
                try dependencies.tasks.save(task)
                if let recurrence { try dependencies.recurrences.save(recurrence) }
                if let reminder {
                    try dependencies.reminders.save(reminder)
                    if reminder.isPending && reminder.remindAt > now() {
                        reminderScheduler.schedule(reminder: reminder, taskTitle: task.displayTitle)
                    }
                }
                for (attachment, stashName) in stashed {
                    try dependencies.fileStore.restoreFromUndo(stashName: stashName, toRelativePath: attachment.relativePath)
                    try dependencies.attachments.save(attachment)
                }
                for noteID in linkedNoteIDs {
                    if var note = try dependencies.notes.fetch(id: noteID), !note.taskIDs.contains(task.id) {
                        note.taskIDs.append(task.id)
                        try dependencies.notes.save(note)
                    }
                }
            } cleanup: { [dependencies] in
                for (_, stashName) in stashed {
                    dependencies.fileStore.purgeUndoStash(stashName: stashName)
                }
            }
            try refreshFromPersistence()
        }
    }

    // MARK: - Subtasks

    public func addSubtask(to taskID: UUID, title: String) {
        guard var task = findTask(id: taskID) else { return }
        let normalized = DomainRules.normalizedTitle(title)
        guard !normalized.isEmpty else { return }
        let timestamp = now()
        let nextOrder = (task.subtasks.map(\.sortOrder).max() ?? 0) + 1
        let subtask = Subtask(
            taskID: taskID,
            title: normalized,
            isDone: false,
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        task.subtasks.append(subtask)
        task.updatedAt = timestamp
        performMutation {
            try dependencies.tasks.save(task)
            try refreshFromPersistence()
        }
    }

    public func toggleSubtask(taskID: UUID, subtaskID: UUID) {
        guard var task = findTask(id: taskID),
              let index = task.subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
        let timestamp = now()
        task.subtasks[index].isDone.toggle()
        task.subtasks[index].updatedAt = timestamp
        task.updatedAt = timestamp
        performMutation {
            try dependencies.tasks.save(task)
            try refreshFromPersistence()
        }
    }

    public func deleteSubtask(taskID: UUID, subtaskID: UUID) {
        guard var task = findTask(id: taskID) else { return }
        task.subtasks.removeAll { $0.id == subtaskID }
        task.updatedAt = now()
        performMutation {
            try dependencies.tasks.save(task)
            try refreshFromPersistence()
        }
    }

    // MARK: - Recurrence & Reminders

    public func setRecurrence(
        for taskID: UUID,
        frequency: RecurrenceFrequency?,
        interval: Int = 1,
        weekdays: [Int] = [],
        endAt: Date? = nil,
        occurrenceCount: Int? = nil
    ) {
        let timestamp = now()
        performMutation {
            if let existing = recurrences[taskID] {
                try dependencies.recurrences.delete(id: existing.id)
            }
            if let frequency {
                let rule = RecurrenceRule(
                    taskID: taskID,
                    frequency: frequency,
                    interval: max(1, interval),
                    weekdays: weekdays,
                    endAt: endAt,
                    occurrenceCount: occurrenceCount,
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
                try dependencies.recurrences.save(rule)
            }
            try refreshFromPersistence()
        }
    }

    public func setReminder(for taskID: UUID, remindAt: Date?) {
        let timestamp = now()
        let taskTitle = findTask(id: taskID)?.displayTitle ?? "Task reminder"
        performMutation {
            if let existing = reminders[taskID] {
                reminderScheduler.cancel(notificationIdentifier: existing.notificationIdentifier)
                try dependencies.reminders.delete(id: existing.id)
            }
            if let remindAt {
                let reminder = Reminder(
                    taskID: taskID,
                    remindAt: remindAt,
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
                try dependencies.reminders.save(reminder)
                reminderScheduler.schedule(reminder: reminder, taskTitle: taskTitle)
            }
            try refreshFromPersistence()
        }
    }

    // MARK: - Tags

    @discardableResult
    public func createTag(name: String, colorHex: String = "#8B8EFB") -> Tag? {
        let normalized = DomainRules.normalizedName(name)
        if let existing = tags.first(where: { $0.name.caseInsensitiveCompare(normalized) == .orderedSame }) {
            return existing
        }
        let timestamp = now()
        let tag = Tag(name: normalized, colorHex: colorHex, createdAt: timestamp, updatedAt: timestamp)
        return performMutation {
            try dependencies.tags.save(tag)
            try refreshFromPersistence()
            return tag
        }
    }

    public func toggleTag(_ tag: Tag, onTask taskID: UUID) {
        guard var task = findTask(id: taskID) else { return }
        if task.tagIDs.contains(tag.id) {
            task.tagIDs.removeAll { $0 == tag.id }
        } else {
            task.tagIDs.append(tag.id)
        }
        task.updatedAt = now()
        performMutation {
            try dependencies.tasks.save(task)
            try refreshFromPersistence()
        }
    }

    public func deleteTag(_ tag: Tag) {
        performMutation {
            try dependencies.tags.delete(id: tag.id)
            try refreshFromPersistence()
        }
    }

    // MARK: - Projects & Lists

    @discardableResult
    public func createProject(
        name: String,
        summary: String = "",
        iconName: String = "square.stack.3d.up",
        accentHex: String = "#8B8EFB"
    ) -> Project? {
        let timestamp = now()
        let nextOrder = ((projects + archivedProjects).map(\.sortOrder).max() ?? 0) + 1
        let project = Project(
            name: DomainRules.normalizedName(name),
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            iconName: iconName,
            accentHex: accentHex,
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        return performMutation {
            try dependencies.projects.save(project)
            try refreshFromPersistence()
            return project
        }
    }

    public func updateProject(_ project: Project) {
        var updated = project
        updated.name = DomainRules.normalizedName(updated.name)
        updated.summary = updated.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.updatedAt = now()
        performMutation {
            try dependencies.projects.save(updated)
            try refreshFromPersistence()
        }
    }

    public func setProjectArchived(_ project: Project, archived: Bool) {
        var updated = project
        updated.isArchived = archived
        updated.updatedAt = now()
        performMutation {
            try dependencies.projects.save(updated)
            try refreshFromPersistence()
        }
    }

    public func deleteProject(_ project: Project) {
        let projectLists = lists(inProject: project.id)
        let affectedTasks = tasks.filter { $0.projectID == project.id }.map { ($0.id, $0.listID) }
        let affectedNoteIDs = notes.filter { $0.projectID == project.id }.map(\.id)

        performMutation {
            try dependencies.projects.delete(id: project.id)
            pushUndo(title: "Delete project \"\(project.displayName)\"") { [dependencies] in
                try dependencies.projects.save(project)
                for list in projectLists {
                    try dependencies.taskLists.save(list)
                }
                for (taskID, listID) in affectedTasks {
                    if var task = try dependencies.tasks.fetch(id: taskID) {
                        task.projectID = project.id
                        task.listID = listID
                        try dependencies.tasks.save(task)
                    }
                }
                for noteID in affectedNoteIDs {
                    if var note = try dependencies.notes.fetch(id: noteID) {
                        note.projectID = project.id
                        try dependencies.notes.save(note)
                    }
                }
            }
            try refreshFromPersistence()
        }
    }

    @discardableResult
    public func createTaskList(projectID: UUID, name: String) -> TaskList? {
        let timestamp = now()
        let existingLists = lists(inProject: projectID)
        let nextOrder = (existingLists.map(\.sortOrder).max() ?? 0) + 1
        let list = TaskList(
            projectID: projectID,
            name: DomainRules.normalizedName(name),
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        return performMutation {
            try dependencies.taskLists.save(list)
            try refreshFromPersistence()
            return list
        }
    }

    public func renameTaskList(_ list: TaskList, name: String) {
        var updated = list
        updated.name = DomainRules.normalizedName(name)
        updated.updatedAt = now()
        performMutation {
            try dependencies.taskLists.save(updated)
            try refreshFromPersistence()
        }
    }

    public func deleteTaskList(_ list: TaskList) {
        performMutation {
            try dependencies.taskLists.delete(id: list.id)
            try refreshFromPersistence()
        }
    }

    // MARK: - Notes & Folders

    @discardableResult
    public func createNote(
        title: String = "",
        bodyMarkdown: String = "",
        folderID: UUID? = nil,
        projectID: UUID? = nil,
        isFavorite: Bool = false,
        isInbox: Bool = false
    ) -> Note? {
        let timestamp = now()
        let note = Note(
            title: title,
            bodyMarkdown: bodyMarkdown,
            folderID: folderID,
            projectID: projectID,
            isFavorite: isFavorite,
            isInbox: isInbox,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        return performMutation {
            try dependencies.notes.save(note)
            try refreshFromPersistence()
            return note
        }
    }

    public func updateNote(_ note: Note) {
        var updated = note
        updated.updatedAt = now()
        performMutation {
            try dependencies.notes.save(updated)
            if let index = notes.firstIndex(where: { $0.id == updated.id }) {
                let previous = notes[index]
                if index == 0 {
                    notes[0] = updated
                } else {
                    notes.remove(at: index)
                    notes.insert(updated, at: 0)
                }
                if previous.folderID != updated.folderID || previous.isFavorite != updated.isFavorite {
                    let noteCounts = try dependencies.notes.counts()
                    let folderCounts = try dependencies.notes.noteCountsByFolder()
                    folderTrees = NoteFolderTree.build(from: folders, noteCounts: folderCounts)
                    counts.notes = noteCounts.total
                    counts.favoriteNotes = noteCounts.favorites
                }
            } else {
                try refreshFromPersistence()
            }
        }
    }

    public func toggleNoteFavorite(_ note: Note) {
        var updated = note
        updated.isFavorite.toggle()
        updated.updatedAt = now()
        performMutation {
            try dependencies.notes.save(updated)
            try refreshFromPersistence()
        }
    }

    public func moveNote(_ note: Note, toFolder folderID: UUID?, projectID: UUID? = nil, isInbox: Bool = false) {
        var updated = note
        updated.folderID = folderID
        updated.projectID = projectID
        updated.isInbox = isInbox
        updated.updatedAt = now()
        performMutation {
            try dependencies.notes.save(updated)
            try refreshFromPersistence()
        }
    }

    public func linkNote(_ noteID: UUID, toTask taskID: UUID) {
        guard var note = findNote(id: noteID), !note.taskIDs.contains(taskID) else { return }
        note.taskIDs.append(taskID)
        note.updatedAt = now()
        performMutation {
            try dependencies.notes.save(note)
            try refreshFromPersistence()
        }
    }

    public func unlinkNote(_ noteID: UUID, fromTask taskID: UUID) {
        guard var note = findNote(id: noteID) else { return }
        note.taskIDs.removeAll { $0 == taskID }
        note.updatedAt = now()
        performMutation {
            try dependencies.notes.save(note)
            try refreshFromPersistence()
        }
    }

    public func deleteNote(_ note: Note) {
        let noteAttachments = attachments(forNote: note.id)
        performMutation {
            var stashed: [(Attachment, String)] = []
            for attachment in noteAttachments {
                if let stashName = try dependencies.fileStore.stashForUndo(relativePath: attachment.relativePath) {
                    stashed.append((attachment, stashName))
                }
            }
            try dependencies.notes.delete(id: note.id)
            pushUndo(title: "Delete \"\(note.displayTitle)\"") { [dependencies] in
                try dependencies.notes.save(note)
                for (attachment, stashName) in stashed {
                    try dependencies.fileStore.restoreFromUndo(stashName: stashName, toRelativePath: attachment.relativePath)
                    try dependencies.attachments.save(attachment)
                }
            } cleanup: { [dependencies] in
                for (_, stashName) in stashed {
                    dependencies.fileStore.purgeUndoStash(stashName: stashName)
                }
            }
            try refreshFromPersistence()
        }
    }

    @discardableResult
    public func createFolder(name: String, parentID: UUID? = nil) -> NoteFolder? {
        let timestamp = now()
        let nextOrder = (folders.map(\.sortOrder).max() ?? 0) + 1
        let folder = NoteFolder(
            name: DomainRules.normalizedName(name),
            parentID: parentID,
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        return performMutation {
            try dependencies.folders.save(folder)
            try refreshFromPersistence()
            return folder
        }
    }

    public func renameFolder(_ folder: NoteFolder, name: String) {
        var updated = folder
        updated.name = DomainRules.normalizedName(name)
        updated.updatedAt = now()
        performMutation {
            try dependencies.folders.save(updated)
            try refreshFromPersistence()
        }
    }

    public func moveFolder(_ folder: NoteFolder, toParent parentID: UUID?) {
        var updated = folder
        updated.parentID = parentID
        updated.updatedAt = now()
        performMutation {
            try dependencies.folders.save(updated)
            try refreshFromPersistence()
        }
    }

    public func deleteFolder(_ folder: NoteFolder) {
        let affectedNoteIDs = notes.filter { $0.folderID == folder.id }.map(\.id)
        let affectedChildFolderIDs = folders.filter { $0.parentID == folder.id }.map(\.id)

        performMutation {
            try dependencies.folders.delete(id: folder.id)
            pushUndo(title: "Delete folder \"\(folder.displayName)\"") { [dependencies] in
                try dependencies.folders.save(folder)
                for noteID in affectedNoteIDs {
                    if var note = try dependencies.notes.fetch(id: noteID) {
                        note.folderID = folder.id
                        try dependencies.notes.save(note)
                    }
                }
                for childID in affectedChildFolderIDs {
                    if var child = try dependencies.folders.fetchAll().first(where: { $0.id == childID }) {
                        child.parentID = folder.id
                        try dependencies.folders.save(child)
                    }
                }
            }
            try refreshFromPersistence()
        }
    }

    // MARK: - Attachments

    @discardableResult
    public func importAttachment(
        from sourceURL: URL,
        noteID: UUID? = nil,
        taskID: UUID? = nil,
        isInbox: Bool = false
    ) -> Attachment? {
        performMutation {
            let stored = try dependencies.fileStore.importFile(from: sourceURL)
            let timestamp = now()
            let attachment = Attachment(
                noteID: noteID,
                taskID: taskID,
                fileName: stored.fileName,
                originalName: stored.originalName,
                uti: stored.uti,
                byteSize: stored.byteSize,
                relativePath: stored.relativePath,
                kind: stored.kind,
                isInbox: isInbox,
                createdAt: timestamp,
                updatedAt: timestamp
            )
            do {
                try dependencies.attachments.save(attachment)
                try refreshFromPersistence()
                return attachment
            } catch {
                try? dependencies.fileStore.remove(relativePath: stored.relativePath)
                throw error
            }
        }
    }

    public func assignAttachment(_ attachment: Attachment, noteID: UUID?, taskID: UUID?, isInbox: Bool) {
        var updated = attachment
        updated.noteID = noteID
        updated.taskID = taskID
        updated.isInbox = isInbox
        updated.updatedAt = now()
        performMutation {
            try dependencies.attachments.save(updated)
            try refreshFromPersistence()
        }
    }

    public func deleteAttachment(_ attachment: Attachment) {
        performMutation {
            let stashName = try dependencies.fileStore.stashForUndo(relativePath: attachment.relativePath)
            try dependencies.attachments.delete(id: attachment.id)
            pushUndo(title: "Delete \"\(attachment.displayName)\"") { [dependencies] in
                if let stashName {
                    try dependencies.fileStore.restoreFromUndo(stashName: stashName, toRelativePath: attachment.relativePath)
                }
                try dependencies.attachments.save(attachment)
            } cleanup: { [dependencies] in
                if let stashName {
                    dependencies.fileStore.purgeUndoStash(stashName: stashName)
                }
            }
            try refreshFromPersistence()
        }
    }

    // MARK: - Helpers

    func pushUndo(title: String, restore: @escaping () throws -> Void, cleanup: @escaping () -> Void = {}) {
        undoStack.append(UndoRecord(title: title, restore: restore, cleanup: cleanup))
        if undoStack.count > 25 {
            let dropped = undoStack.removeFirst()
            dropped.cleanup()
        }
        lastUndoToast = UndoToast(title: title)
    }

    func performMutation(_ block: () throws -> Void) {
        do {
            lastError = nil
            try block()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func performMutation<T>(_ block: () throws -> T) -> T? {
        do {
            lastError = nil
            return try block()
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    private func taskSortComparator(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        if lhs.isCompleted != rhs.isCompleted {
            return !lhs.isCompleted
        }
        if lhs.priority != rhs.priority {
            return lhs.priority > rhs.priority
        }
        switch (lhs.dueAt, rhs.dueAt) {
        case let (l?, r?) where l != r:
            return l < r
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        default:
            return lhs.sortOrder < rhs.sortOrder
        }
    }

    private func refreshTaskCountsAndMissedReminders() throws {
        let current = now()
        let taskCounts = try dependencies.tasks.counts(on: current, calendar: calendar)
        let taskByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        missedReminders = reminders.values.compactMap { reminder -> MissedReminderItem? in
            guard reminder.isPending,
                  reminder.remindAt <= current,
                  let task = taskByID[reminder.taskID],
                  !task.isCompleted else { return nil }
            return MissedReminderItem(task: task, reminder: reminder)
        }
        counts.inbox = taskCounts.inboxOpen
        counts.today = taskCounts.todayOpen
        counts.openTasks = taskCounts.allOpen
        counts.completedToday = taskCounts.completedToday
    }

    func refreshFromPersistence() throws {
        let allProjects = try dependencies.projects.fetchAll(includeArchived: true)
        let activeProjects = allProjects.filter { !$0.isArchived }
        let archived = allProjects.filter(\.isArchived)

        let allTasks = try dependencies.tasks.fetchAll()
        let allLists = try dependencies.taskLists.fetchAll(projectID: nil)
        let allTags = try dependencies.tags.fetchAll()
        let allNotes = try dependencies.notes.fetchAll()
        let allFolders = try dependencies.folders.fetchAll()
        let allAttachments = try dependencies.attachments.fetchAll()
        let allRecurrences = try dependencies.recurrences.fetchAll()
        let allReminders = try dependencies.reminders.fetchAll()
        let allSavedFilters = try dependencies.savedFilters.fetchAll()

        let current = now()
        let taskCounts = try dependencies.tasks.counts(on: current, calendar: calendar)
        let noteCounts = try dependencies.notes.counts()
        let folderCounts = try dependencies.notes.noteCountsByFolder()

        let taskByID = Dictionary(uniqueKeysWithValues: allTasks.map { ($0.id, $0) })
        let missed = allReminders.compactMap { reminder -> MissedReminderItem? in
            guard reminder.isPending,
                  reminder.remindAt <= current,
                  let task = taskByID[reminder.taskID],
                  !task.isCompleted else { return nil }
            return MissedReminderItem(task: task, reminder: reminder)
        }

        self.projects = activeProjects
        self.archivedProjects = archived
        self.tasks = allTasks
        self.taskLists = allLists
        self.tags = allTags
        self.notes = allNotes
        self.folders = allFolders
        self.folderTrees = NoteFolderTree.build(from: allFolders, noteCounts: folderCounts)
        self.attachments = allAttachments
        self.recurrences = Dictionary(uniqueKeysWithValues: allRecurrences.map { ($0.taskID, $0) })
        self.reminders = Dictionary(uniqueKeysWithValues: allReminders.map { ($0.taskID, $0) })
        self.savedFilters = allSavedFilters
        self.missedReminders = missed
        self.counts = WorkspaceCounts(
            inbox: taskCounts.inboxOpen,
            today: taskCounts.todayOpen,
            openTasks: taskCounts.allOpen,
            completedToday: taskCounts.completedToday,
            notes: noteCounts.total,
            favoriteNotes: noteCounts.favorites,
            projects: activeProjects.count,
            folders: allFolders.count
        )
    }
}
