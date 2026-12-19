import DayCore
import Foundation

public struct StorePaths: Sendable {
    public let root: URL
    public let mainDatabase: URL
    public let backups: URL
    public let journal: URL
    public let quarantine: URL

    public init(root: URL) {
        self.root = root
        self.mainDatabase = root.appendingPathComponent("main.sqlite")
        self.backups = root.appendingPathComponent("backups", isDirectory: true)
        self.journal = root.appendingPathComponent("restore-journal.json")
        self.quarantine = root.appendingPathComponent("quarantine", isDirectory: true)
    }
}

public enum StoreStatus: Equatable, Sendable {
    case ready
    case firstUse
    case corrupt(String)

    public var isUsable: Bool {
        if case .corrupt = self { return false }
        return true
    }

    public var message: String? {
        if case .corrupt(let text) = self { return text }
        return nil
    }
}

struct RestoreJournal: Codable {
    var sourcePath: String
    var preRestorePath: String
    var mainPath: String
    var startedAt: Date
    var step: String
}

public final class LocalStore {
    public let paths: StorePaths
    public let clock: Clock
    public let calendar: AppCalendar
    public let faults: FaultInjector
    public private(set) var status: StoreStatus
    public private(set) var database: SQLiteDatabase?
    public private(set) var recoveryMessage: String?
    public private(set) var recoveredFromInterruptedRestore = false
    private var didRecoverJournal = false

    public init(rootDirectory: URL, clock: Clock, calendar: AppCalendar,
                faults: FaultInjector = FaultInjector()) throws {
        self.paths = StorePaths(root: rootDirectory)
        self.clock = clock
        self.calendar = calendar
        self.faults = faults
        self.status = .ready
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: paths.root, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: paths.backups, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: paths.quarantine, withIntermediateDirectories: true)

        recoverInterruptedRestoreIfNeeded()

        let exists = fileManager.fileExists(atPath: paths.mainDatabase.path)
        let attributes = try? fileManager.attributesOfItem(atPath: paths.mainDatabase.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        let isNew = !exists || size == 0

        if isNew {
            let db = try SQLiteDatabase(path: paths.mainDatabase.path)
            try db.execute(Schema.sql)
            try db.execute("PRAGMA user_version = \(Schema.currentVersion)")
            try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('app_id', ?)", ["localdesk"])
            try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', ?)", ["\(Schema.currentVersion)"])
            try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('created_at', ?)", [Self.stamp(clock.now)])
            try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('last_change_at', ?)", [""])
            configure(db)
            database = db
            status = .firstUse
        } else {
            do {
                guard SQLiteDatabase.isSQLiteFile(path: paths.mainDatabase.path) else {
                    throw StoreError.unavailable("主数据文件不是有效的 SQLite 文件")
                }
                let db = try SQLiteDatabase(path: paths.mainDatabase.path)
                do {
                    guard try db.integrityCheck() else {
                        throw StoreError.unavailable("主数据文件未通过完整性检查")
                    }
                    let tables = Set(try db.query("SELECT name FROM sqlite_master WHERE type = 'table'")
                        .compactMap { $0.string("name") })
                    let missing = Schema.requiredTables.subtracting(tables)
                    guard missing.isEmpty else {
                        throw StoreError.unavailable("主数据文件缺少数据表：\(missing.sorted().joined(separator: "、"))")
                    }
                    let version = try db.scalarInt("PRAGMA user_version")
                    if version > Schema.currentVersion {
                        throw StoreError.unavailable("主数据文件由更新版本创建，当前版本无法读取")
                    }
                    if version < 1 {
                        throw StoreError.unavailable("主数据文件版本过旧（\(version)），无法读取")
                    }
                    try migrateReviewsV2IfNeeded(db)
                    try migrateReviewPromptColumnsIfNeeded(db)
                    try migrateMealServingsColumnIfNeeded(db)
                    try migrateWorkoutMinimumSetsIfNeeded(db)
                    try db.execute("PRAGMA user_version = \(Schema.currentVersion)")
                    try db.run("INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', ?)",
                               ["\(Schema.currentVersion)"])
                    try migrateTaskOrderColumnIfNeeded(db)
                    configure(db)
                    database = db
                    status = .ready
                } catch {
                    db.close()
                    throw error
                }
            } catch {
                database = nil
                status = .corrupt(error.localizedDescription)
            }
        }
    }

