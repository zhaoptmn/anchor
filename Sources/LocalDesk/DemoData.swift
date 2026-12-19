import DayCore
import Foundation
import LocalStore

/// Development-only fixture used by the packaging visual checks.
/// Activated with `LOCALDESK_DEMO=1`; never runs in a normal launch.
enum DemoData {
    static func seed(store: LocalStore, today: LocalDate, calendar: AppCalendar, now: Date) {
        guard (try? store.tasks(on: today).isEmpty) == true else { return }
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["LOCALDESK_DEMO_FIXTURE"],
           let data = FileManager.default.contents(atPath: path),
           let fixture = try? JSONDecoder().decode(DemoFixture.self, from: data) {
            seedFixture(fixture, store: store, calendar: calendar, now: now)
            return
        }
        seedDefault(store: store, today: today, calendar: calendar, now: now, environment: environment)
    }

    private static func seedDefault(store: LocalStore, today: LocalDate, calendar: AppCalendar,
                                    now: Date, environment: [String: String]) {
        do {
            let category = try store.addCategory(name: "学习", colorHex: "#5B8DEF")
            let math = try store.createTask(TaskDraft(title: "高数 · 定积分练习", date: today,
                                                      startMinute: 540, endMinute: 585,
                                                      categoryID: category.id, priority: .high))
            _ = try store.addSubtask(taskID: math.id, title: "复习换元法", now: now)
            _ = try store.addSubtask(taskID: math.id, title: "完成例题 3–5", now: now)
            _ = try store.createTask(TaskDraft(title: "Python 函数练习", date: today,
                                               startMinute: 610, endMinute: 660))
            _ = try store.createTask(TaskDraft(title: "去图书馆还书", date: today, startMinute: 930))
            _ = try store.createTask(TaskDraft(title: "阅读《乡土中国》", date: today, startMinute: 1200))
            let done = try store.createTask(TaskDraft(title: "整理实验笔记", date: today))
            _ = try store.setTaskCompletion(id: done.id, completed: true, now: now)
            _ = try store.addMemo("查一下 CMOS 传感器原理", now: now)

            let plan = try store.createWorkoutPlan(name: "上肢训练", date: today,
                                                   startMinute: 1020, endMinute: 1080, now: now)
            let press = try store.addWorkoutExercise(planID: plan.id, name: "卧推", now: now)
            _ = try store.addWorkoutSet(exerciseID: press.id, weightKg: 40, reps: 8, now: now)
            _ = try store.addWorkoutSet(exerciseID: press.id, weightKg: 42.5, reps: 8, now: now)
            let row = try store.addWorkoutExercise(planID: plan.id, name: "划船", now: now)
            _ = try store.addWorkoutSet(exerciseID: row.id, weightKg: 35, reps: 10, now: now)
            _ = try store.setBodyWeight(date: today, kg: 68.4, now: now)

            _ = try store.addMeal(date: today, mealType: .breakfast, kind: .actual,
                                  food: "燕麦粥", timeMinute: 480, now: now)
            _ = try store.addMeal(date: today, mealType: .breakfast, kind: .planned,
                                  food: "鸡蛋", timeMinute: 480, now: now)
            _ = try store.addMeal(date: today, mealType: .lunch, kind: .planned,
                                  food: "食堂 · 两素一荤", timeMinute: 720, now: now)
            _ = try store.addWater(date: today, ml: 500, timeMinute: 600, now: now)
            _ = try store.addWater(date: today, ml: 250, timeMinute: 660, now: now)
            _ = try store.addCommonFood(name: "燕麦粥", now: now)
            _ = try store.addCommonFood(name: "食堂 · 两素一荤", now: now)
            let budgetMode = environment["LOCALDESK_DEMO_ENT_BUDGET"] ?? ""
            switch budgetMode {
            case "none":
                try store.setEntertainmentBudgets(weekdayMinutes: nil, weekendMinutes: nil, now: now)
            case "0":
                try store.setEntertainmentBudgets(weekdayMinutes: 0, weekendMinutes: 0, now: now)
            case "over":
                try store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 120, now: now)
                _ = try store.addEntertainmentManualEntry(date: today, minutes: 65, note: "一局游戏", now: now)
            default:
                try store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 120, now: now)
                _ = try store.addEntertainmentManualEntry(date: today, minutes: 25, note: "一局游戏", now: now)
            }
            var prefs = try store.preferences()
            prefs.waterGoalML = 2000
            try store.savePreferences(prefs)
            try store.saveReview(DailyReview(date: today, rating: 4,
                                             content: "复习了换元法，例题做得比昨天顺。消息有点多，晚上留了半小时给自己。", updatedAt: now), now: now)
        } catch {
            FileHandle.standardError.write(Data("demo seed failed: \(error)\n".utf8))
        }
    }

    // MARK: - 44-day handoff fixture (development only)

    private struct DemoFixture: Decodable {
        let days: [DemoFixtureDay]
    }

    private struct DemoFixtureDay: Decodable {
        let date: String
        let tasks: [String]
        let pending: [String]
        let focus: [DemoFixtureFocus]
        let game: [DemoFixtureFocus]
        let training: [DemoFixtureTraining]
        let meals: [DemoFixtureMeal]
        let water: [DemoFixtureWater]
    }

    private struct DemoFixtureFocus: Decodable {
        let start: Int?
        let len: Int
        let label: String
    }

    private struct DemoFixtureTraining: Decodable {
        let name: String
        let sets: Int
        let reps: Int?
    }

    private struct DemoFixtureMeal: Decodable {
        let i: Int
        let time: Int?
        let dish: String
    }

    private struct DemoFixtureWater: Decodable {
        let time: Int?
        let ml: Int
    }

    private static func seedFixture(_ fixture: DemoFixture, store: LocalStore,
                                    calendar: AppCalendar, now: Date) {
        do {
            if (try store.categories()).isEmpty {
                _ = try store.addCategory(name: "学习", colorHex: "#5B8DEF")
                _ = try store.addCategory(name: "工作", colorHex: "#F4A53F")
                _ = try store.addCategory(name: "生活", colorHex: "#2EB98D")
                _ = try store.addCategory(name: "运动", colorHex: "#ED7796")
            }
            _ = try store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 90, now: now)
            for dayFixture in fixture.days {
                let date = LocalDate(validating: dayFixture.date)
                let stamp = calendar.date(from: date, minute: 1200)

                // A workout plan inherently creates its linked task. When the
                // fixture's task list already contains that plan, complete and
                // reuse it instead of producing a second copy in the ledger.
                let planName: String? = dayFixture.training.isEmpty ? nil :
                    dayFixture.tasks.first(where: { $0.contains("训练") }) ?? "今日训练"
                var planTaskID: String?
                if let planName {
                    let plan = try store.createWorkoutPlan(name: planName, date: date,
                                                           startMinute: nil, endMinute: nil,
                                                           now: stamp)
                    planTaskID = plan.taskID
                    for training in dayFixture.training {
                        let exercise = try store.addWorkoutExercise(planID: plan.id,
                                                                    name: training.name, now: stamp)
                        for _ in 0..<training.sets {
                            _ = try store.addWorkoutSet(exerciseID: exercise.id, weightKg: 20,
                                                        reps: training.reps ?? 10, isDone: true,
                                                        now: stamp)
                        }
                    }
                }
                for title in dayFixture.tasks {
                    if title == planName, let planTaskID {
                        _ = try store.setTaskCompletion(id: planTaskID, completed: true, now: stamp)
                        continue
                    }
                    let task = try store.createTask(TaskDraft(title: title, date: date), now: stamp)
                    _ = try store.setTaskCompletion(id: task.id, completed: true, now: stamp)
                }
                for title in dayFixture.pending {
                    _ = try store.createTask(TaskDraft(title: title, date: date), now: stamp)
                }
                for focus in dayFixture.focus {
                    let start = calendar.date(from: date, minute: focus.start ?? 0)
                    let end = start.addingTimeInterval(TimeInterval(focus.len * 60))
                    let session = FocusSession(taskID: nil, taskTitle: focus.label, kind: .focus,
                                               mode: .stopwatch, plannedSeconds: nil,
                                               startedAt: start, endedAt: end,
                                               segments: SegmentSplitter.split(start: start, end: end,
                                                                               calendar: calendar),
                                               createdAt: stamp)
                    try store.saveSession(session, now: stamp)
                }
                for game in dayFixture.game {
                    let start = calendar.date(from: date, minute: game.start ?? 0)
                    let end = start.addingTimeInterval(TimeInterval(game.len * 60))
                    let session = FocusSession(taskID: nil, taskTitle: game.label, kind: .entertainment,
                                               mode: .stopwatch, plannedSeconds: nil,
                                               startedAt: start, endedAt: end,
                                               segments: SegmentSplitter.split(start: start, end: end,
                                                                               calendar: calendar),
                                               createdAt: stamp)
                    try store.saveSession(session, now: stamp)
                }
                for meal in dayFixture.meals {
                    let types: [MealType] = [.breakfast, .lunch, .dinner, .snack]
                    let type = types[max(0, min(3, meal.i))]
                    _ = try store.addMeal(date: date, mealType: type, kind: .actual, food: meal.dish,
                                          timeMinute: meal.time, now: stamp)
                }
                for water in dayFixture.water {
                    _ = try store.addWater(date: date, ml: water.ml, timeMinute: water.time, now: stamp)
                }
            }
            var prefs = try store.preferences()
            prefs.waterGoalML = 2000
            try store.savePreferences(prefs)
            if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_REVIEW"] != "0",
               let today = fixture.days.last {
                let date = LocalDate(validating: today.date)
                let stamp = calendar.date(from: date, minute: 1200)
                try store.saveReview(DailyReview(date: date, rating: 4,
                                                 done: "复习了换元法，例题做得比昨天顺。消息有点多，晚上留了半小时给自己。",
                                                 interrupted: "消息有点多，晚上留了半小时给自己。",
                                                 tomorrow: "早晨先做一道换元积分题。",
                                                 updatedAt: stamp), now: stamp)
            }
        } catch {
            FileHandle.standardError.write(Data("demo fixture seed failed: \(error)\n".utf8))
        }
    }
}
