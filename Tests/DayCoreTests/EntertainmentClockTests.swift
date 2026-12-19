import Foundation
import Testing
@testable import DayCore

@Suite("娱乐计时读数")
struct EntertainmentClockTests {
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
    private let date = LocalDate(validating: "2026-12-14")

    private func session(minutes: Int) -> FocusSession {
        let start = calendar.date(from: date, minute: 9 * 60)
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        return FocusSession(taskID: nil, taskTitle: "游戏娱乐", kind: .entertainment,
                            mode: .stopwatch, startedAt: start, endedAt: end,
                            segments: SegmentSplitter.split(start: start, end: end, calendar: calendar),
                            createdAt: start)
    }

    @Test("剩余预算时不回绕小时，65 分钟显示 65:00")
    func remainingAndClockFormat() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 60, sessions: [],
                                             manual: [], activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.titleText == "今日剩余")
        #expect(clock.mainText == "60:00")
        #expect(clock.progressFraction == 0)
        #expect(clock.progressText == "已用 0%")
        #expect(EntertainmentClock.clockText(65 * 60) == "65:00")
    }

    @Test("已用 25 分钟显示剩余 35 分钟")
    func usedMinutes() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 60,
                                             sessions: [session(minutes: 25)], manual: [],
                                             activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.titleText == "今日剩余")
        #expect(clock.mainText == "35:00")
        #expect(clock.usedText == "25:00")
        #expect(clock.progressText == "已用 41%")
        #expect(clock.isOver == false)
    }

    @Test("超出预算显示琥珀色用的超出时长")
    func overtime() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 60,
                                             sessions: [session(minutes: 65)], manual: [],
                                             activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.titleText == "已超出预算")
        #expect(clock.mainText == "05:00")
        #expect(clock.isOver)
        #expect(clock.progressText == "已超出 05:00")
        #expect(clock.progressFraction == 1)
    }

    @Test("刚好用完显示 00:00，不显示超时")
    func exactlyUsedUp() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 60,
                                             sessions: [session(minutes: 60)], manual: [],
                                             activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.titleText == "今日已用完")
        #expect(clock.mainText == "00:00")
        #expect(clock.isOver == false)
        #expect(clock.progressFraction == 1)
    }

    @Test("零预算是有效预算：未使用也显示已用完且下部沙满")
    func zeroBudget() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 0, sessions: [],
                                             manual: [], activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.titleText == "今日已用完")
        #expect(clock.mainText == "00:00")
        #expect(clock.progressText == "今日预算为 0 分钟")
        #expect(clock.progressFraction == 1)
        #expect(clock.lowerSandFraction == 1)
        #expect(clock.upperSandFraction == 0)
    }

    @Test("未设置预算仍显示已用时间，并引导设置预算")
    func unsetBudget() {
        let clock = EntertainmentClock.make(date: date, budgetMinutes: nil,
                                             sessions: [session(minutes: 12)], manual: [],
                                             activeTimer: nil,
                                             at: calendar.date(from: date, minute: 10 * 60),
                                             calendar: calendar)
        #expect(clock.isUnset)
        #expect(clock.titleText == "尚未设置预算")
        #expect(clock.mainText == "设置时间预算")
        #expect(clock.isLink)
        #expect(clock.usedText == "12:00")
        #expect(clock.progressText == "未设置时间预算")
        #expect(clock.progressFraction == 0)
    }

    @Test("正在运行的娱乐计时计入今日已用")
    func runningTimerCounts() {
        let start = calendar.date(from: date, minute: 9 * 60)
        let now = start.addingTimeInterval(10 * 60)
        let timer = ActiveTimer(id: "e", kind: .entertainment, mode: .stopwatch,
                                plannedSeconds: nil, taskID: nil, taskTitle: "游戏娱乐",
                                startedAt: start, phase: .running,
                                closedSegments: [], segmentStart: start,
                                lastHeartbeat: now, targetReached: false, needsReconciliation: false)
        let clock = EntertainmentClock.make(date: date, budgetMinutes: 60,
                                             sessions: [], manual: [],
                                             activeTimer: timer, at: now, calendar: calendar)
        #expect(clock.usedSeconds == 600)
        #expect(clock.mainText == "50:00")
        #expect(clock.activeElapsedSeconds == 600)
        #expect(clock.titleText == "今日剩余")
    }
}
