import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage6BackupEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-backup-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 16, hour: 20)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let sampleDate = LocalDate(validating: "2026-12-14")

@Suite("阶段六：备份与恢复")
struct Stage6BackupTests {
    @Test("手动备份会校验并记录各模块数量")
    func createManualBackup() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        _ = try env.store.createTask(TaskDraft(title: "备份任务", date: sampleDate))
        _ = try env.store.addMemo("备份备忘")
        _ = try env.store.addWater(date: sampleDate, ml: 250)
        let inspection = try env.store.createBackup(kind: .manual)
        #expect(inspection.isComplete)
        #expect(inspection.kind == .manual)
        #expect(inspection.taskCount == 1)
        #expect(inspection.memoCount == 1)
        #expect(inspection.waterEntryCount == 1)
        #expect(inspection.earliestTaskDate == sampleDate)
        #expect(FileManager.default.fileExists(atPath: inspection.url.path))
        let name = inspection.url.lastPathComponent
        #expect(env.store.backupFiles().contains { $0.url.lastPathComponent == name && $0.isValid })
        #expect(env.store.restorableBackups().contains { $0.url.lastPathComponent == name })
    }

    @Test("恢复会覆盖当前数据并生成恢复前副本")
    func restoreOverwrites() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        let task = try env.store.createTask(TaskDraft(title: "恢复前", date: sampleDate))
        let backup = try env.store.createBackup(kind: .manual)
        var edited = try #require(try env.store.task(id: task.id))
        edited.title = "被改掉"
        _ = try env.store.updateTask(edited)
        _ = try env.store.createTask(TaskDraft(title: "备份后新增", date: sampleDate))
        let report = try env.store.restore(from: backup.url)
        #expect(report.preRestoreIsValid)
        #expect(report.after.taskCount == 1)
        #expect(try env.store.tasks(on: sampleDate).map(\.title) == ["恢复前"])
        #expect(env.store.backupFiles(kind: .preRestore).count == 1)
        #expect(try env.store.createBackup(kind: .manual).isComplete)
    }

    @Test("损坏的备份被拒绝，当前数据不受影响")
    func rejectCorruptBackup() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        _ = try env.store.createTask(TaskDraft(title: "保留", date: sampleDate))
        let corrupt = env.root.appendingPathComponent("manual-broken.sqlite")
        try Data("not a database".utf8).write(to: corrupt)
        #expect(throws: StoreError.self) {
            _ = try env.store.restore(from: corrupt)
        }
        #expect(try env.store.tasks(on: sampleDate).map(\.title) == ["保留"])
        #expect(!FileManager.default.fileExists(atPath: env.root.appendingPathComponent("restore-journal.json").path))
        #expect(throws: StoreError.self) { _ = try env.store.inspectBackup(at: corrupt) }
    }

    @Test("自动备份按需创建，且只保留最近若干份")
    func autoBackupAndPrune() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        _ = try env.store.createTask(TaskDraft(title: "触发自动备份", date: sampleDate))
        #expect(try env.store.autoBackupRequired() == true)
        let first = try env.store.performAutoBackupIfNeeded()
        #expect(first != nil)
        #expect(try env.store.autoBackupRequired() == false)
        #expect(try env.store.performAutoBackupIfNeeded() == nil)
        #expect(try env.store.latestAutoBackup() != nil)

        let template = try env.store.createBackup(kind: .manual)
        for offset in 1...3 {
            let source = env.root.appendingPathComponent("source-\(offset).sqlite")
            try FileManager.default.copyItem(at: template.url, to: source)
            let destination = env.root.appendingPathComponent("backups/auto-2026121\(offset).sqlite")
            try FileManager.default.copyItem(at: source, to: destination)
        }
        #expect(env.store.backupFiles(kind: .auto).count >= 4)
        try env.store.pruneAutoBackups(keep: 2)
        #expect(env.store.backupFiles(kind: .auto).count == 2)
    }

    @Test("损坏的主数据库会标记为不可用而不是崩溃")
    func corruptMainDatabase() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-corrupt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 0x00, count: 256).write(to: root.appendingPathComponent("main.sqlite"))
        let clock = TestClock(year: 2026, month: 12, day: 16, hour: 20)
        let store = try LocalStore(rootDirectory: root, clock: clock,
                                   calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        #expect(store.status.isUsable == false)
        #expect(store.status.message != nil)
        #expect(throws: StoreError.self) { _ = try store.tasks(on: sampleDate) }
    }
}

@Suite("阶段六：CSV 导出")
struct Stage6ExportTests {
    @Test("CSV 转义逗号、引号与换行，带 BOM 和 CRLF")
    func escaping() {
        let text = CSVWriter.text(headers: ["标题", "备注"],
                                  rows: [["含,逗号", "第一行\n第二行"], ["含\"引号\"", "普通"]])
        #expect(text.hasPrefix("\u{FEFF}"))
        #expect(text.contains("\"含,逗号\""))
        #expect(text.contains("\"含\"\"引号\"\"\""))
        #expect(text.contains("\"第一行\n第二行\""))
        #expect(text.contains("\r\n"))
    }

    @Test("导出为每个模块生成文件并含中文表头与数据")
    func exportAllModules() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        let category = try env.store.addCategory(name: "学习")
        _ = try env.store.createTask(TaskDraft(title: "读,书", notes: "一行\n二行",
                                               date: sampleDate, startMinute: 480, endMinute: 540,
                                               categoryID: category.id, priority: .high))
        _ = try env.store.addWater(date: sampleDate, ml: 250)
        _ = try env.store.addMeal(date: sampleDate, mealType: .breakfast, kind: .actual, food: "燕麦粥")
        _ = try env.store.saveReview(DailyReview(date: sampleDate, rating: 4,
                                                 content: "完成，继续", updatedAt: env.clock.now))
        let directory = env.root.appendingPathComponent("export", isDirectory: true)
        let result = try env.store.exportCSV(to: directory)
        #expect(result.files.count == 8)
        #expect(result.rowCount > 0)
        #expect(result.files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        let taskText = try String(contentsOf: directory.appendingPathComponent("任务.csv"), encoding: .utf8)
        #expect(taskText.contains("日期,标题"))
        #expect(taskText.contains("\"读,书\""))
        #expect(taskText.contains("学习"))
        let reviewText = try String(contentsOf: directory.appendingPathComponent("每日复盘.csv"), encoding: .utf8)
        #expect(reviewText.contains("完成"))
        #expect(result.summaryText.contains("8 个文件"))
    }

    @Test("导出目录无法创建时返回可读错误")
    func exportFailure() throws {
        let env = try Stage6BackupEnvironment()
        defer { env.cleanup() }
        let file = env.root.appendingPathComponent("occupied")
        try Data("x".utf8).write(to: file)
        #expect(throws: StoreError.self) {
            _ = try env.store.exportCSV(to: file.appendingPathComponent("nested"))
        }
    }
}
