import Foundation
import Testing
@testable import DayCore
@testable import LocalStore
@testable import DeskApp

@Suite("日期控件只在实际非今天时显示回到今天")
struct DateLabelTests {
    private let today = LocalDate(validating: "2026-12-14")
    private let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)

    @Test("今天不显示今天按钮，其他日期显示回到今天")
    func visibility() {
        #expect(DateStepper.showsTodayButton(date: today, today: today) == false)
        #expect(DateStepper.showsTodayButton(date: today.adding(days: 1, calendar: calendar), today: today) == true)
        #expect(DateStepper.showsTodayButton(date: today.adding(days: -1, calendar: calendar), today: today) == true)
        #expect(DateStepper.showsTodayButton(date: today, today: nil) == false)
    }

    @Test("健身、饮食、娱乐切换日期后状态与今天按钮同步")
    @MainActor
    func moduleDatesFollowSelection() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-date-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        #expect(DateStepper.showsTodayButton(date: model.workoutDate, today: model.today) == false)
        model.setWorkoutDate(model.today.adding(days: 1, calendar: model.calendar))
        model.setDietDate(model.today.adding(days: 1, calendar: model.calendar))
        model.setEntertainmentDate(model.today.adding(days: 1, calendar: model.calendar))
        #expect(DateStepper.showsTodayButton(date: model.workoutDate, today: model.today))
        #expect(DateStepper.showsTodayButton(date: model.dietDate, today: model.today))
        #expect(DateStepper.showsTodayButton(date: model.entertainmentDate, today: model.today))
    }
}
