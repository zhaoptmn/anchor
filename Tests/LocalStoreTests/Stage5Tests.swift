import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage5Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-stage5-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let monday = LocalDate(validating: "2026-12-14")
private let saturday = LocalDate(validating: "2026-12-19")
private let sunday = LocalDate(validating: "2026-12-20")

@Suite("阶段五：时间预算")
struct Stage5BudgetTests {
    @Test("工作日与周末使用不同预算，未设置时保持未设置")
    func weekdayWeekendBudgets() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        #expect(try env.store.entertainmentBudgets() == EntertainmentBudgets())
        #expect(try env.store.entertainmentDay(on: monday).state == .unset)

        try env.store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 120)
        #expect(try env.store.entertainmentDay(on: monday).budgetMinutes == 60)
        #expect(try env.store.entertainmentDay(on: saturday).budgetMinutes == 120)
        #expect(try env.store.entertainmentDay(on: sunday).budgetMinutes == 120)
        #expect(try env.store.entertainmentDay(on: monday).state == .remaining(60))
    }

    @Test("预算可改为零，也可清空回未设置")
    func zeroAndClear() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        try env.store.setEntertainmentBudgets(weekdayMinutes: 0, weekendMinutes: 0)
        #expect(try env.store.entertainmentDay(on: monday).state == .exactlyUsedUp)
        try env.store.setEntertainmentBudgets(weekdayMinutes: nil, weekendMinutes: nil)
        #expect(try env.store.entertainmentBudgets() == EntertainmentBudgets())
        #expect(try env.store.entertainmentDay(on: monday).state == .unset)
    }

    @Test("负数预算被拒绝")
    func invalidBudget() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        #expect(throws: StoreError.self) {
            try env.store.setEntertainmentBudgets(weekdayMinutes: -1, weekendMinutes: 60)
        }
        #expect(throws: StoreError.self) {
            try env.store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: -5)
        }
        #expect(try env.store.entertainmentBudgets() == EntertainmentBudgets())
    }
}

@Suite("阶段五：补记与超时")
struct Stage5ManualTests {
    @Test("补记时长累加，超过预算后状态变为超出")
    func manualEntries() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        try env.store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 120)
        let entry = try env.store.addEntertainmentManualEntry(date: monday, minutes: 25, note: "视频")
        #expect(try env.store.entertainmentDay(on: monday).usedMinutes == 25)
        #expect(try env.store.entertainmentDay(on: monday).state == .remaining(35))

        try env.store.updateEntertainmentManualEntry(id: entry.id, minutes: 70, note: "视频 + 游戏")
        let day = try env.store.entertainmentDay(on: monday)
        #expect(day.usedMinutes == 70)
        #expect(day.state == .over(10))
        #expect(day.state.isOver)
        #expect(try env.store.entertainmentManualEntries(on: monday).first?.note == "视频 + 游戏")
    }

    @Test("补记可删除，非法时长被拒绝")
    func manualValidation() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        #expect(throws: StoreError.self) {
            _ = try env.store.addEntertainmentManualEntry(date: monday, minutes: 0)
        }
        let entry = try env.store.addEntertainmentManualEntry(date: monday, minutes: 10)
        try env.store.deleteEntertainmentManualEntry(id: entry.id)
        #expect(try env.store.entertainmentManualEntries(on: monday).isEmpty)
        #expect(try env.store.entertainmentDay(on: monday).usedMinutes == 0)
    }

    @Test("补记按补记日期统计，不串到别的天")
    func manualPerDay() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        _ = try env.store.addEntertainmentManualEntry(date: monday, minutes: 20)
        _ = try env.store.addEntertainmentManualEntry(date: sunday, minutes: 45)
        #expect(try env.store.entertainmentDay(on: monday).usedMinutes == 20)
        #expect(try env.store.entertainmentDay(on: sunday).usedMinutes == 45)
        #expect(try env.store.allEntertainmentManualEntries().count == 2)
    }
}

@Suite("阶段五：计时联动")
struct Stage5TimerTests {
    @Test("正在运行的娱乐计时实时计入已用分钟")
    func activeTimerCounts() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        try env.store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 120)
        let now = env.clock.now
        let timer = ActiveTimer(kind: .entertainment, mode: .countdown, plannedSeconds: 3600,
                                taskID: nil, taskTitle: "娱乐", startedAt: now.addingTimeInterval(-600),
                                segmentStart: now.addingTimeInterval(-600), lastHeartbeat: now)
        let day = try env.store.entertainmentDay(on: monday, activeTimer: timer, now: now)
        #expect(day.usedMinutes == 10)
        #expect(day.state == .remaining(50))
        #expect(try env.store.entertainmentSeconds(on: monday, activeTimer: timer, now: now) == 600)
    }

    @Test("已保存的娱乐会话与补记一起汇总，并能写进当天总结")
    func sessionsAndSummary() throws {
        let env = try Stage5Environment()
        defer { env.cleanup() }
        let start = env.clock.now.addingTimeInterval(-1800)
        let end = env.clock.now
        let segment = TimeSegment(start: start, end: end, seconds: 1800, localDate: monday)
        _ = try env.store.saveSession(FocusSession(taskID: nil, taskTitle: "游戏", kind: .entertainment,
                                                   mode: .stopwatch, startedAt: start, endedAt: end,
                                                   segments: [segment], createdAt: end))
        _ = try env.store.addEntertainmentManualEntry(date: monday, minutes: 5)
        #expect(try env.store.entertainmentDay(on: monday).usedMinutes == 35)
        let summary = try env.store.daySummary(on: monday)
        #expect(summary.entertainmentMinutes == 35)
    }
}
