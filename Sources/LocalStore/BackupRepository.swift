import DayCore
import Foundation

public enum BackupKind: String, Codable, Sendable, CaseIterable {
    case auto
    case manual
    case preRestore

    public var title: String {
        switch self {
        case .auto: return "自动备份"
        case .manual: return "手动备份"
        case .preRestore: return "恢复前副本"
        }
    }

    var filePrefix: String {
        switch self {
        case .auto: return "auto"
        case .manual: return "manual"
        case .preRestore: return "pre-restore"
        }
    }
}

public struct BackupInspection: Identifiable, Equatable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let kind: BackupKind
    public let createdAt: Date
    public let byteSize: Int64
    public let schemaVersion: Int
    public let taskCount: Int
    public let earliestTaskDate: LocalDate?
    public let latestTaskDate: LocalDate?
    public let focusSessionCount: Int
    public let memoCount: Int
    public let workoutPlanCount: Int
    public let mealCount: Int
    public let waterEntryCount: Int
    public let entertainmentEntryCount: Int
    public let reviewCount: Int
    public let isComplete: Bool

    public var summaryText: String {
        var pieces: [String] = []
        pieces.append("任务 \(taskCount) 项")
        if let earliestTaskDate, let latestTaskDate {
            if earliestTaskDate == latestTaskDate {
                pieces.append(earliestTaskDate.chineseShort)
            } else {
                pieces.append("\(earliestTaskDate.chineseShort) 至 \(latestTaskDate.chineseShort)")
            }
        }
        if focusSessionCount > 0 { pieces.append("专注 \(focusSessionCount) 条") }
        if workoutPlanCount > 0 { pieces.append("训练 \(workoutPlanCount) 条") }
        if mealCount > 0 { pieces.append("饮食 \(mealCount) 条") }
        if waterEntryCount > 0 { pieces.append("饮水 \(waterEntryCount) 笔") }
        if entertainmentEntryCount > 0 { pieces.append("娱乐 \(entertainmentEntryCount) 条") }
        if memoCount > 0 { pieces.append("备忘 \(memoCount) 条") }
        return pieces.joined(separator: " · ")
    }

    public var sizeText: String {
        ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }
}

public struct BackupFileInfo: Identifiable, Equatable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let kind: BackupKind
    public let inspection: BackupInspection?
    public let problem: String?

    public var isValid: Bool { inspection != nil }
    public var createdAt: Date { inspection?.createdAt ?? Date(timeIntervalSince1970: 0) }
}

public struct RestoreReport: Equatable, Sendable {
    public let sourceURL: URL
    public let preRestoreURL: URL?
    public let preRestoreIsValid: Bool
    public let before: BackupInspection?
    public let after: BackupInspection
    public let restoredAt: Date

    public var summaryText: String {
        "已恢复 \(after.taskCount) 项任务、\(after.focusSessionCount) 条专注记录"
    }
}

extension LocalStore {
    // MARK: - Inspection

    public func backupKind(for url: URL) -> BackupKind {
        let name = url.lastPathComponent
        if name.hasPrefix(BackupKind.auto.filePrefix + "-") { return .auto }
        if name.hasPrefix(BackupKind.preRestore.filePrefix + "-") { return .preRestore }
        return .manual
    }

