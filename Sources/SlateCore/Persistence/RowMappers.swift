import Foundation

enum RowMapping {
    static func uuid(_ row: SQLiteRow, _ column: String) throws -> UUID {
        guard let value = row.string(column) else { throw PersistenceMappingError.missingColumn(column) }
        guard let uuid = UUID(uuidString: value) else { throw PersistenceMappingError.invalidUUID(column) }
        return uuid
    }

    static func optionalUUID(_ row: SQLiteRow, _ column: String) throws -> UUID? {
        guard let value = row.string(column) else { return nil }
        guard let uuid = UUID(uuidString: value) else { throw PersistenceMappingError.invalidUUID(column) }
        return uuid
    }

    static func date(_ row: SQLiteRow, _ column: String) throws -> Date {
        guard let value = row.double(column) else { throw PersistenceMappingError.missingColumn(column) }
        return Date(timeIntervalSince1970: value)
    }

    static func string(_ row: SQLiteRow, _ column: String) throws -> String {
        guard let value = row.string(column) else { throw PersistenceMappingError.missingColumn(column) }
        return value
    }

    static func enumValue<T: RawRepresentable>(_ row: SQLiteRow, _ column: String) throws -> T where T.RawValue == String {
        let raw = try string(row, column)
        guard let value = T(rawValue: raw) else {
            throw PersistenceMappingError.invalidEnum(column: column, value: raw)
        }
        return value
    }
}

