import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct V6DataEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let calendar: AppCalendar

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-v6-data-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
    }

    func reopen() throws -> LocalStore {
        try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let v6Day = LocalDate(validating: "2026-12-14")
private let v6NextDay = LocalDate(validating: "2026-12-15")

@Suite("V6：饮食份数与锻炼最少一组")
struct V6DataTests {
    @Test("饮食份数会持久化、校验并在复制时保留")
    func mealServings() throws {
        let env = try V6DataEnvironment()
        defer { env.cleanup() }

        let meal = try env.store.addMeal(date: v6Day, mealType: .lunch, kind: .planned,
                                         food: "米饭", timeMinute: nil, servings: 3)
        #expect(meal.servings == 3)
        #expect(try env.store.meals(on: v6Day, kind: .planned).first?.servings == 3)

        #expect(throws: StoreError.self) {
            _ = try env.store.addMeal(date: v6Day, mealType: .lunch, kind: .planned,
                                       food: "面", servings: 0)
        }
        #expect(throws: StoreError.self) {
            _ = try env.store.updateMeal(id: meal.id, mealType: .lunch, kind: .planned,
                                         food: "米饭", timeMinute: nil, servings: 100)
        }

        // Updating other fields without explicitly passing servings keeps the
        // stored count instead of silently resetting it to one.
        try env.store.updateMeal(id: meal.id, mealType: .lunch, kind: .planned,
                                 food: "米饭", timeMinute: nil)
        #expect(try env.store.meals(on: v6Day, kind: .planned).first?.servings == 3)

        try env.store.updateMeal(id: meal.id, mealType: .lunch, kind: .planned,
                                 food: "米饭", timeMinute: nil, servings: 2)
        #expect(try env.store.meals(on: v6Day, kind: .planned).first?.servings == 2)

        let preview = try env.store.mealPreview(from: v6Day, kind: .planned)
        #expect(preview.first?.servings == 2)
        let copied = try env.store.copyMeals(preview, to: v6NextDay, kind: .planned)
        #expect(copied.first?.servings == 2)
        #expect(try env.store.meals(on: v6NextDay, kind: .planned).first?.servings == 2)

        let legacyStyle = try env.store.addMeal(date: v6NextDay, mealType: .breakfast,
                                               kind: .actual, food: "鸡蛋")
        #expect(legacyStyle.servings == 1)
    }

    @Test("新增动作时仓库不会隐式建组，最后一组不能被删除")
    func minimumSetGuard() throws {
        let env = try V6DataEnvironment()
        defer { env.cleanup() }

        let plan = try env.store.createWorkoutPlan(name: "推", date: v6Day,
                                                   startMinute: 600, endMinute: nil)
        let exercise = try env.store.addWorkoutExercise(planID: plan.id, name: "卧推")
        #expect(exercise.sets.isEmpty)

        let first = try env.store.addWorkoutSet(exerciseID: exercise.id, weightKg: 40, reps: 8)
        #expect(throws: StoreError.self) {
            try env.store.deleteWorkoutSet(id: first.id)
        }
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.first?.sets.count == 1)

        let second = try env.store.addWorkoutSet(exerciseID: exercise.id, weightKg: 42.5, reps: 8)
        try env.store.deleteWorkoutSet(id: second.id)
        #expect(try env.store.workoutPlan(id: plan.id)?.exercises.first?.sets.count == 1)
    }

    @Test("旧库升级时补饮食份数列，并为零组动作与模板各补一组")
    func migratesLegacyServingsAndZeroSetExercises() throws {
        let env = try V6DataEnvironment()
        defer { env.cleanup() }

        let plan = try env.store.createWorkoutPlan(name: "推", date: v6Day,
                                                   startMinute: 600, endMinute: nil)
        _ = try env.store.addWorkoutExercise(planID: plan.id, name: "卧推")
        let template = try env.store.createTemplate(name: "上肢", fromPlan: plan.id)
        env.store.close()

        let databaseURL = env.root.appendingPathComponent("main.sqlite")
        let db = try SQLiteDatabase(path: databaseURL.path)
        try db.execute("DROP TABLE meals")
        try db.execute("""
        CREATE TABLE meals (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            meal_type TEXT NOT NULL,
            kind TEXT NOT NULL,
            food TEXT NOT NULL,
            time_minute INTEGER,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        )
        """)
        try db.run("INSERT INTO meals (id, date, meal_type, kind, food, time_minute, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                   ["legacy-meal", v6Day.isoString, "lunch", "planned", "旧米饭", nil,
                    "2026-12-14T01:00:00Z", "2026-12-14T01:00:00Z"])
        if let templateExerciseID = try db.query("SELECT id FROM template_exercises LIMIT 1").first?.string("id") {
            try db.run("DELETE FROM template_sets WHERE exercise_id = ?", [templateExerciseID])
        }
        try db.execute("PRAGMA user_version = 4")
        db.close()

        let reopened = try env.reopen()
        defer { reopened.close() }

        #expect(try reopened.meals(on: v6Day, kind: .planned).first?.servings == 1)
        #expect(try reopened.workoutPlan(id: plan.id)?.exercises.first?.sets.count == 1)
        #expect(try reopened.workoutTemplate(id: template.id)?.exercises.first?.sets.count == 1)
    }
}