    /// Validates that a file is a complete, readable LocalDesk backup and
    /// extracts the counts and date range shown before restoring.
    public func inspectBackup(at url: URL, kind: BackupKind? = nil) throws -> BackupInspection {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else {
            throw StoreError.invalidBackup("文件不存在")
        }
        guard fileManager.isReadableFile(atPath: url.path) else {
            throw StoreError.invalidBackup("文件无法读取")
        }
        guard fileSize(url) > 0 else {
            throw StoreError.invalidBackup("文件为空")
        }
        guard SQLiteDatabase.isSQLiteFile(path: url.path) else {
            throw StoreError.invalidBackup("这不是完整备份，只能选择应用生成的备份文件")
        }
        let db: SQLiteDatabase
        do {
            db = try SQLiteDatabase(path: url.path, readOnly: true)
        } catch {
            throw StoreError.invalidBackup("数据库无法打开：\(error.localizedDescription)")
        }
        defer { db.close() }
        do {
            guard try db.integrityCheck() else {
                throw StoreError.invalidBackup("副本未通过完整性检查")
            }
            let tables = Set(try db.query("SELECT name FROM sqlite_master WHERE type = 'table'")
                .compactMap { $0.string("name") })
            let missing = Schema.requiredTables.subtracting(tables)
            guard missing.isEmpty else {
                throw StoreError.invalidBackup("不是完整备份，缺少数据表：\(missing.sorted().joined(separator: "、"))")
            }
            let version = try db.scalarInt("PRAGMA user_version")
            guard version >= 1, version <= Schema.currentVersion else {
                throw StoreError.invalidBackup("备份版本为 \(version)，当前版本无法恢复")
            }
            let appID = try db.query("SELECT value FROM meta WHERE key = 'app_id' LIMIT 1")
                .first?.string("value")
            guard appID == "localdesk" else {
                throw StoreError.invalidBackup("这不是本地日程的备份文件")
            }
            let violations = try db.foreignKeyViolations()
            guard violations.isEmpty else {
                throw StoreError.invalidBackup("备份中的数据关联不完整")
            }
            let taskRange = try db.query("SELECT MIN(date) AS first_date, MAX(date) AS last_date, COUNT(*) AS total FROM tasks").first
            let focusCount = try db.query("SELECT COUNT(*) AS total FROM focus_sessions").first?.int("total") ?? 0
            let memoCount = try db.query("SELECT COUNT(*) AS total FROM memos").first?.int("total") ?? 0
            let workoutCount = try db.query("SELECT COUNT(*) AS total FROM workout_plans").first?.int("total") ?? 0
            let mealCount = try db.query("SELECT COUNT(*) AS total FROM meals").first?.int("total") ?? 0
            let waterCount = try db.query("SELECT COUNT(*) AS total FROM water_entries").first?.int("total") ?? 0
            let entertainmentCount = try db.query("SELECT COUNT(*) AS total FROM entertainment_manual").first?.int("total") ?? 0
            let reviewCount = try db.query("SELECT COUNT(*) AS total FROM reviews").first?.int("total") ?? 0

            return BackupInspection(
                url: url,
                kind: kind ?? backupKind(for: url),
                createdAt: modificationDate(url) ?? now,
                byteSize: fileSize(url),
                schemaVersion: version,
                taskCount: taskRange?.int("total") ?? 0,
                earliestTaskDate: LocalDate.parse(taskRange?.string("first_date") ?? ""),
                latestTaskDate: LocalDate.parse(taskRange?.string("last_date") ?? ""),
                focusSessionCount: focusCount,
                memoCount: memoCount,
                workoutPlanCount: workoutCount,
                mealCount: mealCount,
                waterEntryCount: waterCount,
                entertainmentEntryCount: entertainmentCount,
                reviewCount: reviewCount,
                isComplete: true)
        } catch let error as StoreError {
            throw error
        } catch {
            throw StoreError.invalidBackup("备份内容无法读取：\(error.localizedDescription)")
        }
    }

    // MARK: - Files

