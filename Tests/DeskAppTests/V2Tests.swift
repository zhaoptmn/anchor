import AppKit
import Foundation
import Testing
@testable import DayCore
@testable import DeskApp
@testable import LocalStore

@MainActor
private struct V2Environment {
    let root: URL
    let clock: TestClock
    let store: LocalStore
    let model: AppModel

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("localdesk-v2-\(UUID().uuidString)", isDirectory: true)
        clock = TestClock(year: 2026, month: 12, day: 14, hour: 21)
        store = try LocalStore(rootDirectory: root, clock: clock,
                               calendar: AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!))
        model = AppModel(store: store)
    }

    func cleanup() {
        model.shutdownForTesting()
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite("V2：首页生活摘要")
@MainActor
struct HomeLifeSummaryTests {
    @Test("没有复盘时首页生活摘要显示今天还没有复盘")
    func emptyReviewDetail() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        #expect(env.model.homeReviewDetail == "今天还没有复盘")
    }

    @Test("当天写复盘后首页生活摘要立即显示今天已复盘")
    func todayReviewDetail() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.setReviewDate(env.model.today)
        env.model.saveReview(rating: 4, content: "写完 V2 第一项")
        #expect(env.model.homeReviewDetail == "今天已复盘")
        #expect(env.model.savedReviews.count == 1)
    }

    @Test("只有更早的复盘时首页显示上次复盘日期")
    func previousReviewDetail() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        let yesterday = env.model.today.adding(days: -1, calendar: env.model.calendar)
        try env.store.saveReview(DailyReview(date: yesterday, rating: 3,
                                             content: "昨天的事", updatedAt: env.clock.now))
        env.model.reloadAll()
        #expect(env.model.homeReviewDetail.contains("上次复盘"))
        #expect(env.model.homeReviewDetail.contains("12月13日"))
    }
}

@Suite("V2：时间滚轮")
struct TimeWheelScrollTests {
    @Test("触控板滚动按累计距离逐格前进")
    func preciseSteps() {
        var accumulator = WheelScrollAccumulator()
        #expect(accumulator.consume(delta: -4, precise: true) == 0)
        #expect(accumulator.consume(delta: -5, precise: true) == 1)
        #expect(accumulator.consume(delta: -16, precise: true) == 2)
    }

    @Test("向上滚动回到上一个值，离散滚轮一格一步")
    func directionAndDiscreteWheel() {
        var accumulator = WheelScrollAccumulator()
        #expect(accumulator.consume(delta: 8, precise: true) == -1)
        #expect(accumulator.consume(delta: 1, precise: false) == -1)
        #expect(accumulator.consume(delta: -1, precise: false) == 1)
        #expect(accumulator.consume(delta: 0, precise: false) == 0)
    }

    @Test("滚动到边界后不越界")
    func clampsAtEdges() {
        #expect(WheelScroll.index(after: -1, current: 0, count: 24) == 0)
        #expect(WheelScroll.index(after: 1, current: 23, count: 24) == 23)
        #expect(WheelScroll.index(after: -3, current: 10, count: 60) == 7)
    }
}

@Suite("V2：每日复盘与数据设置分离")
@MainActor
struct DailyReviewNavigationTests {
    @Test("从数据回顾打开每日复盘会切到独立板块并回到当天")
    func openDailyReview() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.section = .data
        env.model.dataTab = .review
        env.model.setReviewPeriod(.week)
        env.model.openDailyReview(date: env.model.today)
        #expect(env.model.section == .review)
        #expect(env.model.reviewPeriod == .day)
        #expect(env.model.reviewDate == env.model.today)
    }

    @Test("每日复盘保存后数据回顾能看到同一条记录")
    func sharedSavedReviews() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.openDailyReview(date: env.model.today)
        env.model.saveReview(rating: 5, content: "独立页面保存")
        env.model.section = .data
        env.model.dataTab = .review
        env.model.loadSavedReviews()
        #expect(env.model.savedReviews.first?.content == "独立页面保存")
    }
}

@Suite("V2：游戏娱乐主状态")
struct EntertainmentPresentationTests {
    private func day(budget: Int?, used: Int) -> EntertainmentDay {
        EntertainmentDay(date: LocalDate(validating: "2026-12-14"), budgetMinutes: budget,
                         usedMinutes: used, state: EntertainmentMath.state(budget: budget, used: used))
    }

