import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("健身与饮食日历数据")
@MainActor
struct CalendarDataTests {
    @Test("切换月份时只加载当月健身计划")
    func workoutMonthData() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-calendar-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        let december = LocalDate(validating: "2026-12-20")
        let january = LocalDate(validating: "2027-01-03")
        _ = try store.createWorkoutPlan(name: "十二月训练", date: december,
                                        startMinute: 600, endMinute: 660,
                                        now: clock.now)
        _ = try store.createWorkoutPlan(name: "一月训练", date: january,
                                        startMinute: 600, endMinute: 660,
                                        now: clock.now)
        model.setWorkoutDate(LocalDate(validating: "2026-12-14"))
        #expect(model.workoutCalendarPlans.map(\.name) == ["十二月训练"])
        model.setWorkoutDate(LocalDate(validating: "2027-01-14"))
        #expect(model.workoutCalendarPlans.map(\.name) == ["一月训练"])
    }

    @Test("饮食日历加载当月餐食与饮水")
    func dietMonthData() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-calendar-diet-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        let day = LocalDate(validating: "2026-12-20")
        _ = try store.addMeal(date: day, mealType: .breakfast, kind: .actual, food: "燕麦粥",
                              timeMinute: 480, now: clock.now)
        _ = try store.addWater(date: day, ml: 250, timeMinute: 600, now: clock.now)
        model.setDietDate(LocalDate(validating: "2026-12-14"))
        #expect(model.dietCalendarMeals.count == 1)
        #expect(model.dietCalendarWater.count == 1)
        let marks = CalendarMarks.diet(meals: model.dietCalendarMeals, water: model.dietCalendarWater)
        #expect(marks[day] == CalendarMarkKind.done)
    }
}
