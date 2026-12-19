import Foundation
import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct AppFlowEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-app-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        model = AppModel(store: store)
    }

    func cleanup() {
        model.shutdownForTesting()
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite("应用流程：任务与编辑")
@MainActor
struct AppTaskFlowTests {
    @Test("从空状态新增任务后列表与选中项同步")
    func addTaskThroughEditor() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        env.model.beginAddTask(on: env.model.today, startMinute: 540)
        #expect(env.model.showingTaskEditor)
        env.model.editorDraft.title = "写周报"
        env.model.editorDraft.endMinute = 600
        env.model.editorDraft.priority = .high
        #expect(env.model.saveTaskEditor())
        #expect(!env.model.showingTaskEditor)
        #expect(env.model.planTasks.count == 1)
        #expect(env.model.planTasks.first?.title == "写周报")
        #expect(env.model.planTasks.first?.priority == .high)
        #expect(env.model.selectedTaskID == env.model.planTasks.first?.id)
        #expect(env.model.errorMessage == nil)
    }

    @Test("编辑任务标题与重复规则后落库")
    func editTask() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "旧标题", date: env.model.today, startMinute: 600)
        let task = try #require(env.model.planTasks.first)
        env.model.beginEditTask(task)
        env.model.editorDraft.title = "新标题"
        env.model.editorDraft.recurrence = RecurrenceRule(
            frequency: .daily, weekdays: [], startDate: env.model.today)
        #expect(env.model.saveTaskEditor())
        #expect(try env.store.task(id: task.id)?.title == "新标题")
        #expect(try env.store.task(id: task.id)?.seriesID != nil)
        #expect(env.model.recurrenceText(for: try #require(try env.store.task(id: task.id))) != nil)
    }

    @Test("完成任务同步首页卡片、已完成区与当天总结")
    func completeTask() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "完成我", date: env.model.today, startMinute: 540)
        let task = try #require(env.model.planTasks.first)
        env.model.toggleTask(task)
        #expect(try env.store.task(id: task.id)?.isCompleted == true)
        env.model.loadPlan()
        #expect(env.model.planTasks.first?.isCompleted == true)
        env.model.reloadAll()
        #expect(env.model.daySummary?.completedTaskCount == 1)
        let reopened = try #require(try env.store.task(id: task.id))
        env.model.toggleTask(reopened)
        #expect(try env.store.task(id: task.id)?.isCompleted == false)
    }

    @Test("子任务增删改同步到详情")
    func subtasks() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "带子任务", date: env.model.today)
        let task = try #require(env.model.planTasks.first)
        env.model.addSubtask(taskID: task.id, title: "第一步")
        env.model.addSubtask(taskID: task.id, title: "第二步")
        let updated = try #require(try env.store.task(id: task.id))
        #expect(updated.subtasks.map(\.title) == ["第一步", "第二步"])
        let first = try #require(updated.subtasks.first)
        env.model.setSubtaskDone(first, done: true)
        #expect(try env.store.task(id: task.id)?.subtasks.first?.isDone == true)
        env.model.deleteSubtask(first)
        #expect(try env.store.task(id: task.id)?.subtasks.count == 1)
    }
}

