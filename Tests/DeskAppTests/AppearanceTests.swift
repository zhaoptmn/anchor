import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("外观切换提示与持久化")
@MainActor
struct AppearanceTests {
    @Test("切换外观保存设置并弹出重启提示")
    func changeAppearanceShowsPrompt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-appearance-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        model.changeAppearance(.dark)
        #expect(model.preferences.appearance == .dark)
        #expect(model.showAppearanceRestartAlert)

        model.showAppearanceRestartAlert = false
        model.changeAppearance(.dark)
        #expect(model.showAppearanceRestartAlert == false, "相同外观不应重复提示")
    }

    @Test("关闭提示后设置仍然持久化")
    func appearancePersists() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-appearance-p-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        model.changeAppearance(.light)
        model.showAppearanceRestartAlert = false
        model.shutdownForTesting()

        let reopened = AppModel(store: try LocalStore(rootDirectory: root, clock: clock, calendar: calendar))
        defer { reopened.shutdownForTesting() }
        #expect(reopened.preferences.appearance == .light)
        #expect(reopened.showAppearanceRestartAlert == false)
    }
}
