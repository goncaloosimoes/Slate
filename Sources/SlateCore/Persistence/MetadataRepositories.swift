import Foundation

public final class SQLiteTaskListRepository: TaskListRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll(projectID: UUID?) throws -> [TaskList] {
        let rows: [SQLiteRow]
        if let projectID {
            rows = try database.query(
                "SELECT * FROM task_lists WHERE project_id = ? ORDER BY sort_order ASC, created_at ASC;",
                [.uuid(projectID)]
            )
        } else {
            rows = try database.query("SELECT * FROM task_lists ORDER BY sort_order ASC, created_at ASC;")
        }
        return try rows.map(TaskList.init(row:))
    }

    public func save(_ list: TaskList) throws {
        try list.validate()
        try database.execute(TaskList.upsertSQL, list.bindings)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM task_lists WHERE id = ?;", [.uuid(id)])
    }
}

public final class SQLiteTagRepository: TagRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [Tag] {
        try database.query("SELECT * FROM tags ORDER BY name COLLATE NOCASE ASC;")
            .map(Tag.init(row:))
    }

    public func save(_ tag: Tag) throws {
        try tag.validate()
        try database.execute(Tag.upsertSQL, tag.bindings)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM tags WHERE id = ?;", [.uuid(id)])
    }
}

public final class SQLiteSavedFilterRepository: SavedFilterRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll() throws -> [SavedFilter] {
        try database.query("SELECT * FROM saved_filters ORDER BY sort_order ASC, created_at ASC;")
            .map(SavedFilter.init(row:))
    }

    public func save(_ filter: SavedFilter) throws {
        try filter.validate()
        try database.execute(SavedFilter.upsertSQL, filter.bindings)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM saved_filters WHERE id = ?;", [.uuid(id)])
    }
}
