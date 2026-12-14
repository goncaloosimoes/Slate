import Foundation

public final class SQLiteProjectRepository: ProjectRepository, @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func fetchAll(includeArchived: Bool) throws -> [Project] {
        let sql = includeArchived
            ? "SELECT * FROM projects ORDER BY sort_order ASC, created_at ASC;"
            : "SELECT * FROM projects WHERE is_archived = 0 ORDER BY sort_order ASC, created_at ASC;"
        return try database.query(sql).map(Project.init(row:))
    }

    public func fetch(id: UUID) throws -> Project? {
        try database.query("SELECT * FROM projects WHERE id = ? LIMIT 1;", [.uuid(id)])
            .first
            .map(Project.init(row:))
    }

    public func save(_ project: Project) throws {
        try project.validate()
        try database.execute(Project.upsertSQL, project.bindings)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM projects WHERE id = ?;", [.uuid(id)])
    }

    public func count(includeArchived: Bool) throws -> Int {
        let sql = includeArchived
            ? "SELECT COUNT(*) AS value FROM projects;"
            : "SELECT COUNT(*) AS value FROM projects WHERE is_archived = 0;"
        return try database.scalarInt(sql)
    }
}
