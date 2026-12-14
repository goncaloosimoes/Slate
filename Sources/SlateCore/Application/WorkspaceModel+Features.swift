import Foundation

extension WorkspaceModel {

    // MARK: - Undo

    public func undo() {
        guard let record = undoStack.popLast() else { return }
        performMutation {
            try record.restore()
            lastUndoToast = nil
            try refreshFromPersistence()
        }
    }

    public func dismissUndoToast() {
        lastUndoToast = nil
    }

    // MARK: - Bulk Actions

    public func bulkCompleteTasks(ids: Set<UUID>) {
        let targets = tasks.filter { ids.contains($0.id) && !$0.isCompleted }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let reminderSnapshots = targets.compactMap { reminders[$0.id] }
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.markCompleted(at: timestamp)
                try dependencies.tasks.save(task)
                if let reminder = reminders[task.id] {
                    reminderScheduler.cancel(notificationIdentifier: reminder.notificationIdentifier)
                    var delivered = reminder
                    delivered.deliveredAt = timestamp
                    delivered.updatedAt = timestamp
                    try dependencies.reminders.save(delivered)
                }
            }
            pushUndo(title: "Complete \(targets.count) task\(targets.count == 1 ? "" : "s")") { [self] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
                for reminder in reminderSnapshots where reminder.isPending && reminder.remindAt > now() {
                    try dependencies.reminders.save(reminder)
                    reminderScheduler.schedule(
                        reminder: reminder,
                        taskTitle: findTask(id: reminder.taskID)?.displayTitle ?? "Task reminder"
                    )
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkReopenTasks(ids: Set<UUID>) {
        let targets = tasks.filter { ids.contains($0.id) && $0.isCompleted }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.reopen(at: timestamp)
                try dependencies.tasks.save(task)
                if var reminder = reminders[task.id], reminder.remindAt > timestamp {
                    reminder.deliveredAt = nil
                    reminder.updatedAt = timestamp
                    try dependencies.reminders.save(reminder)
                    reminderScheduler.schedule(reminder: reminder, taskTitle: task.displayTitle)
                }
            }
            pushUndo(title: "Reopen \(targets.count) task\(targets.count == 1 ? "" : "s")") { [dependencies] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkMoveTasks(ids: Set<UUID>, toProject projectID: UUID?, listID: UUID?, isInbox: Bool) {
        let targets = tasks.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.projectID = projectID
                task.listID = listID
                task.isInbox = isInbox
                task.updatedAt = timestamp
                try dependencies.tasks.save(task)
            }
            pushUndo(title: "Move \(targets.count) task\(targets.count == 1 ? "" : "s")") { [dependencies] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkSetPriority(ids: Set<UUID>, priority: TaskPriority) {
        let targets = tasks.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.priority = priority
                task.updatedAt = timestamp
                try dependencies.tasks.save(task)
            }
            pushUndo(title: "Update priority for \(targets.count) task\(targets.count == 1 ? "" : "s")") { [dependencies] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkAddTag(ids: Set<UUID>, tag: Tag) {
        let targets = tasks.filter { ids.contains($0.id) && !$0.tagIDs.contains(tag.id) }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.tagIDs.append(tag.id)
                task.updatedAt = timestamp
                try dependencies.tasks.save(task)
            }
            pushUndo(title: "Tag \(targets.count) task\(targets.count == 1 ? "" : "s")") { [dependencies] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkRemoveTag(ids: Set<UUID>, tagID: UUID) {
        let targets = tasks.filter { ids.contains($0.id) && $0.tagIDs.contains(tagID) }
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let timestamp = now()
        performMutation {
            for var task in targets {
                task.tagIDs.removeAll { $0 == tagID }
                task.updatedAt = timestamp
                try dependencies.tasks.save(task)
            }
            pushUndo(title: "Remove tag from \(targets.count) task\(targets.count == 1 ? "" : "s")") { [dependencies] in
                for oldTask in snapshots {
                    try dependencies.tasks.save(oldTask)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func bulkDeleteTasks(ids: Set<UUID>) {
        let targets = tasks.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return }

        var attachmentSnapshots: [(Attachment, String)] = []
        let recurrenceSnapshots = targets.compactMap { recurrences[$0.id] }
        let reminderSnapshots = targets.compactMap { reminders[$0.id] }
        let targetIDs = Set(targets.map(\.id))
        let linkedNoteIDs = notes
            .filter { !targetIDs.isDisjoint(with: $0.taskIDs) }
            .map(\.id)

        performMutation {
            for task in targets {
                for attachment in attachments(forTask: task.id) {
                    if let stashName = try dependencies.fileStore.stashForUndo(relativePath: attachment.relativePath) {
                        attachmentSnapshots.append((attachment, stashName))
                    }
                }
                if let reminder = reminders[task.id] {
                    reminderScheduler.cancel(notificationIdentifier: reminder.notificationIdentifier)
                }
                try dependencies.tasks.delete(id: task.id)
            }
            pushUndo(title: "Delete \(targets.count) task\(targets.count == 1 ? "" : "s")") { [self] in
                for task in targets {
                    try dependencies.tasks.save(task)
                }
                for rule in recurrenceSnapshots {
                    try dependencies.recurrences.save(rule)
                }
                for reminder in reminderSnapshots {
                    try dependencies.reminders.save(reminder)
                    if reminder.isPending && reminder.remindAt > now() {
                        reminderScheduler.schedule(
                            reminder: reminder,
                            taskTitle: targets.first(where: { $0.id == reminder.taskID })?.displayTitle ?? "Task reminder"
                        )
                    }
                }
                restoreNoteLinks(noteIDs: linkedNoteIDs, taskIDs: targetIDs, missingTask: nil)
                for (attachment, stashName) in attachmentSnapshots {
                    try dependencies.fileStore.restoreFromUndo(stashName: stashName, toRelativePath: attachment.relativePath)
                    try dependencies.attachments.save(attachment)
                }
            } cleanup: { [dependencies] in
                for (_, stashName) in attachmentSnapshots {
                    dependencies.fileStore.purgeUndoStash(stashName: stashName)
                }
            }
            try refreshFromPersistence()
        }
    }

    private func restoreNoteLinks(noteIDs: [UUID], taskIDs: Set<UUID>, missingTask: UUID?) {
        for noteID in noteIDs {
            guard var note = try? dependencies.notes.fetch(id: noteID) else { continue }
            var changed = false
            for taskID in taskIDs where !note.taskIDs.contains(taskID) {
                note.taskIDs.append(taskID)
                changed = true
            }
            if let missingTask, note.taskIDs.contains(missingTask) == false {
                note.taskIDs.append(missingTask)
                changed = true
            }
            if changed {
                note.updatedAt = now()
                try? dependencies.notes.save(note)
            }
        }
    }

    // MARK: - Drag & Drop / Reordering

    public func reorderTask(_ taskID: UUID, before targetTaskID: UUID?, in list: [TaskItem]) {
        guard findTask(id: taskID) != nil, taskID != targetTaskID else { return }
        var remaining = list.compactMap { findTask(id: $0.id) }.filter { $0.id != taskID }
        guard let moving = findTask(id: taskID) else { return }
        let insertionIndex: Int = if let targetTaskID,
                                     let idx = remaining.firstIndex(where: { $0.id == targetTaskID }) {
            idx
        } else {
            remaining.count
        }
        remaining.insert(moving, at: insertionIndex)

        let timestamp = now()
        performMutation {
            for (index, var item) in remaining.enumerated() {
                let newOrder = Double(index + 1) * 10
                if item.sortOrder != newOrder {
                    item.sortOrder = newOrder
                    item.updatedAt = timestamp
                    try dependencies.tasks.save(item)
                }
            }
            try refreshFromPersistence()
        }
    }

    public func reorderProject(_ projectID: UUID, before targetProjectID: UUID?) {
        guard let moving = findProject(id: projectID), projectID != targetProjectID else { return }
        var remaining = projects.filter { $0.id != projectID }
        let insertionIndex: Int = if let targetProjectID,
                                     let idx = remaining.firstIndex(where: { $0.id == targetProjectID }) {
            idx
        } else {
            remaining.count
        }
        remaining.insert(moving, at: insertionIndex)

        let timestamp = now()
        performMutation {
            for (index, var item) in remaining.enumerated() {
                item.sortOrder = Double(index + 1) * 10
                item.updatedAt = timestamp
                try dependencies.projects.save(item)
            }
            try refreshFromPersistence()
        }
    }

    public func reorderTaskList(_ listID: UUID, before targetListID: UUID?, in projectID: UUID) {
        let projectLists = lists(inProject: projectID)
        guard let moving = projectLists.first(where: { $0.id == listID }), listID != targetListID else { return }
        var remaining = projectLists.filter { $0.id != listID }
        let insertionIndex: Int = if let targetListID,
                                     let idx = remaining.firstIndex(where: { $0.id == targetListID }) {
            idx
        } else {
            remaining.count
        }
        remaining.insert(moving, at: insertionIndex)

        let timestamp = now()
        performMutation {
            for (index, var item) in remaining.enumerated() {
                item.sortOrder = Double(index + 1) * 10
                item.updatedAt = timestamp
                try dependencies.taskLists.save(item)
            }
            try refreshFromPersistence()
        }
    }

    // MARK: - Smart Views & Saved Filters

    public var upcomingTasks: [TaskItem] {
        let startOfToday = calendar.dayInterval(containing: now()).start
        return tasks.filter { task in
            guard !task.isCompleted, let dueAt = task.dueAt else { return false }
            return dueAt >= startOfToday
        }
        .sorted { ($0.dueAt ?? .distantFuture) < ($1.dueAt ?? .distantFuture) }
    }

    public func tasks(matching filter: SavedFilter) -> [TaskItem] {
        let reference = now()
        return tasks.filter { filter.matches(task: $0, referenceDate: reference, calendar: calendar) }
    }

    @discardableResult
    public func createSavedFilter(
        name: String,
        iconName: String = "line.3.horizontal.decrease.circle",
        colorHex: String = "#8B8EFB",
        statusScope: FilterStatusScope = .open,
        priority: TaskPriority? = nil,
        tagID: UUID? = nil,
        projectID: UUID? = nil,
        dueScope: FilterDueScope = .any,
        searchQuery: String = ""
    ) -> SavedFilter? {
        let timestamp = now()
        let nextOrder = (savedFilters.map(\.sortOrder).max() ?? 0) + 1
        let filter = SavedFilter(
            name: DomainRules.normalizedName(name),
            iconName: iconName,
            colorHex: colorHex,
            statusScope: statusScope,
            priority: priority,
            tagID: tagID,
            projectID: projectID,
            dueScope: dueScope,
            searchQuery: searchQuery,
            sortOrder: nextOrder,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        return performMutation {
            try dependencies.savedFilters.save(filter)
            try refreshFromPersistence()
            return filter
        }
    }

    public func deleteSavedFilter(_ filter: SavedFilter) {
        performMutation {
            try dependencies.savedFilters.delete(id: filter.id)
            pushUndo(title: "Delete smart view \"\(filter.displayName)\"") { [dependencies] in
                try dependencies.savedFilters.save(filter)
            }
            try refreshFromPersistence()
        }
    }

    public func updateSavedFilter(_ filter: SavedFilter) {
        var updated = filter
        updated.name = DomainRules.normalizedName(updated.name)
        updated.updatedAt = now()
        performMutation {
            try dependencies.savedFilters.save(updated)
            try refreshFromPersistence()
        }
    }

    public func reorderSavedFilter(_ filterID: UUID, before targetID: UUID?) {
        guard let moving = savedFilters.first(where: { $0.id == filterID }), filterID != targetID else { return }
        var remaining = savedFilters.filter { $0.id != filterID }
        let insertionIndex: Int = if let targetID,
                                     let index = remaining.firstIndex(where: { $0.id == targetID }) {
            index
        } else {
            remaining.count
        }
        remaining.insert(moving, at: insertionIndex)

        let timestamp = now()
        performMutation {
            for (index, var filter) in remaining.enumerated() {
                filter.sortOrder = Double(index + 1) * 10
                filter.updatedAt = timestamp
                try dependencies.savedFilters.save(filter)
            }
            try refreshFromPersistence()
        }
    }

    public func savedFilter(id: UUID) -> SavedFilter? {
        savedFilters.first { $0.id == id }
    }

    // MARK: - Powerful Search & Recent Items

    public func recordRecentItem(id: UUID, kind: RecentItemKind, title: String, subtitle: String) {
        let item = RecentWorkspaceItem(id: id, kind: kind, title: title, subtitle: subtitle, accessedAt: now())
        recentItems.removeAll { $0.id == id && $0.kind == kind }
        recentItems.insert(item, at: 0)
        if recentItems.count > 8 {
            recentItems = Array(recentItems.prefix(8))
        }
        persistRecentItems()
    }

    public func clearRecentItems() {
        recentItems = []
        persistRecentItems()
    }

    func loadPersistedRecentItems() -> [RecentWorkspaceItem] {
        guard let data = defaults.data(forKey: Self.recentItemsKey),
              let decoded = try? JSONDecoder().decode([RecentWorkspaceItem].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(8))
    }

    private func persistRecentItems() {
        guard let data = try? JSONEncoder().encode(recentItems) else { return }
        defaults.set(data, forKey: Self.recentItemsKey)
    }

    public func advancedSearch(_ criteria: SearchFilterCriteria) -> WorkspaceSearchResults {
        var parsedCriteria = criteria
        let freeText = parseInlineSearchOperators(from: criteria.query, into: &parsedCriteria)
        let trimmed = freeText.trimmingCharacters(in: .whitespacesAndNewlines)

        let hasText = !trimmed.isEmpty
        if !hasText && !parsedCriteria.hasActiveFilters {
            return WorkspaceSearchResults(tasks: [], notes: [], projects: [], tags: [])
        }

        let reference = now()
        let filterProxy = SavedFilter(
            name: "Search",
            statusScope: parsedCriteria.status,
            priority: parsedCriteria.priority,
            tagID: parsedCriteria.tagID,
            projectID: parsedCriteria.projectID,
            dueScope: parsedCriteria.dueScope,
            searchQuery: ""
        )

        let scoredTasks: [(TaskItem, Int)] = tasks.compactMap { task in
            guard filterProxy.matches(task: task, referenceDate: reference, calendar: calendar) else {
                return nil
            }
            if !hasText {
                return (task, task.isCompleted ? 1 : 10)
            }
            let score = searchScore(
                query: trimmed,
                title: task.displayTitle,
                body: task.details,
                extraTokens: tags(for: task).map(\.name) + [task.projectID.flatMap { findProject(id: $0)?.name } ?? ""],
                isActive: !task.isCompleted
            )
            return score > 0 ? (task, score) : nil
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.updatedAt > rhs.0.updatedAt
        }

        let scoredNotes: [(Note, Int)] = notes.compactMap { note in
            if let folderID = parsedCriteria.folderID, note.folderID != folderID { return nil }
            if let projectID = parsedCriteria.projectID, note.projectID != projectID { return nil }
            if parsedCriteria.status == .done || parsedCriteria.priority != nil || parsedCriteria.tagID != nil {
                return nil
            }
            if !hasText {
                return (note, note.isFavorite ? 15 : 8)
            }
            let folderName = note.folderID.flatMap { findFolder(id: $0)?.name } ?? ""
            let score = searchScore(
                query: trimmed,
                title: note.displayTitle,
                body: note.bodyMarkdown,
                extraTokens: [folderName],
                isActive: true
            )
            return score > 0 ? (note, score + (note.isFavorite ? 5 : 0)) : nil
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.updatedAt > rhs.0.updatedAt
        }

        let matchingProjects: [Project] = if hasText && parsedCriteria.folderID == nil && parsedCriteria.tagID == nil {
            projects.compactMap { project -> (Project, Int)? in
                let score = searchScore(query: trimmed, title: project.displayName, body: project.summary, extraTokens: [], isActive: true)
                return score > 0 ? (project, score) : nil
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
        } else {
            []
        }

        let matchingTags: [Tag] = if hasText {
            tags.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
        } else {
            []
        }

        return WorkspaceSearchResults(
            tasks: scoredTasks.map(\.0),
            notes: scoredNotes.map(\.0),
            projects: matchingProjects,
            tags: matchingTags
        )
    }

    private func parseInlineSearchOperators(from raw: String, into criteria: inout SearchFilterCriteria) -> String {
        var remainingTokens: [String] = []
        for token in raw.split(separator: " ").map(String.init) {
            let lower = token.lowercased()
            if lower.hasPrefix("tag:") {
                let value = String(lower.dropFirst(4))
                if let tag = tags.first(where: { $0.name.lowercased() == value || $0.name.lowercased().contains(value) }) {
                    criteria.tagID = tag.id
                    continue
                }
            } else if lower.hasPrefix("priority:") {
                let value = String(lower.dropFirst(9))
                if let p = TaskPriority(rawValue: value) {
                    criteria.priority = p
                    continue
                }
            } else if lower.hasPrefix("status:") {
                let value = String(lower.dropFirst(7))
                switch value {
                case "open": criteria.status = .open; continue
                case "inprogress", "progress": criteria.status = .inProgress; continue
                case "done", "completed": criteria.status = .done; continue
                case "all": criteria.status = .all; continue
                default: break
                }
            } else if lower.hasPrefix("project:") {
                let value = String(lower.dropFirst(8))
                if let proj = projects.first(where: { $0.name.lowercased().contains(value) }) {
                    criteria.projectID = proj.id
                    continue
                }
            } else if lower.hasPrefix("folder:") {
                let value = String(lower.dropFirst(7))
                if let folder = folders.first(where: { $0.name.lowercased().contains(value) }) {
                    criteria.folderID = folder.id
                    continue
                }
            } else if lower.hasPrefix("due:") {
                let value = String(lower.dropFirst(4))
                switch value {
                case "overdue": criteria.dueScope = .overdue; continue
                case "today": criteria.dueScope = .today; continue
                case "upcoming": criteria.dueScope = .upcoming; continue
                case "week", "thisweek": criteria.dueScope = .thisWeek; continue
                case "none", "nodate": criteria.dueScope = .noDate; continue
                default: break
                }
            } else if lower == "is:overdue" {
                criteria.dueScope = .overdue
                continue
            } else if lower == "is:today" {
                criteria.dueScope = .today
                continue
            } else if lower == "is:upcoming" {
                criteria.dueScope = .upcoming
                continue
            } else if lower == "is:week" {
                criteria.dueScope = .thisWeek
                continue
            } else if lower == "is:someday" || lower == "is:nodate" {
                criteria.dueScope = .noDate
                continue
            }
            remainingTokens.append(token)
        }
        return remainingTokens.joined(separator: " ")
    }

    private func searchScore(
        query: String,
        title: String,
        body: String,
        extraTokens: [String],
        isActive: Bool
    ) -> Int {
        let q = query.lowercased()
        let lowerTitle = title.lowercased()
        var score = 0

        if lowerTitle == q {
            score += 100
        } else if lowerTitle.hasPrefix(q) {
            score += 75
        } else if lowerTitle.contains(q) {
            score += 50
        } else if body.localizedCaseInsensitiveContains(q) {
            score += 25
        } else if extraTokens.contains(where: { $0.localizedCaseInsensitiveContains(q) }) {
            score += 20
        }

        if score > 0 && isActive {
            score += 10
        }
        return score
    }

    // MARK: - Reminders, Permissions & Missed Alerts

    /// Deterministic preview of the next occurrences for a task, anchored on its
    /// due date (or now when it has none). Used by the inspector and tests.
    public func recurrencePreview(for taskID: UUID, count: Int = 5) -> [Date] {
        guard let rule = recurrences[taskID] else { return [] }
        let anchor = findTask(id: taskID)?.dueAt ?? now()
        return rule.previewDates(startingFrom: anchor, count: count, calendar: calendar)
    }

    public func nextRecurrenceDate(for taskID: UUID) -> Date? {
        recurrencePreview(for: taskID, count: 1).first
    }

    /// Re-evaluates which reminders have slipped past their fire time. The UI
    /// calls this periodically and when the app becomes active so the missed
    /// banner is never stale.
    public func refreshMissedReminders() {
        do {
            try refreshFromPersistence()
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func refreshReminderPermissionStatus() async {
        reminderPermissionStatus = await reminderScheduler.authorizationStatus()
    }

    @discardableResult
    public func requestReminderPermission() async -> Bool {
        let granted = await reminderScheduler.requestAuthorization()
        reminderPermissionStatus = await reminderScheduler.authorizationStatus()
        return granted
    }

    public func sendTestNotification() {
        reminderScheduler.sendTestNotification()
    }

    public func syncPendingReminderNotifications() {
        let current = now()
        let items: [(Reminder, String)] = reminders.values.compactMap { reminder in
            guard reminder.isPending,
                  reminder.remindAt > current,
                  let task = findTask(id: reminder.taskID),
                  !task.isCompleted else { return nil }
            return (reminder, task.displayTitle)
        }
        reminderScheduler.syncPending(items)
    }

    public func rescheduleReminder(_ reminder: Reminder, to newDate: Date) {
        let timestamp = now()
        var updated = reminder
        updated.remindAt = newDate
        updated.deliveredAt = nil
        updated.updatedAt = timestamp
        let title = findTask(id: reminder.taskID)?.displayTitle ?? "Task reminder"

        performMutation {
            reminderScheduler.cancel(notificationIdentifier: reminder.notificationIdentifier)
            try dependencies.reminders.save(updated)
            if newDate > timestamp {
                reminderScheduler.schedule(reminder: updated, taskTitle: title)
            }
            try refreshFromPersistence()
        }
    }

    public func snoozeReminder(taskID: UUID, minutes: Int) {
        let base = now()
        let targetDate = base.addingTimeInterval(TimeInterval(minutes * 60))
        if let existing = reminders[taskID] {
            rescheduleReminder(existing, to: targetDate)
        } else {
            setReminder(for: taskID, remindAt: targetDate)
        }
    }

    public func dismissMissedReminder(_ reminder: Reminder) {
        var updated = reminder
        updated.deliveredAt = now()
        updated.updatedAt = now()
        performMutation {
            try dependencies.reminders.save(updated)
            try refreshFromPersistence()
        }
    }

    public func dismissAllMissedReminders() {
        let current = now()
        performMutation {
            for item in missedReminders {
                var updated = item.reminder
                updated.deliveredAt = current
                updated.updatedAt = current
                try dependencies.reminders.save(updated)
            }
            try refreshFromPersistence()
        }
    }

    public func handleNotificationAction(taskID: UUID, action: ReminderAction) {
        switch action {
        case .completeTask:
            if let task = findTask(id: taskID), !task.isCompleted {
                toggleTaskCompletion(task)
            }
        case .snooze15Minutes:
            snoozeReminder(taskID: taskID, minutes: 15)
        case .snooze1Hour:
            snoozeReminder(taskID: taskID, minutes: 60)
        }
    }

    // MARK: - Backup, Restore & Markdown Export

    public func exportBackupData() throws -> Data {
        let backupAttachments = attachments.map { attachment in
            BackupAttachment(
                attachment: attachment,
                data: try? dependencies.fileStore.read(relativePath: attachment.relativePath)
            )
        }
        let archive = SlateBackupArchive(
            exportedAt: now(),
            projects: projects + archivedProjects,
            taskLists: taskLists,
            tags: tags,
            tasks: tasks,
            notes: notes,
            folders: folders,
            recurrences: Array(recurrences.values),
            reminders: Array(reminders.values),
            savedFilters: savedFilters,
            attachments: backupAttachments
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    public func restoreBackup(from data: Data, mode: BackupRestoreMode) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(SlateBackupArchive.self, from: data)

        guard archive.formatVersion <= SlateBackupArchive.currentFormatVersion else {
            throw BackupValidationError.unsupportedFormat(
                found: archive.formatVersion,
                supported: SlateBackupArchive.currentFormatVersion
            )
        }
        guard !archive.projects.isEmpty
                || !archive.tasks.isEmpty
                || !archive.notes.isEmpty
                || !archive.folders.isEmpty
                || !archive.tags.isEmpty
                || !archive.savedFilters.isEmpty
                || !archive.attachments.isEmpty else {
            throw BackupValidationError.emptyArchive
        }

        let oldAttachmentPaths = attachments.map(\.relativePath)
        var restoredPaths: Set<String> = []
        var restoredAttachments: [Attachment] = []

        for backup in archive.attachments {
            var attachment = backup.attachment
            if let fileData = backup.data {
                let stored = try dependencies.fileStore.importData(
                    fileData,
                    originalName: attachment.originalName,
                    uti: attachment.uti
                )
                attachment.fileName = stored.fileName
                attachment.relativePath = stored.relativePath
                attachment.byteSize = stored.byteSize
                attachment.kind = stored.kind
            }
            restoredPaths.insert(attachment.relativePath)
            restoredAttachments.append(attachment)
        }

        try dependencies.database.transaction {
            if mode == .replace {
                try dependencies.database.execute("DELETE FROM saved_filters;")
                try dependencies.database.execute("DELETE FROM reminders;")
                try dependencies.database.execute("DELETE FROM recurrence_rules;")
                try dependencies.database.execute("DELETE FROM note_tasks;")
                try dependencies.database.execute("DELETE FROM notes;")
                try dependencies.database.execute("DELETE FROM note_folders;")
                try dependencies.database.execute("DELETE FROM task_tags;")
                try dependencies.database.execute("DELETE FROM subtasks;")
                try dependencies.database.execute("DELETE FROM tasks;")
                try dependencies.database.execute("DELETE FROM task_lists;")
                try dependencies.database.execute("DELETE FROM tags;")
                try dependencies.database.execute("DELETE FROM projects;")
                try dependencies.database.execute("DELETE FROM attachments;")
            }

            for project in archive.projects { try dependencies.projects.save(project) }
            for list in archive.taskLists { try dependencies.taskLists.save(list) }
            for tag in archive.tags { try dependencies.tags.save(tag) }
            for task in archive.tasks { try dependencies.tasks.save(task) }
            for folder in archive.folders { try dependencies.folders.save(folder) }
            for note in archive.notes { try dependencies.notes.save(note) }
            for rule in archive.recurrences { try dependencies.recurrences.save(rule) }
            for reminder in archive.reminders { try dependencies.reminders.save(reminder) }
            for filter in archive.savedFilters { try dependencies.savedFilters.save(filter) }
            for attachment in restoredAttachments { try dependencies.attachments.save(attachment) }
        }

        if mode == .replace {
            for path in oldAttachmentPaths where !restoredPaths.contains(path) {
                try? dependencies.fileStore.remove(relativePath: path)
            }
        }

        undoStack.removeAll()
        lastUndoToast = nil
        try refreshFromPersistence()
        syncPendingReminderNotifications()
    }

    @discardableResult
    public func exportMarkdownNotes(to directoryURL: URL) throws -> Int {
        let fm = FileManager.default
        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        var exportedCount = 0
        var usedNames: Set<String> = []

        for note in notes {
            let base = note.displayTitle
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let fileName = (base.isEmpty ? "Untitled Note" : base)
            var candidate = "\(fileName).md"
            var counter = 2
            while usedNames.contains(candidate.lowercased()) {
                candidate = "\(fileName) (\(counter)).md"
                counter += 1
            }
            usedNames.insert(candidate.lowercased())

            let content = "# \(note.displayTitle)\n\n\(note.bodyMarkdown)"
            let fileURL = directoryURL.appendingPathComponent(candidate)
            try Data(content.utf8).write(to: fileURL, options: .atomic)
            exportedCount += 1
        }
        return exportedCount
    }
}
