import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

private struct Stage2Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-stage2-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func reopen() throws -> LocalStore {
        try LocalStore(rootDirectory: root, clock: clock,
                       calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private let day14 = LocalDate(validating: "2026-12-14")
private let day15 = LocalDate(validating: "2026-12-15")
private let day16 = LocalDate(validating: "2026-12-16")
private let day17 = LocalDate(validating: "2026-12-17")

@Suite("阶段二：任务编辑与详情")
struct Stage2EditingTests {
    @Test("编辑标题、备注、时段、优先级、分类和子任务后完整保存")
    func editorFieldsPersist() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let category = try env.store.addCategory(name: "学习", colorHex: "#5B8DEF")
        let task = try env.store.createTask(TaskDraft(title: "初稿", date: day14,
                                                      startMinute: 540, endMinute: 600,
                                                      subtaskTitles: ["旧子任务"]))
        var edited = task
        edited.title = "  定积分复习  "
        edited.notes = "重点：换元法"
        edited.startMinute = 570
        edited.endMinute = 645
        edited.categoryID = category.id
        edited.priority = .high
        let updated = try env.store.updateTask(edited, scope: .onlyThis)
        #expect(updated.title == "定积分复习")
        #expect(updated.notes == "重点：换元法")
        #expect(updated.startMinute == 570 && updated.endMinute == 645)
        #expect(updated.categoryID == category.id)
        #expect(updated.priority == .high)

        _ = try env.store.replaceSubtasks(taskID: updated.id, titles: ["复习换元法", "完成例题 3-5"])
        let reopened = try env.reopen().task(id: updated.id)
        #expect(reopened?.notes == "重点：换元法")
        #expect(reopened?.subtasks.map(\.title) == ["复习换元法", "完成例题 3-5"])
    }

    @Test("改期保留原日期记录，便于首页显示改期任务")
    func rescheduleRecordsOrigin() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let task = try env.store.createTask(TaskDraft(title: "还书", date: day14, startMinute: 900))
        let rescheduled = try env.store.rescheduleTask(id: task.id, to: day15, startMinute: 930, endMinute: 990)
        #expect(rescheduled.date == day15)
        #expect(rescheduled.movedFromDate == day14)
        #expect(try env.store.tasks(on: day14).isEmpty)
        #expect(try env.store.tasks(on: day15).first?.title == "还书")
    }

    @Test("开始晚于结束、非法分钟值都会被拒绝")
    func invalidTimesRejected() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        #expect(throws: TaskValidationError.invalidTimeRange) {
            _ = try env.store.createTask(TaskDraft(title: "坏时间", date: day14,
                                                   startMinute: 600, endMinute: 540))
        }
        #expect(throws: TaskValidationError.invalidMinute) {
            _ = try env.store.createTask(TaskDraft(title: "越界", date: day14, startMinute: 1500))
        }
        #expect(try env.store.tasks(on: day14).isEmpty)
    }
}