    @Test("剩余额度显示还可以玩多少分钟")
    func remaining() {
        let p = EntertainmentPresentation.make(day: day(budget: 60, used: 18), isToday: true)
        #expect(p.headline == "今天还可以玩")
        #expect(p.bigText == "42")
        #expect(p.unit == "分钟")
        #expect(p.detail == "已用 18 分钟 / 预算 60 分钟")
        #expect(!p.isOver)
    }

    @Test("未设置预算时显示不限，零预算显示已用完")
    func unsetAndZero() {
        let unset = EntertainmentPresentation.make(day: day(budget: nil, used: 10), isToday: true)
        #expect(unset.bigText == "不限")
        #expect(unset.unit == "")
        let zero = EntertainmentPresentation.make(day: day(budget: 0, used: 0), isToday: true)
        #expect(zero.headline == "今天的额度已用完")
        #expect(zero.bigText == "0")
    }

    @Test("超出预算显示超出分钟数，非今天使用这一天")
    func overAndOtherDay() {
        let p = EntertainmentPresentation.make(day: day(budget: 30, used: 55), isToday: false)
        #expect(p.headline == "这一天已超出")
        #expect(p.bigText == "25")
        #expect(p.isOver)
    }
}

@Suite("V2：游戏娱乐提醒设置")
@MainActor
struct EntertainmentReminderTests {
    @Test("到时提醒开关会写入偏好")
    func reminderPreference() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.setEntertainmentReminder(enabled: false)
        #expect(env.model.preferences.entertainmentReminderEnabled == false)
        env.model.setEntertainmentReminder(enabled: true)
        #expect(env.model.preferences.entertainmentReminderEnabled == true)
    }
}

@Suite("V2：产品品牌")
struct BrandTests {
    @Test("产品名是锚点，旧的日课副标题已移除")
    func productName() {
        #expect(Brand.productName == "锚点")
        #expect(Brand.tagline == nil)
    }
}

@Suite("V2：应用图标")
struct AppIconAssetTests {
    private var resources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources")
    }

    @Test("图标母版为 1024 透明 PNG，ICNS 已生成")
    func iconAssets() throws {
        let masterURL = resources.appendingPathComponent("AppIcon-Master.png")
        let icnsURL = resources.appendingPathComponent("AppIcon.icns")
        #expect(FileManager.default.fileExists(atPath: masterURL.path))
        #expect(FileManager.default.fileExists(atPath: icnsURL.path))

        let image = NSImage(contentsOf: masterURL)
        #expect(image?.size.width == 1024)
        #expect(image?.size.height == 1024)

        let icns = try Data(contentsOf: icnsURL)
        #expect(icns.count > 10_000)
        #expect(icns.prefix(4) == Data("icns".utf8))
    }
}

@Suite("V2：游戏娱乐计时")
@MainActor
struct EntertainmentTimerTests {
    @Test("没有时间预算也可以开始正计时")
    func startsWithoutBudget() throws {
        let env = try V2Environment()
        defer { env.cleanup() }

        env.model.startEntertainmentTimer()

        let timer = try #require(env.model.activeTimer)
        #expect(timer.kind == .entertainment)
        #expect(timer.mode == .stopwatch)
        #expect(timer.plannedSeconds == nil)
        #expect(env.model.entertainmentClock(at: env.model.now).isUnset)
        #expect(env.model.entertainmentClock(at: env.model.now).mainText == "00:00")
    }

    @Test("预算只显示剩余，不把计时变成倒计时")
    func budgetIsReferenceOnly() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.saveBudgets(weekday: 60, weekend: 120)
        env.model.addEntertainmentManual(minutes: 25, note: "一局游戏")

        env.model.startEntertainmentTimer()

