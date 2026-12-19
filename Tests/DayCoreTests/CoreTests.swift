import Foundation
import Testing
@testable import DayCore

@Suite("基础日期与日历")
struct CoreCalendarTests {
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)

    @Test("日期字符串往返与非法日期校验")
    func dateParsing() throws {
        let date = LocalDate(validating: "2024-02-29")
        #expect(date.year == 2024)
        #expect(date.month == 2)
        #expect(date.day == 29)
        #expect(date.isoString == "2024-02-29")
        #expect(date.chineseShort == "2月29日")
        #expect(LocalDate.parse("2023-02-29") == nil)
        #expect(LocalDate.parse("2024-13-01") == nil)
        #expect(LocalDate.parse("2024-01") == nil)
        #expect(LocalDate(year: 2024, month: 4, day: 31) == nil)
    }

    @Test("跨月与跨年加减")
    func dateArithmetic() throws {
        let date = LocalDate(validating: "2026-12-31")
        #expect(date.adding(days: 1, calendar: calendar).isoString == "2027-01-01")
        #expect(date.adding(days: -31, calendar: calendar).isoString == "2026-11-30")
        let leap = LocalDate(validating: "2028-01-31")
        #expect(leap.adding(days: 29, calendar: calendar).isoString == "2028-02-29")
    }

    @Test("每周从周一开始，周末索引正确")
    func weekStartsMonday() throws {
        // 2026-12-14 is a Monday.
        let monday = LocalDate(validating: "2026-12-14")
        #expect(monday.weekdayIndex(calendar: calendar) == 0)
        #expect(calendar.weekdayName(monday) == "星期一")
        let dates = calendar.weekDates(containing: monday)
        #expect(dates.count == 7)
        #expect(dates.first == monday)
        #expect(dates.last?.isoString == "2026-12-20")
        #expect(calendar.weekDates(containing: LocalDate(validating: "2026-12-17")).first == monday)
        #expect(calendar.weekdayShortNames == ["一", "二", "三", "四", "五", "六", "日"])
    }

    @Test("某月日期范围与月初月末")
    func monthRange() throws {
        let date = LocalDate(validating: "2024-02-15")
        let dates = calendar.monthDates(containing: date)
        #expect(dates.count == 29)
        #expect(calendar.startOfMonth(containing: date).isoString == "2024-02-01")
        #expect(calendar.endOfMonth(containing: date).isoString == "2024-02-29")
        #expect(calendar.dates(from: LocalDate(validating: "2024-02-28"),
                              to: LocalDate(validating: "2024-03-02")).count == 4)
    }

    @Test("本地日与 UTC 时间戳转换")
    func localDayConversion() throws {
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 23, minute: 55,
                              timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        #expect(calendar.localDate(for: clock.now).isoString == "2026-12-14")
        clock.advance(minutes: 10)
        #expect(calendar.localDate(for: clock.now).isoString == "2026-12-15")
    }
}

@Suite("任务与重复规则")
struct TaskModelTests {
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)

    @Test("标题去空白并拒绝空标题")
    func titleValidation() {
        #expect(TaskValidator.normalizedTitle("  写周报  ") == "写周报")
        #expect(throws: TaskValidationError.emptyTitle) {
            try TaskValidator.validate(TaskDraft(title: "   ", date: LocalDate(validating: "2026-12-14")))
        }
    }

    @Test("时间校验覆盖边界")
    func timeValidation() {
        #expect(throws: TaskValidationError.invalidTimeRange) {
            try TaskValidator.validateTimes(start: 600, end: 600)
        }
        #expect(throws: TaskValidationError.invalidTimeRange) {
            try TaskValidator.validateTimes(start: 600, end: 500)
        }
        #expect(throws: TaskValidationError.invalidMinute) {
            try TaskValidator.validateTimes(start: -1, end: 500)
        }
        #expect(throws: TaskValidationError.invalidMinute) {
            try TaskValidator.validateTimes(start: 600, end: 1440)
        }
        #expect(throws: Never.self) {
            try TaskValidator.validateTimes(start: nil, end: nil)
            try TaskValidator.validateTimes(start: 0, end: 1439)
        }
    }

    @Test("每天重复包含起止日期")
    func dailyRecurrence() throws {
        let start = LocalDate(validating: "2026-12-14")
        let end = LocalDate(validating: "2026-12-16")
        let rule = RecurrenceRule(frequency: .daily, startDate: start, endDate: end)
        #expect(rule.occurs(on: start, calendar: calendar))
        #expect(rule.occurs(on: LocalDate(validating: "2026-12-15"), calendar: calendar))
        #expect(rule.occurs(on: end, calendar: calendar))
        #expect(!rule.occurs(on: LocalDate(validating: "2026-12-17"), calendar: calendar))
        #expect(!rule.occurs(on: LocalDate(validating: "2026-12-13"), calendar: calendar))
    }

    @Test("每周重复只在指定星期发生")
    func weeklyRecurrence() throws {
        let start = LocalDate(validating: "2026-12-14") // Monday
        let rule = RecurrenceRule(frequency: .weekly, weekdays: [0, 4], startDate: start)
        #expect(rule.occurs(on: start, calendar: calendar))
        #expect(!rule.occurs(on: LocalDate(validating: "2026-12-15"), calendar: calendar))
        #expect(rule.occurs(on: LocalDate(validating: "2026-12-18"), calendar: calendar))
        #expect(rule.dates(from: start, to: LocalDate(validating: "2026-12-27"), calendar: calendar).count == 4)
        #expect(rule.summary(calendar: calendar) == "每周一、五")
    }

    @Test("每周重复必须选星期")
    func weeklyRequiresWeekdays() {
        let start = LocalDate(validating: "2026-12-14")
        let rule = RecurrenceRule(frequency: .weekly, weekdays: [], startDate: start)
        #expect(throws: TaskValidationError.emptyWeekdays) {
            try TaskValidator.validate(TaskDraft(title: "x", date: start, recurrence: rule))
        }
    }
}

