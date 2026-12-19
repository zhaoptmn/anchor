import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct TestEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init(clock: TestClock? = nil) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-tests-\(UUID().uuidString)", isDirectory: true)
        let testClock = clock ?? TestClock(year: 2026, month: 12, day: 14, hour: 9)
        self.clock = testClock
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        store = try LocalStore(rootDirectory: root, clock: testClock, calendar: calendar)
    }

    func reopen() throws -> LocalStore {
        try LocalStore(rootDirectory: root, clock: clock,
                       calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite("阶段一：任务保存与首页清单")
struct Stage1TaskTests {
    @Test("新建任务只要求标题，默认归属当天")
    func createTaskPersists() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        let task = try env.store.createTask(TaskDraft(title: "  写周报  ", date: today))
        #expect(task.title == "写周报")
        #expect(task.date == today)
        #expect(!task.isCompleted)
        #expect(try env.store.tasks(on: today).count == 1)

        // Reopening the same file keeps the task.
        let reopened = try env.reopen()
        #expect(try reopened.tasks(on: today).first?.title == "写周报")
    }

    @Test("空标题被拒绝且不落库")
    func emptyTitleRejected() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        do {
            _ = try env.store.createTask(TaskDraft(title: "   ", date: today))
            Issue.record("空标题不应被保存")
        } catch let error as TaskValidationError {
            #expect(error == .emptyTitle)
        }
        #expect(try env.store.tasks(on: today).isEmpty)
    }

    @Test("同优先级任务按添加时间排序，新任务追加到末尾")
    func ordering() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        _ = try env.store.createTask(TaskDraft(title: "未排", date: today))
        _ = try env.store.createTask(TaskDraft(title: "下午", date: today, startMinute: 900, endMinute: 960))
        _ = try env.store.createTask(TaskDraft(title: "上午", date: today, startMinute: 540, endMinute: 600))
        let titles = try env.store.tasks(on: today).map(\.title)
        #expect(titles == ["未排", "下午", "上午"])
    }

    @Test("完成任务写入完成时间，撤销后恢复")
    func completion() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        let task = try env.store.createTask(TaskDraft(title: "健身", date: today))
        let done = try env.store.setTaskCompletion(id: task.id, completed: true)
        #expect(done.isCompleted)
        #expect(done.completedAt != nil)
        let undone = try env.store.setTaskCompletion(id: task.id, completed: false)
        #expect(!undone.isCompleted)
        #expect(undone.completedAt == nil)
    }

    @Test("子任务随任务保存并可勾选")
    func subtasks() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        let task = try env.store.createTask(TaskDraft(title: "复习", date: today,
                                                      subtaskTitles: ["第一章", "第二章"]))
        #expect(task.subtasks.count == 2)
        let stored = try #require(try env.store.task(id: task.id))
        #expect(stored.completedSubtasks == 0)
        try env.store.setSubtaskDone(id: stored.subtasks[0].id, isDone: true)
        let updated = try #require(try env.store.task(id: task.id))
        #expect(updated.completedSubtasks == 1)
    }

    @Test("稍后继续标记最新时间供首页使用")
    func deferMarksTask() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        let task = try env.store.createTask(TaskDraft(title: "整理笔记", date: today))
        env.clock.advance(minutes: 5)
        let deferred = try env.store.deferTask(id: task.id)
        #expect(deferred.deferredAt != nil)
        let card = HomeSelector.select(today: today, tasks: try env.store.tasks(on: today),
                                       activeTimer: nil, totals: FocusTotals())
        #expect(card.kind == .deferred)
        #expect(card.task?.id == task.id)
    }
}

@Suite("阶段一：计时与备忘持久化")
struct Stage1TimerTests {
    @Test("计时器单例持久化，重开后仍可恢复")
    func activeTimerPersistence() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let timer = TimerFactory.start(taskID: nil, taskTitle: "自由专注", mode: .countdown,
                                       plannedSeconds: 1500, now: env.clock.now)
        try env.store.saveActiveTimer(timer)
        let reopened = try env.reopen()
        let loaded = try #require(try reopened.loadActiveTimer())
        #expect(loaded.id == timer.id)
        #expect(loaded.mode == .countdown)
        #expect(loaded.plannedSeconds == 1500)
        // A second save replaces, never duplicates.
        var second = timer
        second.nextStep = "下一步"
        try reopened.saveActiveTimer(second)
        #expect(try reopened.loadActiveTimer()?.nextStep == "下一步")
        try reopened.clearActiveTimer()
        #expect(try reopened.loadActiveTimer() == nil)
    }

    @Test("保存计时生成有效片段，按编号去重")
    func sessionDeduplication() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let calendar = env.store.calendar
        var timer = TimerFactory.start(taskID: "t1", taskTitle: "写作", mode: .stopwatch,
                                       plannedSeconds: nil, now: env.clock.now)
        env.clock.advance(minutes: 30)
        timer.pause(at: env.clock.now, calendar: calendar)
        let session = try env.store.finishTimer(timer, endedAt: env.clock.now)
        #expect(session.totalSeconds == 1800)
        #expect(try env.store.sessions(on: LocalDate(validating: "2026-12-14")).count == 1)
        _ = try env.store.saveSession(session)
        #expect(try env.store.sessions(on: LocalDate(validating: "2026-12-14")).count == 1)
        #expect(try env.store.loadActiveTimer() == nil)
    }

    @Test("备忘回车保存，转任务只建一次，取消不建")
    func memoConversion() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let today = LocalDate(validating: "2026-12-14")
        let memo = try env.store.addMemo("  查一下 CMOS 原理  ")
        #expect(memo.body == "查一下 CMOS 原理")
        #expect(try env.store.memos().count == 1)

        // No conversion until explicitly requested.
        #expect(try env.store.tasks(on: today).isEmpty)
        let task = try env.store.convertMemoToTask(memoID: memo.id, draft: TaskDraft(title: memo.body, date: today))
        let again = try env.store.convertMemoToTask(memoID: memo.id, draft: TaskDraft(title: memo.body, date: today))
        #expect(task.id == again.id)
        #expect(try env.store.tasks(on: today).count == 1)
        #expect(try env.store.memo(id: memo.id)?.convertedTaskID == task.id)
    }

    @Test("空白备忘不保存")
    func blankMemoRejected() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        do {
            _ = try env.store.addMemo("   ")
            Issue.record("空白备忘不应保存")
        } catch {
            #expect(try env.store.memos().isEmpty)
        }
    }
}

@Suite("阶段一：重复任务生成")
struct Stage1RecurrenceTests {
    @Test("每天重复懒生成，重复查询不会重复插入")
    func dailyMaterialization() throws {
        let env = try TestEnvironment()
        defer { env.cleanup() }
        let start = LocalDate(validating: "2026-12-14")
        let rule = RecurrenceRule(frequency: .daily, startDate: start)
        let seriesTask = try env.store.createTask(TaskDraft(title: "背单词", date: start, recurrence: rule))
        #expect(seriesTask.seriesID != nil)
        #expect(try env.store.tasks(on: start.adding(days: 1, calendar: env.store.calendar)).count == 1)
        #expect(try env.store.tasks(on: start.adding(days: 1, calendar: env.store.calendar)).count == 1)
        #expect(try env.store.tasks(on: start).count == 1)
        #expect(try env.store.allTasks().count == 2)
    }
}
