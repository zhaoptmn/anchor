import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("任务优先级排序与同优先级手动调整")
@MainActor
struct TaskOrderingTests {
    private func makeEnvironment() throws -> (model: AppModel, store: LocalStore, date: LocalDate, root: URL, calendar: AppCalendar) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-order-\(UUID().uuidString)", isDirectory: true)
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        return (AppModel(store: store), store, LocalDate(validating: "2026-12-14"), root, calendar)
    }

    private func add(_ store: LocalStore, _ title: String, _ priority: Priority,
                     _ minute: Int, on date: LocalDate) throws -> TaskItem {
        try store.createTask(TaskDraft(title: title, date: date, startMinute: minute,
                                       endMinute: minute + 30, priority: priority),
                             now: Date(timeIntervalSince1970: 1_800_000_000 + Double(minute * 60)))
    }

    @Test("默认按优先级降序、同优先级按创建时间升序")
    func defaultOrdering() throws {
        let env = try makeEnvironment()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        _ = try add(env.store, "低", .low, 300, on: env.date)
        _ = try add(env.store, "高1", .high, 200, on: env.date)
        _ = try add(env.store, "中", .normal, 100, on: env.date)
        _ = try add(env.store, "高2", .high, 400, on: env.date)
        _ = try add(env.store, "无", .none, 50, on: env.date)

        let titles = try env.store.tasks(on: env.date).map(\.title)
        #expect(titles == ["高1", "高2", "中", "低", "无"])
    }

    @Test("长按上移只交换同优先级相邻任务并持久化")
    func manualMove() throws {
        let env = try makeEnvironment()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        _ = try add(env.store, "高1", .high, 100, on: env.date)
        let high2 = try add(env.store, "高2", .high, 200, on: env.date)
        _ = try add(env.store, "中", .normal, 300, on: env.date)
        env.model.loadPlan()

        #expect(env.model.canMoveTask(high2.id, up: true))
        #expect(!env.model.canMoveTask(high2.id, up: false) || env.model.samePriorityNeighbors(of: high2.id).count == 2)
        env.model.moveTask(high2.id, up: true)

        #expect(env.model.planTasks.map(\.title) == ["高2", "高1", "中"])
        #expect(try env.store.tasks(on: env.date).map(\.title) == ["高2", "高1", "中"])
    }

    @Test("同优先级边界不能继续上移，且其他优先级不受影响")
    func moveBounds() throws {
        let env = try makeEnvironment()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        let first = try add(env.store, "高1", .high, 100, on: env.date)
        _ = try add(env.store, "中1", .normal, 200, on: env.date)
        _ = try add(env.store, "中2", .normal, 300, on: env.date)
        env.model.loadPlan()

        #expect(!env.model.canMoveTask(first.id, up: true))
        env.model.moveTask(first.id, up: true)
        #expect(env.model.planTasks.map(\.title) == ["高1", "中1", "中2"])
    }

    @Test("新任务在手动排序后追加到同优先级末尾")
    func newTaskAppendsAfterReorder() throws {
        let env = try makeEnvironment()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        _ = try add(env.store, "高1", .high, 100, on: env.date)
        let high2 = try add(env.store, "高2", .high, 200, on: env.date)
        env.model.loadPlan()
        env.model.moveTask(high2.id, up: true)
        _ = try add(env.store, "高3", .high, 300, on: env.date)

        #expect(try env.store.tasks(on: env.date).map(\.title) == ["高2", "高1", "高3"])
    }
}
