import DayCore
import Foundation

extension LocalStore {
    // MARK: - Reading

    public func task(id: String) throws -> TaskItem? {
        let rows = try requireDatabase().query("SELECT * FROM tasks WHERE id = ? LIMIT 1", [id])
        guard let row = rows.first else { return nil }
        var task = try makeTask(row)
        task.subtasks = try loadSubtasks(taskID: task.id)
        return task
    }

    public func tasks(on date: LocalDate) throws -> [TaskItem] {
        try materializeSeries(for: date)
        return try queryTasks(whereSQL: "date = ?", params: [date.isoString])
    }

    public func tasks(from start: LocalDate, to end: LocalDate) throws -> [TaskItem] {
        try ensureSeriesOccurrences(from: start, to: end)
        return try queryTasks(whereSQL: "date >= ? AND date <= ?",
                              params: [start.isoString, end.isoString],
                              orderBy: "date, priority DESC, sort_order, created_at")
    }

    public func allTasks() throws -> [TaskItem] {
        try queryTasks(whereSQL: "1 = 1", params: [])
    }

    /// Incomplete tasks strictly before the given date. They keep their original date.
    public func incompleteTasks(before date: LocalDate) throws -> [TaskItem] {
        try queryTasks(whereSQL: "date < ? AND completed_at IS NULL", params: [date.isoString])
    }

    public func incompleteTasks(on date: LocalDate) throws -> [TaskItem] {
        try tasks(on: date).filter { !$0.isCompleted }
    }

    public func tasksLinked(toWorkout planID: String) throws -> [TaskItem] {
        try queryTasks(whereSQL: "workout_plan_id = ?", params: [planID])
    }

    public func task(seriesID: String, occurrence: LocalDate) throws -> TaskItem? {
        let rows = try requireDatabase().query(
            "SELECT * FROM tasks WHERE series_id = ? AND occurrence_date = ? LIMIT 1",
            [seriesID, occurrence.isoString])
        guard let row = rows.first else { return nil }
        var task = try makeTask(row)
        task.subtasks = try loadSubtasks(taskID: task.id)
        return task
    }

    private func queryTasks(whereSQL: String, params: [Any?],
                            orderBy: String = "priority DESC, sort_order, created_at") throws -> [TaskItem] {
        let rows = try requireDatabase().query(
            "SELECT * FROM tasks WHERE \(whereSQL) ORDER BY \(orderBy)",
            params)
        var tasks = try rows.map { try makeTask($0) }
        let subtasks = try allSubtasks()
        var grouped: [String: [Subtask]] = [:]
        for subtask in subtasks {
            grouped[subtask.taskID, default: []].append(subtask)
        }
        for index in tasks.indices {
            tasks[index].subtasks = grouped[tasks[index].id] ?? []
        }
        return tasks
    }

    private func allSubtasks() throws -> [Subtask] {
        try requireDatabase().query("SELECT * FROM subtasks ORDER BY sort_order, rowid").map { row in
            Subtask(id: row.string("id") ?? UUID().uuidString,
                    taskID: row.string("task_id") ?? "",
                    title: row.string("title") ?? "",
                    isDone: row.bool("is_done"),
                    sortOrder: row.int("sort_order") ?? 0)
        }
    }

    private func loadSubtasks(taskID: String) throws -> [Subtask] {
        try requireDatabase().query(
            "SELECT * FROM subtasks WHERE task_id = ? ORDER BY sort_order, rowid", [taskID]).map { row in
            Subtask(id: row.string("id") ?? UUID().uuidString,
                    taskID: row.string("task_id") ?? taskID,
                    title: row.string("title") ?? "",
                    isDone: row.bool("is_done"),
                    sortOrder: row.int("sort_order") ?? 0)
        }
    }

