import AppKit
import Combine
import DayCore
import Foundation
import LocalStore
import SwiftUI

public enum AppSection: String, CaseIterable, Identifiable, Sendable {
    case home
    case today
    case workout
    case diet
    case entertainment
    case review
    case data

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .home: return "首页总览"
        case .today: return "今日计划"
        case .workout: return "健身计划"
        case .diet: return "饮食计划"
        case .entertainment: return "游戏娱乐"
        case .review: return "每日复盘"
        case .data: return "数据与设置"
        }
    }

    public var symbol: String {
        switch self {
        case .home: return "house"
        case .today: return "calendar"
        case .workout: return "dumbbell"
        case .diet: return "fork.knife"
        case .entertainment: return "gamecontroller"
        case .review: return "text.book.closed"
        case .data: return "gearshape"
        }
    }
}

public enum ReviewPeriod: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .day: return "日"
        case .week: return "周"
        case .month: return "月"
        }
    }
}

@MainActor
public final class AppModel: ObservableObject {
    public let store: LocalStore
    public let calendar: AppCalendar

    @Published public var section: AppSection = .home {
        didSet {
            if section == .today { selectDefaultTask() }
            if section != .entertainment { entertainmentZenMode = false }
            if section != .data { reviewDetailTarget = nil }
        }
    }
    @Published public var now: Date
    @Published public var today: LocalDate

    // Home
    @Published public private(set) var todayTasks: [TaskItem] = []
    @Published public private(set) var memos: [Memo] = []
    @Published public private(set) var homeCard: HomeCard = HomeCard(kind: .noTasks)
    @Published public private(set) var daySummary: DaySummary?
    @Published public private(set) var focusSecondsToday: Int?

    // Today plan
    @Published public var planDate: LocalDate
    @Published public private(set) var planTasks: [TaskItem] = []
    @Published public var selectedTaskID: String?
    @Published public var reorderingTaskID: String?
    @Published public private(set) var planMode: PlanMode = .list
    @Published public var showCompleted = false
    @Published public var showingTaskEditor = false
    @Published public var showAppearanceRestartAlert = false
    @Published public var showingPomodoro = false
    @Published public var editorTaskID: String?
    @Published public var editorDraft = TaskDraft(title: "", date: LocalDate(validating: "2000-01-01"))
    @Published public var editorScope: RecurrenceEditScope = .onlyThis

    // Timer
    @Published public private(set) var activeTimer: ActiveTimer?
    @Published public private(set) var timerNeedsReview = false
    @Published public var focusMemoDraft: String = ""
    @Published public private(set) var focusCollapsed = false
    @Published public var focusMemoFocused = false
    @Published public private(set) var todayWorkoutBrief: WorkoutBrief?
    @Published public private(set) var todayEntertainmentDay: EntertainmentDay?

    // Workout
    @Published public var workoutDate: LocalDate
    @Published public private(set) var workoutPlans: [WorkoutPlan] = []
    @Published public private(set) var workoutCalendarPlans: [WorkoutPlan] = []
    @Published public private(set) var workoutTemplates: [WorkoutTemplate] = []
    @Published public private(set) var bodyWeights: [BodyWeight] = []

    // Diet
    @Published public var dietDate: LocalDate
    @Published public private(set) var dietMeals: [MealEntry] = []
    @Published public private(set) var dietCalendarMeals: [MealEntry] = []
    @Published public private(set) var dietCalendarWater: [WaterEntry] = []
    @Published public private(set) var waterToday: [WaterEntry] = []
    @Published public private(set) var waterTotal: Int?
    @Published public private(set) var commonFoods: [CommonFood] = []
    @Published public var copyPreview: [MealPreviewItem] = []
    @Published public var copyDates: [LocalDate] = []
    @Published public var copySourceDate: LocalDate?
    @Published public var showCopyPreview = false

    // Entertainment
    @Published public var entertainmentDate: LocalDate
    @Published public private(set) var entertainmentBudgets = EntertainmentBudgets()
    @Published public private(set) var manualEntertainment: [EntertainmentManualEntry] = []
    @Published public private(set) var entertainmentSessions: [FocusSession] = []
    @Published public private(set) var entertainmentDay = EntertainmentDay(
        date: LocalDate(validating: "2000-01-01"), budgetMinutes: nil, usedMinutes: 0, state: .unset)
    /// The entertainment page can hide both rails without touching the shared
    /// sidebar preference. Esc or the same button restores them.
    @Published public var entertainmentZenMode = false
    @Published public var showEntertainmentEndConfirm = false
    @Published public private(set) var entertainmentBudgetNotice: String?
    /// Cross-timer guard: one timer must be paused before the other kind may start.
    @Published public var timerConflictMessage: String?
    /// A backup selected in settings and waiting for the app-level restore
    /// dialog. Kept on the model so the dialog can dim the whole window.
    @Published public var restorePreview: BackupInspection?
    /// Brief in-focus nudge after too many pomodoro pauses. It lives above the
    /// focus overlay so the regular bottom toast is never hidden underneath.
    @Published public private(set) var focusReminder: String?
    private var entertainmentEndWasRunning = false
    private var entertainmentNoticeUntil: Date?

    // Data & settings
    @Published public var reviewPeriod: ReviewPeriod = .day
    @Published public var reviewDate: LocalDate
    @Published public private(set) var review: DailyReview?
    /// One-line status for the home “生活摘要” review row, matching the
    /// compact feel of the workout/diet/entertainment rows.
    public var homeReviewDetail: String {
        guard let latest = savedReviews.first else { return "今天还没有复盘" }
        if latest.date == today { return "今天已复盘" }
        return "上次复盘 " + calendar.headerTitle(for: latest.date)
    }

    @Published public private(set) var savedReviews: [DailyReview] = []
    @Published public private(set) var periodSummary: PeriodSummary?
    @Published public private(set) var reviewDay: ReviewDay?
    @Published public private(set) var reviewDays: [ReviewDay] = []
    @Published public var reviewMetric: ReviewMetric = .focus
    @Published public var reviewDetailTarget: ReviewDetailTarget?
    @Published public var reviewDraft = ReviewDraft()
    @Published public private(set) var reviewDraftDirty = false
    @Published public private(set) var reviewReturnPeriod: ReviewPeriod?
    @Published public private(set) var reviewReturnAnchor: LocalDate?
    @Published public private(set) var reviewSaveGeneration = 0
    private var reviewDraftDate: LocalDate?
    private var reviewDraftCache: [String: ReviewDraft] = [:]
    @Published public private(set) var preferences = PreferenceDefaults.current
    @Published public private(set) var categories: [TaskCategory] = []
    @Published public private(set) var backups: [BackupFileInfo] = []
    @Published public private(set) var backupNotice: String?
    @Published public var dataTab: DataTab = .review

    // Feedback
    @Published public var toast: String?
    @Published public var errorMessage: String?
    @Published public private(set) var storeStatusMessage: String?

    private var cancellables: Set<AnyCancellable> = []
    private var lastPersistedHeartbeat = Date.distantPast
    private var lastEntertainmentReminderDate: LocalDate?
    private var toastWorkItem: DispatchWorkItem?
    private var focusReminderWorkItem: DispatchWorkItem?

    public enum PlanMode: String, CaseIterable, Sendable {
        case list
        case timeline
        public var title: String { self == .list ? "清单" : "时间轴" }
    }