    public func backupFiles() -> [BackupFileInfo] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: paths.backups, includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        return urls
            .filter { $0.pathExtension.lowercased() == "sqlite" && !$0.lastPathComponent.hasPrefix("tmp-") }
            .map { url in
                do {
                    let inspection = try inspectBackup(at: url)
                    return BackupFileInfo(url: url, kind: inspection.kind,
                                          inspection: inspection, problem: nil)
                } catch {
                    return BackupFileInfo(url: url, kind: backupKind(for: url),
                                          inspection: nil, problem: error.localizedDescription)
                }
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func backupFiles(kind: BackupKind) -> [BackupFileInfo] {
        backupFiles().filter { $0.kind == kind }
    }

    public func latestAutoBackup() -> BackupFileInfo? {
        backupFiles(kind: .auto).first
    }

    // MARK: - Creating backups

    @discardableResult
    public func createBackup(kind: BackupKind, now: Date? = nil) throws -> BackupInspection {
        let stampDate = now ?? self.now
        if faults.failBackup || (kind == .auto && faults.failAutoBackup) {
            throw StoreError.backupFailed("测试注入的备份失败")
        }
        let db = try requireDatabase()
        guard try db.integrityCheck() else {
            throw StoreError.backupFailed("主数据文件未通过完整性检查，请先修复")
        }
        let fileManager = FileManager.default
        let temporary = paths.backups.appendingPathComponent("tmp-\(UUID().uuidString).sqlite")
        defer { try? fileManager.removeItem(at: temporary) }
        do {
            try db.backup(to: temporary.path)
        } catch {
            throw StoreError.backupFailed(error.localizedDescription)
        }
        do {
            _ = try inspectBackup(at: temporary, kind: kind)
        } catch {
            throw StoreError.backupFailed("新副本验证失败：\(error.localizedDescription)")
        }
        let destination: URL
        switch kind {
        case .auto:
            destination = paths.backups.appendingPathComponent(
                "auto-\(calendar.localDate(for: stampDate).isoString).sqlite")
        case .manual, .preRestore:
            destination = paths.backups.appendingPathComponent(
                "\(kind.filePrefix)-\(DateText.compactStamp(stampDate, calendar: calendar))-\(UUID().uuidString.prefix(6)).sqlite")
        }
        do {
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: temporary, to: destination)
            // Keep the file timestamp on the logical clock so `autoBackupRequired`
            // does not loop when the app clock is ahead of the filesystem clock.
            try? fileManager.setAttributes([.modificationDate: stampDate], ofItemAtPath: destination.path)
        } catch {
            throw StoreError.backupFailed("无法写入备份文件：\(error.localizedDescription)")
        }
        if kind == .auto {
            try? requireDatabase().run("""
            INSERT INTO backup_runs (day, created_at, path) VALUES (?, ?, ?)
            ON CONFLICT(day) DO UPDATE SET created_at = excluded.created_at, path = excluded.path
            """, [calendar.localDate(for: stampDate).isoString, stamp(stampDate), destination.path])
            try? pruneAutoBackups(keep: 7)
        }
        let final = try inspectBackup(at: destination, kind: kind)
        return final
    }

    /// Auto backups keep only the newest file for each changed date, and only
    /// the newest seven dates. Manual and pre-restore copies are never pruned.
    public func pruneAutoBackups(keep: Int = 7) throws {
        let autoFiles = backupFiles(kind: .auto)
        guard autoFiles.count > keep else { return }
        for file in autoFiles.dropFirst(keep) {
            try? FileManager.default.removeItem(at: file.url)
            try? requireDatabase().run("DELETE FROM backup_runs WHERE path = ?", [file.url.path])
        }
    }

    public func autoBackupRequired(now: Date? = nil) throws -> Bool {
        let preferences = try preferences()
        guard preferences.autoBackupEnabled else { return false }
        guard let changedAt = lastChangeAt else { return false }
        guard let latest = latestAutoBackup() else { return true }
        return latest.createdAt < changedAt
    }

    /// Called after changes and on launch. Returns the new backup, if one was made.
    @discardableResult
    public func performAutoBackupIfNeeded(now: Date? = nil) throws -> URL? {
        guard try autoBackupRequired(now: now) else { return nil }
        return try createBackup(kind: .auto, now: now).url
    }

    // MARK: - Restore

