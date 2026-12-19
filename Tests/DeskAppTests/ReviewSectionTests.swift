import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@Suite("复盘独立板块与已保存复盘")
@MainActor
struct ReviewSectionTests {
    private func makeModel() throws -> (model: AppModel, store: LocalStore, root: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-review-section-\(UUID().uuidString)", isDirectory: true)
        let clock = TestClock(year: 2026, month: 12, day: 14, hour: 9)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let store = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        return (AppModel(store: store), store, root)
    }

    @Test("每日复盘是第六个主板块且位于数据设置之前")
    func sectionExists() {
        #expect(AppSection.review.title == "每日复盘")
        #expect(AppSection.allCases == [.home, .today, .workout, .diet, .entertainment, .review, .data])
        #expect(AppSection.review.symbol == "text.book.closed")
    }

    @Test("保存的复盘按日期倒序列出并可切换查看")
    func savedReviewsList() throws {
        let env = try makeModel()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        let today = env.model.today
        let yesterday = today.adding(days: -1, calendar: env.model.calendar)

        env.model.saveReview(rating: 4, content: "完成轮盘时间选择，消息有点多")
        env.model.setReviewDate(yesterday)
        env.model.saveReview(rating: 3, content: "昨天的完成，今天继续")
        env.model.loadSavedReviews()
        #expect(env.model.savedReviews.map(\.date) == [today, yesterday])
        #expect(env.model.savedReviews.first?.rating == 4)
        #expect(env.model.savedReviews.last?.content == "昨天的完成，今天继续")

        env.model.setReviewDate(yesterday)
        #expect(env.model.review?.rating == 3)
    }

    @Test("清空复盘后不会出现在已保存列表")
    func emptyReviewIsRemoved() throws {
        let env = try makeModel()
        defer { env.model.shutdownForTesting(); try? FileManager.default.removeItem(at: env.root) }
        env.model.saveReview(rating: 5, content: "写了")
        #expect(env.model.savedReviews.count == 1)
        env.model.saveReview(rating: nil, content: "")
        #expect(env.model.savedReviews.isEmpty)
        #expect(try env.store.recentReviews().isEmpty)
    }
}
