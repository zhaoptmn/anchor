import DayCore
import Foundation

extension LocalStore {
    // MARK: - Plans

    public func workoutPlan(id: String) throws -> WorkoutPlan? {
        guard let row = try requireDatabase().query(
            "SELECT * FROM workout_plans WHERE id = ? LIMIT 1", [id]).first else { return nil }
        return try makeWorkoutPlan(row)
    }

    public func workoutPlans(on date: LocalDate, includeCancelled: Bool = false) throws -> [WorkoutPlan] {
        var plans = try requireDatabase().query(
            "SELECT * FROM workout_plans WHERE date = ? ORDER BY start_minute", [date.isoString])
            .map { try makeWorkoutPlan($0) }
        if !includeCancelled { plans = plans.filter { $0.status != .cancelled } }
        return plans
    }

    public func workoutPlans(from start: LocalDate, to end: LocalDate,
                             includeCancelled: Bool = false) throws -> [WorkoutPlan] {
        var plans = try requireDatabase().query(
            "SELECT * FROM workout_plans WHERE date >= ? AND date <= ? ORDER BY date, start_minute",
            [start.isoString, end.isoString]).map { try makeWorkoutPlan($0) }
        if !includeCancelled { plans = plans.filter { $0.status != .cancelled } }
        return plans
    }

    public func allWorkoutPlans(includeCancelled: Bool = true) throws -> [WorkoutPlan] {
        var plans = try requireDatabase().query(
            "SELECT * FROM workout_plans ORDER BY date DESC, start_minute").map { try makeWorkoutPlan($0) }
        if !includeCancelled { plans = plans.filter { $0.status != .cancelled } }
        return plans
    }

