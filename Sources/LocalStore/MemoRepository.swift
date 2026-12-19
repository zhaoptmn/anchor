import DayCore
import Foundation

extension LocalStore {
    // MARK: - Notes

    public func memos(limit: Int = 50) throws -> [Memo] {
        try requireDatabase().query(
            "SELECT * FROM memos ORDER BY created_at DESC LIMIT ?", [limit]).map { row in
            Memo(id: row.string("id") ?? "",
                 body: row.string("body") ?? "",
                 createdAt: date(fromStamp: row.string("created_at")) ?? now,
                 updatedAt: date(fromStamp: row.string("updated_at")) ?? now,
                 convertedTaskID: row.string("converted_task_id"))
        }
    }

    public func memo(id: String) throws -> Memo? {
        try requireDatabase().query("SELECT * FROM memos WHERE id = ? LIMIT 1", [id]).first.map { row in
            Memo(id: row.string("id") ?? "",
                 body: row.string("body") ?? "",
                 createdAt: date(fromStamp: row.string("created_at")) ?? now,
                 updatedAt: date(fromStamp: row.string("updated_at")) ?? now,
                 convertedTaskID: row.string("converted_task_id"))
        }
    }

    @discardableResult
    public func addMemo(_ body: String, now: Date? = nil) throws -> Memo {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation("备忘内容不能为空") }
        let timestamp = now ?? self.now
        let memo = Memo(body: trimmed, createdAt: timestamp, updatedAt: timestamp)
        try requireDatabase().run(
            "INSERT INTO memos (id, body, created_at, updated_at, converted_task_id) VALUES (?, ?, ?, ?, NULL)",
            [memo.id, memo.body, stamp(timestamp), stamp(timestamp)])
        markChanged()
        return memo
    }

    public func updateMemo(id: String, body: String, now: Date? = nil) throws {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation("备忘内容不能为空") }
        try requireDatabase().run("UPDATE memos SET body = ?, updated_at = ? WHERE id = ?",
                                  [trimmed, stamp(now ?? self.now), id])
        markChanged()
    }

    public func deleteMemo(id: String) throws {
        try requireDatabase().run("DELETE FROM memos WHERE id = ?", [id])
        markChanged()
    }

    /// Creates a task from a note exactly once. Repeated taps return the existing task.
    @discardableResult
    public func convertMemoToTask(memoID: String, draft: TaskDraft, now: Date? = nil) throws -> TaskItem {
        guard let memo = try memo(id: memoID) else { throw StoreError.notFound("备忘") }
        if let existingID = memo.convertedTaskID, let existing = try task(id: existingID) {
            return existing
        }
        var adjusted = draft
        if adjusted.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            adjusted.title = memo.body
        }
        let created = try createTask(adjusted, now: now)
        try requireDatabase().run("UPDATE memos SET converted_task_id = ?, updated_at = ? WHERE id = ?",
                                  [created.id, stamp(now ?? self.now), memoID])
        markChanged()
        return created
    }

    /// Notes that mention "后天" are not scheduled automatically; the UI decides.
    public func unconvertedMemos(limit: Int = 50) throws -> [Memo] {
        try memos(limit: limit).filter { $0.convertedTaskID == nil }
    }

    // MARK: - Timer

    public func saveActiveTimer(_ timer: ActiveTimer) throws {
        let payload = String(decoding: try JSONEncoder().encode(timer), as: UTF8.self)
        try requireDatabase().run("""
        INSERT INTO active_timer (singleton, payload_json, updated_at) VALUES (1, ?, ?)
        ON CONFLICT(singleton) DO UPDATE SET payload_json = excluded.payload_json, updated_at = excluded.updated_at
        """, [payload, stamp(now)])
        markChanged()
    }

    public func loadActiveTimer() throws -> ActiveTimer? {
        guard let row = try requireDatabase().query(
            "SELECT payload_json FROM active_timer WHERE singleton = 1 LIMIT 1").first,
              let json = row.string("payload_json") else { return nil }
        return try? JSONDecoder().decode(ActiveTimer.self, from: Data(json.utf8))
    }

    public func clearActiveTimer() throws {
        try requireDatabase().run("DELETE FROM active_timer")
        markChanged()
    }

    @discardableResult
    public func saveSession(_ session: FocusSession, now: Date? = nil) throws -> FocusSession {
        let encoder = JSONEncoder()
        let segments = String(decoding: try encoder.encode(session.segments), as: UTF8.self)
        try requireDatabase().run("""
        INSERT INTO focus_sessions (id, task_id, task_title, kind, mode, planned_seconds, started_at,
                                    ended_at, segments_json, next_step, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET task_title = excluded.task_title, ended_at = excluded.ended_at,
            segments_json = excluded.segments_json, next_step = excluded.next_step
        """, [session.id, session.taskID, session.taskTitle, session.kind.rawValue,
              session.mode.rawValue, session.plannedSeconds, stamp(session.startedAt),
              stamp(session.endedAt), segments, session.nextStep, stamp(now ?? self.now)])
        markChanged()
        return session
    }

    /// Ends the active timer exactly once and clears it. The stored id makes this idempotent.
    @discardableResult
    public func finishTimer(_ timer: ActiveTimer, endedAt: Date, now: Date? = nil) throws -> FocusSession {
        let session = timer.makeSession(endedAt: endedAt, calendar: calendar)
        let db = try requireDatabase()
        try db.transaction {
            let encoder = JSONEncoder()
            let segments = String(decoding: try encoder.encode(session.segments), as: UTF8.self)
            try db.run("""
            INSERT INTO focus_sessions (id, task_id, task_title, kind, mode, planned_seconds, started_at,
                                        ended_at, segments_json, next_step, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET ended_at = excluded.ended_at, segments_json = excluded.segments_json
            """, [session.id, session.taskID, session.taskTitle, session.kind.rawValue,
                  session.mode.rawValue, session.plannedSeconds, stamp(session.startedAt),
                  stamp(session.endedAt), segments, session.nextStep, stamp(now ?? self.now)])
            try db.run("DELETE FROM active_timer")
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
        }
        return session
    }

    public func session(id: String) throws -> FocusSession? {
        guard let row = try requireDatabase().query(
            "SELECT * FROM focus_sessions WHERE id = ? LIMIT 1", [id]).first else { return nil }
        return try makeSession(row)
    }

    private func makeSession(_ row: SQLRow) throws -> FocusSession {
        guard let id = row.string("id"),
              let title = row.string("task_title"),
              let kind = TimerKind(rawValue: row.string("kind") ?? ""),
              let mode = FocusMode(rawValue: row.string("mode") ?? ""),
              let startedAt = date(fromStamp: row.string("started_at")),
              let endedAt = date(fromStamp: row.string("ended_at")) else {
            throw StoreError.unavailable("专注记录损坏")
        }
        let segments: [TimeSegment]
        if let json = row.string("segments_json"), let data = json.data(using: .utf8) {
            segments = (try? JSONDecoder().decode([TimeSegment].self, from: data)) ?? []
        } else {
            segments = []
        }
        return FocusSession(id: id, taskID: row.string("task_id"), taskTitle: title,
                            kind: kind, mode: mode, plannedSeconds: row.int("planned_seconds"),
                            startedAt: startedAt, endedAt: endedAt, segments: segments,
                            nextStep: row.string("next_step") ?? "",
                            createdAt: date(fromStamp: row.string("created_at")) ?? startedAt)
    }

    public func allSessions() throws -> [FocusSession] {
        try requireDatabase().query("SELECT * FROM focus_sessions ORDER BY started_at DESC")
            .map { try makeSession($0) }
    }

    /// Sessions with at least one segment on the given local day.
    public func sessions(on date: LocalDate, kind: TimerKind? = nil) throws -> [FocusSession] {
        let all = try allSessions()
        return all.filter { session in
            guard kind == nil || session.kind == kind else { return false }
            return session.segments.contains { $0.localDate == date }
        }
    }

    public func sessions(from start: LocalDate, to end: LocalDate, kind: TimerKind? = nil) throws -> [FocusSession] {
        try allSessions().filter { session in
            guard kind == nil || session.kind == kind else { return false }
            return session.segments.contains { $0.localDate >= start && $0.localDate <= end }
        }
    }

    public func focusSeconds(on date: LocalDate) throws -> Int? {
        let matching = try sessions(on: date, kind: .focus)
        guard !matching.isEmpty else { return nil }
        return matching.reduce(0) { $0 + $1.seconds(on: date) }
    }

    public func lastNextStep(taskID: String, before date: LocalDate) throws -> String? {
        try allSessions()
            .filter { $0.taskID == taskID && !$0.nextStep.isEmpty && $0.segments.contains { $0.localDate <= date } }
            .sorted { $0.createdAt > $1.createdAt }
            .first?.nextStep
    }

    public func lastNextStepText() throws -> String? {
        try allSessions().first(where: { !$0.nextStep.isEmpty })?.nextStep
    }
}
