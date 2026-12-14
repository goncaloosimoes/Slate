import Foundation

public final class SQLiteTaskRepository: TaskRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [TaskItem] {
        let coreRows = try database.query("SELECT * FROM tasks ORDER BY sort_order ASC, created_at ASC;")
        return try assemble(coreRows: coreRows)
    }

    public func fetch(id: UUID) throws -> TaskItem? {
        guard let coreRow = try database.query("SELECT * FROM tasks WHERE id = ? LIMIT 1;", [.uuid(id)]).first else {
            return nil
        }
        let tagRows = try database.query("SELECT tag_id FROM task_tags WHERE task_id = ?;", [.uuid(id)])
        let subtaskRows = try database.query(
            "SELECT * FROM subtasks WHERE task_id = ? ORDER BY sort_order ASC, created_at ASC;",
            [.uuid(id)]
        )
        return try TaskItem(
            core: coreRow,
            tagIDs: tagRows.compactMap { $0.uuid("tag_id") },
            subtasks: subtaskRows.map(Subtask.init(row:))
        )
    }

    public func fetchInbox() throws -> [TaskItem] {
        let rows = try database.query(
            "SELECT * FROM tasks WHERE is_inbox = 1 ORDER BY sort_order ASC, created_at ASC;"
        )
        return try assemble(coreRows: rows)
    }

    public func save(_ task: TaskItem) throws {
        try task.validate()
        for subtask in task.subtasks { try subtask.validate() }

        try database.transaction {
            try database.execute(TaskItem.upsertSQL, task.bindings)

            // Child rows are authoritative in the aggregate, so replace them
            // atomically rather than attempting a fragile diff.
            try database.execute("DELETE FROM subtasks WHERE task_id = ?;", [.uuid(task.id)])
            for subtask in task.subtasks.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                try database.execute(
                    """
                    INSERT INTO subtasks (id, task_id, title, is_done, sort_order, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?);
                    """,
                    subtask.bindings
                )
            }

            try database.execute("DELETE FROM task_tags WHERE task_id = ?;", [.uuid(task.id)])
            for tagID in Array(Set(task.tagIDs)) {
                try database.execute(
                    "INSERT INTO task_tags (task_id, tag_id) VALUES (?, ?);",
                    [.uuid(task.id), .uuid(tagID)]
                )
            }
        }
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM tasks WHERE id = ?;", [.uuid(id)])
    }

    public func counts(on day: Date, calendar: Calendar) throws -> TaskCounts {
        let interval = calendar.dayInterval(containing: day)
        let inbox = try database.scalarInt(
            "SELECT COUNT(*) AS value FROM tasks WHERE is_inbox = 1 AND status != 'done';"
        )
        let today = try database.scalarInt(
            """
            SELECT COUNT(*) AS value FROM tasks
            WHERE status != 'done' AND due_at IS NOT NULL AND due_at < ?;
            """,
            [.double(interval.end.timeIntervalSince1970)]
        )
        let open = try database.scalarInt("SELECT COUNT(*) AS value FROM tasks WHERE status != 'done';")
        let completedToday = try database.scalarInt(
            """
            SELECT COUNT(*) AS value FROM tasks
            WHERE status = 'done' AND completed_at >= ? AND completed_at < ?;
            """,
            [
                .double(interval.start.timeIntervalSince1970),
                .double(interval.end.timeIntervalSince1970)
            ]
        )
        return TaskCounts(
            inboxOpen: inbox,
            todayOpen: today,
            allOpen: open,
            completedToday: completedToday
        )
    }

    private func assemble(coreRows: [SQLiteRow]) throws -> [TaskItem] {
        guard !coreRows.isEmpty else { return [] }

        let tagRows = try database.query("SELECT task_id, tag_id FROM task_tags;")
        var tagsByTask: [UUID: [UUID]] = [:]
        for row in tagRows {
            guard let taskID = row.uuid("task_id"), let tagID = row.uuid("tag_id") else { continue }
            tagsByTask[taskID, default: []].append(tagID)
        }

        let subtaskRows = try database.query("SELECT * FROM subtasks ORDER BY sort_order ASC, created_at ASC;")
        var subtasksByTask: [UUID: [Subtask]] = [:]
        for row in subtaskRows {
            let subtask = try Subtask(row: row)
            subtasksByTask[subtask.taskID, default: []].append(subtask)
        }

        return try coreRows.map { row in
            let id = try RowMapping.uuid(row, "id")
            return try TaskItem(
                core: row,
                tagIDs: tagsByTask[id] ?? [],
                subtasks: subtasksByTask[id] ?? []
            )
        }
    }
}
