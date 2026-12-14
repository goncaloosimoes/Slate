import Foundation
@testable import SlateCore

enum TestSupport {
    static func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    static func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 12,
        _ minute: Int = 0
    ) -> Date {
        calendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func database() throws -> SQLiteDatabase {
        let database = try SQLiteDatabase(path: ":memory:")
        try SchemaMigrator.migrate(database)
        return database
    }

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SlateTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func project(name: String = "Orbit") -> Project {
        Project(
            name: name,
            summary: "A test project",
            iconName: "circle.hexagonpath",
            accentHex: "#55B8EA",
            createdAt: date(2026, 1, 10),
            updatedAt: date(2026, 1, 10)
        )
    }

    static func tag(name: String = "focus") -> Tag {
        Tag(
            name: name,
            colorHex: "#7A7DF0",
            createdAt: date(2026, 1, 10),
            updatedAt: date(2026, 1, 10)
        )
    }
}
