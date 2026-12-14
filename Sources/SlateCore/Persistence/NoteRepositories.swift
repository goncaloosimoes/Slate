import Foundation

public final class SQLiteNoteRepository: NoteRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [Note] {
        let rows = try database.query("SELECT * FROM notes ORDER BY updated_at DESC;")
        return try assemble(coreRows: rows)
    }

    public func fetch(id: UUID) throws -> Note? {
        guard let row = try database.query("SELECT * FROM notes WHERE id = ? LIMIT 1;", [.uuid(id)]).first else {
            return nil
        }
        let taskIDs = try database.query(
            "SELECT task_id FROM note_tasks WHERE note_id = ?;",
            [.uuid(id)]
        ).compactMap { $0.uuid("task_id") }
        let attachmentIDs = try database.query(
            "SELECT id FROM attachments WHERE note_id = ? ORDER BY created_at ASC;",
            [.uuid(id)]
        ).compactMap { $0.uuid("id") }
        return try Note(core: row, taskIDs: taskIDs, attachmentIDs: attachmentIDs)
    }

    public func fetchInbox() throws -> [Note] {
        let rows = try database.query(
            "SELECT * FROM notes WHERE is_inbox = 1 ORDER BY updated_at DESC;"
        )
        return try assemble(coreRows: rows)
    }

    public func save(_ note: Note) throws {
        try database.transaction {
            try database.execute(Note.upsertSQL, note.bindings)
            try database.execute("DELETE FROM note_tasks WHERE note_id = ?;", [.uuid(note.id)])
            for taskID in Array(Set(note.taskIDs)) {
                try database.execute(
                    "INSERT INTO note_tasks (note_id, task_id) VALUES (?, ?);",
                    [.uuid(note.id), .uuid(taskID)]
                )
            }
        }
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM notes WHERE id = ?;", [.uuid(id)])
    }

    public func counts() throws -> (total: Int, favorites: Int) {
        let total = try database.scalarInt("SELECT COUNT(*) AS value FROM notes;")
        let favorites = try database.scalarInt(
            "SELECT COUNT(*) AS value FROM notes WHERE is_favorite = 1;"
        )
        return (total, favorites)
    }

    public func noteCountsByFolder() throws -> [UUID: Int] {
        let rows = try database.query(
            """
            SELECT folder_id, COUNT(*) AS value FROM notes
            WHERE folder_id IS NOT NULL
            GROUP BY folder_id;
            """
        )
        var counts: [UUID: Int] = [:]
        for row in rows {
            guard let folderID = row.uuid("folder_id"), let count = row.int("value") else { continue }
            counts[folderID] = Int(count)
        }
        return counts
    }

    private func assemble(coreRows: [SQLiteRow]) throws -> [Note] {
        guard !coreRows.isEmpty else { return [] }

        let taskRows = try database.query("SELECT note_id, task_id FROM note_tasks;")
        var tasksByNote: [UUID: [UUID]] = [:]
        for row in taskRows {
            guard let noteID = row.uuid("note_id"), let taskID = row.uuid("task_id") else { continue }
            tasksByNote[noteID, default: []].append(taskID)
        }

        let attachmentRows = try database.query(
            "SELECT id, note_id FROM attachments WHERE note_id IS NOT NULL ORDER BY created_at ASC;"
        )
        var attachmentsByNote: [UUID: [UUID]] = [:]
        for row in attachmentRows {
            guard let noteID = row.uuid("note_id"), let attachmentID = row.uuid("id") else { continue }
            attachmentsByNote[noteID, default: []].append(attachmentID)
        }

        return try coreRows.map { row in
            let id = try RowMapping.uuid(row, "id")
            return try Note(
                core: row,
                taskIDs: tasksByNote[id] ?? [],
                attachmentIDs: attachmentsByNote[id] ?? []
            )
        }
    }
}

