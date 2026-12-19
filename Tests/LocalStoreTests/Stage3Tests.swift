import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage3Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-stage3-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func reopen() throws -> LocalStore {
        try LocalStore(rootDirectory: root, clock: clock,
                       calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let day14 = LocalDate(validating: "2026-12-14")
private let day15 = LocalDate(validating: "2026-12-15")

@Suite("阶段三：训练计划与今日计划联动")
struct Stage3PlanTests {
    @Test("创建训练计划时同步创建同名同时段任务")
    func createsLinkedTask() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "上肢训练", date: day14,
                                                   startMinute: 1020, endMinute: 1080)
        let linked = try #require(try env.store.tasksLinked(toWorkout: plan.id).first)
        #expect(linked.title == "上肢训练")
        #expect(linked.date == day14)
        #expect(linked.startMinute == 1020 && linked.endMinute == 1080)
        #expect(plan.taskID == linked.id)
        #expect(try env.store.tasks(on: day14).count == 1)
    }

    @Test("修改训练时间会同步到关联任务")
    func updatesLinkedTask() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "腿", date: day14, startMinute: 600, endMinute: 660)
        _ = try env.store.updateWorkoutPlanDetails(id: plan.id, name: "腿部训练", date: day15,
                                                   startMinute: 700, endMinute: 760)
        let linked = try #require(try env.store.tasksLinked(toWorkout: plan.id).first)
        #expect(linked.title == "腿部训练")
        #expect(linked.date == day15)
        #expect(linked.startMinute == 700 && linked.endMinute == 760)
        #expect(try env.store.tasks(on: day14).isEmpty)
    }

    @Test("完成训练会同时完成关联任务并计入今日已训练")
    func finishMarksBoth() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "拉力", date: day14, startMinute: 960, endMinute: nil)
        let exercise = try env.store.addWorkoutExercise(planID: plan.id, name: "划船")
        let set = try env.store.addWorkoutSet(exerciseID: exercise.id, weightKg: 35, reps: 10)
        try env.store.setWorkoutSetDone(id: set.id, isDone: true)
        let finished = try env.store.finishWorkout(planID: plan.id)
        #expect(finished.status == .completed)
        #expect(try env.store.tasks(on: day14).first?.isCompleted == true)
        let summary = try env.store.daySummary(on: day14)
        #expect(summary.workoutRecordCount == 1)
        #expect(summary.finishedWorkoutSets == 1)
        #expect(try env.store.workoutBriefs(on: day14).first?.hasActualRecord == true)
    }

    @Test("删除训练计划时可保留关联任务")
    func removeKeepsTaskOptionally() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "核心", date: day14, startMinute: 1080, endMinute: nil)
        try env.store.removeWorkoutPlan(id: plan.id, keepTask: true)
        let kept = try #require(try env.store.tasks(on: day14).first)
        #expect(kept.title == "核心")
        #expect(kept.workoutPlanID == nil)
        #expect(try env.store.workoutPlans(on: day14).isEmpty)
        #expect(try env.store.workoutPlan(id: plan.id)?.status == .cancelled)
    }

    @Test("删除训练计划默认同时删除关联任务")
    func removeDeletesTaskByDefault() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "核心", date: day14, startMinute: 1080, endMinute: nil)
        try env.store.removeWorkoutPlan(id: plan.id)
        #expect(try env.store.tasks(on: day14).isEmpty)
        #expect(try env.store.workoutPlans(on: day14).isEmpty)
    }
}