@Suite("应用流程：专注计时")
@MainActor
struct AppTimerFlowTests {
    @Test("倒计时结束后确认保存，计时清空且任务完成")
    func countdownFinish() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "专注任务", date: env.model.today, startMinute: 540)
        let task = try #require(env.model.planTasks.first)
        env.model.startFocus(task: task, mode: .countdown)
        #expect(env.model.activeTimer?.mode == .countdown)
        #expect(env.model.activeTimer?.plannedSeconds == 25 * 60)
        env.model.now = env.model.now.addingTimeInterval(25 * 60 + 5)
        env.model.requestStopTimer()
        #expect(env.model.activeTimer?.phase == .confirming)
        env.model.saveTimer(completeTask: true)
        #expect(env.model.activeTimer == nil)
        #expect(env.model.timerNeedsReview == false)
        #expect(try env.store.task(id: task.id)?.isCompleted == true)
        let sessions = try env.store.sessions(on: env.model.today, kind: .focus)
        #expect(sessions.count == 1)
        #expect(sessions.first?.plannedSeconds == 1500)
        #expect(sessions.first?.mode == .countdown)
    }

    @Test("暂停后不累计暂停时间，继续后正常计时")
    func pauseAndResume() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        env.model.startFocus(task: nil, mode: .stopwatch)
        let started = env.model.now
        env.model.now = started.addingTimeInterval(60)
        env.model.pauseTimer()
        #expect(env.model.activeTimer?.phase == .paused)
        let pausedElapsed = env.model.activeTimer?.elapsedSeconds(at: env.model.now)
        env.model.now = started.addingTimeInterval(180)
        #expect(env.model.activeTimer?.elapsedSeconds(at: env.model.now) == pausedElapsed)
        env.model.resumeTimer()
        #expect(env.model.activeTimer?.phase == .running)
        env.model.now = started.addingTimeInterval(240)
        #expect(env.model.activeTimer?.elapsedSeconds(at: env.model.now) == 120)
        env.model.saveTimer(completeTask: false)
        #expect(env.model.activeTimer == nil)
    }

    @Test("番茄钟按偏好时长启动，专注模式被记住")
    func pomodoroPreference() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        var prefs = try env.store.preferences()
        prefs.pomodoroMinutes = 40
        try env.store.savePreferences(prefs)
        env.model.reloadAll()
        env.model.startFocus(task: nil, mode: .pomodoro)
        #expect(env.model.activeTimer?.plannedSeconds == 40 * 60)
        #expect(try env.store.preferences().lastFocusMode == .pomodoro)
    }

    @Test("未确认的旧计时在启动时恢复为暂停并提示补确认")
    func staleTimerRecovery() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-recover-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let store = try LocalStore(rootDirectory: root, clock: clock,
                                   calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        let stale = ActiveTimer(kind: .focus, mode: .stopwatch, taskID: nil, taskTitle: "旧专注",
                                startedAt: clock.now.addingTimeInterval(-600),
                                segmentStart: clock.now.addingTimeInterval(-600),
                                lastHeartbeat: clock.now)
        try store.saveActiveTimer(stale)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }
        #expect(model.activeTimer != nil)
        #expect(model.activeTimer?.needsReconciliation == true)
        #expect(model.timerNeedsReview == true)
        #expect(model.activeTimer?.phase != .running)
    }
}

