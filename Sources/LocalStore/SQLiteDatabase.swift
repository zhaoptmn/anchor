import Foundation
import SQLite3

public enum SQLValue: Equatable, Sendable {
    case null
    case int(Int64)
    case double(Double)
    case text(String)
    case blob(Data)

    public var string: String? {
        if case .text(let value) = self { return value }
        return nil
    }

    public var int: Int64? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int64(value)
        default: return nil
        }
    }

    public var double: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }
}

public struct SQLRow: Sendable {
    public let values: [String: SQLValue]

    public init(values: [String: SQLValue]) {
        self.values = values
    }

    public func string(_ key: String) -> String? { values[key]?.string }
    public func int(_ key: String) -> Int? { values[key]?.int.map(Int.init) }
    public func int64(_ key: String) -> Int64? { values[key]?.int }
    public func double(_ key: String) -> Double? { values[key]?.double }
    public func bool(_ key: String) -> Bool { (values[key]?.int ?? 0) != 0 }
    public func isNull(_ key: String) -> Bool { values[key] == nil || values[key] == .null }
}

public enum DatabaseError: Error, LocalizedError {
    case openFailed(String)
    case statementFailed(String)
    case stepFailed(String)
    case backupFailed(String)
    case integrityFailed(String)
    case notADatabase

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): return "数据库无法打开：\(message)"
        case .statementFailed(let message): return "数据库语句错误：\(message)"
        case .stepFailed(let message): return "数据库执行失败：\(message)"
        case .backupFailed(let message): return "数据库备份失败：\(message)"
        case .integrityFailed(let message): return "数据库完整性检查失败：\(message)"
        case .notADatabase: return "文件不是有效的 SQLite 数据库"
        }
    }
}

/// Thin, fully materialized SQLite wrapper. All rows are copied into Swift values
/// so no statement stays alive after a query.
public final class SQLiteDatabase {
    private var handle: OpaquePointer?
    public let path: String
    public let isReadOnly: Bool
    /// Invoked before any mutating statement; used by tests to simulate a full disk.
    public var beforeWrite: (() throws -> Void)?

    public init(path: String, readOnly: Bool = false) throws {
        self.path = path
        self.isReadOnly = readOnly
        var database: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        let result = sqlite3_open_v2(path, &database, flags | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let database else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "错误码 \(result)"
            if let database { sqlite3_close(database) }
            throw DatabaseError.openFailed(message)
        }
        self.handle = database
        sqlite3_busy_timeout(database, 3_000)
        if !readOnly {
            try execute("PRAGMA foreign_keys = ON")
            try execute("PRAGMA journal_mode = DELETE")
            try execute("PRAGMA synchronous = FULL")
        }
    }

    deinit {
        close()
    }

    public var rawHandle: OpaquePointer? { handle }

    public func close() {
        if let handle {
            sqlite3_close(handle)
            self.handle = nil
        }
    }

    public var isOpen: Bool { handle != nil }

    private var requireHandle: OpaquePointer {
        guard let handle else { fatalError("Database is closed") }
        return handle
    }

    public func execute(_ sql: String) throws {
        var errorPointer: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(requireHandle, sql, nil, nil, &errorPointer)
        if result != SQLITE_OK {
            let message = errorPointer.map { String(cString: $0) } ?? "错误码 \(result)"
            sqlite3_free(errorPointer)
            throw DatabaseError.statementFailed("\(message) [\(sql.prefix(120))]")
        }
    }

    private func isMutating(_ sql: String) -> Bool {
        let trimmed = sql.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return trimmed.hasPrefix("INSERT") || trimmed.hasPrefix("UPDATE") ||
            trimmed.hasPrefix("DELETE") || trimmed.hasPrefix("REPLACE") ||
            trimmed.hasPrefix("CREATE") || trimmed.hasPrefix("DROP") ||
            trimmed.hasPrefix("ALTER")
    }

    @discardableResult
    public func run(_ sql: String, _ parameters: [Any?] = []) throws -> Int64 {
        if isMutating(sql) {
            try beforeWrite?()
        }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(requireHandle, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            throw DatabaseError.statementFailed(String(cString: sqlite3_errmsg(requireHandle)))
        }
        defer { sqlite3_finalize(statement) }
        try bind(parameters, to: statement)
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE || result == SQLITE_ROW else {
            throw DatabaseError.stepFailed(String(cString: sqlite3_errmsg(requireHandle)))
        }
        return sqlite3_last_insert_rowid(requireHandle)
    }

