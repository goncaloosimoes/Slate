import Foundation

public enum PersistenceMigrationError: LocalizedError {
    case unsupportedSchemaVersion(found: Int, supported: Int)

    public var errorDescription: String? {
        switch self {
        case let .unsupportedSchemaVersion(found, supported):
            "This library was created by a newer version of \(AppBrand.name) (schema \(found), supported \(supported))."
        }
    }
}

public enum SchemaMigrator {
    public static let currentVersion = 2

    public static func migrate(_ database: SQLiteDatabase) throws {
        let version = database.userVersion
        guard version <= currentVersion else {
            throw PersistenceMigrationError.unsupportedSchemaVersion(found: version, supported: currentVersion)
        }
        guard version < currentVersion else { return }

        try database.transaction {
            if version < 1 {
                for statement in versionOneStatements {
                    try database.execute(statement)
                }
                database.userVersion = 1
            }
            if version < 2 {
                for statement in versionTwoStatements {
                    try database.execute(statement)
                }
                database.userVersion = 2
            }
        }
    }

    private static let versionOneStatements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS projects (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK (length(trim(name)) > 0),
            summary TEXT NOT NULL DEFAULT '',
            icon_name TEXT NOT NULL DEFAULT 'square.stack.3d.up',
            accent_hex TEXT NOT NULL DEFAULT '#7A7DF0',
            is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
            completed_at REAL,
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS task_lists (
            id TEXT PRIMARY KEY NOT NULL,
            project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
            name TEXT NOT NULL CHECK (length(trim(name)) > 0),
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL CHECK (length(trim(title)) > 0),
            details TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'todo' CHECK (status IN ('todo', 'inProgress', 'done')),
            priority TEXT NOT NULL DEFAULT 'none' CHECK (priority IN ('none', 'low', 'medium', 'high')),
            due_at REAL,
            completed_at REAL,
            is_inbox INTEGER NOT NULL DEFAULT 0 CHECK (is_inbox IN (0, 1)),
            project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
            list_id TEXT REFERENCES task_lists(id) ON DELETE SET NULL,
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS subtasks (
            id TEXT PRIMARY KEY NOT NULL,
            task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
            title TEXT NOT NULL CHECK (length(trim(title)) > 0),
            is_done INTEGER NOT NULL DEFAULT 0 CHECK (is_done IN (0, 1)),
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS tags (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK (length(trim(name)) > 0),
            color_hex TEXT NOT NULL DEFAULT '#7A7DF0',
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS task_tags (
            task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
            tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
            PRIMARY KEY (task_id, tag_id)
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS note_folders (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK (length(trim(name)) > 0),
            parent_id TEXT REFERENCES note_folders(id) ON DELETE SET NULL,
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS notes (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            body_markdown TEXT NOT NULL DEFAULT '',
            folder_id TEXT REFERENCES note_folders(id) ON DELETE SET NULL,
            project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
            is_favorite INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0, 1)),
            is_inbox INTEGER NOT NULL DEFAULT 0 CHECK (is_inbox IN (0, 1)),
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS note_tasks (
            note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
            task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
            PRIMARY KEY (note_id, task_id)
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS attachments (
            id TEXT PRIMARY KEY NOT NULL,
            note_id TEXT REFERENCES notes(id) ON DELETE CASCADE,
            task_id TEXT REFERENCES tasks(id) ON DELETE CASCADE,
            file_name TEXT NOT NULL,
            original_name TEXT NOT NULL,
            uti TEXT NOT NULL DEFAULT 'public.data',
            byte_size INTEGER NOT NULL DEFAULT 0,
            relative_path TEXT NOT NULL,
            kind TEXT NOT NULL DEFAULT 'other',
            is_inbox INTEGER NOT NULL DEFAULT 0 CHECK (is_inbox IN (0, 1)),
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS recurrence_rules (
            id TEXT PRIMARY KEY NOT NULL,
            task_id TEXT NOT NULL UNIQUE REFERENCES tasks(id) ON DELETE CASCADE,
            frequency TEXT NOT NULL CHECK (frequency IN ('daily', 'weekly', 'monthly', 'yearly')),
            interval INTEGER NOT NULL DEFAULT 1 CHECK (interval >= 1),
            weekdays TEXT NOT NULL DEFAULT '',
            end_at REAL,
            occurrence_count INTEGER,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS reminders (
            id TEXT PRIMARY KEY NOT NULL,
            task_id TEXT NOT NULL UNIQUE REFERENCES tasks(id) ON DELETE CASCADE,
            remind_at REAL NOT NULL,
            delivered_at REAL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        "CREATE INDEX IF NOT EXISTS idx_tasks_project ON tasks(project_id);",
        "CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);",
        "CREATE INDEX IF NOT EXISTS idx_tasks_due ON tasks(due_at);",
        "CREATE INDEX IF NOT EXISTS idx_tasks_inbox ON tasks(is_inbox, status);",
        "CREATE INDEX IF NOT EXISTS idx_tasks_completed ON tasks(completed_at);",
        "CREATE INDEX IF NOT EXISTS idx_subtasks_task ON subtasks(task_id);",
        "CREATE INDEX IF NOT EXISTS idx_note_folders_parent ON note_folders(parent_id);",
        "CREATE INDEX IF NOT EXISTS idx_notes_folder ON notes(folder_id);",
        "CREATE INDEX IF NOT EXISTS idx_notes_project ON notes(project_id);",
        "CREATE INDEX IF NOT EXISTS idx_notes_updated ON notes(updated_at);",
        "CREATE INDEX IF NOT EXISTS idx_attachments_note ON attachments(note_id);",
        "CREATE INDEX IF NOT EXISTS idx_attachments_inbox ON attachments(is_inbox);",
        "CREATE INDEX IF NOT EXISTS idx_reminders_pending ON reminders(delivered_at, remind_at);"
    ]

    private static let versionTwoStatements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS saved_filters (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK (length(trim(name)) > 0),
            icon_name TEXT NOT NULL DEFAULT 'line.3.horizontal.decrease.circle',
            color_hex TEXT NOT NULL DEFAULT '#8B8EFB',
            status_scope TEXT NOT NULL DEFAULT 'open' CHECK (status_scope IN ('open', 'inProgress', 'done', 'all')),
            priority TEXT CHECK (priority IS NULL OR priority IN ('none', 'low', 'medium', 'high')),
            tag_id TEXT REFERENCES tags(id) ON DELETE SET NULL,
            project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
            due_scope TEXT NOT NULL DEFAULT 'any' CHECK (due_scope IN ('any', 'overdue', 'today', 'upcoming', 'thisWeek', 'noDate')),
            search_query TEXT NOT NULL DEFAULT '',
            sort_order REAL NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """,
        "CREATE INDEX IF NOT EXISTS idx_saved_filters_order ON saved_filters(sort_order);"
    ]
}
