import Foundation

public struct DaySummary: Equatable, Sendable, Identifiable {
    public var date: LocalDate
    public var completedTaskCount: Int
    public var focusSeconds: Int?
    public var workouts: [WorkoutBrief]
    public var actualMealTypes: [MealType]
    public var waterML: Int?
    public var entertainmentMinutes: Int?

    public var id: String { date.isoString }

    public init(date: LocalDate, completedTaskCount: Int, focusSeconds: Int?,
                workouts: [WorkoutBrief], actualMealTypes: [MealType],
                waterML: Int?, entertainmentMinutes: Int?) {
        self.date = date
        self.completedTaskCount = completedTaskCount
        self.focusSeconds = focusSeconds
        self.workouts = workouts
        self.actualMealTypes = actualMealTypes
        self.waterML = waterML
        self.entertainmentMinutes = entertainmentMinutes
    }

    public var workoutRecordCount: Int {
        workouts.filter { $0.status == .completed }.count
    }

    public var finishedWorkoutSets: Int {
        workouts.reduce(0) { $0 + $1.completedSetCount }
    }

    /// Data page wording: completed records first, then a planned-but-not-done
    /// state, then a truly empty day.
    public var workoutStatusText: String {
        if workoutRecordCount > 0 { return "\(workoutRecordCount) 次 · \(finishedWorkoutSets) 组" }
        if finishedWorkoutSets > 0 { return "进行中 · \(finishedWorkoutSets) 组" }
        if !workouts.isEmpty { return "待训练" }
        return "未记录"
    }
}

public struct PeriodSummary: Equatable, Sendable {
    public var start: LocalDate
    public var end: LocalDate
    public var days: [DaySummary]

    public init(start: LocalDate, end: LocalDate, days: [DaySummary]) {
        self.start = start
        self.end = end
        self.days = days
    }

    public var completedTaskCount: Int {
        days.reduce(0) { $0 + $1.completedTaskCount }
    }

    public var focusSeconds: Int? {
        let values = days.compactMap(\.focusSeconds)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    public var waterML: Int? {
        let values = days.compactMap(\.waterML)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    public var entertainmentMinutes: Int? {
        let values = days.compactMap(\.entertainmentMinutes)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    public var actualMealCount: Int {
        days.reduce(0) { $0 + $1.actualMealTypes.count }
    }

    public var workoutRecordCount: Int {
        days.reduce(0) { $0 + $1.workoutRecordCount }
    }

    public var workoutSetCount: Int {
        days.reduce(0) { $0 + $1.finishedWorkoutSets }
    }
}

public enum SummaryBuilder {
    public static func focusTotals(sessions: [FocusSession]) -> FocusTotals {
        var byTask: [String: Int] = [:]
        var nextSteps: [String: String] = [:]
        let sorted = sessions.sorted { $0.createdAt < $1.createdAt }
        for session in sorted {
            if let taskID = session.taskID {
                byTask[taskID, default: 0] += session.totalSeconds
                let step = session.nextStep.trimmingCharacters(in: .whitespacesAndNewlines)
                if !step.isEmpty { nextSteps[taskID] = step }
            }
        }
        return FocusTotals(byTask: byTask, lastNextStep: nextSteps)
    }

    public static func day(_ date: LocalDate, calendar: AppCalendar,
                           tasks: [TaskItem], sessions: [FocusSession],
                           workouts: [WorkoutPlan], meals: [MealEntry],
                           water: [WaterEntry], manualEntertainment: [EntertainmentManualEntry],
                           liveActiveTimer: ActiveTimer? = nil, now: Date? = nil) -> DaySummary {
        let completed = tasks.filter { task in
            guard let completedAt = task.completedAt else { return false }
            return LocalDate(completedAt, calendar: calendar) == date
        }.count

        let focusSessionsOnDay = sessions.filter { $0.kind == .focus && $0.seconds(on: date) > 0 }
        let focusSeconds: Int? = focusSessionsOnDay.isEmpty
            ? nil
            : focusSessionsOnDay.reduce(0) { $0 + $1.seconds(on: date) }

        let dayWorkouts = workouts.filter { $0.date == date }
            .map { plan in
                WorkoutBrief(planID: plan.id, name: plan.name, startMinute: plan.startMinute,
                             endMinute: plan.endMinute, status: plan.status,
                             plannedSetCount: plan.plannedSetCount,
                             completedSetCount: plan.completedSetCount)
            }
            .filter { $0.status != .cancelled }

        let mealTypes = DietMath.actualMealTypes(meals, on: date)
        let waterEntries = water.filter { $0.date == date }
        let waterML: Int? = waterEntries.isEmpty ? nil : waterEntries.reduce(0) { $0 + $1.ml }

        var entertainment = EntertainmentMath.usedMinutes(on: date, sessions: sessions,
                                                          manual: manualEntertainment)
        if let liveActiveTimer, liveActiveTimer.kind == .entertainment {
            let seconds = liveActiveTimer.seconds(on: date, at: now ?? liveActiveTimer.lastHeartbeat,
                                                  calendar: calendar)
            entertainment += seconds / 60
        }
        let hasEntertainment = sessions.contains { $0.kind == .entertainment && $0.seconds(on: date) > 0 }
            || manualEntertainment.contains { $0.date == date }
            || (liveActiveTimer?.kind == .entertainment)
        let entertainmentMinutes: Int? = hasEntertainment ? entertainment : nil

        return DaySummary(date: date, completedTaskCount: completed,
                          focusSeconds: focusSeconds, workouts: dayWorkouts,
                          actualMealTypes: mealTypes, waterML: waterML,
                          entertainmentMinutes: entertainmentMinutes)
    }

    public static func period(start: LocalDate, end: LocalDate, calendar: AppCalendar,
                              tasks: [TaskItem], sessions: [FocusSession],
                              workouts: [WorkoutPlan], meals: [MealEntry],
                              water: [WaterEntry], manualEntertainment: [EntertainmentManualEntry],
                              liveActiveTimer: ActiveTimer? = nil, now: Date? = nil) -> PeriodSummary {
        let days = calendar.dates(from: start, to: end).map { date in
            day(date, calendar: calendar, tasks: tasks, sessions: sessions,
                workouts: workouts, meals: meals, water: water,
                manualEntertainment: manualEntertainment,
                liveActiveTimer: liveActiveTimer, now: now)
        }
        return PeriodSummary(start: start, end: end, days: days)
    }

    public static func week(containing date: LocalDate, calendar: AppCalendar,
                            tasks: [TaskItem], sessions: [FocusSession],
                            workouts: [WorkoutPlan], meals: [MealEntry],
                            water: [WaterEntry], manualEntertainment: [EntertainmentManualEntry]) -> PeriodSummary {
        let start = calendar.startOfWeek(containing: date)
        let end = start.adding(days: 6, calendar: calendar)
        return period(start: start, end: end, calendar: calendar, tasks: tasks, sessions: sessions,
                      workouts: workouts, meals: meals, water: water, manualEntertainment: manualEntertainment)
    }

    public static func month(containing date: LocalDate, calendar: AppCalendar,
                             tasks: [TaskItem], sessions: [FocusSession],
                             workouts: [WorkoutPlan], meals: [MealEntry],
                             water: [WaterEntry], manualEntertainment: [EntertainmentManualEntry]) -> PeriodSummary {
        let start = calendar.startOfMonth(containing: date)
        let end = calendar.endOfMonth(containing: date)
        return period(start: start, end: end, calendar: calendar, tasks: tasks, sessions: sessions,
                      workouts: workouts, meals: meals, water: water, manualEntertainment: manualEntertainment)
    }
}
