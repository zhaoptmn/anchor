import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct TaskTimeEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-task-time-\(UUID().uuidString)", isDirectory: true)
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

@Suite("任务时间轮盘与保存")
@MainActor
struct TaskTimeTests {
    @Test("轮盘选中的时间保存后重新打开与时间轴都保留")
    func timeSurvivesSaveAndReopen() throws {
        let env = try TaskTimeEnvironment()
        defer { env.cleanup() }

        env.model.beginAddTask(on: env.model.today, startMinute: 9 * 60)
        env.model.editorDraft.title = "精确到分钟的任务"
        env.model.editorDraft.startMinute = 9 * 60 + 7
        env.model.editorDraft.endMinute = 10 * 60 + 3
        #expect(env.model.saveTaskEditor())

        let savedID = try #require(env.model.selectedTaskID)
        let saved = try #require(try env.store.task(id: savedID))
        #expect(saved.startMinute == 547)
        #expect(saved.endMinute == 603)

        env.model.beginEditTask(saved)
        #expect(env.model.editorDraft.startMinute == 547)
        #expect(env.model.editorDraft.endMinute == 603)
        env.model.showingTaskEditor = false

        env.model.setPlanMode(.timeline)
        env.model.loadPlan()
        #expect(env.model.planTasks.contains { $0.startMinute == 547 && $0.endMinute == 603 })
    }

    @Test("选择开始时间时自动给出 45 分钟结束时间")
    func defaultEndAfterStart() {
        #expect(TaskTimeEditing.normalizedEnd(after: 570, currentEnd: nil) == 615)
        #expect(TaskTimeEditing.normalizedEnd(after: 570, currentEnd: 540) == 615)
        #expect(TaskTimeEditing.normalizedEnd(after: 570, currentEnd: 660) == 660)
        #expect(TaskTimeEditing.normalizedEnd(after: 23 * 60 + 30, currentEnd: nil) == 24 * 60 - 1)
    }

    @Test("结束时间早于开始时间时拒绝保存并保留编辑框")
    func rejectsInvalidRange() throws {
        let env = try TaskTimeEnvironment()
        defer { env.cleanup() }
        env.model.beginAddTask(on: env.model.today)
        env.model.editorDraft.title = "错误时间"
        env.model.editorDraft.startMinute = 600
        env.model.editorDraft.endMinute = 540

        #expect(env.model.saveTaskEditor() == false)
        #expect(env.model.showingTaskEditor)
        #expect(env.model.errorMessage == "结束时间必须晚于开始时间")
        #expect(try env.store.tasks(on: env.model.today).isEmpty)
    }
}