@Suite("首页卡片优先级")
struct HomeSelectorTests {
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var today: LocalDate { LocalDate(validating: "2026-12-14") }

    private func task(_ title: String, start: Int? = nil, completed: Bool = false,
                      deferredAt: Date? = nil, created: Date? = nil) -> TaskItem {
        TaskItem(title: title, date: today, startMinute: start, endMinute: start.map { $0 + 30 },
                 completedAt: completed ? now : nil,
                 createdAt: created ?? now, updatedAt: now, deferredAt: deferredAt)
    }

    @Test("活动计时优先级最高")
    func activeTimerWins() {
        let timer = TimerFactory.start(taskID: nil, taskTitle: "自由专注", mode: .countdown,
                                       plannedSeconds: 1500, now: now)
        let card = HomeSelector.select(today: today, tasks: [task("已安排", start: 540)], activeTimer: timer, totals: FocusTotals())
        #expect(card.kind == .activeTimer)
    }

    @Test("最近稍后继续优先于普通任务")
    func deferredWins() {
        let older = task("稍后1", deferredAt: now.addingTimeInterval(-600))
        let newer = task("稍后2", deferredAt: now.addingTimeInterval(-60))
        let card = HomeSelector.select(today: today, tasks: [older, task("普通", start: 500), newer], activeTimer: nil, totals: FocusTotals())
        #expect(card.kind == .deferred)
        #expect(card.task?.title == "稍后2")
    }

    @Test("选最早未完成的有时段任务，之后才是未排时间任务")
    func scheduledWins() {
        let later = task("晚", start: 900)
        let early = task("早", start: 540)
        let card = HomeSelector.select(today: today, tasks: [later, task("未排"), early], activeTimer: nil, totals: FocusTotals())
        #expect(card.kind == .scheduled)
        #expect(card.task?.title == "早")
        #expect(card.task?.startMinute == 540)

        let unscheduled = HomeSelector.select(today: today, tasks: [task("未排")], activeTimer: nil, totals: FocusTotals())
        #expect(unscheduled.kind == .unscheduledOnly)
        #expect(unscheduled.task?.title == "未排")
    }

    @Test("无任务与全部完成区分")
    func emptyAndComplete() {
        #expect(HomeSelector.select(today: today, tasks: [], activeTimer: nil, totals: FocusTotals()).kind == .noTasks)
        let allDone = HomeSelector.select(today: today,
                                          tasks: [task("完成1", start: 540, completed: true),
                                                  task("完成2", completed: true)],
                                          activeTimer: nil, totals: FocusTotals())
        #expect(allDone.kind == .allComplete)
    }

    @Test("已完成任务不参与选择，过去日期忽略")
    func ignoresCompletedAndOtherDays() {
        var other = task("明天")
        other.date = today.adding(days: 1, calendar: calendar)
        let card = HomeSelector.select(today: today,
                                       tasks: [task("完成", start: 500, completed: true), other],
                                       activeTimer: nil, totals: FocusTotals())
        #expect(card.kind == .allComplete)
        let empty = HomeSelector.select(today: today, tasks: [other], activeTimer: nil, totals: FocusTotals())
        #expect(empty.kind == .noTasks)
    }
}

