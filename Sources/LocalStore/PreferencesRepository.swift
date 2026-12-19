import DayCore
import Foundation

extension LocalStore {
    // MARK: - Preferences

    public func preferences() throws -> Preferences {
        guard let row = try requireDatabase().query(
            "SELECT value FROM preferences WHERE key = 'app' LIMIT 1").first,
              let json = row.string("value"), let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Preferences.self, from: data) else {
            return PreferenceDefaults.current
        }
        return decoded
    }

    public func savePreferences(_ preferences: Preferences) throws {
        guard PreferenceDefaults.focusMinuteRange.contains(preferences.defaultFocusMinutes) else {
            throw StoreError.validation(PreferencesError.invalidMinutes.localizedDescription)
        }
        guard PreferenceDefaults.focusMinuteRange.contains(preferences.countdownMinutes),
              PreferenceDefaults.focusMinuteRange.contains(preferences.pomodoroMinutes) else {
            throw StoreError.validation(PreferencesError.invalidMinutes.localizedDescription)
        }
        if let goal = preferences.waterGoalML, goal <= 0 {
            throw StoreError.validation(PreferencesError.invalidWaterGoal.localizedDescription)
        }
        let json = String(decoding: try JSONEncoder().encode(preferences), as: UTF8.self)
        try requireDatabase().run("""
        INSERT INTO preferences (key, value) VALUES ('app', ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        """, [json])
        markChanged()
    }

    public func updatePreferences(_ mutate: (inout Preferences) -> Void) throws -> Preferences {
        var current = try preferences()
        mutate(&current)
        try savePreferences(current)
        return current
    }

    // MARK: - Categories

    public func categories() throws -> [TaskCategory] {
        try requireDatabase().query("SELECT * FROM categories ORDER BY sort_order, name").map { row in
            TaskCategory(id: row.string("id") ?? UUID().uuidString,
                         name: row.string("name") ?? "",
                         colorHex: row.string("color_hex") ?? "#2F7BF5",
                         sortOrder: row.int("sort_order") ?? 0)
        }
    }

    @discardableResult
    public func addCategory(name: String, colorHex: String = "#2F7BF5",
                            now: Date? = nil) throws -> TaskCategory {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.validation(PreferencesError.emptyCategoryName.localizedDescription)
        }
        let categories = try self.categories()
        guard !categories.contains(where: { $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            throw StoreError.validation(PreferencesError.duplicateCategoryName.localizedDescription)
        }
        let category = TaskCategory(name: trimmed, colorHex: colorHex, sortOrder: categories.count)
        try requireDatabase().run(
            "INSERT INTO categories (id, name, color_hex, sort_order) VALUES (?, ?, ?, ?)",
            [category.id, category.name, category.colorHex, category.sortOrder])
        markChanged()
        return category
    }

    public func renameCategory(id: String, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.validation(PreferencesError.emptyCategoryName.localizedDescription)
        }
        let others = try categories().filter { $0.id != id }
        guard !others.contains(where: { $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            throw StoreError.validation(PreferencesError.duplicateCategoryName.localizedDescription)
        }
        try requireDatabase().run("UPDATE categories SET name = ? WHERE id = ?", [trimmed, id])
        markChanged()
    }

    /// Deleting a category never deletes tasks; their category becomes empty.
    public func deleteCategory(id: String) throws {
        try requireDatabase().run("DELETE FROM categories WHERE id = ?", [id])
        markChanged()
    }

    // MARK: - Daily review

    public func review(on date: LocalDate) throws -> DailyReview? {
        guard let row = try requireDatabase().query(
            "SELECT * FROM reviews WHERE date = ? LIMIT 1", [date.isoString]).first else { return nil }
        return review(from: row, fallbackDate: date)
    }

    /// Every saved non-empty review, newest first.
    public func recentReviews(limit: Int = 60) throws -> [DailyReview] {
        let reviews = try requireDatabase().query(
            "SELECT * FROM reviews ORDER BY date DESC LIMIT ?", [limit]).map { row in
                review(from: row, fallbackDate: nowLocalDate)
            }
        return reviews.sorted { $0.date > $1.date }
    }

    private var nowLocalDate: LocalDate {
        calendar.localDate(for: now)
    }

    public func reviews(from start: LocalDate, to end: LocalDate) throws -> [DailyReview] {
        try requireDatabase().query(
            "SELECT * FROM reviews WHERE date >= ? AND date <= ? ORDER BY date",
            [start.isoString, end.isoString]).map { row in
            review(from: row, fallbackDate: start)
        }
    }

    private func review(from row: SQLRow, fallbackDate: LocalDate) -> DailyReview {
        DailyReview(date: LocalDate.parse(row.string("date") ?? "") ?? fallbackDate,
                    rating: row.int("rating"),
                    content: row.string("content") ?? "",
                    done: row.string("done") ?? "",
                    interrupted: row.string("interrupted") ?? "",
                    tomorrow: row.string("tomorrow") ?? "",
                    updatedAt: date(fromStamp: row.string("updated_at")) ?? now)
    }

    /// An empty review clears the record instead of storing blank text.
    public func saveReview(_ review: DailyReview, now: Date? = nil) throws {
        var value = review
        value.rating = ReviewRating.normalized(value.rating)
        value.content = value.content.trimmingCharacters(in: .whitespacesAndNewlines)
        value.done = value.done.trimmingCharacters(in: .whitespacesAndNewlines)
        value.interrupted = value.interrupted.trimmingCharacters(in: .whitespacesAndNewlines)
        value.tomorrow = value.tomorrow.trimmingCharacters(in: .whitespacesAndNewlines)
        value.updatedAt = now ?? self.now
        if value.isEmpty {
            try requireDatabase().run("DELETE FROM reviews WHERE date = ?", [review.date.isoString])
            markChanged()
            return
        }
        try requireDatabase().run("""
        INSERT INTO reviews (date, rating, content, done, interrupted, tomorrow, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(date) DO UPDATE SET rating = excluded.rating,
            content = excluded.content, done = excluded.done,
            interrupted = excluded.interrupted, tomorrow = excluded.tomorrow,
            updated_at = excluded.updated_at
        """, [review.date.isoString, value.rating, value.content,
              value.done, value.interrupted, value.tomorrow, stamp(value.updatedAt)])
        markChanged()
    }

    // MARK: - Summaries

    public func daySummary(on date: LocalDate, activeTimer: ActiveTimer? = nil,
                           now: Date? = nil) throws -> DaySummary {
        let tasks = try tasks(on: date)
        let sessions = try allSessions()
        let workouts = try workoutPlans(on: date, includeCancelled: true)
        let meals = try meals(on: date)
        let water = try waterEntries(on: date)
        let manual = try entertainmentManualEntries(on: date)
        return SummaryBuilder.day(date, calendar: calendar, tasks: tasks, sessions: sessions,
                                  workouts: workouts, meals: meals, water: water,
                                  manualEntertainment: manual,
                                  liveActiveTimer: activeTimer, now: now ?? self.now)
    }

    public func periodSummary(from start: LocalDate, to end: LocalDate,
                              activeTimer: ActiveTimer? = nil, now: Date? = nil) throws -> PeriodSummary {
        let tasks = try allTasks()
        let sessions = try allSessions()
        let workouts = try workoutPlans(from: start, to: end, includeCancelled: true)
        let meals = try meals(from: start, to: end)
        let water = try waterEntries(from: start, to: end)
        let manual = try entertainmentManualEntries(from: start, to: end)
        return SummaryBuilder.period(start: start, end: end, calendar: calendar,
                                     tasks: tasks, sessions: sessions, workouts: workouts,
                                     meals: meals, water: water, manualEntertainment: manual,
                                     liveActiveTimer: activeTimer, now: now ?? self.now)
    }

    public func weekSummary(containing date: LocalDate, activeTimer: ActiveTimer? = nil) throws -> PeriodSummary {
        let start = calendar.startOfWeek(containing: date)
        return try periodSummary(from: start, to: start.adding(days: 6, calendar: calendar),
                                 activeTimer: activeTimer)
    }

    public func monthSummary(containing date: LocalDate, activeTimer: ActiveTimer? = nil) throws -> PeriodSummary {
        let start = calendar.startOfMonth(containing: date)
        let end = calendar.endOfMonth(containing: date)
        return try periodSummary(from: start, to: end, activeTimer: activeTimer)
    }
}
