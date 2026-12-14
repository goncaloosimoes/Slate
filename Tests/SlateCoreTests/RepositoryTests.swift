import Foundation
import Testing
@testable import SlateCore

@Suite("Project persistence")
struct ProjectRepositoryTests {
    @Test("Project lifecycle and archive filtering")
    func projectLifecycle() throws {
        let database = try TestSupport.database()
        let repository = SQLiteProjectRepository(database: database)

        var project = TestSupport.project(name: "Orbit")
        try repository.save(project)

        #expect(try repository.count(includeArchived: false) == 1)
        var fetched = try #require(try repository.fetch(id: project.id))
        #expect(fetched.name == "Orbit")
        #expect(fetched.accentHex == "#55B8EA")
        #expect(!fetched.isArchived)

        project.name = "Orbit II"
        project.isArchived = true
        project.updatedAt = TestSupport.date(2026, 1, 11)
        try repository.save(project)

        #expect(try repository.count(includeArchived: false) == 0)
        #expect(try repository.count(includeArchived: true) == 1)
        fetched = try #require(try repository.fetch(id: project.id))
        #expect(fetched.name == "Orbit II")
        #expect(fetched.isArchived)

        try repository.delete(id: project.id)
        #expect(try repository.fetch(id: project.id) == nil)
    }

    @Test("Invalid projects are rejected before writing")
    func invalidProject() throws {
        let database = try TestSupport.database()
        let repository = SQLiteProjectRepository(database: database)
        #expect(throws: DomainValidationError.self) {
            try repository.save(Project(name: "  "))
        }
        #expect(try repository.count(includeArchived: true) == 0)
    }
}

@Suite("Task persistence")
struct TaskRepositoryTests {
    @Test("Tasks round-trip with subtasks, tags and relationships")
    func taskRoundTrip() throws {
        let database = try TestSupport.database()
        let projectRepository = SQLiteProjectRepository(database: database)
        let taskRepository = SQLiteTaskRepository(database: database)
        let tagRepository = SQLiteTagRepository(database: database)

        let project = TestSupport.project()
        try projectRepository.save(project)

        let focus = TestSupport.tag(name: "focus")
        let deepWork = TestSupport.tag(name: "deep-work")
        try tagRepository.save(focus)
        try tagRepository.save(deepWork)

        let taskID = UUID()
        let task = TaskItem(
            id: taskID,
            title: "Build persistence",
            details: "Implement repositories",
            status: .inProgress,
            priority: .high,
            dueAt: TestSupport.date(2026, 2, 14, 17),
            projectID: project.id,
            sortOrder: 4,
            createdAt: TestSupport.date(2026, 2, 1),
            updatedAt: TestSupport.date(2026, 2, 2),
            tagIDs: [focus.id, deepWork.id],
            subtasks: [
                Subtask(taskID: taskID, title: "Schema", isDone: true, sortOrder: 0),
                Subtask(taskID: taskID, title: "Repositories", isDone: false, sortOrder: 1)
            ]
        )
        try taskRepository.save(task)

        let fetched = try #require(try taskRepository.fetch(id: taskID))
        #expect(fetched.title == "Build persistence")
        #expect(fetched.details == "Implement repositories")
        #expect(fetched.status == .inProgress)
        #expect(fetched.priority == .high)
        #expect(fetched.dueAt == task.dueAt)
        #expect(fetched.projectID == project.id)
        #expect(fetched.sortOrder == 4)
        #expect(Set(fetched.tagIDs) == Set([focus.id, deepWork.id]))
        #expect(fetched.subtasks.map(\.title) == ["Schema", "Repositories"])
        #expect(fetched.subtasks.map(\.isDone) == [true, false])

        var updated = fetched
        updated.markCompleted(at: TestSupport.date(2026, 2, 3, 9))
        updated.subtasks[1].isDone = true
        updated.subtasks[1].updatedAt = TestSupport.date(2026, 2, 3, 9)
        updated.title = "Build persistence and tests"
        try taskRepository.save(updated)

        let completed = try #require(try taskRepository.fetch(id: taskID))
        #expect(completed.status == .done)
        #expect(completed.completedAt == TestSupport.date(2026, 2, 3, 9))
        #expect(completed.subtaskProgress == 1)
        #expect(completed.title == "Build persistence and tests")

        try taskRepository.delete(id: taskID)
        #expect(try taskRepository.fetch(id: taskID) == nil)
    }