    /// Replaces the whole database with a validated backup. The current file is
    /// copied to a pre-restore file first, and any failure rolls back to it.
    @discardableResult
    public func restore(from source: URL, allowPendingTimer: Bool = false,
                        now: Date? = nil) throws -> RestoreReport {
        let restoreDate = now ?? self.now
        let fileManager = FileManager.default
        let sourceStandardized = source.standardizedFileURL
        guard sourceStandardized.path != paths.mainDatabase.standardizedFileURL.path else {
            throw StoreError.invalidBackup("不能把当前数据文件当作备份恢复")
        }
        if faults.failRestoreValidation {
            faults.failRestoreValidation = false
            throw StoreError.invalidBackup("测试注入的备份验证失败")
        }
        let inspection: BackupInspection
        do {
            inspection = try inspectBackup(at: sourceStandardized)
        } catch let error as StoreError {
            throw error
        }
        let pendingTimer = try loadActiveTimer()
        if !allowPendingTimer, pendingTimer != nil {
            throw StoreError.pendingTimer
        }
        let before = database.flatMap { db in
            db.isOpen ? (try? inspectBackup(at: paths.mainDatabase)) : nil
        }

        // 1. Preserve the current file before touching anything.
        let preRestoreURL = paths.backups.appendingPathComponent(
            "pre-restore-\(DateText.compactStamp(restoreDate, calendar: calendar))-\(UUID().uuidString.prefix(6)).sqlite")
        var preRestoreIsValid = false
        if let db = database, db.isOpen {
            do {
                try db.backup(to: preRestoreURL.path)
                _ = try inspectBackup(at: preRestoreURL, kind: .preRestore)
                preRestoreIsValid = true
            } catch {
                try? fileManager.removeItem(at: preRestoreURL)
            }
        }
        if !preRestoreIsValid, fileManager.fileExists(atPath: paths.mainDatabase.path) {
            try? fileManager.copyItem(at: paths.mainDatabase, to: preRestoreURL)
        }
        let preRestoreExists = fileManager.fileExists(atPath: preRestoreURL.path)

        // 2. Keep a corrupt original in quarantine as well.
        quarantineIfCorrupt(at: paths.mainDatabase, now: restoreDate)

        // 3. Stage and validate the replacement before removing the original.
        let staging = paths.root.appendingPathComponent("main.restoring-\(UUID().uuidString.prefix(6)).sqlite")
        defer { try? fileManager.removeItem(at: staging) }
        do {
            try fileManager.copyItem(at: sourceStandardized, to: staging)
            _ = try inspectBackup(at: staging, kind: inspection.kind)
        } catch {
            throw StoreError.restoreFailed("备份副本无法写入或验证：\(error.localizedDescription)")
        }

        let journal = RestoreJournal(sourcePath: sourceStandardized.path,
                                     preRestorePath: preRestoreURL.path,
                                     mainPath: paths.mainDatabase.path,
                                     startedAt: restoreDate, step: "replacing")
        if let data = try? JSONEncoder().encode(journal) {
            try? data.write(to: paths.journal, options: .atomic)
        }

        close()
        do {
            if fileManager.fileExists(atPath: paths.mainDatabase.path) {
                try fileManager.removeItem(at: paths.mainDatabase)
            }
            try fileManager.moveItem(at: staging, to: paths.mainDatabase)
            if faults.failRestoreAfterReplacing {
                faults.failRestoreAfterReplacing = false
                throw StoreError.restoreFailed("测试注入的恢复后失败")
            }
            try reopen()
            try? fileManager.removeItem(at: paths.journal)
            let after = try inspectBackup(at: paths.mainDatabase, kind: .manual)
            return RestoreReport(sourceURL: sourceStandardized,
                                 preRestoreURL: preRestoreExists ? preRestoreURL : nil,
                                 preRestoreIsValid: preRestoreIsValid,
                                 before: before,
                                 after: after,
                                 restoredAt: restoreDate)
        } catch {
            let failure = error
            // Roll back to the pre-restore file. If recovery succeeds the journal
            // is removed; otherwise it stays for the next launch to retry.
            close()
            var rolledBack = false
            if preRestoreExists {
                try? fileManager.removeItem(at: paths.mainDatabase)
                do {
                    try fileManager.copyItem(at: preRestoreURL, to: paths.mainDatabase)
                    try reopen()
                    rolledBack = true
                    try? fileManager.removeItem(at: paths.journal)
                } catch {
                    rolledBack = false
                }
            }
            if rolledBack {
                throw StoreError.restoreFailed("恢复未完成，已回退到恢复前的数据：\(failure.localizedDescription)")
            }
            throw StoreError.restoreFailed("恢复失败，且无法自动回退：\(failure.localizedDescription)")
        }
    }

    private func quarantineIfCorrupt(at url: URL, now: Date) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let valid: Bool
        if let db = try? SQLiteDatabase(path: url.path, readOnly: true) {
            let integrity = (try? db.integrityCheck()) ?? false
            db.close()
            valid = integrity && SQLiteDatabase.isSQLiteFile(path: url.path)
        } else {
            valid = SQLiteDatabase.isSQLiteFile(path: url.path)
        }
        guard !valid else { return }
        let name = "corrupt-\(DateText.compactStamp(now, calendar: calendar))-\(UUID().uuidString.prefix(4)).sqlite"
        try? FileManager.default.copyItem(at: url, to: paths.quarantine.appendingPathComponent(name))
    }

    /// The latest backup that can be offered for restore, newest first.
    public func restorableBackups() -> [BackupInspection] {
        backupFiles().compactMap { $0.inspection }
    }
}