    public enum DataTab: String, CaseIterable, Sendable {
        case review
        case preferences
        public var title: String { self == .review ? "数据回顾" : "偏好设置" }
    }

    public init(store: LocalStore) {
        self.store = store
        self.calendar = store.calendar
        let start = store.clock.now
        self.now = start
        let startDate = store.calendar.localDate(for: start)
        self.today = startDate
        self.planDate = startDate
        self.workoutDate = startDate
        self.dietDate = startDate
        self.entertainmentDate = startDate
        self.reviewDate = startDate
        self.storeStatusMessage = store.status.message
        TimerNotifications.requestAuthorization()
        reloadAll()
        recoverTimer()

        Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in self?.tick(date) }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleSleep() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleWake() }
        }
    }

    /// Reveals the local data folder in Finder.
    public func revealDataDirectory() {
        NSWorkspace.shared.activateFileViewerSelecting([store.paths.root])
    }

    /// Releases the one-second publisher so tests can tear models down.
    public func shutdownForTesting() {
        cancellables.removeAll()
    }

    // MARK: - Loading

    public var currentFocusedTask: TaskItem? {
        guard let id = activeTimer?.taskID else { return nil }
        return (try? store.task(id: id)) ?? nil
    }

    public func reloadAll() {
        do {
            preferences = try store.preferences()
            categories = try store.categories()
            todayTasks = try store.tasks(on: today)
            memos = try store.memos(limit: 20)
            let sessions = try store.allSessions()
            let totals = SummaryBuilder.focusTotals(sessions: sessions)
            homeCard = HomeSelector.select(today: today, tasks: todayTasks,
                                           activeTimer: activeTimer, totals: totals)
            daySummary = try store.daySummary(on: today, activeTimer: activeTimer)
            focusSecondsToday = try store.focusSeconds(on: today)
            todayWorkoutBrief = try store.workoutBriefs(on: today).first
            todayEntertainmentDay = try store.entertainmentDay(on: today, activeTimer: activeTimer)
            planTasks = try store.tasks(on: planDate)
            workoutPlans = try store.workoutPlans(on: workoutDate)
            workoutTemplates = try store.workoutTemplates()
            bodyWeights = try store.bodyWeights(from: workoutDate.adding(days: -180, calendar: calendar),
                                                to: workoutDate)
            dietMeals = try store.meals(on: dietDate)
            waterToday = try store.waterEntries(on: dietDate)
            waterTotal = try store.totalWater(on: dietDate)
            commonFoods = try store.commonFoods()
            entertainmentBudgets = try store.entertainmentBudgets()
            manualEntertainment = try store.entertainmentManualEntries(on: entertainmentDate)
            entertainmentSessions = try store.sessions(on: entertainmentDate, kind: .entertainment)
            entertainmentDay = try store.entertainmentDay(on: entertainmentDate, activeTimer: activeTimer)
            loadReview()
            backups = store.backupFiles()
        } catch {
            report(error)
        }
    }

    /// Reload only the lists that a mutation can change, keeping it cheap.
    private func refresh(plan: Bool = false) {
        do {
            preferences = try store.preferences()
            todayTasks = try store.tasks(on: today)
            memos = try store.memos(limit: 20)
            daySummary = try store.daySummary(on: today, activeTimer: activeTimer)
            focusSecondsToday = try store.focusSeconds(on: today)
            todayWorkoutBrief = try store.workoutBriefs(on: today).first
            todayEntertainmentDay = try store.entertainmentDay(on: today, activeTimer: activeTimer)
            let totals = SummaryBuilder.focusTotals(sessions: try store.allSessions())
            homeCard = HomeSelector.select(today: today, tasks: todayTasks,
                                           activeTimer: activeTimer, totals: totals)
            if plan { planTasks = try store.tasks(on: planDate) }
            sectionsAfterMutation()
        } catch {
            report(error)
        }
    }

    private func sectionsAfterMutation() {
        workoutPlans = (try? store.workoutPlans(on: workoutDate)) ?? workoutPlans
        dietMeals = (try? store.meals(on: dietDate)) ?? dietMeals
        waterToday = (try? store.waterEntries(on: dietDate)) ?? waterToday
        waterTotal = (try? store.totalWater(on: dietDate)) ?? waterTotal
        entertainmentDay = (try? store.entertainmentDay(on: entertainmentDate, activeTimer: activeTimer))
            ?? entertainmentDay
        todayEntertainmentDay = (try? store.entertainmentDay(on: today, activeTimer: activeTimer))
            ?? todayEntertainmentDay
        manualEntertainment = (try? store.entertainmentManualEntries(on: entertainmentDate)) ?? manualEntertainment
        entertainmentSessions = (try? store.sessions(on: entertainmentDate, kind: .entertainment))
            ?? entertainmentSessions
    }

    /// Selects the first unfinished task when entering 今日计划 so the detail
    /// rail is useful immediately, mirroring the product prototype.
    private func selectDefaultTask() {
        guard selectedTaskID == nil else { return }
        selectedTaskID = planTasks.first(where: { !$0.isCompleted })?.id ?? planTasks.first?.id
    }

    public func loadPlan() {
        planTasks = (try? store.tasks(on: planDate)) ?? []
        if let selected = selectedTaskID, planTasks.contains(where: { $0.id == selected }) {
            return
        }
        selectedTaskID = planTasks.first(where: { !$0.isCompleted })?.id ?? planTasks.first?.id
    }

    public func loadWorkout() {
        workoutPlans = (try? store.workoutPlans(on: workoutDate)) ?? []
        let monthStart = calendar.startOfMonth(containing: workoutDate)
        let monthEnd = calendar.endOfMonth(containing: workoutDate)
        workoutCalendarPlans = (try? store.workoutPlans(from: monthStart, to: monthEnd)) ?? []
        workoutTemplates = (try? store.workoutTemplates()) ?? []
        bodyWeights = (try? store.bodyWeights(from: workoutDate.adding(days: -180, calendar: calendar),
                                              to: workoutDate)) ?? []
    }

    public func loadDiet() {
        dietMeals = (try? store.meals(on: dietDate)) ?? []
        let monthStart = calendar.startOfMonth(containing: dietDate)
        let monthEnd = calendar.endOfMonth(containing: dietDate)
        dietCalendarMeals = (try? store.meals(from: monthStart, to: monthEnd)) ?? []
        dietCalendarWater = (try? store.waterEntries(from: monthStart, to: monthEnd)) ?? []
        waterToday = (try? store.waterEntries(on: dietDate)) ?? []
        waterTotal = (try? store.totalWater(on: dietDate)) ?? nil
    }

    public func loadEntertainment() {
        entertainmentBudgets = (try? store.entertainmentBudgets()) ?? EntertainmentBudgets()
        manualEntertainment = (try? store.entertainmentManualEntries(on: entertainmentDate)) ?? []
        entertainmentSessions = (try? store.sessions(on: entertainmentDate, kind: .entertainment)) ?? []
        entertainmentDay = (try? store.entertainmentDay(on: entertainmentDate, activeTimer: activeTimer))
            ?? EntertainmentDay(date: entertainmentDate, budgetMinutes: nil, usedMinutes: 0, state: .unset)
    }

    public func loadReview() {
        review = try? store.review(on: reviewDate)
        loadSavedReviews()
        switch reviewPeriod {
        case .day:
            periodSummary = (try? store.daySummary(on: reviewDate, activeTimer: activeTimer)).map {
                PeriodSummary(start: $0.date, end: $0.date, days: [$0])
            }
        case .week:
            periodSummary = try? store.weekSummary(containing: reviewDate, activeTimer: activeTimer)
        case .month:
            periodSummary = try? store.monthSummary(containing: reviewDate, activeTimer: activeTimer)
        }
        loadReviewMetrics()
        syncReviewDraft()
    }

    /// Rebuild the flower/review data without touching the active draft. Used
    /// while a timer is running so the live segment remains current.
    public func refreshReviewMetrics() {
        loadReviewMetrics()
        if !reviewDraftDirty { review = try? store.review(on: reviewDate) }
    }

    public func loadReviewMetrics() {
        switch reviewPeriod {
        case .day:
            let day = try? store.reviewDay(on: reviewDate, activeTimer: activeTimer)
            reviewDay = day
            reviewDays = day.map { [$0] } ?? []
        case .week:
            let start = reviewWeekStart
            let end = reviewWeekEnd
            reviewDays = (try? store.reviewDays(from: start, to: end, activeTimer: activeTimer)) ?? []
            reviewDay = reviewDays.first(where: { $0.date == reviewDate })
                ?? (try? store.reviewDay(on: reviewDate, activeTimer: activeTimer))
        case .month:
            let start = reviewMonthStart
            let end = calendar.endOfMonth(containing: reviewDate)
            reviewDays = (try? store.reviewDays(from: start, to: end, activeTimer: activeTimer)) ?? []
            reviewDay = reviewDays.first(where: { $0.date == reviewDate })
                ?? (try? store.reviewDay(on: reviewDate, activeTimer: activeTimer))
        }
    }

    public var reviewWeekStart: LocalDate {
        calendar.startOfWeek(containing: reviewDate)
    }

    public var reviewWeekEnd: LocalDate {
        reviewWeekStart.adding(days: 6, calendar: calendar)
    }

    public var reviewMonthStart: LocalDate {
        calendar.startOfMonth(containing: reviewDate)
    }

    public var reviewWeekIsCurrent: Bool {
        calendar.startOfWeek(containing: reviewDate) == calendar.startOfWeek(containing: today)
    }

    public var reviewMonthIsCurrent: Bool {
        calendar.startOfMonth(containing: reviewDate) == calendar.startOfMonth(containing: today)
    }

    public var reviewCanGoForward: Bool {
        switch reviewPeriod {
        case .day: return reviewDate < today
        case .week: return calendar.startOfWeek(containing: reviewDate) < calendar.startOfWeek(containing: today)
        case .month: return calendar.startOfMonth(containing: reviewDate) < calendar.startOfMonth(containing: today)
        }
    }

    public var reviewHasUnsavedDraft: Bool {
        reviewDraftDirty
    }

    public var reviewHasSavedText: Bool {
        guard let review else { return false }
        return !review.done.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !review.interrupted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !review.tomorrow.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !review.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func syncReviewDraft() {
        let key = reviewDate.isoString
        if reviewDraftDate != reviewDate {
            if let cached = reviewDraftCache[key] {
                reviewDraft = cached
                reviewDraftDirty = true
            } else {
                reviewDraft = ReviewDraft.seed(from: review)
                reviewDraftDirty = false
            }
            reviewDraftDate = reviewDate
        } else if !reviewDraftDirty {
            reviewDraft = ReviewDraft.seed(from: review)
        }
    }

    public func setReviewDraftField(_ field: ReviewPromptField, value: String) {
        switch field {
        case .done: reviewDraft.done = value
        case .interrupted: reviewDraft.interrupted = value
        case .tomorrow: reviewDraft.tomorrow = value
        }
        reviewDraftDirty = true
    }

    public func stashReviewDraft() {
        guard reviewDraftDate == reviewDate, reviewDraftDirty else { return }
        reviewDraftCache[reviewDate.isoString] = reviewDraft
    }

    public func clearReviewDraft() {
        reviewDraft = ReviewDraft()
        reviewDraftDirty = true
        if reviewDraftDate == reviewDate {
            reviewDraftCache[reviewDate.isoString] = reviewDraft
        }
    }

    public func cancelReviewDraft() {
        reviewDraftCache.removeValue(forKey: reviewDate.isoString)
        reviewDraftDirty = false
        reviewDraftDate = nil
        loadReview()
    }

    public func openReviewDetail(_ target: ReviewDetailTarget) {
        reviewDetailTarget = target
    }

    public func closeReviewDetail() {
        reviewDetailTarget = nil
    }

    @discardableResult
    public func saveReviewDraft() -> Bool {
        let trimmed = ReviewDraft(
            done: reviewDraft.done.trimmingCharacters(in: .whitespacesAndNewlines),
            interrupted: reviewDraft.interrupted.trimmingCharacters(in: .whitespacesAndNewlines),
            tomorrow: reviewDraft.tomorrow.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        do {
            let existing = try store.review(on: reviewDate)
            // Clearing all three prompts is an explicit request to remove the
            // day's review. Keep the V3 score only while some answer remains.
            let value = DailyReview(
                date: reviewDate, rating: trimmed.isEmpty ? nil : existing?.rating, content: "",
                done: trimmed.done, interrupted: trimmed.interrupted,
                tomorrow: trimmed.tomorrow, updatedAt: now
            )
            try store.saveReview(value)
            reviewDraftCache.removeValue(forKey: reviewDate.isoString)
            reviewDraftDirty = false
            reviewDraftDate = nil
            reviewSaveGeneration += 1
            loadReview()
            maybeAutoBackup()
            showToast(value.isEmpty ? "这天的复盘已清空" : "复盘已保存")
            return true
        } catch {
            report(error)
            return false
        }
    }

    public enum ReviewPromptField: Sendable {
        case done
        case interrupted
        case tomorrow
    }

    public func loadBackups() {
        backups = store.backupFiles()
    }

    // MARK: - Feedback

    public func report(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    private func showFocusReminder(_ message: String) {
        focusReminder = message
        focusReminderWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.focusReminder = nil }
        }
        focusReminderWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
    }

    private func clearFocusReminder() {
        focusReminderWorkItem?.cancel()
        focusReminder = nil
    }

    #if DEBUG
    /// Replays the paused-nudge just before a visual-check snapshot so the
    /// transient three-second capsule is captured instead of expiring during setup.
    public func replayFocusReminderForSnapshot() {
        guard let timer = activeTimer, timer.mode == .pomodoro, timer.pauseCount > 3 else { return }
        showFocusReminder("已暂停 \(timer.pauseCount) 次 · 集中注意力，回到这一件事。")
    }
    #endif

    public func showToast(_ message: String) {
        toast = message
        toastWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.toast = nil }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
    }

    // MARK: - Dates

    public func setPlanMode(_ mode: PlanMode) {
        planMode = mode
    }

    public func recurrenceText(for task: TaskItem) -> String? {
        guard let seriesID = task.seriesID, let series = try? store.series(id: seriesID) else { return nil }
        return series.rule.summary(calendar: calendar)
    }

    public func setPlanDate(_ date: LocalDate) {
        planDate = date
        selectedTaskID = nil
        reorderingTaskID = nil
        loadPlan()
    }

    public func setWorkoutDate(_ date: LocalDate) {
        workoutDate = date
        loadWorkout()
    }

    public func setDietDate(_ date: LocalDate) {
        dietDate = date
        loadDiet()
    }

    public func setEntertainmentDate(_ date: LocalDate) {
        entertainmentDate = date
        loadEntertainment()
    }

    public func loadSavedReviews() {
        savedReviews = (try? store.recentReviews()) ?? []
    }

    public func setReviewDate(_ date: LocalDate) {
        guard date <= today else {
            showToast("未来的日子还没有记录")
            return
        }
        if date == reviewDate {
            loadReview()
            return
        }
        reviewDetailTarget = nil
        stashReviewDraft()
        reviewReturnPeriod = nil
        reviewReturnAnchor = nil
        reviewDate = date
        loadReview()
    }

    public func goToDate(_ date: LocalDate, section: AppSection) {
        self.section = section
        switch section {
        case .today:
            setPlanDate(date)
        case .workout:
            setWorkoutDate(date)
        case .diet:
            setDietDate(date)
        case .entertainment:
            setEntertainmentDate(date)
        case .data, .review:
            setReviewDate(date)
        case .home:
            break
        }
    }

    // MARK: - Tasks

    @discardableResult
    public func addTask(title: String, notes: String = "", date: LocalDate, startMinute: Int? = nil,
                        endMinute: Int? = nil, categoryID: String? = nil, priority: Priority = .none,
                        subtaskTitles: [String] = [], recurrence: RecurrenceRule? = nil) throws -> TaskItem {
        let draft = TaskDraft(title: title, notes: notes, date: date, startMinute: startMinute,
                              endMinute: endMinute, categoryID: categoryID, priority: priority,
                              subtaskTitles: subtaskTitles, recurrence: recurrence)
        let task = try store.createTask(draft)
        refresh(plan: true)
        maybeAutoBackup()
        return task
    }

    public func updateTask(_ task: TaskItem, scope: RecurrenceEditScope) throws {
        try store.updateTask(task, scope: scope)
        refresh(plan: true)
        loadWorkout()
        maybeAutoBackup()
    }

    public func toggleTask(_ task: TaskItem) {
        do {
            try store.toggleTask(id: task.id)
            refresh(plan: true)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func setTaskDone(_ task: TaskItem, done: Bool, scope: RecurrenceEditScope = .onlyThis) {
        do {
            if task.isRecurring && !done {
                // Unchecking a recurring instance affects only this occurrence.
                try store.setTaskCompletion(id: task.id, completed: done)
            } else {
                try store.setTaskCompletion(id: task.id, completed: done)
            }
            _ = scope
            refresh(plan: true)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteTask(_ task: TaskItem, scope: RecurrenceEditScope) {
        do {
            try store.deleteTask(id: task.id, scope: scope)
            if selectedTaskID == task.id { selectedTaskID = nil }
            refresh(plan: true)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deferTask(_ task: TaskItem) {
        do {
            try store.deferTask(id: task.id)
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func moveToToday(_ task: TaskItem) {
        do {
            try store.moveTaskToToday(id: task.id)
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func reschedule(_ task: TaskItem, to date: LocalDate, startMinute: Int?, endMinute: Int?) {
        do {
            try store.rescheduleTask(id: task.id, to: date, startMinute: startMinute, endMinute: endMinute)
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addSubtask(taskID: String, title: String) {
        do {
            try store.addSubtask(taskID: taskID, title: title)
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func setSubtaskDone(_ subtask: Subtask, done: Bool) {
        do {
            try store.setSubtaskDone(id: subtask.id, isDone: done)
            refresh(plan: true)
        } catch {
            report(error)
        }
    }

    public func deleteSubtask(_ subtask: Subtask) {
        do {
            try store.deleteSubtask(id: subtask.id)
            refresh(plan: true)
        } catch {
            report(error)
        }
    }

    public func openTask(_ task: TaskItem) {
        section = .today
        setPlanDate(task.date)
        selectedTaskID = task.id
    }

    public func toggleReordering(_ taskID: String) {
        reorderingTaskID = reorderingTaskID == taskID ? nil : taskID
    }

    public func samePriorityNeighbors(of taskID: String) -> [TaskItem] {
        guard let task = planTasks.first(where: { $0.id == taskID }), !task.isCompleted else { return [] }
        return planTasks.filter { !$0.isCompleted && $0.priority == task.priority }
    }

    public func canMoveTask(_ taskID: String, up: Bool) -> Bool {
        let group = samePriorityNeighbors(of: taskID)
        guard let index = group.firstIndex(where: { $0.id == taskID }) else { return false }
        return up ? index > 0 : index < group.count - 1
    }

    /// Long-press ordering only swaps inside one priority group; priority
    /// remains the primary sort key.
    public func moveTask(_ taskID: String, up: Bool) {
        let group = samePriorityNeighbors(of: taskID)
        guard let index = group.firstIndex(where: { $0.id == taskID }) else { return }
        let target = up ? index - 1 : index + 1
        guard group.indices.contains(target) else { return }
        var ids = group.map(\.id)
        ids.swapAt(index, target)
        do {
            try store.setTaskOrder(ids: ids)
            reorderingTaskID = taskID
            refresh(plan: true)
        } catch {
            report(error)
        }
    }

    public func beginAddTask(on date: LocalDate, startMinute: Int? = nil) {
        editorTaskID = nil
        editorScope = .onlyThis
        editorDraft = TaskDraft(title: "", date: date, startMinute: startMinute)
        showingTaskEditor = true
    }

    public func beginEditTask(_ task: TaskItem) {
        editorTaskID = task.id
        editorScope = .onlyThis
        let subtasks = task.subtasks.sorted { $0.sortOrder < $1.sortOrder }
        editorDraft = TaskDraft(title: task.title, notes: task.notes, date: task.date,
                                startMinute: task.startMinute, endMinute: task.endMinute,
                                categoryID: task.categoryID, priority: task.priority,
                                subtaskTitles: subtasks.map(\.title),
                                recurrence: task.seriesID.flatMap { try? store.series(id: $0) }?.rule,
                                subtaskIDs: subtasks.map(\.id))
        showingTaskEditor = true
    }

    @discardableResult
    public func saveTaskEditor() -> Bool {
        do {
            if let id = editorTaskID, var task = try store.task(id: id) {
                let hadSeries = task.seriesID != nil
                if let rule = editorDraft.recurrence {
                    if hadSeries, let seriesID = task.seriesID,
                       var series = try store.series(id: seriesID) {
                        series.rule = rule
                        try store.updateSeries(series)
                    } else {
                        try store.attachRecurrence(to: id, rule: rule)
                        task = try store.task(id: id) ?? task
                    }
                } else if hadSeries {
                    try store.detachRecurrence(taskID: id, scope: editorScope)
                    task = try store.task(id: id) ?? task
                }
                task.title = editorDraft.title
                task.notes = editorDraft.notes
                task.date = editorDraft.date
                task.startMinute = editorDraft.startMinute
                task.endMinute = editorDraft.endMinute
                task.categoryID = editorDraft.categoryID
                task.priority = editorDraft.priority
                task.subtasks = mergedEditorSubtasks(for: task)
                _ = try store.updateTask(task, scope: editorScope)
                if let seriesID = task.seriesID, var series = try store.series(id: seriesID) {
                    if let rule = editorDraft.recurrence { series.rule = rule }
                    series.title = task.title
                    series.notes = task.notes
                    series.categoryID = task.categoryID
                    series.priority = task.priority
                    series.startMinute = task.startMinute
                    series.endMinute = task.endMinute
                    series.subtaskTitles = task.subtasks.sorted { $0.sortOrder < $1.sortOrder }.map(\.title)
                    try store.updateSeries(series)
                }
                let updated = try store.task(id: id)
                if let updated { selectedTaskID = updated.id }
            } else {
                let created = try store.createTask(editorDraft)
                selectedTaskID = created.id
            }
            showingTaskEditor = false
            refresh(plan: true)
            maybeAutoBackup()
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Reconciles the editable title list with the stored subtasks. Existing
    /// rows carry their store ID through the edit session, so renaming a row
    /// keeps its identity and completion state even while other rows are
    /// deleted or appended. Rows without an ID fall back to title matching,
    /// and anything unmatched becomes a genuinely new subtask.
    private func mergedEditorSubtasks(for task: TaskItem) -> [Subtask] {
        var remaining = task.subtasks.sorted { $0.sortOrder < $1.sortOrder }
        let hasIdentity = editorDraft.subtaskIDs.count == editorDraft.subtaskTitles.count
        var result: [Subtask] = []
        for (index, rawTitle) in editorDraft.subtaskTitles.enumerated() {
            let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            if hasIdentity, let id = editorDraft.subtaskIDs[index],
               let match = remaining.firstIndex(where: { $0.id == id }) {
                let old = remaining.remove(at: match)
                result.append(Subtask(id: old.id, taskID: task.id, title: title,
                                      isDone: old.isDone, sortOrder: result.count))
            } else if let match = remaining.firstIndex(where: { $0.title == title }) {
                let old = remaining.remove(at: match)
                result.append(Subtask(id: old.id, taskID: task.id, title: title,
                                      isDone: old.isDone, sortOrder: result.count))
            } else {
                result.append(Subtask(taskID: task.id, title: title, sortOrder: result.count))
            }
        }
        return result
    }

    public func updateEditorSubtasks(_ titles: [String]) {
        let oldTitles = editorDraft.subtaskTitles
        let oldIDs = editorDraft.subtaskIDs
        let alignedIDs = oldIDs.count == oldTitles.count
            ? oldIDs
            : Array(repeating: nil, count: oldTitles.count)
        editorDraft.subtaskTitles = titles
        editorDraft.subtaskIDs = titles.indices.map { index in
            index < alignedIDs.count ? alignedIDs[index] : nil
        }
    }

    public func incompleteBeforeToday() -> [TaskItem] {
        (try? store.incompleteTasks(before: today)) ?? []
    }

    public func task(id: String) -> TaskItem? {
        (try? store.task(id: id)) ?? nil
    }

    // MARK: - Memos

    @discardableResult
    public func saveMemo(_ body: String) -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            _ = try store.addMemo(trimmed)
            refresh()
            if activeTimer != nil, focusCollapsed {
                focusCollapsed = false
            }
            return true
        } catch {
            report(error)
            return false
        }
    }

    public func deleteMemo(_ memo: Memo) {
        do {
            try store.deleteMemo(id: memo.id)
            refresh()
        } catch {
            report(error)
        }
    }

    public func convertMemo(_ memo: Memo) {
        do {
            let draft = TaskDraft(title: memo.body, date: today)
            let task = try store.convertMemoToTask(memoID: memo.id, draft: draft)
            refresh(plan: true)
            section = .today
            setPlanDate(today)
            selectedTaskID = task.id
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func openTaskForMemo(_ memo: Memo) {
        guard let id = memo.convertedTaskID, let task = task(id: id) else { return }
        section = .today
        setPlanDate(task.date)
        selectedTaskID = task.id
    }

    // MARK: - Timer

    private func recoverTimer() {
        guard var timer = try? store.loadActiveTimer() else { return }
        if timer.phase == .running {
            timer.recoverInterrupted(at: now, calendar: calendar)
            try? store.saveActiveTimer(timer)
            timerNeedsReview = true
            showToast("上次专注已暂停，确认后可继续")
        } else if timer.phase == .confirming {
            timerNeedsReview = true
        }
        activeTimer = timer
        refresh()
    }

    public func startPomodoro(task: TaskItem? = nil, minutes: Int? = nil) {
        if let minutes {
            guard (1...180).contains(minutes) else {
                showToast("番茄时长需在 1–180 分钟之间")
                return
            }
        }
        startFocus(task: task, mode: .pomodoro, minutes: minutes)
    }

    /// Open-ended focus for the "正向计时" entry; no target and no auto-stop.
    public func startStopwatch(task: TaskItem? = nil) {
        startFocus(task: task, mode: .stopwatch)
    }

    public func startFocus(task: TaskItem?, mode: FocusMode, minutes overrideMinutes: Int? = nil) {
        if let current = activeTimer {
            if current.kind == .entertainment {
                timerConflictMessage = "游戏娱乐正在计时。请先暂停正在进行的计时器，再开始专注。"
            } else {
                showToast("已有正在进行的计时，请先处理")
            }
            return
        }
        do {
            let minutes = overrideMinutes ?? preferences.plannedMinutes(for: mode)
            let planned = TimerFactory.plannedSeconds(mode: mode, minutes: minutes)
            let title = task?.title ?? (mode == .pomodoro ? "番茄钟" : "自由专注")
            let timer = TimerFactory.start(taskID: task?.id, taskTitle: title,
                                           kind: .focus, mode: mode, plannedSeconds: planned, now: now)
            try store.saveActiveTimer(timer)
            var updated = preferences
            updated.lastFocusMode = mode
            try store.savePreferences(updated)
            preferences = updated
            activeTimer = timer
            focusCollapsed = false
            refresh()
        } catch {
            report(error)
        }
    }

    public func startEntertainmentTimer() {
        guard entertainmentDate == today else {
            showToast("只能从今天开始计时")
            return
        }
        if let current = activeTimer {
            if current.kind == .focus {
                timerConflictMessage = "专注计时正在进行。请先暂停正在进行的计时器，再开始游戏娱乐。"
            } else {
                showToast("已有正在进行的计时，请先保存")
            }
            return
        }
        do {
            // The budget is a reference line, not a countdown deadline: the
            // trip continues into overtime until the user ends it.
            let timer = TimerFactory.start(taskID: nil, taskTitle: "游戏娱乐", kind: .entertainment,
                                           mode: .stopwatch, plannedSeconds: nil, now: now)
            entertainmentBudgetNotice = nil
            entertainmentNoticeUntil = nil
            try store.saveActiveTimer(timer)
            activeTimer = timer
            refresh()
            loadEntertainment()
        } catch {
            report(error)
        }
    }

    /// Freeze the current run and open the app-level confirmation dialog.
    public func requestEndEntertainment() {
        guard let timer = activeTimer, timer.kind == .entertainment else { return }
        entertainmentEndWasRunning = timer.phase == .running
        if entertainmentEndWasRunning { pauseTimer() }
        showEntertainmentEndConfirm = true
    }

    public func cancelEndEntertainment() {
        showEntertainmentEndConfirm = false
        if entertainmentEndWasRunning { resumeTimer() }
        entertainmentEndWasRunning = false
    }

    public func confirmEndEntertainment() {
        showEntertainmentEndConfirm = false
        entertainmentEndWasRunning = false
        stopEntertainmentTimer()
    }

    /// Entertainment has no task confirmation step: stopping saves the
    /// already-visible duration directly, so the page can stay on one screen.
    public func stopEntertainmentTimer() {
        guard let original = activeTimer, original.kind == .entertainment else { return }
        do {
            var timer = original
            if timer.phase == .running {
                timer.beginConfirmation(at: now, calendar: calendar)
            }
            let session = try store.finishTimer(timer, endedAt: now)
            activeTimer = nil
            entertainmentBudgetNotice = nil
            entertainmentNoticeUntil = nil
            timerNeedsReview = false
            focusCollapsed = false
            refresh()
            loadEntertainment()
            maybeAutoBackup()
            showToast("已记录娱乐时间 \(session.totalSeconds / 60) 分钟")
        } catch {
            report(error)
        }
    }

    public func pauseTimer() {
        guard var timer = activeTimer else { return }
        if timer.phase == .paused {
            timer.resume(at: now)
            clearFocusReminder()
        } else if timer.phase == .running {
            timer.pause(at: now, calendar: calendar)
            if timer.kind == .focus, timer.mode == .pomodoro,
               timer.phase == .paused, timer.pauseCount > 3 {
                showFocusReminder("已暂停 \(timer.pauseCount) 次 · 集中注意力，回到这一件事。")
            }
        }
        activeTimer = timer
        try? store.saveActiveTimer(timer)
        refresh()
    }

    public func resumeTimer() {
        guard var timer = activeTimer, timer.phase == .paused else { return }
        timer.resume(at: now)
        clearFocusReminder()
        activeTimer = timer
        try? store.saveActiveTimer(timer)
        refresh()
    }

    public func requestStopTimer() {
        guard let timer = activeTimer else { return }
        if timer.kind == .entertainment {
            stopEntertainmentTimer()
            return
        }
        var stopping = timer
        stopping.beginConfirmation(at: now, calendar: calendar)
        activeTimer = stopping
        try? store.saveActiveTimer(stopping)
        focusCollapsed = false
    }

    public func returnToTimer() {
        guard var timer = activeTimer else { return }
        timer.returnToPaused(at: now)
        activeTimer = timer
        try? store.saveActiveTimer(timer)
        focusCollapsed = false
        timerNeedsReview = false
    }

    public func updateNextStep(_ text: String) {
        guard var timer = activeTimer else { return }
        timer.setNextStep(text)
        activeTimer = timer
    }

    public func minimizeFocus() {
        focusCollapsed = true
    }

    public func acknowledgeTimerReview() {
        timerNeedsReview = false
    }

    public func reopenFocus() {
        focusCollapsed = false
        timerNeedsReview = false
    }

    public func collapseFocusForMemo() {
        guard activeTimer != nil else { return }
        focusCollapsed = true
        focusMemoFocused = true
    }

    public func saveTimer(completeTask: Bool) {
        guard let original = activeTimer else { return }
        do {
            var timer = original
            if timer.phase == .running {
                timer.beginConfirmation(at: now, calendar: calendar)
            }
            let session = try store.finishTimer(timer, endedAt: now)
            if completeTask, let taskID = timer.taskID {
                _ = try? store.setTaskCompletion(id: taskID, completed: true)
            } else if !completeTask, let taskID = timer.taskID {
                if let task = try? store.task(id: taskID), !task.isCompleted {
                    _ = try? store.deferTask(id: taskID)
                }
            }
            activeTimer = nil
            timerNeedsReview = false
            focusCollapsed = false
            focusMemoDraft = ""
            clearFocusReminder()
            refresh(plan: true)
            loadWorkout()
            loadEntertainment()
            maybeAutoBackup()
            showToast(completeTask ? "已保存并完成任务" : "已保存，\(session.totalSeconds / 60) 分钟")
        } catch {
            report(error)
        }
    }

    public var elapsedSeconds: Int {
        activeTimer?.elapsedSeconds(at: now) ?? 0
    }

    public var timerRemainingSeconds: Int? {
        activeTimer?.remainingSeconds(at: now)
    }

    public var isTimerRunning: Bool { activeTimer?.phase == .running }

    /// Shared source for the entertainment page: big number, sand, records and
    /// reminder all read this one clock.
    public func entertainmentClock(at date: Date) -> EntertainmentClock {
        let active = entertainmentDate == today && activeTimer?.kind == .entertainment
            ? activeTimer : nil
        return EntertainmentClock.make(date: entertainmentDate,
                                       budgetMinutes: entertainmentDay.budgetMinutes,
                                       sessions: entertainmentSessions,
                                       manual: manualEntertainment,
                                       activeTimer: active, at: date, calendar: calendar)
    }

    func handleTimerTickForTesting(at date: Date) {
        tick(date)
    }

    private func tick(_ date: Date) {
        if let until = entertainmentNoticeUntil, date >= until {
            entertainmentBudgetNotice = nil
            entertainmentNoticeUntil = nil
        }
        let newToday = calendar.localDate(for: date)
        if newToday != today {
            today = newToday
            if section == .home { reloadAll() }
        }
        guard var timer = activeTimer else {
            if now.timeIntervalSince(date) < 2 { now = date }
            return
        }
        now = date
        guard timer.phase == .running else { return }
        let reached = timer.heartbeat(at: date, calendar: calendar)
        activeTimer = timer
        if reached {
            try? store.saveActiveTimer(timer)
            lastPersistedHeartbeat = date
            if timer.kind == .entertainment {
                stopEntertainmentTimer()
                notifyEntertainmentFinished()
            } else {
                notifyTimerFinished(timer)
            }
            refresh()
            loadEntertainment()
        } else if date.timeIntervalSince(lastPersistedHeartbeat) >= 15 {
            lastPersistedHeartbeat = date
            try? store.saveActiveTimer(timer)
        }
        if timer.kind == .entertainment, activeTimer != nil,
           preferences.entertainmentReminderEnabled {
            checkEntertainmentReminder(at: date)
        }
    }

    private func notifyTimerFinished(_ timer: ActiveTimer) {
        if preferences.reminderEnabled {
            if let sound = NSSound(named: "Glass") { sound.play() } else { NSSound.beep() }
            NSApplication.shared.requestUserAttention(.criticalRequest)
            TimerNotifications.post(title: timer.kind == .focus ? "专注时间到了" : "娱乐时间到了",
                                    body: timer.kind == .focus ? "确认一下这次专注记录吧。" : "今天的娱乐额度已经用完。")
        }
        toast = timer.kind == .focus ? "专注时间到了，请确认本次记录" : "娱乐计时已到点"
        timerNeedsReview = true
        refresh()
    }

    private func notifyEntertainmentFinished() {
        if preferences.reminderEnabled {
            if let sound = NSSound(named: "Glass") { sound.play() } else { NSSound.beep() }
            NSApplication.shared.requestUserAttention(.criticalRequest)
            TimerNotifications.post(title: "娱乐时间到了", body: "本次倒计时已记录，先休息一下吧。")
        }
        toast = "娱乐时间到，本次已记录"
        refresh()
    }

    private func checkEntertainmentReminder(at date: Date) {
        guard preferences.entertainmentReminderEnabled else { return }
        let clock = entertainmentClock(at: date)
        guard let budget = clock.budgetSeconds else { return }
        let crossed = budget > 0 ? clock.usedSeconds >= budget : clock.usedSeconds > 0
        guard crossed, lastEntertainmentReminderDate != entertainmentDate else { return }
        lastEntertainmentReminderDate = entertainmentDate
        entertainmentBudgetNotice = "今日预算已用完，计时继续"
        entertainmentNoticeUntil = date.addingTimeInterval(5)
        if let sound = NSSound(named: "Ping") {
            sound.play()
        } else {
            NSSound.beep()
        }
        TimerNotifications.post(title: "娱乐额度已用完", body: "今天先收一收，明天再玩。")
    }

    private func handleSleep() {
        guard var timer = activeTimer, timer.phase == .running else { return }
        timer.pause(at: now, calendar: calendar)
        activeTimer = timer
        try? store.saveActiveTimer(timer)
    }

    private func handleWake() {
        // Time asleep must never count. Everything stays paused, never auto-resumed.
        if let timer = activeTimer, timer.phase == .running, timer.needsReconciliation {
            pauseTimer()
        }
        now = store.clock.now
    }

    // MARK: - Workouts

    public func createWorkoutPlan(name: String, date: LocalDate, startMinute: Int?, endMinute: Int?,
                                  templateID: String? = nil) {
        do {
            _ = try store.createWorkoutPlan(name: name, date: date, startMinute: startMinute,
                                            endMinute: endMinute, templateID: templateID)
            loadWorkout()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func updateWorkoutPlan(id: String, name: String, date: LocalDate, startMinute: Int?,
                                  endMinute: Int?) {
        do {
            try store.updateWorkoutPlanDetails(id: id, name: name, date: date,
                                               startMinute: startMinute, endMinute: endMinute)
            loadWorkout()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addExercise(planID: String, name: String) {
        do {
            let exercise = try store.addWorkoutExercise(planID: planID, name: name)
            _ = try store.addWorkoutSet(exerciseID: exercise.id, weightKg: nil, reps: nil)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func renameExercise(id: String, name: String) {
        do {
            try store.renameWorkoutExercise(id: id, name: name)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteExercise(id: String) {
        do {
            try store.deleteWorkoutExercise(id: id)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addSet(exerciseID: String, weight: Double?, reps: Int?) {
        do {
            _ = try store.addWorkoutSet(exerciseID: exerciseID, weightKg: weight, reps: reps)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func updateSet(id: String, weight: Double?, reps: Int?, done: Bool? = nil) {
        do {
            try store.updateWorkoutSet(id: id, weightKg: weight, reps: reps, isDone: done)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func setSetDone(_ set: WorkoutSet, done: Bool) {
        do {
            try store.setWorkoutSetDone(id: set.id, isDone: done)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteSet(_ set: WorkoutSet) {
        do {
            try store.deleteWorkoutSet(id: set.id)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func finishWorkout(planID: String) {
        do {
            _ = try store.finishWorkout(planID: planID)
            loadWorkout()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func removeWorkoutPlan(id: String) {
        do {
            try store.removeWorkoutPlan(id: id)
            loadWorkout()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func saveTemplate(name: String, from planID: String) {
        do {
            _ = try store.createTemplate(name: name, fromPlan: planID)
            workoutTemplates = try store.workoutTemplates()
            showToast("已保存训练模板")
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteTemplate(_ template: WorkoutTemplate) {
        do {
            try store.deleteTemplate(id: template.id)
            workoutTemplates = try store.workoutTemplates()
        } catch {
            report(error)
        }
    }

    public func saveBodyWeight(kg: Double, date: LocalDate) {
        do {
            _ = try store.setBodyWeight(date: date, kg: kg)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteBodyWeight(_ weight: BodyWeight) {
        do {
            try store.deleteBodyWeight(id: weight.id)
            loadWorkout()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    // MARK: - Diet

    public func addMeal(mealType: MealType, kind: MealKind, food: String, timeMinute: Int?,
                        servings: Int = 1) {
        do {
            _ = try store.addMeal(date: dietDate, mealType: mealType, kind: kind, food: food,
                                  timeMinute: timeMinute, servings: servings)
            loadDiet()
            if kind == .actual { addCommonFood(food) }
            refresh()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func updateMeal(id: String, mealType: MealType, kind: MealKind, food: String, timeMinute: Int?,
                           servings: Int? = nil) {
        do {
            try store.updateMeal(id: id, mealType: mealType, kind: kind, food: food,
                                 timeMinute: timeMinute, servings: servings, date: dietDate)
            loadDiet()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteMeal(_ meal: MealEntry) {
        do {
            try store.deleteMeal(id: meal.id)
            loadDiet()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func prepareCopyFromYesterday() {
        prepareCopy(from: dietDate.adding(days: -1, calendar: calendar))
    }

    public func prepareCopy(from source: LocalDate) {
        do {
            copySourceDate = source
            copyPreview = try store.mealPreview(from: source)
            showCopyPreview = true
        } catch {
            report(error)
        }
    }

    public func presentCopySourcePicker() {
        do {
            copyDates = try store.plannedMealDates(before: dietDate)
            if let first = copyDates.first {
                prepareCopy(from: first)
            } else {
                copyPreview = []
                copySourceDate = nil
                showCopyPreview = true
            }
        } catch {
            report(error)
        }
    }

    public func selectCopySource(_ date: LocalDate) {
        do {
            copySourceDate = date
            copyPreview = try store.mealPreview(from: date)
        } catch {
            report(error)
        }
    }

    public func confirmCopyPreview() {
        do {
            _ = try store.copyMeals(copyPreview, to: dietDate)
            showCopyPreview = false
            copyPreview = []
            loadDiet()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addWater(_ ml: Int) {
        do {
            _ = try store.addWater(date: dietDate, ml: ml)
            loadDiet()
            refresh()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func updateWater(_ entry: WaterEntry, ml: Int) {
        do {
            try store.updateWater(id: entry.id, ml: ml, timeMinute: entry.timeMinute, date: dietDate)
            loadDiet()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteWater(_ entry: WaterEntry) {
        do {
            try store.deleteWater(id: entry.id)
            loadDiet()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addCommonFood(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = try? store.addCommonFood(name: trimmed)
        commonFoods = (try? store.commonFoods()) ?? commonFoods
    }

    public func deleteCommonFood(_ food: CommonFood) {
        do {
            try store.deleteCommonFood(id: food.id)
            commonFoods = try store.commonFoods()
        } catch {
            report(error)
        }
    }

    public func saveWaterGoal(_ goal: Int?) {
        do {
            var updated = preferences
            updated.waterGoalML = goal
            try store.savePreferences(updated)
            preferences = updated
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    // MARK: - Entertainment

    public func saveBudgets(weekday: Int?, weekend: Int?) {
        do {
            try store.setEntertainmentBudgets(weekdayMinutes: weekday, weekendMinutes: weekend)
            entertainmentBudgets = try store.entertainmentBudgets()
            lastEntertainmentReminderDate = nil
            entertainmentBudgetNotice = nil
            entertainmentNoticeUntil = nil
            loadEntertainment()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func addEntertainmentManual(minutes: Int, note: String) {
        addEntertainmentManual(on: entertainmentDate, minutes: minutes, note: note)
    }

    public func addEntertainmentManual(on date: LocalDate, minutes: Int, note: String) {
        do {
            _ = try store.addEntertainmentManualEntry(date: date, minutes: minutes, note: note)
            if date == entertainmentDate { loadEntertainment() }
            refresh()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func updateEntertainmentManual(_ entry: EntertainmentManualEntry, minutes: Int, note: String) {
        do {
            try store.updateEntertainmentManualEntry(id: entry.id, minutes: minutes, note: note)
            loadEntertainment()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteEntertainmentManual(_ entry: EntertainmentManualEntry) {
        do {
            try store.deleteEntertainmentManualEntry(id: entry.id)
            loadEntertainment()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func setEntertainmentReminder(enabled: Bool) {
        var updated = preferences
        updated.entertainmentReminderEnabled = enabled
        savePreferences(updated)
    }

    /// Recent manual entertainment entries for the “查看历史” sheet.
    public func entertainmentHistory(days: Int = 14) -> [EntertainmentManualEntry] {
        let start = today.adding(days: -max(1, days) + 1, calendar: calendar)
        let entries = (try? store.entertainmentManualEntries(from: start, to: today)) ?? []
        return entries.sorted { $0.date > $1.date }
    }

    public func entertainmentQuickAdd(_ minutes: Int) {
        do {
            _ = try store.addEntertainmentManualEntry(date: entertainmentDate, minutes: minutes)
            loadEntertainment()
            refresh()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    // MARK: - Review & preferences

    public func saveReview(rating: Int?, content: String) {
        do {
            try store.saveReview(DailyReview(date: reviewDate, rating: rating,
                                             content: content, updatedAt: now))
            loadReview()
            maybeAutoBackup()
            showToast("复盘已保存")
        } catch {
            report(error)
        }
    }

    /// Opens the standalone daily-review page on a specific date. The
    /// data/settings page only links here; it no longer embeds an editor.
    public func openDailyReview(date: LocalDate) {
        setReviewDate(date)
        setReviewPeriod(.day)
        section = .review
    }

    public func setReviewPeriod(_ period: ReviewPeriod) {
        let previous = reviewPeriod
        let preferLastWeek = period == .week && previous == .day
            && reviewDate == today && today.weekdayIndex(calendar: calendar) == 0
        reviewDetailTarget = nil
        stashReviewDraft()
        reviewReturnPeriod = nil
        reviewReturnAnchor = nil
        reviewPeriod = period
        if preferLastWeek {
            reviewDate = today.adding(days: -1, calendar: calendar)
        }
        loadReview()
    }

    public func setReviewWeekToCurrent() {
        reviewDetailTarget = nil
        stashReviewDraft()
        reviewReturnPeriod = nil
        reviewReturnAnchor = nil
        reviewPeriod = .week
        reviewDate = today
        loadReview()
    }

    public func shiftReview(by delta: Int) {
        let candidate: LocalDate
        switch reviewPeriod {
        case .day:
            candidate = reviewDate.adding(days: delta, calendar: calendar)
        case .week:
            candidate = reviewDate.adding(days: 7 * delta, calendar: calendar)
        case .month:
            candidate = reviewDate.adding(months: delta, calendar: calendar)
        }
        guard candidate <= today else { return }
        switch reviewPeriod {
        case .week:
            guard calendar.startOfWeek(containing: candidate)
                <= calendar.startOfWeek(containing: today) else { return }
        case .month:
            guard calendar.startOfMonth(containing: candidate)
                <= calendar.startOfMonth(containing: today) else { return }
        default: break
        }
        setReviewDate(candidate)
    }

    public func openReviewDay(_ date: LocalDate, parentPeriod: ReviewPeriod,
                              parentAnchor: LocalDate) {
        guard date <= today else { return }
        reviewDetailTarget = nil
        stashReviewDraft()
        if reviewReturnPeriod == nil {
            reviewReturnPeriod = parentPeriod
            reviewReturnAnchor = parentAnchor
        }
        reviewPeriod = .day
        reviewDate = date
        loadReview()
    }

    public func returnFromReviewDay() {
        guard let period = reviewReturnPeriod, let anchor = reviewReturnAnchor else {
            setReviewDate(today)
            return
        }
        reviewDetailTarget = nil
        stashReviewDraft()
        reviewPeriod = period
        reviewDate = anchor
        reviewReturnPeriod = nil
        reviewReturnAnchor = nil
        loadReview()
    }

    public func changeAppearance(_ appearance: Appearance) {
        guard appearance != preferences.appearance else { return }
        var updated = preferences
        updated.appearance = appearance
        savePreferences(updated)
        showAppearanceRestartAlert = true
    }

    /// Explicit user-confirmed restart from the appearance alert. Keeps the data
    /// directory and command line arguments by relaunching the same bundle.
    public func restartApplication() {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = ["-n", bundleURL.path]
            try? process.run()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NSApplication.shared.terminate(nil)
        }
    }

    /// Sends one immediate reminder through the same path used at timer end.
    /// The in-app toast is the fallback when macOS notifications are denied.
    public func sendTestReminder() {
        guard preferences.reminderEnabled else {
            showToast("结束提醒已关闭，请先打开")
            return
        }
        if let sound = NSSound(named: "Glass") { sound.play() } else { NSSound.beep() }
        NSApplication.shared.requestUserAttention(.criticalRequest)
        TimerNotifications.post(title: "锚点 · 提醒测试",
                                body: "到点时会像这样提醒你，不会自动勾选任务。")
        showToast("提醒已发送，请查看右上角通知")
    }

    public func savePreferences(_ updated: Preferences) {
        do {
            try store.savePreferences(updated)
            preferences = updated
            refresh()
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    @discardableResult
    public func addCategory(name: String, colorHex: String) -> TaskCategory? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let existing = categories.first(where: {
            $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) {
            return existing
        }
        do {
            let created = try store.addCategory(name: trimmed, colorHex: colorHex)
            categories = try store.categories()
            maybeAutoBackup()
            return categories.first(where: { $0.id == created.id })
                ?? categories.first(where: { $0.name == trimmed })
        } catch {
            report(error)
            return nil
        }
    }

    public func renameCategory(id: String, name: String) {
        do {
            try store.renameCategory(id: id, name: name)
            categories = try store.categories()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    public func deleteCategory(id: String) {
        do {
            try store.deleteCategory(id: id)
            categories = try store.categories()
            refresh(plan: true)
            maybeAutoBackup()
        } catch {
            report(error)
        }
    }

    // MARK: - Backup & export

    public func createManualBackup() {
        do {
            let inspection = try store.createBackup(kind: .manual)
            loadBackups()
            backupNotice = "已备份：\(inspection.summaryText)"
            showToast("已创建手动备份")
        } catch {
            report(error)
        }
    }

    public func maybeAutoBackup() {
        guard preferences.autoBackupEnabled else { return }
        do {
            if try store.performAutoBackupIfNeeded() != nil {
                loadBackups()
            }
        } catch {
            backupNotice = "自动备份失败：\(error.localizedDescription)"
        }
    }

    public func restore(_ inspection: BackupInspection, allowPendingTimer: Bool) {
        do {
            let report = try store.restore(from: inspection.url, allowPendingTimer: allowPendingTimer)
            restorePreview = nil
            activeTimer = nil
            timerNeedsReview = false
            backupNotice = "已恢复 \(report.preRestoreIsValid ? "，恢复前副本可用" : "（原数据文件无法验证，已原样保留）")"
            reloadAll()
            showToast(report.summaryText)
        } catch {
            report(error)
        }
    }

    public func exportCSV(to directory: URL) {
        do {
            let result = try store.exportCSV(to: directory)
            showToast(result.summaryText)
        } catch {
            report(error)
        }
    }

    public func setDataTab(_ tab: DataTab) {
        dataTab = tab
        reviewDetailTarget = nil
        if tab == .preferences { loadBackups() }
    }
}
