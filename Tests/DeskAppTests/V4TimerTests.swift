import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct V4TimerEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-v4-timer-\(UUID().uuidString)", isDirectory: true)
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

@Suite("V4：番茄钟与游戏计时互斥")
@MainActor
struct V4TimerConflictTests {
    @Test("专注运行时启动娱乐会弹窗且不覆盖原计时")
    func focusBlocksEntertainment() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()
        let original = try #require(env.model.activeTimer)

        env.model.startEntertainmentTimer()

        #expect(env.model.activeTimer?.id == original.id)
        #expect(env.model.activeTimer?.kind == .focus)
        #expect(env.model.timerConflictMessage?.contains("请先暂停") == true)
        #expect(env.model.activeTimer != nil)
    }

    @Test("娱乐运行时启动番茄会弹窗且不覆盖原计时")
    func entertainmentBlocksFocus() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startEntertainmentTimer()
        let original = try #require(env.model.activeTimer)

        env.model.startPomodoro(minutes: 25)

        #expect(env.model.activeTimer?.id == original.id)
        #expect(env.model.activeTimer?.kind == .entertainment)
        #expect(env.model.timerConflictMessage?.contains("请先暂停") == true)
    }

    @Test("暂停中的另一类计时同样会触发冲突弹窗")
    func pausedOtherTimerAlsoConflicts() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()
        env.model.pauseTimer()
        #expect(env.model.activeTimer?.phase == .paused)

        env.model.startEntertainmentTimer()

        #expect(env.model.activeTimer?.kind == .focus)
        #expect(env.model.timerConflictMessage != nil)
    }
}

@Suite("V4：番茄暂停累计与提醒")
@MainActor
struct V4PomodoroPauseTests {
    @Test("一次番茄内暂停时长累计，暂停不计入专注")
    func accumulatesPausedTime() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()
        env.clock.advance(seconds: 10)
        env.model.now = env.clock.now

        env.model.pauseTimer()
        #expect(env.model.activeTimer?.phase == .paused)
        #expect(env.model.activeTimer?.pauseCount == 1)
        env.clock.advance(seconds: 5)
        env.model.now = env.clock.now
        #expect(env.model.activeTimer?.totalPausedSeconds(at: env.model.now) == 5)
        #expect(env.model.activeTimer?.elapsedSeconds(at: env.model.now) == 10)

        env.model.resumeTimer()
        #expect(env.model.activeTimer?.phase == .running)
        #expect(env.model.activeTimer?.completedPauseSeconds == 5)
        env.clock.advance(seconds: 7)
        env.model.now = env.clock.now
        #expect(env.model.activeTimer?.elapsedSeconds(at: env.model.now) == 17)
    }

    @Test("第四次暂停弹出集中注意力提醒，前三次不提醒")
    func fourthPauseReminder() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()

        for count in 1...4 {
            env.model.pauseTimer()
            #expect(env.model.activeTimer?.pauseCount == count)
            if count <= 3 {
                #expect(env.model.focusReminder == nil)
                env.model.resumeTimer()
            }
        }
        #expect(env.model.focusReminder?.contains("4 次") == true)
        #expect(env.model.focusReminder?.contains("集中注意力") == true)
    }

    @Test("新的番茄计时不会继承上一次的暂停次数")
    func newTimerResetsPauseCount() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()
        for _ in 1...4 {
            env.model.pauseTimer()
            env.model.resumeTimer()
        }
        env.model.requestStopTimer()
        env.model.saveTimer(completeTask: false)
        #expect(env.model.activeTimer == nil)

        env.model.startPomodoro()
        #expect(env.model.activeTimer?.pauseCount == 0)
        #expect(env.model.activeTimer?.completedPauseSeconds == 0)
    }
}
@Suite("V4：娱乐计时数据刷新")
@MainActor
struct V4EntertainmentReloadTests {
    @Test("重新载入后已保存的娱乐计时也进入沙漏与今日已用")
    func reloadLoadsEntertainmentSessions() throws {
        let env = try V4TimerEnvironment()
        defer { env.cleanup() }
        let end = env.clock.now
        let start = end.addingTimeInterval(-20 * 60)
        let session = FocusSession(taskID: nil, taskTitle: "游戏娱乐", kind: .entertainment,
                                   mode: .stopwatch, plannedSeconds: nil,
                                   startedAt: start, endedAt: end,
                                   segments: SegmentSplitter.split(start: start, end: end,
                                                                   calendar: env.model.calendar),
                                   createdAt: start)
        try env.store.saveSession(session)

        env.model.reloadAll()

        #expect(env.model.entertainmentSessions.count == 1)
        #expect(env.model.entertainmentClock(at: end).usedSeconds == 1200)
        #expect(env.model.entertainmentDay.usedMinutes == 20)
    }
}