    /// Creates a training plan and its one-to-one linked task in one step.
    @discardableResult
    public func createWorkoutPlan(name: String, date: LocalDate, startMinute: Int?, endMinute: Int?,
                                  templateID: String? = nil, now: Date? = nil) throws -> WorkoutPlan {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        try TaskValidator.validateTimes(start: startMinute, end: endMinute)
        let timestamp = now ?? self.now
        let task = try createTask(TaskDraft(title: trimmed, date: date, startMinute: startMinute,
                                            endMinute: endMinute), now: timestamp)
        let planID = UUID().uuidString
        do {
            try requireDatabase().run("""
            INSERT INTO workout_plans (id, name, date, start_minute, end_minute, task_id, template_id,
                                       status, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [planID, trimmed, date.isoString, startMinute, endMinute, task.id, templateID,
                  WorkoutStatus.planned.rawValue, stamp(timestamp), stamp(timestamp)])
            try requireDatabase().run("UPDATE tasks SET workout_plan_id = ? WHERE id = ?", [planID, task.id])
            if let templateID, let template = try workoutTemplate(id: templateID) {
                try copyTemplateContent(template, toPlan: planID)
            }
            markChanged()
        } catch {
            try? deleteTask(id: task.id)
            throw error
        }
        guard let plan = try workoutPlan(id: planID) else {
            throw StoreError.writeFailed("训练计划创建失败")
        }
        return plan
    }

    public func updateWorkoutPlanDetails(id: String, name: String, date: LocalDate,
                                         startMinute: Int?, endMinute: Int?,
                                         now: Date? = nil) throws -> WorkoutPlan {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        try TaskValidator.validateTimes(start: startMinute, end: endMinute)
        guard let plan = try workoutPlan(id: id) else { throw StoreError.notFound("训练计划") }
        let db = try requireDatabase()
        try db.transaction {
            try db.run("""
            UPDATE workout_plans SET name = ?, date = ?, start_minute = ?, end_minute = ?, updated_at = ?
            WHERE id = ?
            """, [trimmed, date.isoString, startMinute, endMinute, stamp(now ?? self.now), id])
            if let taskID = plan.taskID {
                try db.run("""
                UPDATE tasks SET title = ?, date = ?, start_minute = ?, end_minute = ?, updated_at = ?
                WHERE id = ?
                """, [trimmed, date.isoString, startMinute, endMinute, stamp(now ?? self.now), taskID])
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(now ?? self.now)])
        }
        return try workoutPlan(id: id) ?? plan
    }

    public func addWorkoutExercise(planID: String, name: String, now: Date? = nil) throws -> WorkoutExercise {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        let count = try requireDatabase().query(
            "SELECT COUNT(*) AS c FROM workout_exercises WHERE plan_id = ?", [planID]).first?.int("c") ?? 0
        let exercise = WorkoutExercise(planID: planID, name: trimmed, sortOrder: count)
        try requireDatabase().run(
            "INSERT INTO workout_exercises (id, plan_id, name, sort_order) VALUES (?, ?, ?, ?)",
            [exercise.id, planID, exercise.name, exercise.sortOrder])
        markChanged()
        return exercise
    }

    public func renameWorkoutExercise(id: String, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        try requireDatabase().run("UPDATE workout_exercises SET name = ? WHERE id = ?", [trimmed, id])
        markChanged()
    }

    public func deleteWorkoutExercise(id: String) throws {
        try requireDatabase().run("DELETE FROM workout_exercises WHERE id = ?", [id])
        markChanged()
    }

    public func addWorkoutSet(exerciseID: String, weightKg: Double?, reps: Int?, isDone: Bool = false,
                              now: Date? = nil) throws -> WorkoutSet {
        try validateSet(weightKg: weightKg, reps: reps)
        let count = try requireDatabase().query(
            "SELECT COUNT(*) AS c FROM workout_sets WHERE exercise_id = ?", [exerciseID]).first?.int("c") ?? 0
        let set = WorkoutSet(exerciseID: exerciseID, weightKg: weightKg, reps: reps,
                             isDone: isDone, sortOrder: count)
        try requireDatabase().run(
            "INSERT INTO workout_sets (id, exercise_id, weight_kg, reps, is_done, sort_order) VALUES (?, ?, ?, ?, ?, ?)",
            [set.id, exerciseID, weightKg, reps, isDone, set.sortOrder])
        markChanged()
        return set
    }

    public func updateWorkoutSet(id: String, weightKg: Double?, reps: Int?, isDone: Bool? = nil,
                                 now: Date? = nil) throws {
        try validateSet(weightKg: weightKg, reps: reps)
        if let isDone {
            try requireDatabase().run("UPDATE workout_sets SET weight_kg = ?, reps = ?, is_done = ? WHERE id = ?",
                                      [weightKg, reps, isDone, id])
        } else {
            try requireDatabase().run("UPDATE workout_sets SET weight_kg = ?, reps = ? WHERE id = ?",
                                      [weightKg, reps, id])
        }
        markChanged()
    }

    public func setWorkoutSetDone(id: String, isDone: Bool, now: Date? = nil) throws {
        try requireDatabase().run("UPDATE workout_sets SET is_done = ? WHERE id = ?", [isDone, id])
        markChanged()
    }

    public func deleteWorkoutSet(id: String) throws {
        let db = try requireDatabase()
        guard let exerciseID = try db.query(
            "SELECT exercise_id FROM workout_sets WHERE id = ? LIMIT 1", [id]).first?.string("exercise_id") else {
            return
        }
        let count = try db.query(
            "SELECT COUNT(*) AS c FROM workout_sets WHERE exercise_id = ?", [exerciseID]).first?.int("c") ?? 0
        guard count > 1 else {
            throw StoreError.validation(WorkoutValidationError.minimumSets.localizedDescription)
        }
        try db.run("DELETE FROM workout_sets WHERE id = ?", [id])
        markChanged()
    }

    private func validateSet(weightKg: Double?, reps: Int?) throws {
        if let weightKg, weightKg <= 0 {
            throw StoreError.validation(WorkoutValidationError.invalidWeight.localizedDescription)
        }
        if let reps, reps <= 0 {
            throw StoreError.validation(WorkoutValidationError.invalidSets.localizedDescription)
        }
    }

    /// Finishes a workout: only completed sets count, and the linked task is completed too.
    @discardableResult
    public func finishWorkout(planID: String, now: Date? = nil) throws -> WorkoutPlan {
        guard let plan = try workoutPlan(id: planID) else { throw StoreError.notFound("训练计划") }
        let timestamp = now ?? self.now
        let db = try requireDatabase()
        try db.transaction {
            try db.run("UPDATE workout_plans SET status = ?, updated_at = ? WHERE id = ?",
                       [WorkoutStatus.completed.rawValue, stamp(timestamp), planID])
            if let taskID = plan.taskID {
                try db.run("UPDATE tasks SET completed_at = ?, updated_at = ? WHERE id = ?",
                           [stamp(timestamp), stamp(timestamp), taskID])
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        return try workoutPlan(id: planID) ?? plan
    }

    /// Removes an upcoming arrangement but keeps its history (plan marked cancelled).
    /// With `keepTask` the linked task survives and is simply detached.
    public func removeWorkoutPlan(id: String, keepTask: Bool = false, now: Date? = nil) throws {
        guard let plan = try workoutPlan(id: id) else { throw StoreError.notFound("训练计划") }
        let timestamp = now ?? self.now
        let db = try requireDatabase()
        try db.transaction {
            try db.run("UPDATE workout_plans SET status = ?, task_id = NULL, updated_at = ? WHERE id = ?",
                       [WorkoutStatus.cancelled.rawValue, stamp(timestamp), id])
            if let taskID = plan.taskID {
                if keepTask {
                    try db.run("UPDATE tasks SET workout_plan_id = NULL WHERE id = ?", [taskID])
                } else {
                    try db.run("DELETE FROM tasks WHERE id = ?", [taskID])
                }
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
    }

    public func workoutBriefs(on date: LocalDate) throws -> [WorkoutBrief] {
        try workoutPlans(on: date).map { plan in
            WorkoutBrief(planID: plan.id, name: plan.name, startMinute: plan.startMinute,
                         endMinute: plan.endMinute, status: plan.status,
                         plannedSetCount: plan.plannedSetCount,
                         completedSetCount: plan.completedSetCount)
        }
    }

    // MARK: - Templates

    public func workoutTemplates() throws -> [WorkoutTemplate] {
        try requireDatabase().query("SELECT * FROM workout_templates ORDER BY created_at DESC")
            .map { try makeTemplate($0) }
    }

    public func workoutTemplate(id: String) throws -> WorkoutTemplate? {
        guard let row = try requireDatabase().query(
            "SELECT * FROM workout_templates WHERE id = ? LIMIT 1", [id]).first else { return nil }
        return try makeTemplate(row)
    }

    /// Saves the exercise plan only; completion state and actual weights are not copied as "done".
    @discardableResult
    public func createTemplate(name: String, fromPlan planID: String, now: Date? = nil) throws -> WorkoutTemplate {
        guard let plan = try workoutPlan(id: planID) else { throw StoreError.notFound("训练计划") }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        let timestamp = now ?? self.now
        let template = WorkoutTemplate(name: trimmed, createdAt: timestamp)
        let db = try requireDatabase()
        try db.transaction {
            try db.run("INSERT INTO workout_templates (id, name, created_at) VALUES (?, ?, ?)",
                       [template.id, template.name, stamp(timestamp)])
            for (exerciseIndex, exercise) in plan.exercises.enumerated() {
                let newExerciseID = UUID().uuidString
                try db.run("INSERT INTO template_exercises (id, template_id, name, sort_order) VALUES (?, ?, ?, ?)",
                           [newExerciseID, template.id, exercise.name, exerciseIndex])
                if exercise.sets.isEmpty {
                    try db.run("INSERT INTO template_sets (id, exercise_id, weight_kg, reps, sort_order) VALUES (?, ?, NULL, NULL, 0)",
                               [UUID().uuidString, newExerciseID])
                } else {
                    for (setIndex, set) in exercise.sets.enumerated() {
                        try db.run("INSERT INTO template_sets (id, exercise_id, weight_kg, reps, sort_order) VALUES (?, ?, ?, ?, ?)",
                                   [UUID().uuidString, newExerciseID, set.weightKg, set.reps, setIndex])
                    }
                }
            }
            try db.run("UPDATE meta SET value = ? WHERE key = 'last_change_at'", [stamp(timestamp)])
        }
        return try workoutTemplate(id: template.id) ?? template
    }

    public func deleteTemplate(id: String) throws {
        try requireDatabase().run("DELETE FROM workout_templates WHERE id = ?", [id])
        markChanged()
    }

    public func renameTemplate(id: String, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(WorkoutValidationError.emptyName.localizedDescription) }
        try requireDatabase().run("UPDATE workout_templates SET name = ? WHERE id = ?", [trimmed, id])
        markChanged()
    }

    private func copyTemplateContent(_ template: WorkoutTemplate, toPlan planID: String) throws {
        let db = try requireDatabase()
        for exercise in template.exercises {
            let newID = UUID().uuidString
            try db.run("INSERT INTO workout_exercises (id, plan_id, name, sort_order) VALUES (?, ?, ?, ?)",
                       [newID, planID, exercise.name, exercise.sortOrder])
            if exercise.sets.isEmpty {
                try db.run("""
                INSERT INTO workout_sets (id, exercise_id, weight_kg, reps, is_done, sort_order)
                VALUES (?, ?, NULL, NULL, 0, 0)
                """, [UUID().uuidString, newID])
            } else {
                for set in exercise.sets {
                    try db.run("""
                    INSERT INTO workout_sets (id, exercise_id, weight_kg, reps, is_done, sort_order)
                    VALUES (?, ?, ?, ?, 0, ?)
                    """, [UUID().uuidString, newID, set.weightKg, set.reps, set.sortOrder])
                }
            }
        }
    }

    // MARK: - Body weight

    public func bodyWeights(from start: LocalDate, to end: LocalDate) throws -> [BodyWeight] {
        try requireDatabase().query("SELECT * FROM body_weights WHERE date >= ? AND date <= ? ORDER BY date",
                                    [start.isoString, end.isoString]).map { try makeBodyWeight($0) }
    }

    public func bodyWeight(on date: LocalDate) throws -> BodyWeight? {
        try requireDatabase().query("SELECT * FROM body_weights WHERE date = ? LIMIT 1", [date.isoString])
            .first.map { try makeBodyWeight($0) }
    }

    public func latestBodyWeight(beforeOrOn date: LocalDate) throws -> BodyWeight? {
        try requireDatabase().query("SELECT * FROM body_weights WHERE date <= ? ORDER BY date DESC LIMIT 1",
                                    [date.isoString]).first.map { try makeBodyWeight($0) }
    }

    @discardableResult
    public func setBodyWeight(date: LocalDate, kg: Double, now: Date? = nil) throws -> BodyWeight {
        guard kg > 0, kg < 500 else { throw StoreError.validation("体重必须为正数") }
        let existing = try bodyWeight(on: date)
        let weight = BodyWeight(id: existing?.id ?? UUID().uuidString, date: date, kg: kg,
                                createdAt: existing?.createdAt ?? (now ?? self.now))
        try requireDatabase().run("""
        INSERT INTO body_weights (id, date, kg, created_at) VALUES (?, ?, ?, ?)
        ON CONFLICT(date) DO UPDATE SET kg = excluded.kg
        """, [weight.id, date.isoString, kg, stamp(weight.createdAt)])
        markChanged()
        return weight
    }

    public func deleteBodyWeight(id: String) throws {
        try requireDatabase().run("DELETE FROM body_weights WHERE id = ?", [id])
        markChanged()
    }

    public func deleteBodyWeight(on date: LocalDate) throws {
        try requireDatabase().run("DELETE FROM body_weights WHERE date = ?", [date.isoString])
        markChanged()
    }

    // MARK: - Mapping

    private func makeWorkoutPlan(_ row: SQLRow) throws -> WorkoutPlan {
        guard let id = row.string("id"), let name = row.string("name"),
              let planDate = localDate(from: row.string("date")),
              let status = WorkoutStatus(rawValue: row.string("status") ?? "") else {
            throw StoreError.unavailable("训练计划记录损坏")
        }
        let createdAt = self.date(fromStamp: row.string("created_at")) ?? now
        var plan = WorkoutPlan(id: id, name: name, date: planDate,
                               startMinute: row.int("start_minute"), endMinute: row.int("end_minute"),
                               taskID: row.string("task_id"), templateID: row.string("template_id"),
                               status: status, createdAt: createdAt,
                               updatedAt: self.date(fromStamp: row.string("updated_at")) ?? createdAt)
        plan.exercises = try loadExercises(planID: id)
        return plan
    }

    private func loadExercises(planID: String) throws -> [WorkoutExercise] {
        let db = try requireDatabase()
        let exerciseRows = try db.query(
            "SELECT * FROM workout_exercises WHERE plan_id = ? ORDER BY sort_order, rowid", [planID])
        return try exerciseRows.map { row in
            guard let id = row.string("id"), let name = row.string("name") else {
                throw StoreError.unavailable("训练动作记录损坏")
            }
            let setRows = try db.query(
                "SELECT * FROM workout_sets WHERE exercise_id = ? ORDER BY sort_order, rowid", [id])
            let sets = setRows.map { setRow in
                WorkoutSet(id: setRow.string("id") ?? UUID().uuidString,
                           exerciseID: id,
                           weightKg: setRow.double("weight_kg"),
                           reps: setRow.int("reps"),
                           isDone: setRow.bool("is_done"),
                           sortOrder: setRow.int("sort_order") ?? 0)
            }
            return WorkoutExercise(id: id, planID: planID, name: name,
                                   sortOrder: row.int("sort_order") ?? 0, sets: sets)
        }
    }

    private func makeTemplate(_ row: SQLRow) throws -> WorkoutTemplate {
        guard let id = row.string("id"), let name = row.string("name") else {
            throw StoreError.unavailable("训练模板记录损坏")
        }
        let createdAt = date(fromStamp: row.string("created_at")) ?? now
        var template = WorkoutTemplate(id: id, name: name, createdAt: createdAt)
        let db = try requireDatabase()
        let exerciseRows = try db.query(
            "SELECT * FROM template_exercises WHERE template_id = ? ORDER BY sort_order, rowid", [id])
        template.exercises = try exerciseRows.map { exerciseRow in
            guard let exerciseID = exerciseRow.string("id"), let exerciseName = exerciseRow.string("name") else {
                throw StoreError.unavailable("训练模板动作损坏")
            }
            let setRows = try db.query(
                "SELECT * FROM template_sets WHERE exercise_id = ? ORDER BY sort_order, rowid", [exerciseID])
            let sets = setRows.map { setRow in
                TemplateSet(id: setRow.string("id") ?? UUID().uuidString,
                            exerciseID: exerciseID,
                            weightKg: setRow.double("weight_kg"),
                            reps: setRow.int("reps"),
                            sortOrder: setRow.int("sort_order") ?? 0)
            }
            return TemplateExercise(id: exerciseID, templateID: id, name: exerciseName,
                                    sortOrder: exerciseRow.int("sort_order") ?? 0, sets: sets)
        }
        return template
    }

    private func makeBodyWeight(_ row: SQLRow) throws -> BodyWeight {
        guard let id = row.string("id"), let weightDate = localDate(from: row.string("date")),
              let kg = row.double("kg") else {
            throw StoreError.unavailable("体重记录损坏")
        }
        return BodyWeight(id: id, date: weightDate, kg: kg,
                          createdAt: self.date(fromStamp: row.string("created_at")) ?? now)
    }
}
