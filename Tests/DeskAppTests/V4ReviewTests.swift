import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct V4ReviewEnvironment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-v4-review-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        model = AppModel(store: store)
    }

    func cleanup() {
        model.shutdownForTesting()
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite("V4：每日复盘草稿与花笺")
@MainActor
struct V4ReviewTests {
    @Test("三问草稿按日期隔离，切日再回来仍保留")
    func draftsAreIsolatedByDate() throws {
        let env = try V4ReviewEnvironment()
        defer { env.cleanup() }
        let yesterday = env.model.today.adding(days: -1, calendar: env.model.calendar)

        env.model.setReviewDate(env.model.today)
        env.model.setReviewDraftField(.done, value: "今天写下的答案")
        #expect(env.model.reviewDraftDirty)
        env.model.stashReviewDraft()

        env.model.setReviewDate(yesterday)
        #expect(env.model.reviewDraft.isEmpty)
        #expect(!env.model.reviewDraftDirty)
        env.model.setReviewDraftField(.interrupted, value: "昨天被打断的事")
        env.model.stashReviewDraft()

        env.model.setReviewDate(env.model.today)
        #expect(env.model.reviewDraft.done == "今天写下的答案")
        #expect(env.model.reviewDraft.interrupted.isEmpty)
        #expect(env.model.reviewDraftDirty)

        #expect(env.model.saveReviewDraft())
        let saved = try #require(try env.store.review(on: env.model.today))
        #expect(saved.done == "今天写下的答案")
        #expect(try env.store.review(on: yesterday) == nil)
        #expect(!env.model.reviewDraftDirty)
    }

    @Test("取消编辑丢弃草稿，清空并保存后删除整条复盘")
    func cancelAndClear() throws {
        let env = try V4ReviewEnvironment()
        defer { env.cleanup() }
        env.model.setReviewDate(env.model.today)
        env.model.setReviewDraftField(.done, value: "先保存这一句")
        #expect(env.model.saveReviewDraft())
        #expect(try env.store.review(on: env.model.today)?.done == "先保存这一句")

        env.model.setReviewDraftField(.done, value: "还没保存的修改")
        env.model.cancelReviewDraft()
        #expect(env.model.reviewDraft.done == "先保存这一句")
        #expect(!env.model.reviewDraftDirty)

        env.model.clearReviewDraft()
        #expect(try env.store.review(on: env.model.today) != nil)
        #expect(env.model.saveReviewDraft())
        #expect(try env.store.review(on: env.model.today) == nil)
        #expect(env.model.review == nil)
        #expect(env.model.toast == "这天的复盘已清空")
    }

    @Test("周视图首次进入显示上周，并可切换到本周")
    func weekDefaultsToLastWeekOnMonday() throws {
        let env = try V4ReviewEnvironment()
        defer { env.cleanup() }
        env.model.setReviewDate(env.model.today)
        env.model.setReviewPeriod(.week)
        #expect(env.model.calendar.startOfWeek(containing: env.model.reviewDate)
                == LocalDate(validating: "2026-12-07"))
        #expect(!env.model.reviewWeekIsCurrent)

        env.model.setReviewWeekToCurrent()
        #expect(env.model.reviewDate == env.model.today)
        #expect(env.model.reviewWeekIsCurrent)
    }

    @Test("从周视图打开某日可返回原周并保持原锚点")
    func openDayAndReturn() throws {
        let env = try V4ReviewEnvironment()
        defer { env.cleanup() }
        let monday = env.model.today
        env.model.setReviewDate(monday)
        env.model.setReviewPeriod(.week)
        let anchor = env.model.reviewDate
        env.model.openReviewDay(LocalDate(validating: "2026-12-09"),
                                parentPeriod: .week, parentAnchor: anchor)
        #expect(env.model.reviewPeriod == .day)
        #expect(env.model.reviewDate == LocalDate(validating: "2026-12-09"))
        #expect(env.model.reviewReturnPeriod == .week)

        env.model.returnFromReviewDay()
        #expect(env.model.reviewPeriod == .week)
        #expect(env.model.reviewDate == anchor)
        #expect(env.model.reviewReturnPeriod == nil)
    }

    @Test("花笺引用：两次专注、已保存复盘与空白日")
    func storyBuilder() {
        let date = LocalDate(validating: "2026-12-14")
        let focus = [
            ReviewFocusEntry(id: "1", title: "高数 · 定积分练习",
                             startMinute: 510, endMinute: 535, minutes: 25),
            ReviewFocusEntry(id: "2", title: "高数 · 定积分练习",
                             startMinute: 550, endMinute: 580, minutes: 30),
            ReviewFocusEntry(id: "3", title: "Python · 回文素数",
                             startMinute: 625, endMinute: 670, minutes: 45),
            ReviewFocusEntry(id: "4", title: "阅读《社会学的邀请》",
                             startMinute: 860, endMinute: 895, minutes: 35)
        ]
        let day = ReviewDay(
            date: date,
            values: [4, 135, 9, 3, 1500, 24],
            taskMarkers: [ReviewTaskMarker(id: "task", title: "定积分练习", isCompleted: true)],
            focusEntries: focus
        )
        let focusStory = ReviewStoryBuilder.story(day: day, review: nil,
                                                  selected: .focus, isToday: true)
        #expect(focusStory.line == "隔了 15 分钟，你又回来了。")
        #expect(focusStory.detail == "回到定积分练习，又专注了 30 分钟。")

        let defaultStory = ReviewStoryBuilder.story(day: day, review: nil,
                                                    selected: nil, isToday: true)
        #expect(defaultStory.line == "那道题，后来你做完了。")
        #expect(defaultStory.detail == "定积分练习 · 两次专注，共 55 分钟")

        let saved = DailyReview(date: date, rating: 4,
                                done: "复习了换元法，例题做得比昨天顺。",
                                interrupted: "消息有点多。",
                                tomorrow: "早晨先做一道换元积分题。",
                                updatedAt: Date())
        let savedStory = ReviewStoryBuilder.story(day: day, review: saved,
                                                  selected: nil, isToday: true)
        #expect(savedStory.line == "留给明天的自己")
        #expect(savedStory.detail == "「早晨先做一道换元积分题。」")

        let empty = ReviewDay(date: LocalDate(validating: "2026-12-12"),
                              values: [nil, nil, nil, nil, nil, nil])
        let emptyStory = ReviewStoryBuilder.story(day: empty, review: nil,
                                                  selected: nil, isToday: false)
        #expect(emptyStory.line == "留白的日子也值得记下。")
        #expect(emptyStory.detail == "这天暂无记录，想写的话，一句就好。")
    }
}