@Suite("阶段三：动作、组与校验")
struct Stage3ExerciseTests {
    @Test("动作可改名、组可增删并保留顺序")
    func exerciseCRUD() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "推", date: day14, startMinute: 600, endMinute: nil)
        let press = try env.store.addWorkoutExercise(planID: plan.id, name: "卧推")
        _ = try env.store.addWorkoutSet(exerciseID: press.id, weightKg: 40, reps: 8)
        let second = try env.store.addWorkoutSet(exerciseID: press.id, weightKg: 42.5, reps: 8)
        try env.store.renameWorkoutExercise(id: press.id, name: "杠铃卧推")
        let reloaded = try #require(try env.store.workoutPlan(id: plan.id))
        #expect(reloaded.exercises.first?.name == "杠铃卧推")
        #expect(reloaded.exercises.first?.sets.map(\.weightKg) == [40, 42.5])
        try env.store.deleteWorkoutSet(id: second.id)
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.first?.sets.count == 1)
        try env.store.deleteWorkoutExercise(id: press.id)
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.isEmpty == true)
    }

    @Test("重量或次数非法时拒绝写入")
    func invalidSetRejected() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "推", date: day14, startMinute: 600, endMinute: nil)
        let press = try env.store.addWorkoutExercise(planID: plan.id, name: "卧推")
        #expect(throws: StoreError.self) {
            _ = try env.store.addWorkoutSet(exerciseID: press.id, weightKg: 0, reps: 8)
        }
        #expect(throws: StoreError.self) {
            _ = try env.store.addWorkoutSet(exerciseID: press.id, weightKg: 40, reps: 0)
        }
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.first?.sets.isEmpty == true)
    }

    @Test("可只填次数，重量留空")
    func bodyweightSet() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "自重", date: day14, startMinute: 600, endMinute: nil)
        let pull = try env.store.addWorkoutExercise(planID: plan.id, name: "引体向上")
        let set = try env.store.addWorkoutSet(exerciseID: pull.id, weightKg: nil, reps: 6)
        #expect(set.weightKg == nil)
        #expect(set.reps == 6)
    }
}

@Suite("阶段三：模板")
struct Stage3TemplateTests {
    @Test("从训练保存模板并复用到新训练，只复制动作与组")
    func templateRoundTrip() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let source = try env.store.createWorkoutPlan(name: "上肢日", date: day14,
                                                     startMinute: 1020, endMinute: 1080)
        let press = try env.store.addWorkoutExercise(planID: source.id, name: "卧推")
        let set = try env.store.addWorkoutSet(exerciseID: press.id, weightKg: 40, reps: 8, isDone: true)
        try env.store.setWorkoutSetDone(id: set.id, isDone: true)
        let template = try env.store.createTemplate(name: "上肢 A", fromPlan: source.id)
        #expect(template.exercises.first?.name == "卧推")
        #expect(template.exercises.first?.sets.map(\.weightKg) == [40])

        let applied = try env.store.createWorkoutPlan(name: "上肢日", date: day15,
                                                      startMinute: 1020, endMinute: 1080,
                                                      templateID: template.id)
        #expect(applied.exercises.map(\.name) == ["卧推"])
        #expect(applied.exercises.first?.sets.map(\.isDone) == [false])
        #expect(applied.completedSetCount == 0)
        #expect(try env.store.tasks(on: day15).count == 1)
    }

    @Test("重命名与删除模板")
    func templateRenameDelete() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        let plan = try env.store.createWorkoutPlan(name: "计划", date: day14, startMinute: 600, endMinute: nil)
        _ = try env.store.addWorkoutExercise(planID: plan.id, name: "深蹲")
        let template = try env.store.createTemplate(name: "旧名", fromPlan: plan.id)
        try env.store.renameTemplate(id: template.id, name: "腿 A")
        #expect(try env.store.workoutTemplate(id: template.id)?.name == "腿 A")
        try env.store.deleteTemplate(id: template.id)
        #expect(try env.store.workoutTemplate(id: template.id) == nil)
    }
}

@Suite("阶段三：体重")
struct Stage3BodyWeightTests {
    @Test("同一天只保留一条体重，并按日期取最近值")
    func upsertAndLatest() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        _ = try env.store.setBodyWeight(date: day14, kg: 68.4)
        _ = try env.store.setBodyWeight(date: day14, kg: 68.0)
        #expect(try env.store.bodyWeights(from: day14, to: day14).count == 1)
        #expect(try env.store.bodyWeight(on: day14)?.kg == 68.0)
        _ = try env.store.setBodyWeight(date: day15, kg: 67.8)
        #expect(try env.store.latestBodyWeight(beforeOrOn: day15)?.kg == 67.8)
        #expect(try env.store.latestBodyWeight(beforeOrOn: day14)?.kg == 68.0)
        #expect(try env.store.latestBodyWeight(beforeOrOn: LocalDate(validating: "2026-12-13")) == nil)
    }

    @Test("非法体重被拒绝，删除后查询为空")
    func validationAndDelete() throws {
        let env = try Stage3Environment()
        defer { env.cleanup() }
        #expect(throws: StoreError.self) {
            _ = try env.store.setBodyWeight(date: day14, kg: 0)
        }
        _ = try env.store.setBodyWeight(date: day14, kg: 68.4)
        try env.store.deleteBodyWeight(on: day14)
        #expect(try env.store.bodyWeight(on: day14) == nil)
    }
}