extension Project {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            name: try RowMapping.string(row, "name"),
            summary: row.string("summary") ?? "",
            iconName: row.string("icon_name") ?? "square.stack.3d.up",
            accentHex: row.string("accent_hex") ?? "#7A7DF0",
            isArchived: row.bool("is_archived"),
            completedAt: row.date("completed_at"),
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(name), .text(summary), .text(iconName), .text(accentHex),
            .bool(isArchived), .date(completedAt), .double(sortOrder),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO projects (id, name, summary, icon_name, accent_hex, is_archived, completed_at, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        summary = excluded.summary,
        icon_name = excluded.icon_name,
        accent_hex = excluded.accent_hex,
        is_archived = excluded.is_archived,
        completed_at = excluded.completed_at,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}

extension TaskList {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            projectID: try RowMapping.uuid(row, "project_id"),
            name: try RowMapping.string(row, "name"),
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .uuid(projectID), .text(name), .double(sortOrder),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO task_lists (id, project_id, name, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        project_id = excluded.project_id,
        name = excluded.name,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}

extension Subtask {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            taskID: try RowMapping.uuid(row, "task_id"),
            title: try RowMapping.string(row, "title"),
            isDone: row.bool("is_done"),
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .uuid(taskID), .text(title), .bool(isDone), .double(sortOrder),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO subtasks (id, task_id, title, is_done, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        task_id = excluded.task_id,
        title = excluded.title,
        is_done = excluded.is_done,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}

extension Tag {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            name: try RowMapping.string(row, "name"),
            colorHex: row.string("color_hex") ?? "#7A7DF0",
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(name), .text(colorHex),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO tags (id, name, color_hex, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        color_hex = excluded.color_hex,
        updated_at = excluded.updated_at;
    """
}

extension TaskItem {
    init(core row: SQLiteRow, tagIDs: [UUID], subtasks: [Subtask]) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            title: try RowMapping.string(row, "title"),
            details: row.string("details") ?? "",
            status: try RowMapping.enumValue(row, "status"),
            priority: try RowMapping.enumValue(row, "priority"),
            dueAt: row.date("due_at"),
            completedAt: row.date("completed_at"),
            isInbox: row.bool("is_inbox"),
            projectID: try RowMapping.optionalUUID(row, "project_id"),
            listID: try RowMapping.optionalUUID(row, "list_id"),
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at"),
            tagIDs: tagIDs,
            subtasks: subtasks
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(title), .text(details), .text(status.rawValue), .text(priority.rawValue),
            .date(dueAt), .date(completedAt), .bool(isInbox), .uuid(projectID), .uuid(listID),
            .double(sortOrder), .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO tasks (id, title, details, status, priority, due_at, completed_at, is_inbox, project_id, list_id, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        details = excluded.details,
        status = excluded.status,
        priority = excluded.priority,
        due_at = excluded.due_at,
        completed_at = excluded.completed_at,
        is_inbox = excluded.is_inbox,
        project_id = excluded.project_id,
        list_id = excluded.list_id,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}

extension NoteFolder {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            name: try RowMapping.string(row, "name"),
            parentID: try RowMapping.optionalUUID(row, "parent_id"),
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(name), .uuid(parentID), .double(sortOrder),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO note_folders (id, name, parent_id, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        parent_id = excluded.parent_id,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}

extension Note {
    init(core row: SQLiteRow, taskIDs: [UUID], attachmentIDs: [UUID]) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            title: row.string("title") ?? "",
            bodyMarkdown: row.string("body_markdown") ?? "",
            folderID: try RowMapping.optionalUUID(row, "folder_id"),
            projectID: try RowMapping.optionalUUID(row, "project_id"),
            isFavorite: row.bool("is_favorite"),
            isInbox: row.bool("is_inbox"),
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at"),
            taskIDs: taskIDs,
            attachmentIDs: attachmentIDs
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(title), .text(bodyMarkdown), .uuid(folderID), .uuid(projectID),
            .bool(isFavorite), .bool(isInbox),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO notes (id, title, body_markdown, folder_id, project_id, is_favorite, is_inbox, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        body_markdown = excluded.body_markdown,
        folder_id = excluded.folder_id,
        project_id = excluded.project_id,
        is_favorite = excluded.is_favorite,
        is_inbox = excluded.is_inbox,
        updated_at = excluded.updated_at;
    """
}

extension Attachment {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            noteID: try RowMapping.optionalUUID(row, "note_id"),
            taskID: try RowMapping.optionalUUID(row, "task_id"),
            fileName: try RowMapping.string(row, "file_name"),
            originalName: try RowMapping.string(row, "original_name"),
            uti: row.string("uti") ?? "public.data",
            byteSize: row.int("byte_size") ?? 0,
            relativePath: try RowMapping.string(row, "relative_path"),
            kind: try RowMapping.enumValue(row, "kind"),
            isInbox: row.bool("is_inbox"),
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .uuid(noteID), .uuid(taskID), .text(fileName), .text(originalName),
            .text(uti), .int(byteSize), .text(relativePath), .text(kind.rawValue), .bool(isInbox),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO attachments (id, note_id, task_id, file_name, original_name, uti, byte_size, relative_path, kind, is_inbox, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        note_id = excluded.note_id,
        task_id = excluded.task_id,
        file_name = excluded.file_name,
        original_name = excluded.original_name,
        uti = excluded.uti,
        byte_size = excluded.byte_size,
        relative_path = excluded.relative_path,
        kind = excluded.kind,
        is_inbox = excluded.is_inbox,
        updated_at = excluded.updated_at;
    """
}

extension RecurrenceRule {
    init(row: SQLiteRow) throws {
        let rawWeekdays = row.string("weekdays") ?? ""
        let weekdays = rawWeekdays
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        self.init(
            id: try RowMapping.uuid(row, "id"),
            taskID: try RowMapping.uuid(row, "task_id"),
            frequency: try RowMapping.enumValue(row, "frequency"),
            interval: Int(row.int("interval") ?? 1),
            weekdays: weekdays,
            endAt: row.date("end_at"),
            occurrenceCount: row.int("occurrence_count").map(Int.init),
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .uuid(taskID), .text(frequency.rawValue), .int(Int64(interval)),
            .text(weekdays.map(String.init).joined(separator: ",")), .date(endAt),
            occurrenceCount.map { .int(Int64($0)) } ?? .null,
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO recurrence_rules (id, task_id, frequency, interval, weekdays, end_at, occurrence_count, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        task_id = excluded.task_id,
        frequency = excluded.frequency,
        interval = excluded.interval,
        weekdays = excluded.weekdays,
        end_at = excluded.end_at,
        occurrence_count = excluded.occurrence_count,
        updated_at = excluded.updated_at;
    """
}

extension Reminder {
    init(row: SQLiteRow) throws {
        self.init(
            id: try RowMapping.uuid(row, "id"),
            taskID: try RowMapping.uuid(row, "task_id"),
            remindAt: try RowMapping.date(row, "remind_at"),
            deliveredAt: row.date("delivered_at"),
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .uuid(taskID), .double(remindAt.persistenceTimestamp), .date(deliveredAt),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO reminders (id, task_id, remind_at, delivered_at, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?);
    """
}

extension SavedFilter {
    init(row: SQLiteRow) throws {
        let priority: TaskPriority? = if let raw = row.string("priority") {
            TaskPriority(rawValue: raw)
        } else {
            nil
        }
        self.init(
            id: try RowMapping.uuid(row, "id"),
            name: try RowMapping.string(row, "name"),
            iconName: row.string("icon_name") ?? "line.3.horizontal.decrease.circle",
            colorHex: row.string("color_hex") ?? "#8B8EFB",
            statusScope: try RowMapping.enumValue(row, "status_scope"),
            priority: priority,
            tagID: try RowMapping.optionalUUID(row, "tag_id"),
            projectID: try RowMapping.optionalUUID(row, "project_id"),
            dueScope: try RowMapping.enumValue(row, "due_scope"),
            searchQuery: row.string("search_query") ?? "",
            sortOrder: row.double("sort_order") ?? 0,
            createdAt: try RowMapping.date(row, "created_at"),
            updatedAt: try RowMapping.date(row, "updated_at")
        )
    }

    var bindings: [SQLiteValue] {
        [
            .uuid(id), .text(name), .text(iconName), .text(colorHex),
            .text(statusScope.rawValue), priority.map { .text($0.rawValue) } ?? .null,
            .uuid(tagID), .uuid(projectID), .text(dueScope.rawValue),
            .text(searchQuery), .double(sortOrder),
            .double(createdAt.persistenceTimestamp), .double(updatedAt.persistenceTimestamp)
        ]
    }

    static let upsertSQL = """
    INSERT INTO saved_filters (id, name, icon_name, color_hex, status_scope, priority, tag_id, project_id, due_scope, search_query, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        icon_name = excluded.icon_name,
        color_hex = excluded.color_hex,
        status_scope = excluded.status_scope,
        priority = excluded.priority,
        tag_id = excluded.tag_id,
        project_id = excluded.project_id,
        due_scope = excluded.due_scope,
        search_query = excluded.search_query,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at;
    """
}
