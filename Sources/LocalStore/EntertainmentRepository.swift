import DayCore
import Foundation

extension LocalStore {
    // MARK: - Budget

    public func entertainmentBudgets() throws -> EntertainmentBudgets {
        guard let row = try requireDatabase().query(
            "SELECT * FROM entertainment_budgets WHERE singleton = 1 LIMIT 1").first else {
            return EntertainmentBudgets()
        }
        return EntertainmentBudgets(weekdayMinutes: row.int("weekday_minutes"),
                                    weekendMinutes: row.int("weekend_minutes"))
    }

    /// nil keeps "never set" distinct from a budget of zero.
    public func setEntertainmentBudgets(weekdayMinutes: Int?, weekendMinutes: Int?,
                                        now: Date? = nil) throws {
        if let weekdayMinutes, weekdayMinutes < 0 {
            throw StoreError.validation(EntertainmentValidationError.invalidBudget.localizedDescription)
        }
        if let weekendMinutes, weekendMinutes < 0 {
            throw StoreError.validation(EntertainmentValidationError.invalidBudget.localizedDescription)
        }
        if weekdayMinutes == nil && weekendMinutes == nil {
            try requireDatabase().run("DELETE FROM entertainment_budgets")
            markChanged()
            return
        }
        try requireDatabase().run("""
        INSERT INTO entertainment_budgets (singleton, weekday_minutes, weekend_minutes) VALUES (1, ?, ?)
        ON CONFLICT(singleton) DO UPDATE SET weekday_minutes = excluded.weekday_minutes,
            weekend_minutes = excluded.weekend_minutes
        """, [weekdayMinutes, weekendMinutes])
        markChanged()
    }

    // MARK: - Manual entries

    public func entertainmentManualEntries(on date: LocalDate) throws -> [EntertainmentManualEntry] {
        try requireDatabase().query(
            "SELECT * FROM entertainment_manual WHERE date = ? ORDER BY created_at, rowid",
            [date.isoString]).map { try makeManual($0) }
    }

    public func entertainmentManualEntries(from start: LocalDate, to end: LocalDate) throws -> [EntertainmentManualEntry] {
        try requireDatabase().query(
            "SELECT * FROM entertainment_manual WHERE date >= ? AND date <= ? ORDER BY date, created_at, rowid",
            [start.isoString, end.isoString]).map { try makeManual($0) }
    }

    public func allEntertainmentManualEntries() throws -> [EntertainmentManualEntry] {
        try requireDatabase().query("SELECT * FROM entertainment_manual ORDER BY date, created_at")
            .map { try makeManual($0) }
    }

    private func makeManual(_ row: SQLRow) throws -> EntertainmentManualEntry {
        guard let id = row.string("id"), let date = localDate(from: row.string("date")),
              let minutes = row.int("minutes") else {
            throw StoreError.unavailable("娱乐记录损坏")
        }
        return EntertainmentManualEntry(id: id, date: date, minutes: minutes,
                                        note: row.string("note") ?? "",
                                        createdAt: self.date(fromStamp: row.string("created_at")) ?? now)
    }

    @discardableResult
    public func addEntertainmentManualEntry(date: LocalDate, minutes: Int, note: String = "",
                                            now: Date? = nil) throws -> EntertainmentManualEntry {
        guard minutes > 0 else {
            throw StoreError.validation(EntertainmentValidationError.invalidMinutes.localizedDescription)
        }
        let entry = EntertainmentManualEntry(date: date, minutes: minutes,
                                             note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                             createdAt: now ?? self.now)
        try requireDatabase().run(
            "INSERT INTO entertainment_manual (id, date, minutes, note, created_at) VALUES (?, ?, ?, ?, ?)",
            [entry.id, date.isoString, minutes, entry.note, stamp(entry.createdAt)])
        markChanged()
        return entry
    }

    public func updateEntertainmentManualEntry(id: String, minutes: Int, note: String,
                                               date: LocalDate? = nil, now: Date? = nil) throws {
        guard minutes > 0 else {
            throw StoreError.validation(EntertainmentValidationError.invalidMinutes.localizedDescription)
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let date {
            try requireDatabase().run(
                "UPDATE entertainment_manual SET date = ?, minutes = ?, note = ? WHERE id = ?",
                [date.isoString, minutes, trimmed, id])
        } else {
            try requireDatabase().run("UPDATE entertainment_manual SET minutes = ?, note = ? WHERE id = ?",
                                      [minutes, trimmed, id])
        }
        markChanged()
    }

    public func deleteEntertainmentManualEntry(id: String) throws {
        try requireDatabase().run("DELETE FROM entertainment_manual WHERE id = ?", [id])
        markChanged()
    }

    // MARK: - Day summary

    public func entertainmentDay(on date: LocalDate, activeTimer: ActiveTimer? = nil,
                                 now: Date? = nil) throws -> EntertainmentDay {
        let budgets = try entertainmentBudgets()
        let budget = budgets.budget(for: date, calendar: calendar)
        let sessions = try sessions(on: date, kind: .entertainment)
        let manual = try entertainmentManualEntries(on: date)
        let timestamp = now ?? self.now
        let used = EntertainmentMath.liveUsedMinutes(on: date, sessions: sessions, manual: manual,
                                                     activeTimer: activeTimer, now: timestamp,
                                                     calendar: calendar)
        return EntertainmentDay(date: date, budgetMinutes: budget, usedMinutes: used,
                                state: EntertainmentMath.state(budget: budget, used: used))
    }

    /// Today's entertainment seconds, used by the running timer card and reminder logic.
    public func entertainmentSeconds(on date: LocalDate, activeTimer: ActiveTimer? = nil,
                                     now: Date? = nil) throws -> Int {
        let sessions = try sessions(on: date, kind: .entertainment)
        var seconds = sessions.reduce(0) { $0 + $1.seconds(on: date) }
        if let activeTimer, activeTimer.kind == .entertainment {
            seconds += activeTimer.seconds(on: date, at: now ?? self.now, calendar: calendar)
        }
        return seconds
    }
}