    @Test("Counts respect status, due dates and timezone boundaries")
    func taskCounts() throws {
        let database = try TestSupport.database()
        let repository = SQLiteTaskRepository(database: database)
        let calendar = TestSupport.calendar()
        let now = TestSupport.date(2026, 3, 10, 9)
        let today = TestSupport.date(2026, 3, 10, 18)
        let yesterday = TestSupport.date(2026, 3, 9, 23)
        let tomorrow = TestSupport.date(2026, 3, 11, 9)

        try repository.save(TaskItem(title: "Inbox item", dueAt: today, isInbox: true))
        try repository.save(TaskItem(title: "Overdue", status: .inProgress, dueAt: yesterday))
        try repository.save(TaskItem(title: "Due today", dueAt: today))
        try repository.save(TaskItem(title: "Future", dueAt: tomorrow))
        try repository.save(
            TaskItem(
                title: "Completed today",
                status: .done,
                dueAt: today,
                completedAt: TestSupport.date(2026, 3, 10, 8)
            )
        )
        try repository.save(
            TaskItem(
                title: "Completed yesterday",
                status: .done,
                dueAt: yesterday,
                completedAt: TestSupport.date(2026, 3, 9, 20)
            )
        )

        let counts = try repository.counts(on: now, calendar: calendar)
        #expect(counts.inboxOpen == 1)
        #expect(counts.todayOpen == 3)
        #expect(counts.allOpen == 4)
        #expect(counts.completedToday == 1)
    }
}

@Suite("Relationships and cascades")
struct RelationshipRepositoryTests {
    @Test("Deleting a project nullifies task and note associations")
    func projectDeletion() throws {
        let database = try TestSupport.database()
        let projectRepository = SQLiteProjectRepository(database: database)
        let listRepository = SQLiteTaskListRepository(database: database)
        let taskRepository = SQLiteTaskRepository(database: database)
        let noteRepository = SQLiteNoteRepository(database: database)

        let project = TestSupport.project()
        try projectRepository.save(project)

        let list = TaskList(projectID: project.id, name: "Foundation")
        try listRepository.save(list)

        let task = TaskItem(title: "Task in project", projectID: project.id, listID: list.id)
        try taskRepository.save(task)

        let note = Note(title: "Project note", bodyMarkdown: "Hello", projectID: project.id)
        try noteRepository.save(note)

        try projectRepository.delete(id: project.id)

        let taskAfter = try #require(try taskRepository.fetch(id: task.id))
        #expect(taskAfter.projectID == nil)
        #expect(taskAfter.listID == nil)
        #expect(try listRepository.fetchAll(projectID: nil).isEmpty)
        let noteAfter = try #require(try noteRepository.fetch(id: note.id))
        #expect(noteAfter.projectID == nil)
    }

    @Test("Folder hierarchy prevents cycles and preserves contents on deletion")
    func folderHierarchy() throws {
        let database = try TestSupport.database()
        let folderRepository = SQLiteFolderRepository(database: database)
        let noteRepository = SQLiteNoteRepository(database: database)

        let root = NoteFolder(name: "Work", sortOrder: 0)
        let child = NoteFolder(name: "Meetings", parentID: root.id, sortOrder: 0)
        let grandchild = NoteFolder(name: "Weekly", parentID: child.id, sortOrder: 0)
        try folderRepository.save(root)
        try folderRepository.save(child)
        try folderRepository.save(grandchild)

        let note = Note(title: "Standup", bodyMarkdown: "Notes", folderID: child.id)
        try noteRepository.save(note)

        let trees = NoteFolderTree.build(
            from: try folderRepository.fetchAll(),
            noteCounts: try noteRepository.noteCountsByFolder()
        )
        #expect(trees.first?.folder.name == "Work")
        #expect(trees.first?.children.first?.noteCount == 1)

        try folderRepository.moveNote(noteID: note.id, to: grandchild.id)
        #expect(try noteRepository.fetch(id: note.id)?.folderID == grandchild.id)
        try folderRepository.moveNote(noteID: note.id, to: nil)
        #expect(try noteRepository.fetch(id: note.id)?.folderID == nil)

        var cyclicRoot = root
        cyclicRoot.parentID = grandchild.id
        #expect(throws: RepositoryValidationError.self) {
            try folderRepository.save(cyclicRoot)
        }
        #expect(try folderRepository.fetchAll().first(where: { $0.id == root.id })?.parentID == nil)

