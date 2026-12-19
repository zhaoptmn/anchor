import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct PomodoroEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-pomodoro-\(UUID().uuidString)", isDirectory: true)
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

@Suite("番茄钟功能与入口")
@MainActor
struct PomodoroTests {
    @Test("无任务也能从番茄钟入口开始 25 分钟专注")
    func startsWithoutTask() throws {
        let env = try PomodoroEnvironment()
        defer { env.cleanup() }

        #expect(env.model.showingPomodoro == false)
        env.model.showingPomodoro = true
        env.model.startPomodoro()

        let timer = try #require(env.model.activeTimer)
        #expect(timer.mode == .pomodoro)
        #expect(timer.taskID == nil)
        #expect(timer.taskTitle == "番茄钟")
        #expect(timer.plannedSeconds == 25 * 60)
        #expect(try env.store.loadActiveTimer()?.mode == .pomodoro)
    }

    @Test("番茄钟可以关联任务并支持自定义时长")
    func startsWithTaskAndMinutes() throws {
        let env = try PomodoroEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "复习线代", date: env.model.today, startMinute: 540)
        let task = try #require(env.model.planTasks.first)

        env.model.startFocus(task: task, mode: .pomodoro, minutes: 15)

        let timer = try #require(env.model.activeTimer)
        #expect(timer.taskID == task.id)
        #expect(timer.taskTitle == "复习线代")
        #expect(timer.plannedSeconds == 15 * 60)
        #expect(env.model.preferences.lastFocusMode == .pomodoro)
    }

    @Test("番茄钟支持自定义二十分钟以上时长")
    func customMinutes() throws {
        let env = try PomodoroEnvironment()
        defer { env.cleanup() }

        env.model.startPomodoro(minutes: 50)

        let timer = try #require(env.model.activeTimer)
        #expect(timer.mode == .pomodoro)
        #expect(timer.plannedSeconds == 50 * 60)
        #expect(timer.taskTitle == "番茄钟")
        #expect(env.model.preferences.lastFocusMode == .pomodoro)
    }

    @Test("正向计时不设目标时长，按已过时间累计")
    func stopwatch() throws {
        let env = try PomodoroEnvironment()
        defer { env.cleanup() }
        try env.model.addTask(title: "自由写作", date: env.model.today)
        let task = try #require(env.model.planTasks.first)

        env.model.startStopwatch(task: task)

        let timer = try #require(env.model.activeTimer)
        #expect(timer.mode == .stopwatch)
        #expect(timer.plannedSeconds == nil)
        #expect(timer.taskID == task.id)
        #expect(env.model.preferences.lastFocusMode == .stopwatch)
        env.clock.advance(minutes: 7)
        #expect(timer.elapsedSeconds(at: env.clock.now) == 7 * 60)
    }

    @Test("已有计时时番茄钟入口不会覆盖当前计时")
    func refusesWhenBusy() throws {
        let env = try PomodoroEnvironment()
        defer { env.cleanup() }
        env.model.startPomodoro()
        let first = try #require(env.model.activeTimer)

        env.model.startPomodoro()

        #expect(env.model.activeTimer?.id == first.id)
        #expect(env.model.toast == "已有正在进行的计时，请先处理")
    }
}
