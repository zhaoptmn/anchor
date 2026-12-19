import Foundation
import Testing
@testable import DayCore
@testable import LocalStore

@Suite("阶段六：复盘数据迁移")
struct ReviewMigrationTests {
    @Test("v1 的三段复盘升级为自由书写，原文不丢失")
    func migratesLegacyAnswers() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-review-migration-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 16, hour: 20)
        let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let date = LocalDate(validating: "2026-12-15")

        let first = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        first.close()

        let db = try SQLiteDatabase(path: root.appendingPathComponent("main.sqlite").path)
        try db.execute("DROP TABLE reviews")
        try db.execute("""
        CREATE TABLE reviews (
            date TEXT PRIMARY KEY,
            done TEXT NOT NULL DEFAULT '',
            interrupted TEXT NOT NULL DEFAULT '',
            tomorrow TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL
        )
        """)
        try db.run("INSERT INTO reviews (date, done, interrupted, tomorrow, updated_at) VALUES (?, ?, ?, ?, ?)",
                   [date.isoString, "看完一章", "消息太多", "写总结", "2026-12-15T12:00:00Z"])
        try db.execute("PRAGMA user_version = 1")
        db.close()

        let reopened = try LocalStore(rootDirectory: root, clock: clock, calendar: calendar)
        defer { reopened.close() }
        let review = try #require(try reopened.review(on: date))
        #expect(review.rating == nil)
        #expect(review.content.contains("看完一章"))
        #expect(review.content.contains("消息太多"))
        #expect(review.content.contains("写总结"))
    }

    @Test("评分只接受一至五分，点同一颗星可取消")
    func ratingRules() {
        #expect(ReviewRating.normalized(0) == nil)
        #expect(ReviewRating.normalized(6) == nil)
        #expect(ReviewRating.normalized(3) == 3)
        #expect(ReviewRating.toggled(current: 3, selected: 3) == nil)
        #expect(ReviewRating.toggled(current: 3, selected: 5) == 5)
        #expect(ReviewRating.toggled(current: nil, selected: 4) == 4)
    }

    @Test("只打分不写字也能保存，清空后删除记录")
    func ratingOnly() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-review-rating-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock(year: 2026, month: 12, day: 16, hour: 20)
        let store = try LocalStore(rootDirectory: root, clock: clock,
                                   calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        defer { store.close() }
        let date = LocalDate(validating: "2026-12-16")
        try store.saveReview(DailyReview(date: date, rating: 5, content: "", updatedAt: clock.now))
        #expect(try store.review(on: date)?.rating == 5)
        try store.saveReview(DailyReview(date: date, rating: nil, content: "", updatedAt: clock.now))
        #expect(try store.review(on: date) == nil)
    }
}
