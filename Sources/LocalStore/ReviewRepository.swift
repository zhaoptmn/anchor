import Foundation
import DayCore

public extension LocalStore {
    /// One real day for the review page. All metrics are derived from the same
    /// records the rest of the app shows; `nil` means "no record of this kind".
    func reviewDay(on date: LocalDate,
                   activeTimer: ActiveTimer? = nil,
                   now: Date? = nil) throws -> ReviewDay {
        let stamp = now ?? self.now
        let tasks = try allTasks()
        let sessions = try allSessions()
        let workouts = try allWorkoutPlans()
        let meals = try allMeals()
        let water = try allWaterEntries()
        let manual = try entertainmentManualEntries(from: date, to: date)
        let budgets = try entertainmentBudgets()
        return ReviewEngine.day(on: date, calendar: calendar,
                                tasks: tasks, sessions: sessions, workouts: workouts,
                                meals: meals, water: water,
                                manualEntertainment: manual,
                                activeTimer: activeTimer, now: stamp, budgets: budgets)
    }

    /// A week or month is always built from the same source of truth and keeps
    /// the day boundaries (and missing values) intact.
    func reviewDays(from start: LocalDate, to end: LocalDate,
                    activeTimer: ActiveTimer? = nil,
                    now: Date? = nil) throws -> [ReviewDay] {
        guard end >= start else { return [] }
        let stamp = now ?? self.now
        let tasks = try allTasks()
        let sessions = try allSessions()
        let workouts = try allWorkoutPlans()
        let meals = try allMeals()
        let water = try allWaterEntries()
        let manual = try entertainmentManualEntries(from: start, to: end)
        let budgets = try entertainmentBudgets()
        return ReviewEngine.period(from: start, to: end, calendar: calendar,
                                   tasks: tasks, sessions: sessions, workouts: workouts,
                                   meals: meals, water: water,
                                   manualEntertainment: manual,
                                   activeTimer: activeTimer, now: stamp, budgets: budgets)
    }
}
