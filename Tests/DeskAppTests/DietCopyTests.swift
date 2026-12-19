import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct DietCopyEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel
    let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-diet-copy-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        model = AppModel(store: store)
    }

    func cleanup() {
        model.shutdownForTesting()
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite("饮食复用指定日期")
@MainActor
struct DietCopyTests {
    @Test("列出有计划的过去日期并从指定日期复制")
    func copyFromArbitraryDate() throws {
        let env = try DietCopyEnvironment()
        defer { env.cleanup() }
        let ten = LocalDate(validating: "2026-12-10")
        let twelve = LocalDate(validating: "2026-12-12")
        _ = try env.store.addMeal(date: ten, mealType: .breakfast, kind: .planned, food: "十号鸡蛋")
        _ = try env.store.addMeal(date: twelve, mealType: .lunch, kind: .planned, food: "十二号食堂")
        _ = try env.store.addMeal(date: twelve, mealType: .dinner, kind: .actual, food: "实际晚餐")

        #expect(try env.store.plannedMealDates(before: env.model.dietDate) == [twelve, ten])

        env.model.presentCopySourcePicker()
        #expect(env.model.showCopyPreview)
        #expect(env.model.copyDates == [twelve, ten])
        #expect(env.model.copySourceDate == twelve)
        #expect(env.model.copyPreview.map(\.food) == ["十二号食堂"])

        env.model.selectCopySource(ten)
        #expect(env.model.copySourceDate == ten)
        #expect(env.model.copyPreview.map(\.food) == ["十号鸡蛋"])
        env.model.confirmCopyPreview()

        let copied = try env.store.meals(on: env.model.dietDate, kind: .planned)
        #expect(copied.map(\.food) == ["十号鸡蛋"])
        #expect(try env.store.meals(on: twelve, kind: .actual).count == 1)
    }

    @Test("重复复用同一日期不会产生重复食物")
    func copyIsIdempotent() throws {
        let env = try DietCopyEnvironment()
        defer { env.cleanup() }
        let source = LocalDate(validating: "2026-12-13")
        _ = try env.store.addMeal(date: source, mealType: .breakfast, kind: .planned, food: "燕麦粥")

        env.model.prepareCopy(from: source)
        env.model.confirmCopyPreview()
        env.model.prepareCopy(from: source)
        env.model.confirmCopyPreview()

        let copied = try env.store.meals(on: env.model.dietDate, kind: .planned)
        #expect(copied.map(\.food) == ["燕麦粥"])
    }
}
