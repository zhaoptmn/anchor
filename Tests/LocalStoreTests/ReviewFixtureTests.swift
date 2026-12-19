import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

@Suite("V4：今日花笺数据口径")
struct ReviewFixtureTests {
    private struct Fixture: Decodable {
        let today: String
        let days: [FixtureDay]
    }

    private struct FixtureDay: Decodable {
        let date: String
        let tasks: [String]
        let focus: [FixtureFocus]
        let training: [FixtureTraining]
        let meals: [FixtureMeal]
        let water: [FixtureWater]
        let game: [FixtureFocus]
        let planned: Int
        let budget: Int
        let pending: [String]
    }

    private struct FixtureFocus: Decodable {
        let start: Int?
        let len: Int
        let label: String
    }

    private struct FixtureTraining: Decodable {
        let name: String
        let sets: Int
        let reps: Int?
    }

    private struct FixtureMeal: Decodable {
        let i: Int
        let time: Int?
        let dish: String
    }

    private struct FixtureWater: Decodable {
        let time: Int?
        let ml: Int
    }

    private struct Expected: Decodable {
        let daily: [ExpectedDay]
        let periods: [ExpectedPeriod]
    }

    private struct ExpectedDay: Decodable {
        let date: String
        let tasksDone: Int?
        let focusMinutes: Int?
        let setsDone: Int?
        let mealsTaken: Int?
        let waterML: Int?
        let gameMinutes: Int?
    }

    private struct ExpectedPeriod: Decodable {
        let from: String
        let to: String
        let tasksDone: Int?
        let focusMinutes: Int?
        let setsDone: Int?
        let mealsTaken: Int?
        let waterML: Int?
        let gameMinutes: Int?
    }

    private static func fixtureURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
    }

    @Test("44 天逐日数值与 6 个区间汇总均来自真实存储")
    func fixtureMatchesExpected() throws {
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: Self.fixtureURL("fixture.json")))
        let expected = try JSONDecoder().decode(Expected.self, from: Data(contentsOf: Self.fixtureURL("expected.json")))
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let today = LocalDate(validating: fixture.today)
        let clock = TestClock(year: today.year, month: today.month, day: today.day, hour: 23)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-review-fixture-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        defer { store.close() }

        try store.setEntertainmentBudgets(weekdayMinutes: 60, weekendMinutes: 90, now: clock.now)

        for dayFixture in fixture.days {
            let date = LocalDate(validating: dayFixture.date)
            let stamp = calendar.date(from: date, minute: 1200)

            for title in dayFixture.tasks {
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
                                           segments: SegmentSplitter.split(start: start, end: end, calendar: calendar),
                                           createdAt: stamp)
                try store.saveSession(session, now: stamp)
            }
            for game in dayFixture.game {
                let start = calendar.date(from: date, minute: game.start ?? 0)
                let end = start.addingTimeInterval(TimeInterval(game.len * 60))
                let session = FocusSession(taskID: nil, taskTitle: game.label, kind: .entertainment,
                                           mode: .stopwatch, plannedSeconds: nil,
                                           startedAt: start, endedAt: end,
                                           segments: SegmentSplitter.split(start: start, end: end, calendar: calendar),
                                           createdAt: stamp)
                try store.saveSession(session, now: stamp)
            }
            for training in dayFixture.training {
                let plan = try store.createWorkoutPlan(name: training.name, date: date,
                                                       startMinute: nil, endMinute: nil, now: stamp)
                let exercise = try store.addWorkoutExercise(planID: plan.id, name: training.name, now: stamp)
                for _ in 0..<training.sets {
                    _ = try store.addWorkoutSet(exerciseID: exercise.id, weightKg: 20,
                                                reps: training.reps ?? 10, isDone: true, now: stamp)
                }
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

        let days = try store.reviewDays(from: LocalDate(validating: fixture.days[0].date), to: today,
                                        activeTimer: nil, now: clock.now)
        let byDate = Dictionary<String, ReviewDay>(days.map { ($0.date.isoString, $0) }, uniquingKeysWith: { first, _ in first })
        #expect(days.count == fixture.days.count)
        for item in expected.daily {
            let day = try #require(byDate[item.date], "missing \(item.date)")
            #expect(day.value(for: .tasks) == item.tasksDone, "tasks \(item.date)")
            #expect(day.value(for: .focus) == item.focusMinutes, "focus \(item.date)")
            #expect(day.value(for: .training) == item.setsDone, "training \(item.date)")
            #expect(day.value(for: .meals) == item.mealsTaken, "meals \(item.date)")
            #expect(day.value(for: .water) == item.waterML, "water \(item.date)")
            #expect(day.value(for: .game) == item.gameMinutes, "game \(item.date)")
        }

        for window in expected.periods {
            let start = LocalDate(validating: window.from)
            let end = LocalDate(validating: window.to)
            let period = try store.reviewDays(from: start, to: end, activeTimer: nil, now: clock.now)
            let totals = ReviewEngine.aggregate(period)
            func sum(_ metric: ReviewMetric) -> Int? {
                let values = period.compactMap { $0.value(for: metric) }
                return values.isEmpty ? nil : values.reduce(0, +)
            }
            #expect(totals[ReviewMetric.tasks.rawValue] == window.tasksDone, "tasks \(window.from)–\(window.to)")
            #expect(totals[ReviewMetric.focus.rawValue] == window.focusMinutes, "focus \(window.from)–\(window.to)")
            #expect(totals[ReviewMetric.training.rawValue] == window.setsDone, "training \(window.from)–\(window.to)")
            #expect(totals[ReviewMetric.meals.rawValue] == window.mealsTaken, "meals \(window.from)–\(window.to)")
            #expect(totals[ReviewMetric.water.rawValue] == window.waterML, "water \(window.from)–\(window.to)")
            #expect(totals[ReviewMetric.game.rawValue] == window.gameMinutes, "game \(window.from)–\(window.to)")
            #expect(sum(.tasks) == window.tasksDone)
            #expect(sum(.focus) == window.focusMinutes)
            #expect(sum(.training) == window.setsDone)
            #expect(sum(.meals) == window.mealsTaken)
            #expect(sum(.water) == window.waterML)
            #expect(sum(.game) == window.gameMinutes)
        }
    }
}