public final class SQLiteFolderRepository: FolderRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [NoteFolder] {
        try database.query(
            "SELECT * FROM note_folders ORDER BY sort_order ASC, name COLLATE NOCASE ASC;"
        ).map(NoteFolder.init(row:))
    }

    public func save(_ folder: NoteFolder) throws {
        try folder.validate()
        if let parentID = folder.parentID {
            try ensureNoCycle(folderID: folder.id, proposedParentID: parentID)
        }
        try database.execute(NoteFolder.upsertSQL, folder.bindings)
    }

    public func delete(id: UUID) throws {
        // The folder tree preserves its contents: subfolders and notes are
        // re-parented to the root by the schema's ON DELETE SET NULL rules.
        try database.execute("DELETE FROM note_folders WHERE id = ?;", [.uuid(id)])
    }

    public func moveNote(noteID: UUID, to folderID: UUID?) throws {
        try database.execute(
            "UPDATE notes SET folder_id = ?, updated_at = ? WHERE id = ?;",
            [.uuid(folderID), .double(Date.now.persistenceTimestamp), .uuid(noteID)]
        )
    }

    private func ensureNoCycle(folderID: UUID, proposedParentID: UUID) throws {
        if folderID == proposedParentID { throw RepositoryValidationError.folderCycle }
        var current: UUID? = proposedParentID
        var visited: Set<UUID> = []
        while let id = current, !visited.contains(id) {
            if id == folderID { throw RepositoryValidationError.folderCycle }
            visited.insert(id)
            current = try database.query(
                "SELECT parent_id FROM note_folders WHERE id = ?;",
                [.uuid(id)]
            ).first?.uuid("parent_id")
        }
    }
}

public final class SQLiteAttachmentRepository: AttachmentRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [Attachment] {
        try database.query("SELECT * FROM attachments ORDER BY created_at DESC;")
            .map(Attachment.init(row:))
    }

    public func fetch(id: UUID) throws -> Attachment? {
        try database.query("SELECT * FROM attachments WHERE id = ? LIMIT 1;", [.uuid(id)])
            .first
            .map(Attachment.init(row:))
    }

    public func fetchInbox() throws -> [Attachment] {
        try database.query(
            "SELECT * FROM attachments WHERE is_inbox = 1 ORDER BY created_at DESC;"
        ).map(Attachment.init(row:))
    }

    public func save(_ attachment: Attachment) throws {
        try attachment.validate()
        try database.execute(Attachment.upsertSQL, attachment.bindings)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM attachments WHERE id = ?;", [.uuid(id)])
    }
}

public final class SQLiteRecurrenceRepository: RecurrenceRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [RecurrenceRule] {
        try database.query("SELECT * FROM recurrence_rules;")
            .map(RecurrenceRule.init(row:))
    }

    public func fetch(taskID: UUID) throws -> RecurrenceRule? {
        try database.query(
            "SELECT * FROM recurrence_rules WHERE task_id = ? LIMIT 1;",
            [.uuid(taskID)]
        ).first.map(RecurrenceRule.init(row:))
    }

    public func save(_ rule: RecurrenceRule) throws {
        try rule.validate()
        try database.transaction {
            try database.execute("DELETE FROM recurrence_rules WHERE task_id = ?;", [.uuid(rule.taskID)])
            try database.execute(RecurrenceRule.upsertSQL, rule.bindings)
        }
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM recurrence_rules WHERE id = ?;", [.uuid(id)])
    }
}

public final class SQLiteReminderRepository: ReminderRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [Reminder] {
        try database.query("SELECT * FROM reminders ORDER BY remind_at ASC;")
            .map(Reminder.init(row:))
    }

    public func fetch(taskID: UUID) throws -> Reminder? {
        try database.query(
            "SELECT * FROM reminders WHERE task_id = ? LIMIT 1;",
            [.uuid(taskID)]
        ).first.map(Reminder.init(row:))
    }

    public func fetchPending(before date: Date) throws -> [Reminder] {
        try database.query(
            """
            SELECT * FROM reminders
            WHERE delivered_at IS NULL AND remind_at <= ?
            ORDER BY remind_at ASC;
            """,
            [.double(date.persistenceTimestamp)]
        ).map(Reminder.init(row:))
    }

    public func save(_ reminder: Reminder) throws {
        try database.transaction {
            try database.execute("DELETE FROM reminders WHERE task_id = ?;", [.uuid(reminder.taskID)])
            try database.execute(Reminder.upsertSQL, reminder.bindings)
        }
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM reminders WHERE id = ?;", [.uuid(id)])
    }
}
