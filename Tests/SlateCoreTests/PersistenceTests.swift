import Foundation
import Testing
@testable import SlateCore

@Suite("Attachment file store")
struct AttachmentFileStoreTests {
    @Test("Imported files are copied into the managed store and removed cleanly")
    func importReadRemove() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDirectory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: sourceDirectory) }
        let source = sourceDirectory.appendingPathComponent("Meeting Notes.txt")
        let payload = Data("A local attachment".utf8)
        try payload.write(to: source)

        let store = try FileAttachmentStore(rootURL: root.appendingPathComponent("Attachments"))
        let stored = try store.importFile(from: source)

        #expect(stored.originalName == "Meeting Notes.txt")
        #expect(stored.fileName == "Meeting Notes.txt")
        #expect(stored.byteSize == Int64(payload.count))
        #expect(stored.kind == .document)
        #expect(!stored.relativePath.hasPrefix("/"))
        #expect(store.exists(relativePath: stored.relativePath))

        let fileURL = try store.fileURL(forRelativePath: stored.relativePath)
        #expect(try Data(contentsOf: fileURL) == payload)
        #expect(fileURL.path.hasPrefix(store.rootURL.path))

        let relativeContainer = fileURL.deletingLastPathComponent()
        try store.remove(relativePath: stored.relativePath)
        #expect(!store.exists(relativePath: stored.relativePath))
        #expect(!FileManager.default.fileExists(atPath: relativeContainer.path))
    }

    @Test("Paths escaping the store are rejected")
    func pathTraversal() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try FileAttachmentStore(rootURL: root.appendingPathComponent("Attachments"))
        for path in ["../secret.txt", "/etc/passwd", "folder/../../secret.txt", ""] {
            #expect(throws: AttachmentStoreError.self) {
                _ = try store.fileURL(forRelativePath: path)
            }
        }
    }

    @Test("Unsafe file names are sanitized while the original name is preserved")
    func sanitizedNames() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceDirectory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: sourceDirectory) }

        let source = sourceDirectory.appendingPathComponent("plan:final?.txt")
        try Data("x".utf8).write(to: source)

        let store = try FileAttachmentStore(rootURL: root.appendingPathComponent("Attachments"))
        let stored = try store.importFile(from: source)

        #expect(!stored.fileName.contains(":"))
        #expect(!stored.fileName.contains("?"))
        #expect(stored.originalName == "plan:final?.txt")
        #expect(store.exists(relativePath: stored.relativePath))
    }
}

@Suite("Persistence lifecycle")
struct PersistenceLifecycleTests {
    @Test("Data survives closing and reopening the database")
    func persistenceAcrossRelaunch() throws {
        let directory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("library.sqlite")
        let project = TestSupport.project(name: "Persistent project")

        do {
            let database = try SQLiteDatabase(path: databaseURL.path)
            try SchemaMigrator.migrate(database)
            #expect(database.userVersion == SchemaMigrator.currentVersion)
            let repository = SQLiteProjectRepository(database: database)
            try repository.save(project)
            database.close()
        }

        do {
            let database = try SQLiteDatabase(path: databaseURL.path)
            try SchemaMigrator.migrate(database)
            #expect(try database.integrityCheck() == "ok")
            #expect(database.userVersion == SchemaMigrator.currentVersion)
            let repository = SQLiteProjectRepository(database: database)
            let fetched = try #require(try repository.fetch(id: project.id))
            #expect(fetched.name == "Persistent project")
            #expect(fetched.summary == "A test project")
            database.close()
        }
    }

    @Test("Migrations are idempotent and create every relationship table")
    func migrationsCreateSchema() throws {
        let database = try TestSupport.database()
        try SchemaMigrator.migrate(database)
        try SchemaMigrator.migrate(database)

        let tables = Set(
            try database.query("SELECT name FROM sqlite_master WHERE type = 'table';")
                .compactMap { $0.string("name") }
        )
        for table in [
            "projects", "task_lists", "tasks", "subtasks", "tags", "task_tags",
            "note_folders", "notes", "note_tasks", "attachments",
            "recurrence_rules", "reminders", "saved_filters"
        ] {
            #expect(tables.contains(table), "Expected table \(table)")
        }
        #expect(database.userVersion == 2)
    }

    @Test("A corrupt library fails loudly instead of being overwritten")
    func corruptLibraryFails() throws {
        let directory = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("library.sqlite")
        try Data("not a sqlite database".utf8).write(to: databaseURL)
        let paths = try AppPaths(rootDirectory: directory)

        #expect(throws: (any Error).self) {
            _ = try AppDependencies(paths: paths)
        }
    }
}