@Suite("应用流程：数据与设置")
@MainActor
struct AppDataFlowTests {
    @Test("数据页切换日周月刷新汇总")
    func reviewPeriods() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "周任务", date: env.model.today)
        env.model.section = .data
        env.model.setReviewPeriod(.week)
        #expect(env.model.reviewPeriod == .week)
        #expect(env.model.periodSummary?.days.count == 7)
        env.model.setReviewPeriod(.month)
        #expect(env.model.periodSummary?.days.count == 31)
        env.model.setReviewPeriod(.day)
        #expect(env.model.periodSummary?.days.count == 1)
        #expect(env.model.errorMessage == nil)
    }

    @Test("保存复盘后重新载入仍存在")
    func saveReview() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        env.model.saveReview(rating: 4, content: "完成，明天继续")
        env.model.loadReview()
        #expect(env.model.review?.rating == 4)
        #expect(env.model.review?.content == "完成，明天继续")
        env.model.saveReview(rating: nil, content: "  ")
        #expect(env.model.review == nil)
    }

    @Test("创建备份、修改数据、恢复后回到备份状态")
    func backupRestoreFlow() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "备份任务", date: env.model.today)
        env.model.createManualBackup()
        #expect(env.model.backups.contains { $0.kind == .manual })
        let backup = try #require(env.model.backups.first { $0.kind == .manual })
        try env.model.addTask(title: "新任务", date: env.model.today)
        #expect(env.model.planTasks.count == 2)
        env.model.restore(try #require(backup.inspection), allowPendingTimer: false)
        #expect(env.model.planTasks.map(\.title) == ["备份任务"])
        #expect(env.model.backupNotice != nil)
        #expect(env.model.errorMessage == nil)
    }


    @Test("把已有任务改为每天重复后，次日自动生成且可再关闭重复")
    func attachAndDetachRecurrence() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "每日阅读", date: env.model.today, startMinute: 1200)
        let task = try #require(env.model.planTasks.first)
        env.model.beginEditTask(task)
        env.model.editorDraft.recurrence = RecurrenceRule(frequency: .daily,
                                                          startDate: env.model.today)
        #expect(env.model.saveTaskEditor())
        #expect(try env.store.task(id: task.id)?.seriesID != nil)

        let tomorrow = env.model.today.adding(days: 1, calendar: env.model.calendar)
        env.model.setPlanDate(tomorrow)
        #expect(env.model.planTasks.contains { $0.title == "每日阅读" })
        let next = try #require(env.model.planTasks.first { $0.title == "每日阅读" })

        env.model.beginEditTask(next)
        env.model.editorDraft.recurrence = nil
        #expect(env.model.saveTaskEditor())
        #expect(try env.store.task(id: next.id)?.seriesID == nil)
        env.model.setPlanDate(tomorrow)
        #expect(env.model.planTasks.contains { $0.id == next.id })
    }

    @Test("未确认计时存在时恢复被拒绝，确认后才允许覆盖")
    func restoreRejectsPendingTimer() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "基线任务", date: env.model.today)
        env.model.createManualBackup()
        let backup = try #require(env.model.backups.first { $0.kind == .manual }?.inspection)
        env.model.startFocus(task: nil, mode: .stopwatch)
        env.model.restore(backup, allowPendingTimer: false)
        #expect(env.model.errorMessage != nil)
        #expect(env.model.activeTimer != nil)
        env.model.errorMessage = nil
        env.model.restore(backup, allowPendingTimer: true)
        #expect(env.model.errorMessage == nil)
        #expect(env.model.activeTimer == nil)
    }

    @Test("损坏数据库重建时移入 recovery 而不是删除")
    func quarantineCorruptDatabase() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("recovery-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data([0x01]).write(to: root.appendingPathComponent("main.sqlite"))
        try Data([0x02]).write(to: root.appendingPathComponent("main.sqlite-wal"))
        #expect(DatabaseRecovery.quarantineMainDatabase(root: root))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("main.sqlite").path))
        let recovery = root.appendingPathComponent("recovery")
        let files = try FileManager.default.contentsOfDirectory(atPath: recovery.path)
        #expect(files.contains { $0.hasPrefix("corrupt-") && $0.hasSuffix(".sqlite") })
        #expect(files.contains { $0.hasSuffix("-wal") })
    }

    @Test("导出 CSV 写入指定目录")
    func export() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "导出任务", date: env.model.today)
        let directory = env.root.appendingPathComponent("exports", isDirectory: true)
        env.model.exportCSV(to: directory)
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("任务.csv").path))
        #expect(env.model.toast?.contains("8 个文件") == true)
    }

    @Test("切换页面和日期时各自状态独立")
    func navigation() throws {
        let env = try AppFlowEnvironment()
        defer { env.cleanup() }
        let other = env.model.today.adding(days: -1, calendar: env.model.calendar)
        env.model.goToDate(other, section: .today)
        #expect(env.model.section == .today)
        #expect(env.model.planDate == other)
        env.model.goToDate(other, section: .diet)
        #expect(env.model.dietDate == other)
        env.model.goToDate(env.model.today, section: .workout)
        #expect(env.model.workoutDate == env.model.today)
        env.model.setDataTab(.preferences)
        #expect(env.model.dataTab == .preferences)
    }
}
