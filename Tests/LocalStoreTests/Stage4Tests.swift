import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage4Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-stage4-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let yesterday = LocalDate(validating: "2026-12-13")
private let today = LocalDate(validating: "2026-12-14")

@Suite("阶段四：饮食记录")
struct Stage4MealTests {
    @Test("计划与实际分开记录，空食物被拒绝")
    func planAndActual() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addMeal(date: today, mealType: .breakfast, kind: .planned,
                                  food: "  鸡蛋  ", timeMinute: 480)
        _ = try env.store.addMeal(date: today, mealType: .breakfast, kind: .actual,
                                  food: "燕麦粥", timeMinute: 490)
        let planned = try env.store.meals(on: today, kind: .planned)
        let actual = try env.store.meals(on: today, kind: .actual)
        #expect(planned.map(\.food) == ["鸡蛋"])
        #expect(actual.map(\.food) == ["燕麦粥"])
        #expect(throws: StoreError.self) {
            _ = try env.store.addMeal(date: today, mealType: .lunch, kind: .planned, food: "   ")
        }
    }

    @Test("修改记录可以换餐次、换日期并删除")
    func updateAndDelete() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        let meal = try env.store.addMeal(date: today, mealType: .breakfast, kind: .planned, food: "包子")
        try env.store.updateMeal(id: meal.id, mealType: .lunch, kind: .actual,
                                 food: "米饭", timeMinute: 720, date: yesterday)
        let moved = try env.store.meals(on: yesterday, kind: .actual)
        #expect(moved.map(\.mealType) == [.lunch])
        #expect(moved.map(\.food) == ["米饭"])
        try env.store.deleteMeal(id: meal.id)
        #expect(try env.store.meals(on: yesterday).isEmpty)
    }

    @Test("同餐次多条记录按时间排序")
    func ordering() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addMeal(date: today, mealType: .dinner, kind: .planned, food: "晚", timeMinute: 1140)
        _ = try env.store.addMeal(date: today, mealType: .dinner, kind: .planned, food: "早", timeMinute: 1080)
        let foods = try env.store.meals(on: today, kind: .planned).map(\.food)
        #expect(foods == ["早", "晚"])
    }
}

@Suite("阶段四：复用昨日")
struct Stage4CopyTests {
    @Test("预览只包含昨日计划，确认后复制到今日且不复制实际记录")
    func previewOnlyPlanned() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addMeal(date: yesterday, mealType: .breakfast, kind: .planned, food: "鸡蛋")
        _ = try env.store.addMeal(date: yesterday, mealType: .lunch, kind: .planned, food: "食堂")
        _ = try env.store.addMeal(date: yesterday, mealType: .breakfast, kind: .actual, food: "燕麦粥")
        let preview = try env.store.mealPreview(from: yesterday, kind: .planned)
        #expect(preview.map(\.food) == ["鸡蛋", "食堂"])
        #expect(preview.allSatisfy { $0.sourceDate == yesterday })
        let created = try env.store.copyMeals(preview, to: today, kind: .planned)
        #expect(created.count == 2)
        #expect(try env.store.meals(on: today, kind: .actual).isEmpty)
        #expect(try env.store.meals(on: today, kind: .planned).map(\.food) == ["鸡蛋", "食堂"])
    }

    @Test("已有相同项不重复覆盖，第二次复用不会产生重复")
    func copyIsIdempotent() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addMeal(date: yesterday, mealType: .breakfast, kind: .planned, food: "鸡蛋")
        _ = try env.store.addMeal(date: yesterday, mealType: .lunch, kind: .planned, food: "食堂")
        _ = try env.store.addMeal(date: today, mealType: .breakfast, kind: .planned, food: "鸡蛋")
        let preview = try env.store.mealPreview(from: yesterday, kind: .planned)
        let created = try env.store.copyMeals(preview, to: today, kind: .planned)
        #expect(created.map(\.food) == ["食堂"])
        let second = try env.store.copyMeals(preview, to: today, kind: .planned)
        #expect(second.isEmpty)
        #expect(try env.store.meals(on: today, kind: .planned).count == 2)
    }
}

