import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum SQLiteValue: Equatable, Sendable {
    case null
    case int(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    public static func date(_ date: Date?) -> SQLiteValue {
        guard let date else { return .null }
        return .double(date.timeIntervalSince1970)
    }

    public static func bool(_ value: Bool) -> SQLiteValue {
        .int(value ? 1 : 0)
    }

    public static func uuid(_ value: UUID?) -> SQLiteValue {
        guard let value else { return .null }
        return .text(value.uuidString)
    }
}

public struct SQLiteError: LocalizedError, Sendable {
    public let code: Int32
    public let message: String
    public let sql: String?

    public var errorDescription: String? {
        if let sql {
            return "SQLite error \(code): \(message) — \(sql)"
        }
        return "SQLite error \(code): \(message)"
    }
}

public struct SQLiteRow: Sendable {
    private let storage: [String: SQLiteValue]

    init(storage: [String: SQLiteValue]) {
        self.storage = storage
    }

    public subscript(_ column: String) -> SQLiteValue {
        storage[column] ?? .null
    }

    public func string(_ column: String) -> String? {
        if case let .text(value) = self[column] { return value }
        return nil
    }

    public func requiredString(_ column: String) throws -> String {
        guard let value = string(column) else {
            throw SQLiteError(code: SQLITE_MISMATCH, message: "Missing text column '\(column)'", sql: nil)
        }
        return value
    }

    public func int(_ column: String) -> Int64? {
        switch self[column] {
        case let .int(value): value
        case let .double(value): Int64(value)
        default: nil
        }
    }

    public func bool(_ column: String) -> Bool {
        (int(column) ?? 0) != 0
    }

    public func double(_ column: String) -> Double? {
        switch self[column] {
        case let .double(value): value
        case let .int(value): Double(value)
        default: nil
        }
    }

    public func date(_ column: String) -> Date? {
        guard let value = double(column) else { return nil }
        return Date(timeIntervalSince1970: value)
    }

    public func uuid(_ column: String) -> UUID? {
        guard let value = string(column) else { return nil }
        return UUID(uuidString: value)
    }

    public func requiredUUID(_ column: String) throws -> UUID {
        guard let value = uuid(column) else {
            throw SQLiteError(code: SQLITE_MISMATCH, message: "Missing UUID column '\(column)'", sql: nil)
        }
        return value
    }
}

/// A small, thread-safe wrapper around the system SQLite library. Persistence is
/// deliberately isolated behind repository protocols; no view ever touches this
/// type directly.
public final class SQLiteDatabase: @unchecked Sendable {
    public let path: String
    private var handle: OpaquePointer?
    private let lock = NSRecursiveLock()
    private var isClosed = false
    private var transactionDepth = 0

    public init(path: String) throws {
        self.path = path
        try open()
        try configure()
    }

    deinit {
        close()
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !isClosed else { return }
        if let handle {
            sqlite3_close_v2(handle)
            self.handle = nil
        }
        isClosed = true
    }

    private func open() throws {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(path, &database, flags, nil)
        guard result == SQLITE_OK, let database else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open database"
            if let database { sqlite3_close_v2(database) }
            throw SQLiteError(code: result, message: message, sql: nil)
        }
        handle = database
    }

    private func configure() throws {
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA busy_timeout = 4000;")
        if path != ":memory:" {
            try execute("PRAGMA journal_mode = WAL;")
            try execute("PRAGMA synchronous = NORMAL;")
            try execute("PRAGMA wal_autocheckpoint = 1000;")
        }
    }

    public func execute(_ sql: String, _ bindings: [SQLiteValue] = []) throws {
        lock.lock()
        defer { lock.unlock() }
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        try bind(bindings, to: statement, sql: sql)
        var result = sqlite3_step(statement)
        // Drain rows returned by statements such as PRAGMA.
        while result == SQLITE_ROW {
            result = sqlite3_step(statement)
        }
        guard result == SQLITE_DONE else {
            throw error(code: result, sql: sql)
        }
    }

    public func query(_ sql: String, _ bindings: [SQLiteValue] = []) throws -> [SQLiteRow] {
        lock.lock()
        defer { lock.unlock() }
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        try bind(bindings, to: statement, sql: sql)

        var rows: [SQLiteRow] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw error(code: result, sql: sql) }
            rows.append(readRow(statement))
        }
        return rows
    }

    public func scalarInt(_ sql: String, _ bindings: [SQLiteValue] = []) throws -> Int {
        guard let row = try query(sql, bindings).first, let value = row.int("value") else { return 0 }
        return Int(value)
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        if transactionDepth > 0 {
            return try body()
        }
        try execute("BEGIN IMMEDIATE;")
        transactionDepth += 1
        defer { transactionDepth -= 1 }
        do {
            let value = try body()
            try execute("COMMIT;")
            return value
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    public var userVersion: Int {
        get {
            guard let rows = try? query("PRAGMA user_version;"),
                  let value = rows.first?.int("user_version") else { return 0 }
            return Int(value)
        }
        set {
            try? execute("PRAGMA user_version = \(newValue);")
        }
    }

    public func integrityCheck() throws -> String {
        try query("PRAGMA integrity_check;").first?.string("integrity_check") ?? "unknown"
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let handle else {
            throw SQLiteError(code: SQLITE_MISUSE, message: "Database is closed", sql: sql)
        }
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else {
            throw error(code: result, sql: sql)
        }
        return statement
    }

    private func bind(_ values: [SQLiteValue], to statement: OpaquePointer, sql: String) throws {
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32
            switch value {
            case .null:
                result = sqlite3_bind_null(statement, index)
            case let .int(number):
                result = sqlite3_bind_int64(statement, index, number)
            case let .double(number):
                result = sqlite3_bind_double(statement, index, number)
            case let .text(text):
                result = sqlite3_bind_text(statement, index, text, -1, SQLITE_TRANSIENT)
            case let .blob(data):
                result = data.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), SQLITE_TRANSIENT)
                }
            }
            guard result == SQLITE_OK else {
                throw error(code: result, sql: sql)
            }
        }
    }

    private func readRow(_ statement: OpaquePointer) -> SQLiteRow {
        var storage: [String: SQLiteValue] = [:]
        let count = sqlite3_column_count(statement)
        for index in 0..<count {
            guard let namePointer = sqlite3_column_name(statement, index) else { continue }
            let name = String(cString: namePointer)
            switch sqlite3_column_type(statement, index) {
            case SQLITE_INTEGER:
                storage[name] = .int(sqlite3_column_int64(statement, index))
            case SQLITE_FLOAT:
                storage[name] = .double(sqlite3_column_double(statement, index))
            case SQLITE_TEXT:
                if let text = sqlite3_column_text(statement, index) {
                    storage[name] = .text(String(cString: text))
                } else {
                    storage[name] = .null
                }
            case SQLITE_BLOB:
                let length = Int(sqlite3_column_bytes(statement, index))
                if let bytes = sqlite3_column_blob(statement, index), length > 0 {
                    storage[name] = .blob(Data(bytes: bytes, count: length))
                } else {
                    storage[name] = .blob(Data())
                }
            default:
                storage[name] = .null
            }
        }
        return SQLiteRow(storage: storage)
    }

    private func error(code: Int32, sql: String?) -> SQLiteError {
        let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
        return SQLiteError(code: code, message: message, sql: sql)
    }
}
