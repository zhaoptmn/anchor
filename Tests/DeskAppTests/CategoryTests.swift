import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("任务分类可在编辑器中创建并保存")
@MainActor
struct CategoryTests {
    @Test("新建分类会立即出现在列表并绑定到任务")
    func createAndAssign() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-category-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        #expect(model.categories.isEmpty)
        model.beginAddTask(on: model.today)
        let created = try #require(model.addCategory(name: "  学习  ", colorHex: "#5B8DEF"))
        #expect(created.name == "学习")
        #expect(model.categories.map(\.name) == ["学习"])

        model.editorDraft.title = "复习"
        model.editorDraft.categoryID = created.id
        #expect(model.saveTaskEditor())
        let task = try #require(try store.tasks(on: model.today).first)
        #expect(task.categoryID == created.id)
    }

    @Test("重复名称复用已有分类而不是创建第二个")
    func duplicateCategory() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-category-dup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        let model = AppModel(store: store)
        defer { model.shutdownForTesting() }

        let first = try #require(model.addCategory(name: "工作", colorHex: "#FF9500"))
        let second = try #require(model.addCategory(name: " 工作 ", colorHex: "#34C759"))
        #expect(first.id == second.id)
        #expect(model.categories.count == 1)
        #expect(model.categories.first?.name == "工作")
    }
}
