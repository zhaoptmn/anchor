import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("饮水记录与常用食物删除")
@MainActor
struct DietDeleteTests {
    @Test("自定义饮水记录可以删除并更新总量")
    func deleteWater() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-diet-delete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        model.addWater(300)
        model.addWater(250)
        #expect(model.waterTotal == 550)
        let entry = try #require(model.waterToday.first(where: { $0.ml == 300 }))
        model.deleteWater(entry)
        #expect(model.waterTotal == 250)
        #expect(model.waterToday.count == 1)
    }

    @Test("常用食物可以删除，历史饮食记录不受影响")
    func deleteCommonFood() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-food-delete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        model.addCommonFood("苹果")
        let food = try #require(model.commonFoods.first)
        model.addMeal(mealType: .breakfast, kind: .actual, food: food.name, timeMinute: nil)
        #expect(model.dietMeals.filter { $0.kind == .actual }.map { $0.food } == ["苹果"])

        model.deleteCommonFood(food)
        #expect(model.commonFoods.isEmpty)
        #expect(try store.commonFoods().isEmpty)
        #expect(try store.meals(on: model.dietDate, kind: .actual).map(\.food) == ["苹果"])
    }
}