        try folderRepository.delete(id: child.id)
        let remainingFolders = try folderRepository.fetchAll()
        #expect(remainingFolders.first(where: { $0.id == grandchild.id })?.parentID == nil)
        #expect(remainingFolders.contains(where: { $0.id == root.id }))
        #expect(try noteRepository.fetch(id: note.id) != nil)
    }

    @Test("Note associations and attachment metadata cascade safely")
    func noteAssociations() throws {
        let database = try TestSupport.database()
        let projectRepository = SQLiteProjectRepository(database: database)
        let taskRepository = SQLiteTaskRepository(database: database)
        let noteRepository = SQLiteNoteRepository(database: database)
        let attachmentRepository = SQLiteAttachmentRepository(database: database)
        let folderRepository = SQLiteFolderRepository(database: database)

        let project = TestSupport.project()
        try projectRepository.save(project)
        let task = TaskItem(title: "Related task", projectID: project.id)
        try taskRepository.save(task)
        let folder = NoteFolder(name: "Research")
        try folderRepository.save(folder)

        let note = Note(
            title: "Architecture notes",
            bodyMarkdown: "# Design\n\nSome **markdown**.",
            folderID: folder.id,
            projectID: project.id,
            isFavorite: true,
            taskIDs: [task.id]
        )
        try noteRepository.save(note)

        let attachment = Attachment(
            noteID: note.id,
            fileName: "diagram.png",
            originalName: "diagram.png",
            uti: "public.png",
            byteSize: 128,
            relativePath: "\(UUID().uuidString)/diagram.png",
            kind: .image
        )
        try attachmentRepository.save(attachment)

        let fetched = try #require(try noteRepository.fetch(id: note.id))
        #expect(fetched.taskIDs == [task.id])
        #expect(fetched.attachmentIDs == [attachment.id])
        #expect(fetched.isFavorite)
        #expect(fetched.projectID == project.id)
        #expect(fetched.folderID == folder.id)
        #expect(try noteRepository.counts().total == 1)
        #expect(try noteRepository.counts().favorites == 1)
        #expect(try noteRepository.noteCountsByFolder()[folder.id] == 1)

        try taskRepository.delete(id: task.id)
        #expect(try noteRepository.fetch(id: note.id)?.taskIDs == [])
        #expect(try noteRepository.fetch(id: note.id) != nil)

        try noteRepository.delete(id: note.id)
        #expect(try attachmentRepository.fetch(id: attachment.id) == nil)
    }
}

@Suite("Recurrence and reminders")
struct ReminderRepositoryTests {
    @Test("Recurrence rules and reminders round-trip and cascade")
    func recurrenceAndReminders() throws {
        let database = try TestSupport.database()
        let taskRepository = SQLiteTaskRepository(database: database)
        let recurrenceRepository = SQLiteRecurrenceRepository(database: database)
        let reminderRepository = SQLiteReminderRepository(database: database)

        let task = TaskItem(title: "Recurring task")
        try taskRepository.save(task)

        var rule = RecurrenceRule(
            taskID: task.id,
            frequency: .weekly,
            interval: 2,
            weekdays: [2, 4],
            endAt: TestSupport.date(2026, 12, 31)
        )
        try recurrenceRepository.save(rule)
        var fetchedRule = try #require(try recurrenceRepository.fetch(taskID: task.id))
        #expect(fetchedRule.frequency == .weekly)
        #expect(fetchedRule.interval == 2)
        #expect(fetchedRule.weekdays == [2, 4])

        rule.interval = 3
        try recurrenceRepository.save(rule)
        fetchedRule = try #require(try recurrenceRepository.fetch(taskID: task.id))
        #expect(fetchedRule.interval == 3)

        var reminder = Reminder(taskID: task.id, remindAt: TestSupport.date(2026, 6, 1))
        try reminderRepository.save(reminder)
        #expect(try reminderRepository.fetch(taskID: task.id)?.remindAt == reminder.remindAt)
        #expect(try reminderRepository.fetchPending(before: TestSupport.date(2026, 6, 2)).count == 1)

        reminder.deliveredAt = TestSupport.date(2026, 6, 1, 9)
        try reminderRepository.save(reminder)
        #expect(try reminderRepository.fetchPending(before: TestSupport.date(2026, 6, 2)).isEmpty)

        try taskRepository.delete(id: task.id)
        #expect(try recurrenceRepository.fetch(taskID: task.id) == nil)
        #expect(try reminderRepository.fetch(taskID: task.id) == nil)
    }
}
