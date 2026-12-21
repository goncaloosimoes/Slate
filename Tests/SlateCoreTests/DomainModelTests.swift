import Foundation
import Testing
@testable import SlateCore

@Suite("Domain models")
struct DomainModelTests {
    @Test("Completion records a timestamp and never silently completes subtasks")
    func taskCompletionPreservesSubtasks() {
        let taskID = UUID()
        var task = TaskItem(
            title: "Ship the foundation",
            subtasks: [
                Subtask(taskID: taskID, title: "Design tokens", isDone: true),
                Subtask(taskID: taskID, title: "Persistence", isDone: false)
            ]
        )

        let completionDate = TestSupport.date(2026, 2, 3, 18)
        task.markCompleted(at: completionDate)

        #expect(task.status == .done)
        #expect(task.completedAt == completionDate)
        #expect(task.subtasks[1].isDone == false)
        #expect(task.completedSubtaskCount == 1)
        #expect(abs(task.subtaskProgress - 0.5) < 0.0001)

        task.reopen(at: completionDate)
        #expect(task.status == .todo)
        #expect(task.completedAt == nil)
        #expect(task.subtasks.count == 2)
    }

    @Test("Overdue and due-today use calendar day boundaries")
    func overdueAndDueTodayUseCalendarBoundaries() {
        let calendar = TestSupport.calendar()
        let now = TestSupport.date(2026, 3, 10, 9)

        let overdue = TaskItem(title: "Overdue", dueAt: TestSupport.date(2026, 3, 9, 23))
        let dueToday = TaskItem(title: "Today", dueAt: TestSupport.date(2026, 3, 10, 18))
        let tomorrow = TaskItem(title: "Tomorrow", dueAt: TestSupport.date(2026, 3, 11, 9))
        var completedOverdue = overdue
        completedOverdue.markCompleted(at: now)

        #expect(overdue.isOverdue(on: now, calendar: calendar))
        #expect(dueToday.isDue(on: now, calendar: calendar))
        #expect(!tomorrow.isDue(on: now, calendar: calendar))
        #expect(!completedOverdue.isOverdue(on: now, calendar: calendar))
    }

    @Test("Calendar day and week intervals are half-open and timezone aware")
    func calendarIntervals() {
        let calendar = TestSupport.calendar()
        let now = TestSupport.date(2026, 12, 31, 23, 30)

        let day = calendar.dayInterval(containing: now)
        #expect(day.start == TestSupport.date(2026, 12, 31, 0))
        #expect(day.end == TestSupport.date(2027, 1, 1, 0))
        // The helper uses a half-open convention even though DateInterval
        // itself treats both bounds as closed.
        #expect(day.start..<day.end ~= now)
        #expect(!(day.start..<day.end ~= day.end))

        let week = calendar.weekInterval(containing: TestSupport.date(2026, 12, 31), firstWeekday: 2)
        #expect(abs(week.duration - 7 * 86_400) < 0.1)
    }

    @Test("Task calendar groups scheduled tasks by day and preserves time when moved")
    func taskCalendarGroupingAndMove() {
        let calendar = TestSupport.calendar()
        let first = TaskItem(title: "First", dueAt: TestSupport.date(2026, 5, 12, 9))
        let second = TaskItem(title: "Second", dueAt: TestSupport.date(2026, 5, 12, 17))
        let otherDay = TaskItem(title: "Other", dueAt: TestSupport.date(2026, 5, 13, 12))
        let unscheduled = TaskItem(title: "Unscheduled")

        let grouped = TaskCalendar.tasksByDay(
            [second, unscheduled, otherDay, first],
            calendar: calendar
        )
        let may12 = TestSupport.date(2026, 5, 12, 0)
        let may13 = TestSupport.date(2026, 5, 13, 0)

        #expect(grouped[may12]?.map(\.id) == [first.id, second.id])
        #expect(grouped[may13]?.map(\.id) == [otherDay.id])
        #expect(grouped.values.flatMap(\.self).count == 3)

        let moved = TaskCalendar.moveDueDate(
            second,
            to: TestSupport.date(2026, 5, 20, 23),
            calendar: calendar
        )
        #expect(moved?.dueAt == TestSupport.date(2026, 5, 20, 17))
        #expect(TaskCalendar.moveDueDate(unscheduled, to: may13, calendar: calendar) == nil)
    }

