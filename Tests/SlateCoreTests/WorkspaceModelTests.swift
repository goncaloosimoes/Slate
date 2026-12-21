import Foundation
import Testing
@testable import SlateCore

@MainActor
@Suite("Workspace application model")
struct WorkspaceModelTests {
    @Test("Sidebar counts and folder summaries come from persisted data")
    func workspaceCounts() throws {
        let directory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let paths = try AppPaths(rootDirectory: directory)
        let dependencies = try AppDependencies(paths: paths)

        let project = TestSupport.project()
        try dependencies.projects.save(project)

        let dueToday = TaskItem(
            title: "Due today",
            dueAt: TestSupport.date(2026, 5, 12, 16)
        )
        try dependencies.tasks.save(dueToday)

        let inbox = TaskItem(title: "Inbox thought", isInbox: true)
        try dependencies.tasks.save(inbox)

        var completed = TaskItem(title: "Finished item")
        completed.markCompleted(at: TestSupport.date(2026, 5, 12, 8))
        try dependencies.tasks.save(completed)

        let folder = NoteFolder(name: "Research")
        try dependencies.folders.save(folder)
        let note = Note(title: "A note", bodyMarkdown: "# Hello", folderID: folder.id)
        try dependencies.notes.save(note)

        let calendar = TestSupport.calendar()
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: calendar,
            now: { TestSupport.date(2026, 5, 12, 12) }
        )
        workspace.load()

        #expect(workspace.state == .ready)
        #expect(workspace.projects.map(\.id) == [project.id])
        #expect(workspace.counts.projects == 1)
        #expect(workspace.counts.inbox == 1)
        #expect(workspace.counts.today == 1)
        #expect(workspace.counts.openTasks == 2)
        #expect(workspace.counts.completedToday == 1)
        #expect(workspace.counts.notes == 1)
        #expect(workspace.counts.folders == 1)
        #expect(workspace.folderTrees.first?.folder.id == folder.id)
        #expect(workspace.folderTrees.first?.noteCount == 1)
        #expect(workspace.verifyDatabase().lowercased() == "ok")