@Suite("阶段二：重复任务")
struct Stage2RecurrenceTests {
    @Test("每天重复任务跨天懒生成且只生成一次")
    func dailySeriesMaterializesOnce() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let rule = RecurrenceRule(frequency: .daily, startDate: day14)
        _ = try env.store.createTask(TaskDraft(title: "背单词", date: day14,
                                               startMinute: 480, recurrence: rule))
        #expect(try env.store.tasks(on: day14).count == 1)
        _ = try env.store.tasks(on: day15)
        _ = try env.store.tasks(on: day15)
        _ = try env.store.tasks(on: day16)
        let all = try env.store.tasks(from: day14, to: day16)
        #expect(all.count == 3)
        #expect(Set(all.map(\.occurrenceDate)).count == 3)
        #expect(all.allSatisfy { $0.seriesID != nil })
    }

    @Test("每周重复只落在选中的星期几")
    func weeklySeriesRespectsWeekdays() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        // 2026-12-14 is a Monday (weekday index 0); Wednesday is 2.
        let rule = RecurrenceRule(frequency: .weekly, weekdays: [0, 2], startDate: day14)
        _ = try env.store.createTask(TaskDraft(title: "跑步", date: day14, recurrence: rule))
        let dates = try env.store.tasks(from: day14, to: day17).map(\.date)
        #expect(dates == [day14, day16])
    }

    @Test("重复任务的完成状态按天独立")
    func completionPerOccurrence() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let rule = RecurrenceRule(frequency: .daily, startDate: day14)
        let first = try env.store.createTask(TaskDraft(title: "喝水", date: day14, recurrence: rule))
        _ = try env.store.setTaskCompletion(id: first.id, completed: true)
        let second = try env.store.tasks(on: day15).first
        #expect(second?.isCompleted == false)
        #expect(try env.store.tasks(on: day14).first?.isCompleted == true)
    }

    @Test("修改「本次及以后」会拆分系列，未来沿用新时间")
    func editThisAndFollowingSplits() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let rule = RecurrenceRule(frequency: .daily, startDate: day14)
        _ = try env.store.createTask(TaskDraft(title: "晨读", date: day14,
                                               startMinute: 420, endMinute: 450, recurrence: rule))
        var occurrence = try #require(try env.store.tasks(on: day15).first)
        occurrence.startMinute = 600
        occurrence.endMinute = 630
        occurrence.title = "午读"
        _ = try env.store.updateTask(occurrence, scope: .thisAndFollowing)

        #expect(try env.store.tasks(on: day14).first?.title == "晨读")
        #expect(try env.store.tasks(on: day14).first?.startMinute == 420)
        #expect(try env.store.tasks(on: day15).first?.startMinute == 600)
        #expect(try env.store.tasks(on: day16).first?.startMinute == 600)
        #expect(try env.store.tasks(on: day16).first?.title == "午读")
        let reopened = try env.reopen()
        #expect(try reopened.tasks(on: day17).first?.startMinute == 600)
    }

    @Test("只删除本次不会影响以后的重复实例")
    func deleteOnlyThisKeepsSeries() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let rule = RecurrenceRule(frequency: .daily, startDate: day14)
        _ = try env.store.createTask(TaskDraft(title: "拉伸", date: day14, recurrence: rule))
        let occurrence = try #require(try env.store.tasks(on: day15).first)
        try env.store.deleteTask(id: occurrence.id, scope: .onlyThis)
        #expect(try env.store.tasks(on: day15).isEmpty)
        #expect(try env.store.tasks(on: day16).count == 1)
        #expect(try env.store.tasks(on: day14).count == 1)
    }

    @Test("结束日期之后的日期不再生成实例")
    func seriesEndDateStops() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let rule = RecurrenceRule(frequency: .daily, startDate: day14, endDate: day15)
        _ = try env.store.createTask(TaskDraft(title: "限时", date: day14, recurrence: rule))
        #expect(try env.store.tasks(from: day14, to: day17).map(\.date) == [day14, day15])
    }
}

@Suite("阶段二：计划数据与统计")
struct Stage2PlanTests {
    @Test("跨天查询按日期排列，便于时间轴与复盘")
    func rangeOrdering() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        _ = try env.store.createTask(TaskDraft(title: "第二天", date: day15, startMinute: 480))
        _ = try env.store.createTask(TaskDraft(title: "第一天", date: day14, startMinute: 900))
        let titles = try env.store.tasks(from: day14, to: day15).map(\.title)
        #expect(titles == ["第一天", "第二天"])
    }

    @Test("完成与撤销都即时反映到当天清单")
    func completionToggles() throws {
        let env = try Stage2Environment()
        defer { env.cleanup() }
        let task = try env.store.createTask(TaskDraft(title: "整理笔记", date: day14))
        let done = try env.store.toggleTask(id: task.id)
        #expect(done.isCompleted)
        #expect(try env.store.daySummary(on: day14).completedTaskCount == 1)
        let undone = try env.store.toggleTask(id: task.id)
        #expect(!undone.isCompleted)
        #expect(try env.store.daySummary(on: day14).completedTaskCount == 0)
    }
}