    @Test("Validation rejects blank titles and names")
    func validationRejectsBlankValues() {
        #expect(throws: DomainValidationError.self) {
            try TaskItem(title: "   ").validate()
        }
        #expect(throws: DomainValidationError.self) {
            try Project(name: "\n").validate()
        }
        #expect((try? TaskItem(title: "  Real title  ").validate()) != nil)
    }

    @Test("Note titles fall back to the first text line")
    func noteDisplayTitleFallback() {
        let note = Note(title: "", bodyMarkdown: "\n## A plain text heading\n\nBody text.")
        #expect(note.displayTitle == "## A plain text heading")
        #expect(note.wordCount == 7)
        #expect(note.excerpt == "## A plain text heading\n\nBody text.")

        let untitled = Note(title: "   ", bodyMarkdown: "")
        #expect(untitled.displayTitle == "Untitled Note")
    }

    @Test("Folder trees are deterministic and surface orphaned folders")
    func folderTree() {
        let root = NoteFolder(name: "Work")
        let child = NoteFolder(name: "Meetings", parentID: root.id)
        let grandchild = NoteFolder(name: "Weekly", parentID: child.id)
        let orphan = NoteFolder(name: "Orphan", parentID: UUID())

        let trees = NoteFolderTree.build(
            from: [grandchild, root, orphan, child],
            noteCounts: [child.id: 3]
        )

        #expect(trees.count == 2)
        #expect(trees[0].folder.name == "Work")
        #expect(trees[1].folder.name == "Orphan")
        #expect(trees[0].children.first?.folder.name == "Meetings")
        #expect(trees[0].children.first?.noteCount == 3)
        #expect(trees[0].children.first?.children.first?.folder.name == "Weekly")
        #expect(trees[0].flattened().map(\.depth) == [0, 1, 2])
    }

    @Test("Recurrence advances by interval and respects its end date")
    func recurrence() {
        var rule = RecurrenceRule(
            taskID: UUID(),
            frequency: .weekly,
            interval: 2,
            weekdays: [2, 6, 4, 2],
            endAt: TestSupport.date(2026, 4, 1)
        )
        #expect(rule.weekdays == [2, 4, 6])

        let start = TestSupport.date(2026, 3, 2)
        let next = rule.nextDate(after: start, calendar: TestSupport.calendar())
        #expect(next == TestSupport.date(2026, 3, 16))

        rule.endAt = TestSupport.date(2026, 3, 10)
        #expect(rule.nextDate(after: start, calendar: TestSupport.calendar()) == nil)
    }

    @Test("Reminder identifiers are stable per record")
    func reminderIdentifiers() {
        let reminder = Reminder(taskID: UUID(), remindAt: TestSupport.date(2026, 6, 1))
        #expect(
            reminder.notificationIdentifier ==
                "slate.reminder.\(reminder.id.uuidString)"
        )
        #expect(reminder.notificationIdentifier == reminder.notificationIdentifier)
    }

    @Test("Attachment kinds are derived from UTI and extension")
    func attachmentKinds() {
        #expect(AttachmentKind(uti: "public.png", fallbackExtension: "png") == .image)
        #expect(AttachmentKind(uti: "com.adobe.pdf", fallbackExtension: "pdf") == .pdf)
        #expect(AttachmentKind(uti: "public.plain-text", fallbackExtension: "txt") == .document)
        #expect(AttachmentKind(uti: "public.zip-archive", fallbackExtension: "zip") == .archive)
        #expect(AttachmentKind(uti: "com.example.unknown", fallbackExtension: nil) == .other)
    }
}