        let info = workspace.libraryInfo
        #expect(FileManager.default.fileExists(atPath: info.databaseURL.path))
        #expect(FileManager.default.fileExists(atPath: info.attachmentsURL.path))
        #expect(info.databaseBytes > 0)
    }

    @Test("Text note export writes plain text files")
    func textNoteExport() throws {
        let directory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dependencies = try AppDependencies.ephemeral()
        let workspace = WorkspaceModel(dependencies: dependencies)
        workspace.load()

        _ = workspace.createNote(title: "Release", bodyMarkdown: "Plain text body")
        let exportDirectory = directory.appendingPathComponent("notes")
        let count = try workspace.exportTextNotes(to: exportDirectory)

        #expect(count == 1)
        let exported = try String(
            contentsOf: exportDirectory.appendingPathComponent("Release.txt"),
            encoding: .utf8
        )
        #expect(exported == "Plain text body")
    }

    @Test("Task creation, subtasks, tags and recurrence completion work end-to-end")
    func taskLifecycleAndRecurrence() throws {
        let dependencies = try AppDependencies.ephemeral()
        let calendar = TestSupport.calendar()
        var current = TestSupport.date(2026, 5, 12, 9)
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: calendar,
            now: { current }
        )
        workspace.load()

        let tag = try #require(workspace.createTag(name: "Deep Work", colorHex: "#8B8EFB"))
        let created = try #require(workspace.createTask(
            title: "Weekly Review",
            priority: .high,
            dueAt: TestSupport.date(2026, 5, 12, 17),
            isInbox: true,
            tagIDs: [tag.id],
            recurrenceFrequency: .weekly
        ))

        workspace.addSubtask(to: created.id, title: "Clear inbox")
        workspace.addSubtask(to: created.id, title: "Plan sprint")

        var loaded = try #require(workspace.findTask(id: created.id))
        #expect(loaded.subtasks.count == 2)
        #expect(workspace.tags(for: loaded).map(\.id) == [tag.id])
        #expect(workspace.recurrences[created.id]?.frequency == .weekly)

        let firstSubtask = try #require(loaded.subtasks.first)
        workspace.toggleSubtask(taskID: created.id, subtaskID: firstSubtask.id)
        loaded = try #require(workspace.findTask(id: created.id))
        #expect(loaded.completedSubtaskCount == 1)

        // Completing a recurring task marks it done and spawns the next occurrence with reset subtasks
        current = TestSupport.date(2026, 5, 12, 18)
        workspace.toggleTaskCompletion(loaded)

        #expect(workspace.tasks.count == 2)
        let completed = try #require(workspace.findTask(id: created.id))
        #expect(completed.isCompleted)
        #expect(workspace.recurrences[created.id] == nil)

        let next = try #require(workspace.tasks.first(where: { $0.id != created.id }))
        #expect(!next.isCompleted)
        #expect(next.title == "Weekly Review")
        #expect(next.subtasks.count == 2)
        #expect(next.subtasks.allSatisfy { !$0.isDone })
        #expect(next.tagIDs == [tag.id])
        #expect(workspace.recurrences[next.id]?.frequency == .weekly)
        #expect(calendar.isDate(try #require(next.dueAt), inSameDayAs: TestSupport.date(2026, 5, 19, 17)))
    }

    @Test("Projects preserve tasks and notes on deletion and support lists and archiving")
    func projectAndNoteOperations() throws {
        let dependencies = try AppDependencies.ephemeral()
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: TestSupport.calendar(),
            now: { TestSupport.date(2026, 5, 12, 12) }
        )
        workspace.load()

        let project = try #require(workspace.createProject(name: "Orbit", summary: "Launch prep"))
        let list = try #require(workspace.createTaskList(projectID: project.id, name: "Milestones"))
        let task = try #require(workspace.createTask(title: "Ship 1.0", projectID: project.id, listID: list.id))
        let folder = try #require(workspace.createFolder(name: "Specs"))
        let note = try #require(workspace.createNote(title: "Release Notes", bodyMarkdown: "All systems go.", folderID: folder.id, projectID: project.id))

        workspace.linkNote(note.id, toTask: task.id)
        #expect(workspace.linkedTasks(for: try #require(workspace.findNote(id: note.id))).map(\.id) == [task.id])
        #expect(workspace.linkedNotes(for: task).map(\.id) == [note.id])

        workspace.setProjectArchived(project, archived: true)
        #expect(workspace.projects.isEmpty)
        #expect(workspace.archivedProjects.count == 1)

        workspace.deleteProject(project)
        #expect(workspace.archivedProjects.isEmpty)

        // Tasks and notes survive project deletion
        let survivingTask = try #require(workspace.findTask(id: task.id))
        let survivingNote = try #require(workspace.findNote(id: note.id))
        #expect(survivingTask.projectID == nil)
        #expect(survivingNote.projectID == nil)
    }

    @Test("Attachments are cleaned up when deleting notes and statistics reflect real activity")
    func attachmentsAndStatistics() throws {
        let dependencies = try AppDependencies.ephemeral()
        let sourceDir = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: sourceDir) }
        let fileURL = sourceDir.appendingPathComponent("spec.md")
        try Data("# Spec".utf8).write(to: fileURL)

        let calendar = TestSupport.calendar()
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: calendar,
            now: { TestSupport.date(2026, 5, 12, 12) }
        )
        workspace.load()

        let note = try #require(workspace.createNote(title: "Spec Note", bodyMarkdown: "Word one two three"))
        let attachment = try #require(workspace.importAttachment(from: fileURL, noteID: note.id))
        let storedURL = try #require(workspace.attachmentURL(for: attachment))
        #expect(FileManager.default.fileExists(atPath: storedURL.path))

        let openTask = try #require(workspace.createTask(title: "Overdue task", priority: .high, dueAt: TestSupport.date(2026, 5, 10, 12)))
        let doneTask = try #require(workspace.createTask(title: "Done today", priority: .medium, dueAt: TestSupport.date(2026, 5, 12, 15)))
        workspace.toggleTaskCompletion(doneTask)

        let stats = workspace.statistics(days: 7)
        #expect(stats.totalTasks == 2)
        #expect(stats.openTasks == 1)
        #expect(stats.completedTasks == 1)
        #expect(stats.completedToday == 1)
        #expect(stats.overdueTasks == 1)
        #expect(stats.currentStreakDays == 1)
        #expect(stats.totalNotes == 1)
        #expect(stats.totalWords == 4)
        #expect(stats.dailyCompletions.count == 7)
        #expect(stats.dailyCompletions.last?.count == 1)

        let search = workspace.search(query: "Overdue")
        #expect(search.tasks.map(\.id) == [openTask.id])

        workspace.deleteNote(note)
        #expect(workspace.notes.isEmpty)
        #expect(workspace.attachments.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: storedURL.path))
    }

    @Test("Weekly weekday recurrence and previewDates generate deterministic schedules")
    func weeklyWeekdayRecurrenceAndPreview() throws {
        let calendar = TestSupport.calendar()
        // 2026-05-12 is a Tuesday (weekday = 3)
        let tuesday = TestSupport.date(2026, 5, 12, 9)
        let rule = RecurrenceRule(
            taskID: UUID(),
            frequency: .weekly,
            interval: 1,
            weekdays: [2, 4, 6] // Mon, Wed, Fri
        )

        let preview = rule.previewDates(startingFrom: tuesday, count: 4, calendar: calendar)
        #expect(preview.count == 4)
        // Next after Tuesday should be Wednesday (4), then Friday (6), then Monday (2), then Wednesday (4)
        #expect(calendar.component(.weekday, from: preview[0]) == 4)
        #expect(calendar.component(.weekday, from: preview[1]) == 6)
        #expect(calendar.component(.weekday, from: preview[2]) == 2)
        #expect(calendar.component(.weekday, from: preview[3]) == 4)
    }

    @Test("Undo restores deleted tasks, notes, projects, folders and attachments")
    func undoDeletionWorkflows() throws {
        let dependencies = try AppDependencies.ephemeral()
        let sourceDir = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: sourceDir) }
        let fileURL = sourceDir.appendingPathComponent("brief.txt")
        try Data("Brief".utf8).write(to: fileURL)

        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: TestSupport.calendar(),
            now: { TestSupport.date(2026, 5, 12, 10) }
        )
        workspace.load()

        let project = try #require(workspace.createProject(name: "Alpha"))
        let folder = try #require(workspace.createFolder(name: "Docs"))
        let task = try #require(workspace.createTask(title: "Keep me", projectID: project.id))
        let note = try #require(workspace.createNote(title: "Spec", bodyMarkdown: "Hello", folderID: folder.id, projectID: project.id))
        let attachment = try #require(workspace.importAttachment(from: fileURL, noteID: note.id))
        let storedURL = try #require(workspace.attachmentURL(for: attachment))

        // Delete task -> undo
        workspace.deleteTask(task)
        #expect(workspace.tasks.isEmpty)
        #expect(workspace.canUndo)
        workspace.undo()
        #expect(workspace.tasks.count == 1)

        // Delete note (with attachment) -> undo
        workspace.deleteNote(note)
        #expect(workspace.notes.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: storedURL.path))
        workspace.undo()
        #expect(workspace.notes.count == 1)
        #expect(workspace.attachments.count == 1)
        #expect(FileManager.default.fileExists(atPath: storedURL.path))

        // Delete project -> undo restores project and task/note links
        workspace.deleteProject(project)
        #expect(workspace.projects.isEmpty)
        #expect(workspace.findTask(id: task.id)?.projectID == nil)
        workspace.undo()
        #expect(workspace.projects.count == 1)
        #expect(workspace.findTask(id: task.id)?.projectID == project.id)
        #expect(workspace.findNote(id: note.id)?.projectID == project.id)

        // Delete folder -> undo restores folder and note membership
        workspace.deleteFolder(folder)
        #expect(workspace.folders.isEmpty)
        #expect(workspace.findNote(id: note.id)?.folderID == nil)
        workspace.undo()
        #expect(workspace.folders.count == 1)
        #expect(workspace.findNote(id: note.id)?.folderID == folder.id)
    }

    @Test("Bulk actions, reordering, saved filters, advanced search and backup work end-to-end")
    func organizationSearchAndBackup() throws {
        let dependencies = try AppDependencies.ephemeral()
        let calendar = TestSupport.calendar()
        let current = TestSupport.date(2026, 5, 12, 12)
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: calendar,
            now: { current }
        )
        workspace.load()

        let proj = try #require(workspace.createProject(name: "Core"))
        let tag = try #require(workspace.createTag(name: "Urgent", colorHex: "#F06A63"))
        let t1 = try #require(workspace.createTask(title: "Fix crash", priority: .high, dueAt: TestSupport.date(2026, 5, 10, 12)))
        let t2 = try #require(workspace.createTask(title: "Write docs", priority: .low, dueAt: TestSupport.date(2026, 5, 14, 12)))

        // Bulk priority, tag, move, complete
        workspace.bulkSetPriority(ids: [t1.id, t2.id], priority: .medium)
        workspace.bulkAddTag(ids: [t1.id, t2.id], tag: tag)
        workspace.bulkMoveTasks(ids: [t1.id, t2.id], toProject: proj.id, listID: nil, isInbox: false)
        #expect(workspace.findTask(id: t1.id)?.priority == .medium)
        #expect(workspace.findTask(id: t2.id)?.tagIDs == [tag.id])
        #expect(workspace.findTask(id: t1.id)?.projectID == proj.id)

        // Reorder tasks
        workspace.reorderTask(t2.id, before: t1.id, in: [t1, t2])
        #expect(workspace.tasks.first?.id == t2.id)

        // Saved filter
        let overdueFilter = try #require(workspace.createSavedFilter(name: "Overdue Urgent", tagID: tag.id, dueScope: .overdue))
        #expect(workspace.tasks(matching: overdueFilter).map(\.id) == [t1.id])

        // Advanced search with inline operator
        let searchResults = workspace.advancedSearch(SearchFilterCriteria(query: "tag:urgent is:overdue fix"))
        #expect(searchResults.tasks.map(\.id) == [t1.id])

        // Missed reminders
        workspace.setReminder(for: t1.id, remindAt: TestSupport.date(2026, 5, 12, 11))
        #expect(workspace.missedReminders.count == 1)
        workspace.handleNotificationAction(taskID: t1.id, action: .snooze1Hour)
        #expect(workspace.missedReminders.isEmpty)

        // Backup & restore (replace)
        let backupData = try workspace.exportBackupData()
        workspace.deleteTask(t1)
        workspace.deleteTask(t2)
        #expect(workspace.tasks.isEmpty)
        try workspace.restoreBackup(from: backupData, mode: .replace)
        #expect(workspace.tasks.count == 2)
        #expect(workspace.savedFilters.count == 1)
        _ = current
    }

    @Test("Updating task or note content updates local state and persists cleanly")
    func localContentUpdates() throws {
        let dependencies = try AppDependencies.ephemeral()
        var current = TestSupport.date(2026, 5, 12, 10)
        let workspace = WorkspaceModel(
            dependencies: dependencies,
            calendar: TestSupport.calendar(),
            now: { current }
        )
        workspace.load()

        var task = try #require(workspace.createTask(title: "Initial task", details: "Old details", isInbox: true))
        let note1 = try #require(workspace.createNote(title: "First", bodyMarkdown: "Body 1"))
        current = TestSupport.date(2026, 5, 12, 10, 5)
        let note2 = try #require(workspace.createNote(title: "Second", bodyMarkdown: "Body 2"))
        #expect(workspace.notes.first?.id == note2.id)

        // Update task title & details locally
        current = TestSupport.date(2026, 5, 12, 10, 10)
        task.title = "Updated task"
        task.details = "New details"
        workspace.updateTask(task)
        #expect(workspace.findTask(id: task.id)?.title == "Updated task")
        #expect(workspace.findTask(id: task.id)?.details == "New details")
        #expect(workspace.counts.inbox == 1)
        #expect(try dependencies.tasks.fetch(id: task.id)?.details == "New details")

        // Update note1 content locally — moves to top (most recently updated) and persists
        current = TestSupport.date(2026, 5, 12, 10, 15)
        var editedNote1 = note1
        editedNote1.bodyMarkdown = "Updated body 1"
        workspace.updateNote(editedNote1)
        #expect(workspace.notes.first?.id == note1.id)
        #expect(workspace.findNote(id: note1.id)?.bodyMarkdown == "Updated body 1")
        #expect(try dependencies.notes.fetch(id: note1.id)?.bodyMarkdown == "Updated body 1")
    }
}