        let timer = try #require(env.model.activeTimer)
        #expect(timer.kind == .entertainment)
        #expect(timer.mode == .stopwatch)
        #expect(timer.plannedSeconds == nil)
        let clock = env.model.entertainmentClock(at: env.model.now)
        #expect(clock.titleText == "今日剩余")
        #expect(clock.mainText == "35:00")
        #expect(clock.progressFraction > 0.41 && clock.progressFraction < 0.42)
    }

    @Test("零预算仍可开始，计时跨过零预算后显示超时")
    func zeroBudgetAllowsOvertime() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.saveBudgets(weekday: 0, weekend: 0)

        env.model.startEntertainmentTimer()
        #expect(env.model.activeTimer != nil)

        env.clock.advance(seconds: 30)
        env.model.now = env.clock.now
        let clock = env.model.entertainmentClock(at: env.model.now)
        #expect(clock.isOver)
        #expect(clock.titleText == "已超出预算")
        #expect(clock.mainText == "00:30")
    }

    @Test("结束确认会先暂停，取消后恢复计时")
    func endConfirmationRestoresRun() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.saveBudgets(weekday: 60, weekend: 120)
        env.model.startEntertainmentTimer()
        env.clock.advance(minutes: 5)
        env.model.now = env.clock.now

        env.model.requestEndEntertainment()
        #expect(env.model.showEntertainmentEndConfirm)
        #expect(env.model.activeTimer?.phase == .paused)

        env.model.cancelEndEntertainment()
        #expect(env.model.showEntertainmentEndConfirm == false)
        #expect(env.model.activeTimer?.phase == .running)
    }

    @Test("结束并记录会保存本次娱乐记录")
    func stopSavesSession() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.saveBudgets(weekday: 60, weekend: 120)
        env.model.startEntertainmentTimer()
        env.clock.advance(minutes: 5)
        env.model.now = env.clock.now

        env.model.requestEndEntertainment()
        env.model.confirmEndEntertainment()

        #expect(env.model.activeTimer == nil)
        #expect(try env.store.sessions(on: env.model.today, kind: .entertainment).count == 1)
        #expect(env.model.entertainmentDay.usedMinutes >= 5)
    }
}

@Suite("V2：到时提醒")
@MainActor
struct TimerReminderTests {
    @Test("结束提醒关闭时测试按钮会提示先打开")
    func disabledReminder() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        var prefs = env.model.preferences
        prefs.reminderEnabled = false
        env.model.savePreferences(prefs)

        env.model.sendTestReminder()

        #expect(env.model.toast == "结束提醒已关闭，请先打开")
    }

    @Test("结束提醒开启时测试按钮走同一套提醒路径")
    func enabledReminder() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        var prefs = env.model.preferences
        prefs.reminderEnabled = true
        env.model.savePreferences(prefs)

        env.model.sendTestReminder()

        #expect(env.model.toast == "提醒已发送，请查看右上角通知")
    }
}

@Suite("V2：娱乐计时跨预算与提醒")
@MainActor
struct EntertainmentBudgetReminderTests {
    @Test("越过预算只提醒一次，计时不停止")
    func reminderOnceAndTimerContinues() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.saveBudgets(weekday: 60, weekend: 120)
        env.model.startEntertainmentTimer()

        env.clock.advance(minutes: 61)
        env.model.now = env.clock.now
        env.model.handleTimerTickForTesting(at: env.clock.now)

        #expect(env.model.activeTimer != nil)
        #expect(env.model.entertainmentBudgetNotice == "今日预算已用完，计时继续")
        #expect(env.model.entertainmentClock(at: env.model.now).isOver)

        env.clock.advance(seconds: 6)
        env.model.now = env.clock.now
        env.model.handleTimerTickForTesting(at: env.clock.now)

        #expect(env.model.entertainmentBudgetNotice == nil)
        #expect(env.model.activeTimer != nil)
    }

    @Test("暂停期间不累计娱乐时间")
    func pauseDoesNotAccumulate() throws {
        let env = try V2Environment()
        defer { env.cleanup() }
        env.model.startEntertainmentTimer()
        env.clock.advance(minutes: 5)
        env.model.now = env.clock.now
        let before = env.model.entertainmentClock(at: env.model.now).usedSeconds
        env.model.pauseTimer()

        env.clock.advance(minutes: 10)
        env.model.now = env.clock.now
        let after = env.model.entertainmentClock(at: env.model.now).usedSeconds

        #expect(before == 5 * 60)
        #expect(after == 5 * 60)
    }
}