@Suite("计时核心")
struct TimerCoreTests {
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
    private let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9, minute: 0)

    @Test("正计时只累计有效片段，暂停不累计")
    func stopwatchExcludesPause() {
        var timer = TimerFactory.start(taskID: "t1", taskTitle: "写作", mode: .stopwatch, plannedSeconds: nil,
                                       now: clock.now)
        clock.advance(minutes: 10)
        timer.pause(at: clock.now, calendar: calendar)
        #expect(timer.elapsedSeconds(at: clock.now) == 600)
        clock.advance(minutes: 30)
        #expect(timer.elapsedSeconds(at: clock.now) == 600)
        timer.resume(at: clock.now)
        clock.advance(minutes: 5)
        #expect(timer.elapsedSeconds(at: clock.now) == 900)
    }

    @Test("倒计时封顶且到点进入确认，不自动完成")
    func countdownCapsAndConfirms() {
        var timer = TimerFactory.start(taskID: "t1", taskTitle: "阅读", mode: .countdown,
                                       plannedSeconds: 1500, now: clock.now)
        clock.advance(minutes: 10)
        #expect(timer.remainingSeconds(at: clock.now) == 900)
        clock.advance(minutes: 20)
        let reached = timer.heartbeat(at: clock.now, calendar: calendar)
        #expect(reached)
        #expect(timer.phase == .confirming)
        #expect(timer.targetReached)
        #expect(timer.elapsedSeconds(at: clock.now) == 1500)
        #expect(timer.makeSession(endedAt: clock.now, calendar: calendar).totalSeconds == 1500)
    }

    @Test("确认页返回计时不写结束记录且回到暂停")
    func returnToTimer() {
        var timer = TimerFactory.start(taskID: nil, taskTitle: "自由", mode: .stopwatch,
                                       plannedSeconds: nil, now: clock.now)
        clock.advance(minutes: 25)
        timer.beginConfirmation(at: clock.now, calendar: calendar)
        #expect(timer.phase == .confirming)
        clock.advance(minutes: 5)
        #expect(timer.elapsedSeconds(at: clock.now) == 1500)
        timer.returnToPaused(at: clock.now)
        #expect(timer.phase == .paused)
        #expect(timer.elapsedSeconds(at: clock.now) == 1500)
    }

    @Test("番茄到点后不再增长")
    func pomodoroStops() {
        var timer = TimerFactory.start(taskID: nil, taskTitle: "番茄", mode: .pomodoro,
                                       plannedSeconds: 1500, now: clock.now)
        clock.advance(minutes: 40)
        _ = timer.heartbeat(at: clock.now, calendar: calendar)
        #expect(timer.elapsedSeconds(at: clock.now) == 1500)
        clock.advance(minutes: 20)
        #expect(timer.elapsedSeconds(at: clock.now) == 1500)
        #expect(timer.makeSession(endedAt: clock.now, calendar: calendar).totalSeconds == 1500)
    }

    @Test("跨午夜按本地日期切分，任务日期不变")
    func midnightSplit() throws {
        let night = TestClock(year: 2026, month: 12, day: 14, hour: 23, minute: 55)
        var timer = TimerFactory.start(taskID: "t1", taskTitle: "夜间写作", mode: .stopwatch,
                                       plannedSeconds: nil, now: night.now)
        night.advance(minutes: 10)
        timer.pause(at: night.now, calendar: calendar)
        let session = timer.makeSession(endedAt: night.now, calendar: calendar)
        #expect(session.totalSeconds == 600)
        #expect(session.seconds(on: LocalDate(validating: "2026-12-14")) == 300)
        #expect(session.seconds(on: LocalDate(validating: "2026-12-15")) == 300)
        #expect(session.segments.count == 2)
    }

    @Test("上次未正常退出只计心跳前时间")
    func recoverInterrupted() {
        var timer = TimerFactory.start(taskID: nil, taskTitle: "写作", mode: .stopwatch,
                                       plannedSeconds: nil, now: clock.now)
        clock.advance(minutes: 10)
        _ = timer.heartbeat(at: clock.now, calendar: calendar)
        clock.advance(minutes: 60)
        timer.recoverInterrupted(at: clock.now, calendar: calendar)
        #expect(timer.phase == .paused)
        #expect(timer.needsReconciliation)
        #expect(timer.elapsedSeconds(at: clock.now) == 600)
    }
}