    /// v1 kept three fixed review answers. v2 keeps a free-form note and an
    /// optional star rating; old answers are folded into the note so nothing
    /// the user wrote is lost.
    private func migrateReviewsV2IfNeeded(_ db: SQLiteDatabase) throws {
        let columns = try db.query("PRAGMA table_info(reviews)").compactMap { $0.string("name") }
        guard !columns.contains("content") else { return }
        let oldRows = try db.query("SELECT * FROM reviews ORDER BY date")
        try db.transaction {
            try db.run("ALTER TABLE reviews RENAME TO reviews_v1")
            try db.run("""
            CREATE TABLE reviews (
                date TEXT PRIMARY KEY,
                rating INTEGER,
                content TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL
            )
            """)
            for row in oldRows {
                var parts: [String] = []
                let prompts = [
                    ("今天完成了什么？", row.string("done") ?? ""),
                    ("什么打断了计划？", row.string("interrupted") ?? ""),
                    ("明天最重要的一件事？", row.string("tomorrow") ?? "")
                ]
                for (title, value) in prompts {
                    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { parts.append("\(title)\n\(text)") }
                }
                try db.run("INSERT INTO reviews (date, rating, content, updated_at) VALUES (?, ?, ?, ?)",
                           [row.string("date"),
                            nil,
                            parts.joined(separator: "\n\n"),
                            row.string("updated_at") ?? Self.stamp(clock.now)])
            }
            try db.run("DROP TABLE reviews_v1")
        }
    }

    /// v3 keeps the original free-form note and rating, and adds the three
    /// structured prompts used by the review flower. Columns are additive.
    private func migrateReviewPromptColumnsIfNeeded(_ db: SQLiteDatabase) throws {
        let columns = try db.query("PRAGMA table_info(reviews)").compactMap { $0.string("name") }
        for name in ["done", "interrupted", "tomorrow"] where !columns.contains(name) {
            try db.run("ALTER TABLE reviews ADD COLUMN \(name) TEXT NOT NULL DEFAULT ''")
        }
    }

    /// v4 adds servings to meal entries. Existing meals are one serving.
    private func migrateMealServingsColumnIfNeeded(_ db: SQLiteDatabase) throws {
        let columns = try db.query("PRAGMA table_info(meals)").compactMap { $0.string("name") }
        if !columns.contains("servings") {
            try db.run("ALTER TABLE meals ADD COLUMN servings INTEGER NOT NULL DEFAULT 1")
        }
    }

    /// v5 guarantees that every exercise has at least one set. Older data may
    /// contain exercises without rows in workout_sets (or template_sets); an
    /// empty first set keeps the action usable and editable in the UI.
    private func migrateWorkoutMinimumSetsIfNeeded(_ db: SQLiteDatabase) throws {
        let exerciseIDs = try db.query("""
            SELECT e.id AS exercise_id FROM workout_exercises e
            WHERE NOT EXISTS (SELECT 1 FROM workout_sets s WHERE s.exercise_id = e.id)
            """).compactMap { $0.string("exercise_id") }
        for exerciseID in exerciseIDs {
            try db.run("""
                INSERT INTO workout_sets (id, exercise_id, weight_kg, reps, is_done, sort_order)
                VALUES (?, ?, NULL, NULL, 0, 0)
                """, [UUID().uuidString, exerciseID])
        }
        let templateExerciseIDs = try db.query("""
            SELECT e.id AS exercise_id FROM template_exercises e
            WHERE NOT EXISTS (SELECT 1 FROM template_sets s WHERE s.exercise_id = e.id)
            """).compactMap { $0.string("exercise_id") }
        for exerciseID in templateExerciseIDs {
            try db.run("""
                INSERT INTO template_sets (id, exercise_id, weight_kg, reps, sort_order)
                VALUES (?, ?, NULL, NULL, 0)
                """, [UUID().uuidString, exerciseID])
        }
    }

    /// v1 databases predate manual task ordering. The column is additive, so
    /// an old file can be upgraded in place without a full schema rewrite.
    private func migrateTaskOrderColumnIfNeeded(_ db: SQLiteDatabase) throws {
        let columns = try db.query("PRAGMA table_info(tasks)").compactMap { $0.string("name") }
        if !columns.contains("sort_order") {
            try db.run("ALTER TABLE tasks ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0")
            try db.execute("PRAGMA user_version = \(Schema.currentVersion)")
        }
    }

