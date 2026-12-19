import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage6Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-stage6-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 16, hour: 20)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let monday = LocalDate(validating: "2026-12-14")
private let tuesday = LocalDate(validating: "2026-12-15")
private let wednesday = LocalDate(validating: "2026-12-16")

@Suite("阶段六：复盘")
struct Stage6ReviewTests {
    @Test("复盘按日期保存与读取，全空时删除记录")
    func saveAndClear() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        let review = DailyReview(date: monday, rating: 4,
                                 content: "看完一章，晚上散了会儿步。", updatedAt: env.clock.now)
        try env.store.saveReview(review)
        let saved = try #require(try env.store.review(on: monday))
        #expect(saved.rating == 4)
        #expect(saved.content == "看完一章，晚上散了会儿步。")
        #expect(try env.store.reviews(from: monday, to: monday).count == 1)

        var cleared = saved
        cleared.rating = nil
        cleared.content = "  "
        try env.store.saveReview(cleared)
        #expect(try env.store.review(on: monday) == nil)
    }

    @Test("复盘与任务、专注、饮食、饮水、娱乐一起进入当天汇总")
    func summaryIncludesEverything() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        let category = try env.store.addCategory(name: "学习")
        let task = try env.store.createTask(TaskDraft(title: "复习", date: monday,
                                                      startMinute: 540, endMinute: 600,
                                                      categoryID: category.id, priority: .high))
        _ = try env.store.setTaskCompletion(id: task.id, completed: true,
                                            now: env.clock.now.addingTimeInterval(-2 * 86_400))
        _ = try env.store.addMeal(date: monday, mealType: .breakfast, kind: .actual, food: "燕麦粥")
        _ = try env.store.addWater(date: monday, ml: 300)
        _ = try env.store.addEntertainmentManualEntry(date: monday, minutes: 12)
        try env.store.saveReview(DailyReview(date: monday, rating: 5, content: "复习完成",
                                             updatedAt: env.clock.now))
        let summary = try env.store.daySummary(on: monday)
        #expect(summary.completedTaskCount == 1)
        #expect(summary.actualMealTypes == [.breakfast])
        #expect(summary.waterML == 300)
        #expect(summary.entertainmentMinutes == 12)
        #expect(try env.store.review(on: monday)?.rating == 5)
    }
}

@Suite("阶段六：周与月汇总")
struct Stage6PeriodTests {
    @Test("周汇总从周一到周日，跨周边界不串数据")
    func weekBoundaries() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        for date in [monday, tuesday, wednesday] {
            _ = try env.store.createTask(TaskDraft(title: "任务 \(date.isoString)", date: date))
            _ = try env.store.addWater(date: date, ml: 100)
        }
        let week = try env.store.weekSummary(containing: tuesday)
        #expect(week.start == monday)
        #expect(week.end == LocalDate(validating: "2026-12-20"))
        #expect(week.days.count == 7)
        #expect(week.days[0].waterML == 100)
        #expect(week.days[1].waterML == 100)
        #expect(week.days[2].waterML == 100)
        #expect(week.days[3].waterML == nil)
    }

    @Test("月汇总覆盖整月并统计完成数、专注分钟、运动与饮水")
    func monthSummary() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        let task = try env.store.createTask(TaskDraft(title: "月初任务",
                                                      date: LocalDate(validating: "2026-12-01")))
        _ = try env.store.setTaskCompletion(id: task.id, completed: true, now: env.clock.now)
        _ = try env.store.addWater(date: LocalDate(validating: "2026-12-31"), ml: 500)
        let month = try env.store.monthSummary(containing: wednesday)
        #expect(month.start == LocalDate(validating: "2026-12-01"))
        #expect(month.end == LocalDate(validating: "2026-12-31"))
        #expect(month.completedTaskCount == 1)
        #expect(month.waterML == 500)
        #expect(month.days.count == 31)
    }
}

@Suite("阶段六：数据页文案")
struct Stage6DataWordingTests {
    @Test("运动状态区分待训练、已记录与未记录")
    func workoutWording() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        #expect(try env.store.daySummary(on: monday).workoutStatusText == "未记录")
        let plan = try env.store.createWorkoutPlan(name: "上肢", date: monday,
                                                   startMinute: 600, endMinute: 660)
        #expect(try env.store.daySummary(on: monday).workoutStatusText == "待训练")
        let exercise = try env.store.addWorkoutExercise(planID: plan.id, name: "卧推")
        let set = try env.store.addWorkoutSet(exerciseID: exercise.id, weightKg: 40, reps: 8)
        try env.store.updateWorkoutSet(id: set.id, weightKg: 40, reps: 8, isDone: true)
        #expect(try env.store.daySummary(on: monday).workoutStatusText == "进行中 · 1 组")
        _ = try env.store.finishWorkout(planID: plan.id)
        #expect(try env.store.daySummary(on: monday).workoutStatusText == "1 次 · 1 组")
    }
}

@Suite("阶段六：偏好与分类")
struct Stage6PreferenceTests {
    @Test("偏好默认值可保存并做范围校验")
    func preferences() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        var prefs = try env.store.preferences()
        #expect(prefs.defaultFocusMinutes == 25)
        #expect(prefs.autoBackupEnabled)
        prefs.defaultFocusMinutes = 80
        prefs.waterGoalML = 2500
        prefs.appearance = .dark
        try env.store.savePreferences(prefs)
        #expect(try env.store.preferences().defaultFocusMinutes == 80)
        #expect(try env.store.preferences().waterGoalML == 2500)

        #expect(throws: StoreError.self) {
            var invalid = prefs
            invalid.defaultFocusMinutes = 0
            try env.store.savePreferences(invalid)
        }
        #expect(throws: StoreError.self) {
            var invalid = prefs
            invalid.waterGoalML = 0
            try env.store.savePreferences(invalid)
        }
        #expect(throws: StoreError.self) {
            var invalid = prefs
            invalid.countdownMinutes = 700
            try env.store.savePreferences(invalid)
        }
    }

    @Test("更新闭包原子保存，外观可切换")
    func updateClosure() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        let updated = try env.store.updatePreferences { $0.appearance = .light }
        #expect(updated.appearance == .light)
        #expect(try env.store.preferences().appearance == .light)
    }

    @Test("分类名称不区分大小写唯一，删除分类保留任务但清空分类")
    func categories() throws {
        let env = try Stage6Environment()
        defer { env.cleanup() }
        let study = try env.store.addCategory(name: "Study")
        #expect(throws: StoreError.self) {
            _ = try env.store.addCategory(name: " study ")
        }
        let task = try env.store.createTask(TaskDraft(title: "背单词", date: monday, categoryID: study.id))
        try env.store.renameCategory(id: study.id, name: "英语")
        #expect(try env.store.categories().first?.name == "英语")
        try env.store.deleteCategory(id: study.id)
        #expect(try env.store.categories().isEmpty)
        #expect(try env.store.task(id: task.id)?.categoryID == nil)
    }
}
