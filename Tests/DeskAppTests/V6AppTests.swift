import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct V6AppEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-v6-app-\(UUID().uuidString)", isDirectory: true)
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

@Suite("V6：任务子任务编辑、时间循环与锻炼默认组")
@MainActor
struct V6AppTests {
    @Test("子任务改名保留原 id 与完成状态，追加的新子任务不破坏旧状态")
    func subtaskTextSurvivesSave() throws {
        let env = try V6AppEnvironment()
        defer { env.cleanup() }

        env.model.beginAddTask(on: env.model.today)
        env.model.editorDraft.title = "整理书桌"
        env.model.editorDraft.subtaskTitles = ["擦桌子", "收纳"]
        #expect(env.model.saveTaskEditor())

        let taskID = try #require(env.model.selectedTaskID)
        let original = try #require(try env.store.task(id: taskID))
        let firstSubtask = try #require(original.subtasks.first { $0.title == "擦桌子" })
        try env.store.setSubtaskDone(id: firstSubtask.id, isDone: true)

        let withDone = try #require(try env.store.task(id: taskID))
        env.model.beginEditTask(withDone)
        env.model.editorDraft.subtaskTitles[0] = "擦干净桌子"
        #expect(env.model.saveTaskEditor())

        let renamed = try #require(try env.store.task(id: taskID))
        let renamedSubtask = try #require(renamed.subtasks.first { $0.title == "擦干净桌子" })
        #expect(renamedSubtask.id == firstSubtask.id)
        #expect(renamedSubtask.isDone)

        env.model.beginEditTask(renamed)
        env.model.editorDraft.appendSubtask("买收纳盒")
        #expect(env.model.saveTaskEditor())

        let final = try #require(try env.store.task(id: taskID))
        #expect(final.subtasks.map(\.title) == ["擦干净桌子", "收纳", "买收纳盒"])
        #expect(final.subtasks.first?.isDone == true)
    }

    @Test("同一编辑会话中改名、删除和追加子任务保留各自完成状态")
    func subtaskIdentitySurvivesCombinedEdits() throws {
        let env = try V6AppEnvironment()
        defer { env.cleanup() }

        env.model.beginAddTask(on: env.model.today)
        env.model.editorDraft.title = "组合编辑"
        env.model.editorDraft.subtaskTitles = ["甲", "乙", "丙"]
        #expect(env.model.saveTaskEditor())

        let taskID = try #require(env.model.selectedTaskID)
        let original = try #require(try env.store.task(id: taskID))
        let first = try #require(original.subtasks.first { $0.title == "甲" })
        let third = try #require(original.subtasks.first { $0.title == "丙" })
        try env.store.setSubtaskDone(id: first.id, isDone: true)

        let withDone = try #require(try env.store.task(id: taskID))
        env.model.beginEditTask(withDone)
        env.model.editorDraft.subtaskTitles[0] = "甲改"
        env.model.editorDraft.removeSubtask(at: 1)
        env.model.editorDraft.appendSubtask("丁")
        #expect(env.model.saveTaskEditor())

        let final = try #require(try env.store.task(id: taskID))
        #expect(final.subtasks.map(\.title) == ["甲改", "丙", "丁"])
        let renamed = try #require(final.subtasks.first { $0.title == "甲改" })
        #expect(renamed.id == first.id)
        #expect(renamed.isDone)
        let untouched = try #require(final.subtasks.first { $0.title == "丙" })
        #expect(untouched.id == third.id)
        #expect(!untouched.isDone)
        let added = try #require(final.subtasks.first { $0.title == "丁" })
        #expect(!added.isDone)
        #expect(added.id != first.id && added.id != third.id)
    }

    @Test("删除已完成子任务后新增同数量子任务不会继承完成状态")
    func subtaskIdentityDoesNotLeakAcrossReplacement() throws {
        let env = try V6AppEnvironment()
        defer { env.cleanup() }

        env.model.beginAddTask(on: env.model.today)
        env.model.editorDraft.title = "替换子任务"
        env.model.editorDraft.subtaskTitles = ["已办", "保留"]
        #expect(env.model.saveTaskEditor())

        let taskID = try #require(env.model.selectedTaskID)
        let original = try #require(try env.store.task(id: taskID))
        let completed = try #require(original.subtasks.first { $0.title == "已办" })
        let kept = try #require(original.subtasks.first { $0.title == "保留" })
        try env.store.setSubtaskDone(id: completed.id, isDone: true)

        let withDone = try #require(try env.store.task(id: taskID))
        env.model.beginEditTask(withDone)
        env.model.editorDraft.removeSubtask(at: 0)
        env.model.editorDraft.appendSubtask("新增")
        #expect(env.model.saveTaskEditor())

        let final = try #require(try env.store.task(id: taskID))
        #expect(final.subtasks.map(\.title) == ["保留", "新增"])
        let keptAfter = try #require(final.subtasks.first { $0.title == "保留" })
        #expect(keptAfter.id == kept.id)
        #expect(!keptAfter.isDone)
        let added = try #require(final.subtasks.first { $0.title == "新增" })
        #expect(added.id != completed.id)
        #expect(!added.isDone)
        #expect(final.subtasks.allSatisfy { !$0.isDone })
    }

    @Test("时间滚轮在开启循环时 23 点后回到 0 点、0 点前回到 59")
    func timeWheelWraps() {
        #expect(WheelScroll.index(after: 1, current: 23, count: 24, wraps: true) == 0)
        #expect(WheelScroll.index(after: -1, current: 0, count: 24, wraps: true) == 23)
        #expect(WheelScroll.index(after: 1, current: 59, count: 60, wraps: true) == 0)
        #expect(WheelScroll.index(after: -1, current: 0, count: 60, wraps: true) == 59)
        // The default remains clamped so older callers keep their behavior.
        #expect(WheelScroll.index(after: 1, current: 23, count: 24) == 23)
        #expect(WheelScroll.index(after: -1, current: 0, count: 24) == 0)
    }

    @Test("从界面新增锻炼动作时自带一组，且最后一组无法删除")
    func exerciseStartsWithOneSet() throws {
        let env = try V6AppEnvironment()
        defer { env.cleanup() }

        env.model.createWorkoutPlan(name: "推力日", date: env.model.today,
                                    startMinute: 600, endMinute: nil)
        let plan = try #require(try env.store.workoutPlans(on: env.model.today).first)
        env.model.addExercise(planID: plan.id, name: "卧推")

        let exercise = try #require(try env.store.workoutPlan(id: plan.id)?.exercises.first)
        #expect(exercise.name == "卧推")
        #expect(exercise.sets.count == 1)
        #expect(throws: StoreError.self) {
            try env.store.deleteWorkoutSet(id: exercise.sets[0].id)
        }
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.first?.sets.count == 1)
    }
}