    public func close() {
        database?.close()
        database = nil
    }

    deinit {
        close()
    }

    private func configure(_ db: SQLiteDatabase) {
        db.beforeWrite = { [faults] in
            if faults.failNextWrite {
                faults.failNextWrite = false
                throw StoreError.writeFailed("测试注入的写入失败")
            }
        }
    }

    public func requireDatabase() throws -> SQLiteDatabase {
        guard let database, database.isOpen else {
            throw StoreError.unavailable(status.message ?? "数据库未打开")
        }
        return database
    }

    public var isUsable: Bool {
        database != nil && status.isUsable
    }

    public func reopen() throws {
        database?.close()
        database = nil
        let db = try SQLiteDatabase(path: paths.mainDatabase.path)
        guard try db.integrityCheck() else {
            db.close()
            throw StoreError.restoreFailed("恢复后的数据文件未通过完整性检查")
        }
        let tables = Set(try db.query("SELECT name FROM sqlite_master WHERE type = 'table'")
            .compactMap { $0.string("name") })
        guard Schema.requiredTables.isSubset(of: tables) else {
            db.close()
            throw StoreError.restoreFailed("恢复后的数据文件缺少必要的数据表")
        }
        configure(db)
        database = db
        status = .ready
    }

    // MARK: - Time helpers

    public static func stamp(_ date: Date) -> String {
        DateText.iso(date, timeZone: TimeZone(secondsFromGMT: 0)!)
    }

    public func stamp(_ date: Date) -> String { Self.stamp(date) }

    public func date(fromStamp text: String?) -> Date? {
        guard let text else { return nil }
        return DateText.parseISO(text)
    }

    public func localDate(from text: String?) -> LocalDate? {
        guard let text else { return nil }
        return LocalDate.parse(text)
    }

    public var now: Date { clock.now }

    // MARK: - Meta

    public func meta(_ key: String) throws -> String? {
        let rows = try requireDatabase().query("SELECT value FROM meta WHERE key = ? LIMIT 1", [key])
        return rows.first?.string("value")
    }

    public func setMeta(_ key: String, _ value: String) throws {
        try requireDatabase().run(
            "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            [key, value])
    }

    /// Best-effort change marker used by automatic backup scheduling.
    public func markChanged() {
        try? setMeta("last_change_at", Self.stamp(now))
    }

    public var lastChangeAt: Date? {
        (try? meta("last_change_at")).flatMap { $0.isEmpty ? nil : DateText.parseISO($0) }
    }

    // MARK: - Journal / interrupted restore

    private func recoverInterruptedRestoreIfNeeded() {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: paths.journal.path) else { return }
        defer {
            try? fileManager.removeItem(at: paths.journal)
            didRecoverJournal = true
        }
        guard let data = try? Data(contentsOf: paths.journal),
              let journal = try? JSONDecoder().decode(RestoreJournal.self, from: data) else {
            recoveryMessage = "上次恢复的临时记录已损坏，主数据文件保持原样。"
            return
        }
        recoveredFromInterruptedRestore = true
        let preRestore = URL(fileURLWithPath: journal.preRestorePath)
        guard fileManager.fileExists(atPath: preRestore.path),
              SQLiteDatabase.isSQLiteFile(path: preRestore.path) else {
            recoveryMessage = "上次恢复中断，恢复前副本不可用，主数据文件保持原样，请从备份恢复。"
            return
        }
        do {
            if fileManager.fileExists(atPath: paths.mainDatabase.path) {
                let quarantineName = "interrupted-\(DateText.compactStamp(now, calendar: calendar)).sqlite"
                let destination = paths.quarantine.appendingPathComponent(quarantineName)
                if !fileManager.fileExists(atPath: destination.path) {
                    try fileManager.copyItem(at: paths.mainDatabase, to: destination)
                }
            }
            if fileManager.fileExists(atPath: paths.mainDatabase.path) {
                try fileManager.removeItem(at: paths.mainDatabase)
            }
            try fileManager.copyItem(at: preRestore, to: paths.mainDatabase)
            recoveryMessage = "上次恢复过程中断，已自动回退到恢复前的数据。"
        } catch {
            recoveryMessage = "上次恢复中断，自动回退失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Files

    public func fileSize(_ url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    public func modificationDate(_ url: URL) -> Date? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.modificationDate] as? Date
    }
}