@Suite("阶段四：饮水")
struct Stage4WaterTests {
    @Test("添加、累加、修改与删除饮水记录")
    func waterCRUD() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        let first = try env.store.addWater(date: today, ml: 250, timeMinute: 540)
        _ = try env.store.addWater(date: today, ml: 500, timeMinute: 600)
        #expect(try env.store.totalWater(on: today) == 750)
        try env.store.updateWater(id: first.id, ml: 300, timeMinute: 545)
        #expect(try env.store.totalWater(on: today) == 800)
        try env.store.deleteWater(id: first.id)
        #expect(try env.store.totalWater(on: today) == 500)
        #expect(try env.store.waterEntries(on: today).count == 1)
    }

    @Test("没有记录时总量为 nil，非法水量被拒绝")
    func waterValidation() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        #expect(try env.store.totalWater(on: today) == nil)
        #expect(throws: StoreError.self) {
            _ = try env.store.addWater(date: today, ml: 0)
        }
        #expect(throws: StoreError.self) {
            _ = try env.store.addWater(date: today, ml: -100)
        }
        #expect(try env.store.waterEntries(on: today).isEmpty)
    }
}

@Suite("阶段四：常用食物")
struct Stage4CommonFoodTests {
    @Test("同名食物只保存一次，按名称排序并可删除")
    func commonFoods() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addCommonFood(name: "燕麦粥")
        _ = try env.store.addCommonFood(name: "  燕麦粥 ")
        _ = try env.store.addCommonFood(name: "鸡蛋")
        let foods = try env.store.commonFoods()
        #expect(Set(foods.map(\.name)) == ["鸡蛋", "燕麦粥"])
        #expect(foods.count == 2)
        let target = try #require(foods.first { $0.name == "燕麦粥" })
        try env.store.deleteCommonFood(id: target.id)
        #expect(try env.store.commonFoods().map(\.name) == ["鸡蛋"])
        #expect(throws: StoreError.self) {
            _ = try env.store.addCommonFood(name: "  ")
        }
    }
}

@Suite("阶段四：饮食汇总")
struct Stage4SummaryTests {
    @Test("当天汇总统计实际餐次与饮水量")
    func daySummary() throws {
        let env = try Stage4Environment()
        defer { env.cleanup() }
        _ = try env.store.addMeal(date: today, mealType: .breakfast, kind: .actual, food: "燕麦粥")
        _ = try env.store.addMeal(date: today, mealType: .lunch, kind: .actual, food: "食堂")
        _ = try env.store.addMeal(date: today, mealType: .dinner, kind: .planned, food: "面条")
        _ = try env.store.addWater(date: today, ml: 500)
        let summary = try env.store.daySummary(on: today)
        #expect(summary.actualMealTypes.count == 2)
        #expect(summary.waterML == 500)
        let week = try env.store.weekSummary(containing: today)
        #expect(week.actualMealCount == 2)
        #expect(week.waterML == 500)
    }
}

@Suite("阶段四：饮水目标进度")
struct WaterProgressTests {
    @Test("进度按总量与目标计算并封顶")
    func fraction() {
        #expect(DietMath.waterFraction(total: 0, goal: 2_000) == 0)
        #expect(DietMath.waterFraction(total: 1_000, goal: 2_000) == 0.5)
        #expect(DietMath.waterFraction(total: 2_500, goal: 2_000) == 1)
        #expect(DietMath.waterRemaining(total: 1_500, goal: 2_000) == 500)
    }

    @Test("未设置目标时不显示进度且不产生负数剩余")
    func withoutGoal() {
        #expect(DietMath.waterFraction(total: 800, goal: nil) == 0)
        #expect(DietMath.waterRemaining(total: 800, goal: nil) == nil)
        #expect(DietMath.waterRemaining(total: 2_500, goal: 2_000) == 0)
    }
}