    internal func makeTask(_ row: SQLRow) throws -> TaskItem {
        guard let id = row.string("id"),
              let title = row.string("title"),
              let taskDate = localDate(from: row.string("date")) else {
            throw StoreError.unavailable("任务记录损坏")
        }
        let createdAt = date(fromStamp: row.string("created_at")) ?? now
        return TaskItem(
            id: id,
            title: title,
            notes: row.string("notes") ?? "",
            date: taskDate,
            startMinute: row.int("start_minute"),
            endMinute: row.int("end_minute"),
            categoryID: row.string("category_id"),
            priority: Priority(rawValue: row.int("priority") ?? 0) ?? .none,
            completedAt: date(fromStamp: row.string("completed_at")),
            createdAt: createdAt,
            updatedAt: date(fromStamp: row.string("updated_at")) ?? createdAt,
            seriesID: row.string("series_id"),
            occurrenceDate: localDate(from: row.string("occurrence_date")),
            workoutPlanID: row.string("workout_plan_id"),
            memoID: row.string("memo_id"),
            deferredAt: date(fromStamp: row.string("deferred_at")),
            movedFromDate: localDate(from: row.string("moved_from_date")),
            sortOrder: row.int("sort_order") ?? 0,
            subtasks: [])
    }

    // MARK: - Writing

    @discardableResult
    public func createTask(_ draft: TaskDraft, now: Date? = nil) throws -> TaskItem {
        let timestamp = now ?? self.now
        try TaskValidator.validate(draft)
        guard let title = TaskValidator.normalizedTitle(draft.title) else {
            throw StoreError.validation(TaskValidationError.emptyTitle.localizedDescription)
        }
        if let rule = draft.recurrence, rule.endDate != nil, rule.startDate > rule.endDate! {
            throw StoreError.validation("重复结束日期不能早于开始日期")
        }
        let db = try requireDatabase()
        let taskID = UUID().uuidString
        var seriesID: String?
        if let rule = draft.recurrence {
            var normalizedRule = rule
            normalizedRule.startDate = draft.date
            if let end = normalizedRule.endDate, end < draft.date {
                throw StoreError.validation("重复结束日期不能早于开始日期")
            }
            let newSeries = RecurringSeries(
                id: UUID().uuidString, title: title, notes: draft.notes,
                categoryID: draft.categoryID, priority: draft.priority,
                startMinute: draft.startMinute, endMinute: draft.endMinute,
                subtaskTitles: draft.subtaskTitles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty },
                rule: normalizedRule, createdAt: timestamp, updatedAt: timestamp)
            try insertSeries(newSeries)
            seriesID = newSeries.id
            try materialize(series: newSeries, on: draft.date, now: timestamp)
            markChanged()
            if let created = try self.task(seriesID: newSeries.id, occurrence: draft.date) {
                return created
            }
            throw StoreError.writeFailed("重复任务创建后未能生成当天实例")
        }