    public func query(_ sql: String, _ parameters: [Any?] = []) throws -> [SQLRow] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(requireHandle, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            throw DatabaseError.statementFailed(String(cString: sqlite3_errmsg(requireHandle)))
        }
        defer { sqlite3_finalize(statement) }
        try bind(parameters, to: statement)
        var rows: [SQLRow] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW {
                rows.append(readRow(statement))
            } else if result == SQLITE_DONE {
                break
            } else {
                throw DatabaseError.stepFailed(String(cString: sqlite3_errmsg(requireHandle)))
            }
        }
        return rows
    }

    public func scalarInt(_ sql: String, _ parameters: [Any?] = []) throws -> Int {
        guard let row = try query(sql, parameters).first else { return 0 }
        if let value = row.int("value") { return value }
        // PRAGMA statements name their column after the pragma (e.g. user_version).
        return row.values.values.compactMap(\.int).first.map(Int.init) ?? 0
    }

    private func bind(_ parameters: [Any?], to statement: OpaquePointer) throws {
        for (offset, parameter) in parameters.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32
            switch parameter {
            case nil:
                result = sqlite3_bind_null(statement, index)
            case let value as String:
                result = sqlite3_bind_text(statement, index, value, -1, Self.transient)
            case let value as Int:
                result = sqlite3_bind_int64(statement, index, Int64(value))
            case let value as Int64:
                result = sqlite3_bind_int64(statement, index, value)
            case let value as Double:
                result = sqlite3_bind_double(statement, index, value)
            case let value as Bool:
                result = sqlite3_bind_int64(statement, index, value ? 1 : 0)
            case let value as Data:
                result = value.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(value.count), Self.transient)
                }
            default:
                result = sqlite3_bind_text(statement, index, String(describing: parameter!), -1, Self.transient)
            }
            if result != SQLITE_OK {
                throw DatabaseError.stepFailed("绑定参数失败，索引 \(index)")
            }
        }
    }

    private func readRow(_ statement: OpaquePointer) -> SQLRow {
        var values: [String: SQLValue] = [:]
        let count = sqlite3_column_count(statement)
        for index in 0..<count {
            let name = String(cString: sqlite3_column_name(statement, index))
            switch sqlite3_column_type(statement, index) {
            case SQLITE_INTEGER:
                values[name] = .int(sqlite3_column_int64(statement, index))
            case SQLITE_FLOAT:
                values[name] = .double(sqlite3_column_double(statement, index))
            case SQLITE_TEXT:
                if let pointer = sqlite3_column_text(statement, index) {
                    values[name] = .text(String(cString: pointer))
                } else {
                    values[name] = .null
                }
            case SQLITE_BLOB:
                if let pointer = sqlite3_column_blob(statement, index) {
                    let length = Int(sqlite3_column_bytes(statement, index))
                    values[name] = .blob(Data(bytes: pointer, count: length))
                } else {
                    values[name] = .null
                }
            default:
                values[name] = .null
            }
        }
        return SQLRow(values: values)
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let value = try body()
            try execute("COMMIT")
            return value
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Consistent copy using SQLite's online backup API.
    public func backup(to destinationPath: String) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destinationPath) {
            try fileManager.removeItem(atPath: destinationPath)
        }
        let destination = try SQLiteDatabase(path: destinationPath)
        defer { destination.close() }
        guard let backup = sqlite3_backup_init(destination.requireHandle, "main",
                                               requireHandle, "main") else {
            throw DatabaseError.backupFailed(String(cString: sqlite3_errmsg(destination.requireHandle)))
        }
        var stepResult: Int32 = SQLITE_OK
        repeat {
            stepResult = sqlite3_backup_step(backup, 256)
            if stepResult == SQLITE_BUSY || stepResult == SQLITE_LOCKED {
                sqlite3_sleep(20)
            }
        } while stepResult == SQLITE_OK || stepResult == SQLITE_BUSY || stepResult == SQLITE_LOCKED
        sqlite3_backup_finish(backup)
        guard stepResult == SQLITE_DONE else {
            throw DatabaseError.backupFailed("备份步骤返回 \(stepResult)")
        }
        try destination.execute("PRAGMA foreign_keys = ON")
        let integrity = try destination.query("PRAGMA integrity_check")
        guard integrity.first?.string("integrity_check") == "ok" else {
            throw DatabaseError.integrityFailed("备份副本未通过完整性检查")
        }
    }

    public func integrityCheck() throws -> Bool {
        let rows = try query("PRAGMA integrity_check")
        return rows.count == 1 && rows[0].string("integrity_check") == "ok"
    }

    public func foreignKeyViolations() throws -> [SQLRow] {
        try query("PRAGMA foreign_key_check")
    }

    public static func isSQLiteFile(path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        let header = handle.readData(ofLength: 16)
        return header == Data("SQLite format 3\u{0}".utf8)
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}