        let newTask = TaskItem(id: taskID, title: title, notes: draft.notes, date: draft.date,
                            startMinute: draft.startMinute, endMinute: draft.endMinute,
                            categoryID: draft.categoryID, priority: draft.priority,
                            createdAt: timestamp, updatedAt: timestamp,
                            seriesID: seriesID, occurrenceDate: nil,
                            subtasks: draft.subtaskTitles.enumerated().compactMap { index, text in
                                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return nil }
                                return Subtask(taskID: taskID, title: trimmed, sortOrder: index)
                            })
        try db.transaction {
            try insertTaskRow(newTask)
            for subtask in newTask.subtasks {
                try insertSubtask(subtask)
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        if try db.query("SELECT value FROM meta WHERE key='last_change_at'").first == nil {
            try db.run("INSERT INTO meta (key, value) VALUES ('last_change_at', ?)", [stamp(timestamp)])
        }
        return try self.task(id: taskID) ?? newTask
    }

    @discardableResult
    public func updateTask(_ task: TaskItem, scope: RecurrenceEditScope = .onlyThis,
                           now: Date? = nil) throws -> TaskItem {
        let timestamp = now ?? self.now
        guard let title = TaskValidator.normalizedTitle(task.title) else {
            throw StoreError.validation(TaskValidationError.emptyTitle.localizedDescription)
        }
        try TaskValidator.validateTimes(start: task.startMinute, end: task.endMinute)
        guard let existing = try self.task(id: task.id) else {
            throw StoreError.notFound("任务")
        }
        var updated = task
        updated.title = title
        updated.updatedAt = timestamp

        if let seriesID = existing.seriesID, let occurrence = existing.occurrenceDate,
           scope == .thisAndFollowing, let series = try self.series(id: seriesID) {
            let anchor = occurrence
            let newSeriesID = UUID().uuidString
            var oldSeries = series
            oldSeries.rule.endDate = anchor.adding(days: -1, calendar: calendar)
            oldSeries.updatedAt = timestamp
            let newRule = RecurrenceRule(frequency: series.rule.frequency,
                                         weekdays: series.rule.weekdays,
                                         startDate: anchor,
                                         endDate: series.rule.endDate)
            let newSeries = RecurringSeries(
                id: newSeriesID, title: title, notes: updated.notes,
                categoryID: updated.categoryID, priority: updated.priority,
                startMinute: updated.startMinute, endMinute: updated.endMinute,
                subtaskTitles: updated.subtasks.map { $0.title }, rule: newRule,
                createdAt: timestamp, updatedAt: timestamp)
            let db = try requireDatabase()
            try db.transaction {
                try updateSeriesRow(oldSeries)
                try db.run("DELETE FROM tasks WHERE series_id = ? AND occurrence_date >= ? AND completed_at IS NULL",
                           [seriesID, anchor.isoString])
                try insertSeries(newSeries)
                try updateTaskRow(updated)
                try syncSubtasks(updated)
                try syncWorkoutIfNeeded(updated)
                try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
            }
            try materialize(series: newSeries, on: anchor, now: timestamp)
            if let regenerated = try self.task(seriesID: newSeriesID, occurrence: anchor) {
                return regenerated
            }
            return try self.task(id: updated.id) ?? updated
        }

        updated.movedFromDate = task.date != existing.date ? existing.date : task.movedFromDate
        let db = try requireDatabase()
        try db.transaction {
            try updateTaskRow(updated)
            try syncSubtasks(updated)
            try syncWorkoutIfNeeded(updated)
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        return try self.task(id: updated.id) ?? updated
    }

    public func setTaskCompletion(id: String, completed: Bool, now: Date? = nil) throws -> TaskItem {
        let timestamp = now ?? self.now
        guard var task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        task.completedAt = completed ? timestamp : nil
        task.updatedAt = timestamp
        let db = try requireDatabase()
        try db.transaction {
            try db.run("UPDATE tasks SET completed_at = ?, updated_at = ? WHERE id = ?",
                       [task.completedAt.map(stamp), stamp(timestamp), id])
            if let planID = task.workoutPlanID {
                try db.run("UPDATE workout_plans SET status = ?, updated_at = ? WHERE id = ?",
                           [completed ? WorkoutStatus.completed.rawValue : WorkoutStatus.planned.rawValue,
                            stamp(timestamp), planID])
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        return try self.task(id: id) ?? task
    }

    @discardableResult
    public func toggleTask(id: String, now: Date? = nil) throws -> TaskItem {
        guard let task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        return try setTaskCompletion(id: id, completed: !task.isCompleted, now: now)
    }

    public func deferTask(id: String, now: Date? = nil) throws -> TaskItem {
        let timestamp = now ?? self.now
        guard let task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        try requireDatabase().run("UPDATE tasks SET deferred_at = ?, updated_at = ? WHERE id = ?",
                                  [stamp(timestamp), stamp(timestamp), id])
        markChanged()
        return try self.task(id: task.id) ?? task
    }

    @discardableResult
    public func moveTaskToToday(id: String, now: Date? = nil) throws -> TaskItem {
        let today = calendar.localDate(for: now ?? self.now)
        guard var task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        let oldDate = task.date
        task.date = today
        task.movedFromDate = oldDate
        task.updatedAt = now ?? self.now
        try applyTaskUpdate(task)
        if let planID = task.workoutPlanID {
            try requireDatabase().run("UPDATE workout_plans SET date = ? WHERE id = ?", [today.isoString, planID])
        }
        return try self.task(id: id) ?? task
    }

    /// Explicit reschedule (drag/date editor). Recurring occurrences stay linked to their series.
    @discardableResult
    public func rescheduleTask(id: String, to date: LocalDate, startMinute: Int?,
                               endMinute: Int?, now: Date? = nil) throws -> TaskItem {
        guard var task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        try TaskValidator.validateTimes(start: startMinute, end: endMinute)
        let oldDate = task.date
        task.date = date
        task.startMinute = startMinute
        task.endMinute = endMinute
        task.movedFromDate = oldDate == date ? task.movedFromDate : oldDate
        task.updatedAt = now ?? self.now
        try applyTaskUpdate(task)
        if let planID = task.workoutPlanID {
            try requireDatabase().run(
                "UPDATE workout_plans SET date = ?, start_minute = ?, end_minute = ? WHERE id = ?",
                [date.isoString, startMinute, endMinute, planID])
        }
        return try self.task(id: id) ?? task
    }

    private func applyTaskUpdate(_ task: TaskItem) throws {
        let db = try requireDatabase()
        try db.transaction {
            try updateTaskRow(task)
            try syncWorkoutIfNeeded(task)
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(task.updatedAt)])
        }
    }

    public func deleteTask(id: String, scope: RecurrenceEditScope = .onlyThis,
                           now: Date? = nil) throws {
        guard let task = try self.task(id: id) else { throw StoreError.notFound("任务") }
        let db = try requireDatabase()
        if let seriesID = task.seriesID, let occurrence = task.occurrenceDate {
            if scope == .thisAndFollowing, let series = try series(id: seriesID) {
                var updatedSeries = series
                updatedSeries.rule.endDate = occurrence.adding(days: -1, calendar: calendar)
                updatedSeries.updatedAt = now ?? self.now
                try db.transaction {
                    try updateSeriesRow(updatedSeries)
                    try db.run("DELETE FROM tasks WHERE series_id = ? AND occurrence_date >= ? AND completed_at IS NULL",
                               [seriesID, occurrence.isoString])
                    try deleteLinkedWorkoutIfNeeded(task, db: db)
                    try deleteTaskRow(id: id, db: db)
                    try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
                }
                return
            }
            try db.transaction {
                try db.run("INSERT OR REPLACE INTO series_exceptions (series_id, occurrence_date, kind, created_at) VALUES (?, ?, 'cancelled', ?)",
                           [seriesID, occurrence.isoString, stamp(now ?? self.now)])
                try deleteLinkedWorkoutIfNeeded(task, db: db)
                try deleteTaskRow(id: id, db: db)
                try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
            }
            return
        }
        try db.transaction {
            try deleteLinkedWorkoutIfNeeded(task, db: db)
            try deleteTaskRow(id: id, db: db)
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
        }
    }

    private func deleteLinkedWorkoutIfNeeded(_ task: TaskItem, db: SQLiteDatabase) throws {
        if let planID = task.workoutPlanID {
            try db.run("DELETE FROM workout_plans WHERE id = ?", [planID])
        }
        if let memoID = task.memoID {
            try db.run("UPDATE memos SET converted_task_id = NULL WHERE id = ?", [memoID])
        }
    }

    private func deleteTaskRow(id: String, db: SQLiteDatabase) throws {
        try db.run("DELETE FROM tasks WHERE id = ?", [id])
    }

    public func replaceSubtasks(taskID: String, titles: [String], now: Date? = nil) throws -> TaskItem {
        guard var task = try self.task(id: taskID) else { throw StoreError.notFound("任务") }
        task.subtasks = titles.enumerated().compactMap { index, text in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            if let existing = task.subtasks.first(where: { $0.title == trimmed && !$0.isDone }) {
                return Subtask(id: existing.id, taskID: taskID, title: trimmed,
                               isDone: existing.isDone, sortOrder: index)
            }
            return Subtask(taskID: taskID, title: trimmed, sortOrder: index)
        }
        let db = try requireDatabase()
        try db.transaction {
            try syncSubtasks(task)
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
        }
        return try self.task(id: taskID) ?? task
    }

    public func addSubtask(taskID: String, title: String, now: Date? = nil) throws -> Subtask {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation("子任务不能为空") }
        guard let task = try self.task(id: taskID) else { throw StoreError.notFound("任务") }
        let subtask = Subtask(taskID: taskID, title: trimmed, sortOrder: task.subtasks.count)
        try insertSubtask(subtask)
        markChanged()
        return subtask
    }

    public func setSubtaskDone(id: String, isDone: Bool, now: Date? = nil) throws {
        try requireDatabase().run("UPDATE subtasks SET is_done = ? WHERE id = ?", [isDone, id])
        markChanged()
    }

    public func subtask(id: String) throws -> Subtask? {
        try requireDatabase().query("SELECT * FROM subtasks WHERE id = ? LIMIT 1", [id]).first.map { row in
            Subtask(id: row.string("id") ?? "", taskID: row.string("task_id") ?? "",
                    title: row.string("title") ?? "", isDone: row.bool("is_done"),
                    sortOrder: row.int("sort_order") ?? 0)
        }
    }

    public func deleteSubtask(id: String) throws {
        try requireDatabase().run("DELETE FROM subtasks WHERE id = ?", [id])
        markChanged()
    }

    /// Persist a manual order for one priority group. Smaller numbers appear
    /// first; unrelated tasks keep their own order.
    public func setTaskOrder(ids: [String], now: Date? = nil) throws {
        let db = try requireDatabase()
        let timestamp = stamp(now ?? self.now)
        try db.transaction {
            for (index, id) in ids.enumerated() {
                try db.run("UPDATE tasks SET sort_order = ?, updated_at = ? WHERE id = ?",
                           [index, timestamp, id])
            }
        }
        markChanged()
    }

    // MARK: - SQL helpers

    private func insertTaskRow(_ task: TaskItem) throws {
        // New rows append to their priority group even after a manual reorder
        // has assigned small integer positions to existing rows.
        let order: Int
        if task.sortOrder != 0 {
            order = task.sortOrder
        } else {
            let maxOrder = try requireDatabase().scalarInt(
                "SELECT COALESCE(MAX(sort_order), 0) FROM tasks WHERE date = ? AND priority = ?",
                [task.date.isoString, task.priority.rawValue])
            order = maxOrder + 1
        }
        try requireDatabase().run("""
        INSERT INTO tasks (id, title, notes, date, start_minute, end_minute, category_id, priority,
                           sort_order, completed_at, created_at, updated_at, series_id, occurrence_date,
                           workout_plan_id, memo_id, deferred_at, moved_from_date)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            task.id, task.title, task.notes, task.date.isoString, task.startMinute, task.endMinute,
            task.categoryID, task.priority.rawValue, order, task.completedAt.map(stamp),
            stamp(task.createdAt), stamp(task.updatedAt), task.seriesID,
            task.occurrenceDate?.isoString, task.workoutPlanID, task.memoID,
            task.deferredAt.map(stamp), task.movedFromDate?.isoString
        ])
    }

    private func updateTaskRow(_ task: TaskItem) throws {
        try requireDatabase().run("""
        UPDATE tasks SET title = ?, notes = ?, date = ?, start_minute = ?, end_minute = ?,
                         category_id = ?, priority = ?, sort_order = ?, completed_at = ?, updated_at = ?,
                         deferred_at = ?, moved_from_date = ?
        WHERE id = ?
        """, [
            task.title, task.notes, task.date.isoString, task.startMinute, task.endMinute,
            task.categoryID, task.priority.rawValue, task.sortOrder, task.completedAt.map(stamp),
            stamp(task.updatedAt), task.deferredAt.map(stamp),
            task.movedFromDate?.isoString, task.id
        ])
    }

    private func insertSubtask(_ subtask: Subtask) throws {
        try requireDatabase().run(
            "INSERT INTO subtasks (id, task_id, title, is_done, sort_order) VALUES (?, ?, ?, ?, ?)",
            [subtask.id, subtask.taskID, subtask.title, subtask.isDone, subtask.sortOrder])
    }

    private func syncSubtasks(_ task: TaskItem) throws {
        let db = try requireDatabase()
        let existingRows = try db.query("SELECT id FROM subtasks WHERE task_id = ?", [task.id])
        let existingIDs = Set(existingRows.compactMap { $0.string("id") })
        let incomingIDs = Set(task.subtasks.map(\.id))
        for subtask in task.subtasks {
            if existingIDs.contains(subtask.id) {
                try db.run("UPDATE subtasks SET title = ?, is_done = ?, sort_order = ? WHERE id = ?",
                           [subtask.title, subtask.isDone, subtask.sortOrder, subtask.id])
            } else {
                try db.run("INSERT INTO subtasks (id, task_id, title, is_done, sort_order) VALUES (?, ?, ?, ?, ?)",
                           [subtask.id, task.id, subtask.title, subtask.isDone, subtask.sortOrder])
            }
        }
        for id in existingIDs.subtracting(incomingIDs) {
            try db.run("DELETE FROM subtasks WHERE id = ?", [id])
        }
    }

    private func syncWorkoutIfNeeded(_ task: TaskItem) throws {
        guard let planID = task.workoutPlanID else { return }
        try requireDatabase().run(
            "UPDATE workout_plans SET name = ?, date = ?, start_minute = ?, end_minute = ?, updated_at = ? WHERE id = ?",
            [task.title, task.date.isoString, task.startMinute, task.endMinute, stamp(task.updatedAt), planID])
    }

    // MARK: - Series

    public func series(id: String) throws -> RecurringSeries? {
        let rows = try requireDatabase().query("SELECT * FROM series WHERE id = ? LIMIT 1", [id])
        guard let row = rows.first else { return nil }
        return try makeSeries(row)
    }

    public func allSeries() throws -> [RecurringSeries] {
        try requireDatabase().query("SELECT * FROM series ORDER BY created_at").map { try makeSeries($0) }
    }

    public func activeSeries(on date: LocalDate) throws -> [RecurringSeries] {
        try allSeries().filter { $0.rule.occurs(on: date, calendar: calendar) }
    }

    private func makeSeries(_ row: SQLRow) throws -> RecurringSeries {
        guard let id = row.string("id"), let title = row.string("title"),
              let startDate = localDate(from: row.string("start_date")),
              let frequency = RecurrenceRule.Frequency(rawValue: row.string("frequency") ?? "") else {
            throw StoreError.unavailable("重复任务记录损坏")
        }
        let weekdays = Set((row.string("weekdays") ?? "").split(separator: ",").compactMap { Int($0) })
        let rule = RecurrenceRule(frequency: frequency, weekdays: weekdays,
                                  startDate: startDate,
                                  endDate: localDate(from: row.string("end_date")))
        let createdAt = date(fromStamp: row.string("created_at")) ?? now
        let subtitles = try requireDatabase().query(
            "SELECT title FROM series_subtasks WHERE series_id = ? ORDER BY sort_order, rowid", [id])
            .compactMap { $0.string("title") }
        return RecurringSeries(
            id: id, title: title, notes: row.string("notes") ?? "",
            categoryID: row.string("category_id"),
            priority: Priority(rawValue: row.int("priority") ?? 0) ?? .none,
            startMinute: row.int("start_minute"), endMinute: row.int("end_minute"),
            subtaskTitles: subtitles, rule: rule, createdAt: createdAt,
            updatedAt: date(fromStamp: row.string("updated_at")) ?? createdAt)
    }

    private func insertSeries(_ series: RecurringSeries) throws {
        let db = try requireDatabase()
        let weekdays = series.rule.weekdays.sorted().map(String.init).joined(separator: ",")
        try db.run("""
        INSERT INTO series (id, title, notes, category_id, priority, start_minute, end_minute,
                            frequency, weekdays, start_date, end_date, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
            series.id, series.title, series.notes, series.categoryID, series.priority.rawValue,
            series.startMinute, series.endMinute, series.rule.frequency.rawValue, weekdays,
            series.rule.startDate.isoString, series.rule.endDate?.isoString,
            stamp(series.createdAt), stamp(series.updatedAt)
        ])
        for (index, title) in series.subtaskTitles.enumerated() {
            try db.run("INSERT INTO series_subtasks (id, series_id, title, sort_order) VALUES (?, ?, ?, ?)",
                       [UUID().uuidString, series.id, title, index])
        }
    }

    private func updateSeriesRow(_ series: RecurringSeries) throws {
        let weekdays = series.rule.weekdays.sorted().map(String.init).joined(separator: ",")
        try requireDatabase().run("""
        UPDATE series SET title = ?, notes = ?, category_id = ?, priority = ?, start_minute = ?,
                          end_minute = ?, frequency = ?, weekdays = ?, start_date = ?, end_date = ?, updated_at = ?
        WHERE id = ?
        """, [
            series.title, series.notes, series.categoryID, series.priority.rawValue,
            series.startMinute, series.endMinute, series.rule.frequency.rawValue, weekdays,
            series.rule.startDate.isoString, series.rule.endDate?.isoString,
            stamp(series.updatedAt), series.id
        ])
    }

    private func materialize(series: RecurringSeries, on date: LocalDate, now: Date) throws {
        guard series.rule.occurs(on: date, calendar: calendar) else { return }
        let db = try requireDatabase()
        if let existing = try task(seriesID: series.id, occurrence: date) {
            _ = existing
            return
        }
        let exception = try db.query(
            "SELECT 1 FROM series_exceptions WHERE series_id = ? AND occurrence_date = ? LIMIT 1",
            [series.id, date.isoString])
        guard exception.isEmpty else { return }
        let taskID = UUID().uuidString
        let task = TaskItem(id: taskID, title: series.title, notes: series.notes, date: date,
                            startMinute: series.startMinute, endMinute: series.endMinute,
                            categoryID: series.categoryID, priority: series.priority,
                            createdAt: now, updatedAt: now, seriesID: series.id, occurrenceDate: date)
        try db.transaction {
            try insertTaskRow(task)
            for (index, title) in series.subtaskTitles.enumerated() {
                try insertSubtask(Subtask(taskID: taskID, title: title, sortOrder: index))
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now)])
        }
    }

    public func ensureOccurrences(seriesID: String, from start: LocalDate, to end: LocalDate,
                                  now: Date? = nil) throws {
        guard let series = try series(id: seriesID) else { return }
        let timestamp = now ?? self.now
        for date in series.rule.dates(from: start, to: end, calendar: calendar) {
            try materialize(series: series, on: date, now: timestamp)
        }
    }

    public func ensureSeriesOccurrences(from start: LocalDate, to end: LocalDate,
                                        now: Date? = nil) throws {
        for series in try allSeries() {
            let dates = series.rule.dates(from: start, to: end, calendar: calendar)
            guard !dates.isEmpty else { continue }
            for date in dates {
                try materialize(series: series, on: date, now: now ?? self.now)
            }
        }
    }

    public func materializeSeries(for date: LocalDate) throws {
        try ensureSeriesOccurrences(from: date, to: date)
    }

    public func updateSeries(_ series: RecurringSeries) throws {
        try updateSeriesRow(series)
        if let end = series.rule.endDate {
            try requireDatabase().run(
                "DELETE FROM tasks WHERE series_id = ? AND date > ? AND completed_at IS NULL",
                [series.id, end.isoString])
        }
        markChanged()
    }

    /// Converts an existing one-off task into the first occurrence of a series.
    /// Used when the editor switches a task from 不重复 to 每天/每周.
    @discardableResult
    public func attachRecurrence(to taskID: String, rule: RecurrenceRule,
                                 now: Date? = nil) throws -> TaskItem {
        guard let task = try self.task(id: taskID) else { throw StoreError.notFound("任务") }
        guard task.seriesID == nil else { return task }
        var normalized = rule
        if normalized.startDate > task.date { normalized.startDate = task.date }
        if let end = normalized.endDate, end < task.date {
            throw StoreError.validation("重复结束日期不能早于任务日期")
        }
        if normalized.frequency == .weekly, normalized.weekdays.isEmpty {
            normalized.weekdays = [task.date.weekdayIndex(calendar: calendar)]
        }
        let timestamp = now ?? self.now
        let series = RecurringSeries(
            id: UUID().uuidString, title: task.title, notes: task.notes,
            categoryID: task.categoryID, priority: task.priority,
            startMinute: task.startMinute, endMinute: task.endMinute,
            subtaskTitles: task.subtasks.sorted { $0.sortOrder < $1.sortOrder }.map(\.title),
            rule: normalized, createdAt: timestamp, updatedAt: timestamp)
        let db = try requireDatabase()
        try db.transaction {
            try insertSeries(series)
            try db.run("UPDATE tasks SET series_id = ?, occurrence_date = ? WHERE id = ?",
                       [series.id, task.date.isoString, taskID])
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        return try self.task(id: taskID) ?? task
    }

    /// Detaches an occurrence from its series. `.onlyThis` leaves a cancelled
    /// exception so the occurrence is not regenerated; `.thisAndFollowing`
    /// also ends the series before this date.
    public func detachRecurrence(taskID: String, scope: RecurrenceEditScope = .onlyThis,
                                 now: Date? = nil) throws {
        guard let task = try self.task(id: taskID),
              let seriesID = task.seriesID, let occurrence = task.occurrenceDate else { return }
        let timestamp = now ?? self.now
        let db = try requireDatabase()
        try db.transaction {
            try db.run("""
            INSERT OR REPLACE INTO series_exceptions (series_id, occurrence_date, kind, created_at)
            VALUES (?, ?, 'cancelled', ?)
            """, [seriesID, occurrence.isoString, stamp(timestamp)])
            try db.run("UPDATE tasks SET series_id = NULL, occurrence_date = NULL WHERE id = ?", [taskID])
            if scope == .thisAndFollowing, var series = try self.series(id: seriesID) {
                series.rule.endDate = occurrence.adding(days: -1, calendar: calendar)
                series.updatedAt = timestamp
                try updateSeriesRow(series)
                try db.run("DELETE FROM tasks WHERE series_id = ? AND occurrence_date >= ? AND completed_at IS NULL",
                           [seriesID, occurrence.isoString])
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
    }

    public func cancelSeries(id: String, from date: LocalDate, now: Date? = nil) throws {
        guard var series = try series(id: id) else { return }
        series.rule.endDate = date.adding(days: -1, calendar: calendar)
        series.updatedAt = now ?? self.now
        try updateSeriesRow(series)
        try requireDatabase().run(
            "DELETE FROM tasks WHERE series_id = ? AND occurrence_date >= ? AND completed_at IS NULL",
            [id, date.isoString])
        markChanged()
    }
}
