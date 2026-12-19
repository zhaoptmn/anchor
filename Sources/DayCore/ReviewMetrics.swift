import Foundation

/// The six measures shown on the review page, in the same order as the
/// stored value array. The petal order is different and lives in the view.
public enum ReviewMetric: Int, CaseIterable, Identifiable, Sendable {
    case tasks = 0
    case focus = 1
    case training = 2
    case meals = 3
    case water = 4
    case game = 5

    public var id: Int { rawValue }

    /// Stable key used by snapshot and test hooks.
    public static func named(_ name: String) -> ReviewMetric? {
        switch name {
        case "tasks": return .tasks
        case "focus": return .focus
        case "training": return .training
        case "meals": return .meals
        case "water": return .water
        case "game": return .game
        default: return nil
        }
    }

    /// Row title on the review page.
    public var title: String {
        switch self {
        case .tasks: return "完成任务"
        case .focus: return "专注时长"
        case .training: return "运动训练"
        case .meals: return "实际用餐"
        case .water: return "饮水量"
        case .game: return "娱乐时长"
        }
    }

    public var unit: String {
        switch self {
        case .tasks: return "项"
        case .focus: return "分钟"
        case .training: return "组"
        case .meals: return "餐"
        case .water: return "mL"
        case .game: return "分钟"
        }
    }

    /// Unit used by one grid cell in the weekly history.
    public var weekCellUnit: String {
        switch self {
        case .tasks: return "1 项"
        case .focus: return "15 分钟"
        case .training: return "1 组"
        case .meals: return "1 餐"
        case .water: return "250 mL"
        case .game: return "10 分钟"
        }
    }

    public var weekCellMinutes: Int {
        switch self {
        case .focus: return 15
        case .water: return 250
        case .game: return 10
        default: return 1
        }
    }

    public var minimumCells: Int {
        switch self {
        case .tasks: return 6
        case .focus: return 10
        case .training: return 12
        case .meals: return 3
        case .water: return 8
        case .game: return 6
        }
    }

    public var compactTitle: String {
        switch self {
        case .tasks: return "完成任务"
        case .focus: return "专注"
        case .training: return "训练"
        case .meals: return "用餐"
        case .water: return "饮水"
        case .game: return "娱乐"
        }
    }
}

public struct ReviewTaskMarker: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let isCompleted: Bool

    public init(id: String, title: String, isCompleted: Bool) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
    }
}

public struct ReviewFocusEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startMinute: Int
    public let endMinute: Int
    public let minutes: Int
    public let isLive: Bool

    public init(id: String, title: String, startMinute: Int, endMinute: Int,
                minutes: Int, isLive: Bool = false) {
        self.id = id
        self.title = title
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.minutes = minutes
        self.isLive = isLive
    }
}

public struct ReviewTrainingEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let planName: String
    public let exerciseName: String
    public let doneSets: Int
    public let plannedSets: Int
    public let completedWithoutSets: Bool

    public init(id: String, planName: String, exerciseName: String,
                doneSets: Int, plannedSets: Int, completedWithoutSets: Bool = false) {
        self.id = id
        self.planName = planName
        self.exerciseName = exerciseName
        self.doneSets = doneSets
        self.plannedSets = plannedSets
        self.completedWithoutSets = completedWithoutSets
    }

    public var detailText: String {
        if completedWithoutSets { return "已完成，未记组数" }
        return "已做 \(doneSets) 组" + (plannedSets > 0 ? " / 计划 \(plannedSets) 组" : "")
    }
}

public struct ReviewMealEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let mealType: MealType
    public let foods: [String]
    public let timeMinute: Int?

    public init(id: String, mealType: MealType, foods: [String], timeMinute: Int?) {
        self.id = id
        self.mealType = mealType
        self.foods = foods
        self.timeMinute = timeMinute
    }

    public var detailText: String { foods.joined(separator: "、") }
}

public struct ReviewWaterEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let timeMinute: Int?
    public let ml: Int

    public init(id: String, timeMinute: Int?, ml: Int) {
        self.id = id
        self.timeMinute = timeMinute
        self.ml = ml
    }
}

public struct ReviewEntertainmentEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let startMinute: Int?
    public let endMinute: Int?
    public let minutes: Int
    public let isLive: Bool

    public init(id: String, label: String, startMinute: Int?, endMinute: Int?,
                minutes: Int, isLive: Bool = false) {
        self.id = id
        self.label = label
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.minutes = minutes
        self.isLive = isLive
    }
}

/// One day of verified records. A `nil` value means that the source has no
/// record at all for that measure; an explicit `0` means a record exists and
/// its amount is zero.
public struct ReviewDay: Equatable, Sendable {
    public let date: LocalDate
    public let values: [Int?]
    public let taskMarkers: [ReviewTaskMarker]
    public let focusEntries: [ReviewFocusEntry]
    public let trainingEntries: [ReviewTrainingEntry]
    public let mealEntries: [ReviewMealEntry]
    public let waterEntries: [ReviewWaterEntry]
    public let entertainmentEntries: [ReviewEntertainmentEntry]
    public let gameBudgetMinutes: Int?

    public init(date: LocalDate, values: [Int?],
                taskMarkers: [ReviewTaskMarker] = [],
                focusEntries: [ReviewFocusEntry] = [],
                trainingEntries: [ReviewTrainingEntry] = [],
                mealEntries: [ReviewMealEntry] = [],
                waterEntries: [ReviewWaterEntry] = [],
                entertainmentEntries: [ReviewEntertainmentEntry] = [],
                gameBudgetMinutes: Int? = nil) {
        var padded = values
        while padded.count < ReviewMetric.allCases.count { padded.append(nil) }
        self.date = date
        self.values = Array(padded.prefix(ReviewMetric.allCases.count))
        self.taskMarkers = taskMarkers
        self.focusEntries = focusEntries
        self.trainingEntries = trainingEntries
        self.mealEntries = mealEntries
        self.waterEntries = waterEntries
        self.entertainmentEntries = entertainmentEntries
        self.gameBudgetMinutes = gameBudgetMinutes
    }

    public func value(for metric: ReviewMetric) -> Int? { values[metric.rawValue] }

    public var hasAnyRecord: Bool { values.contains { $0 != nil } }

    public var completedTaskCount: Int { values[ReviewMetric.tasks.rawValue] ?? 0 }

    public var focusMinutes: Int? { values[ReviewMetric.focus.rawValue] }
    public var setsDone: Int? { values[ReviewMetric.training.rawValue] }
    public var mealsTaken: Int? { values[ReviewMetric.meals.rawValue] }
    public var waterML: Int? { values[ReviewMetric.water.rawValue] }
    public var gameMinutes: Int? { values[ReviewMetric.game.rawValue] }
}

public enum ReviewEngine {
    /// Build a complete day from the same source records used by the review
    /// page. No sample data is injected here; callers pass real store rows.
    public static func day(on date: LocalDate,
                           calendar: AppCalendar,
                           tasks: [TaskItem],
                           sessions: [FocusSession],
                           workouts: [WorkoutPlan],
                           meals: [MealEntry],
                           water: [WaterEntry],
                           manualEntertainment: [EntertainmentManualEntry],
                           activeTimer: ActiveTimer?,
                           now: Date,
                           budgets: EntertainmentBudgets) -> ReviewDay {
        let completed = tasks.compactMap { task -> (TaskItem, Date)? in
            guard let completedAt = task.completedAt,
                  calendar.localDate(for: completedAt) == date else { return nil }
            return (task, completedAt)
        }.sorted { $0.1 < $1.1 }.map(\.0)
        let pending = tasks.filter { !$0.isCompleted && $0.date == date }
            .sorted { $0.createdAt < $1.createdAt }
        var markers: [ReviewTaskMarker] = []
        var seenTaskIDs = Set<String>()
        for task in completed where seenTaskIDs.insert(task.id).inserted {
            markers.append(ReviewTaskMarker(id: task.id, title: task.title, isCompleted: true))
        }
        for task in pending where seenTaskIDs.insert(task.id).inserted {
            markers.append(ReviewTaskMarker(id: task.id, title: task.title, isCompleted: false))
        }
        let taskValue: Int? = markers.isEmpty ? nil : completed.count

        var focusEntries: [ReviewFocusEntry] = []
        var focusSeconds = 0
        for session in sessions where session.kind == .focus {
            for segment in session.segments where segment.localDate == date && segment.seconds > 0 {
                focusSeconds += segment.seconds
                focusEntries.append(ReviewFocusEntry(
                    id: segment.id,
                    title: session.taskTitle,
                    startMinute: minuteOfDay(segment.start, on: date, calendar: calendar),
                    endMinute: minuteOfDay(segment.end, on: date, calendar: calendar, clampToMidnight: true),
                    minutes: segment.seconds / 60
                ))
            }
        }
        var gameEntries: [ReviewEntertainmentEntry] = []
        for session in sessions where session.kind == .entertainment {
            for segment in session.segments where segment.localDate == date && segment.seconds > 0 {
                gameEntries.append(ReviewEntertainmentEntry(
                    id: segment.id,
                    label: session.taskTitle.isEmpty ? "游戏娱乐" : session.taskTitle,
                    startMinute: minuteOfDay(segment.start, on: date, calendar: calendar),
                    endMinute: minuteOfDay(segment.end, on: date, calendar: calendar, clampToMidnight: true),
                    minutes: segment.seconds / 60
                ))
            }
        }
        for entry in manualEntertainment where entry.date == date {
            gameEntries.append(ReviewEntertainmentEntry(
                id: entry.id,
                label: entry.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "游戏娱乐（补记）" : entry.note,
                startMinute: nil, endMinute: nil, minutes: entry.minutes
            ))
        }
        var activeFocusSeconds = 0
        var activeGameSeconds = 0
        if let activeTimer {
            let onDate = activeTimer.seconds(on: date, at: now, calendar: calendar)
            if activeTimer.kind == .focus {
                activeFocusSeconds = onDate
                for segment in activeSegments(activeTimer, on: date, now: now, calendar: calendar) {
                    focusEntries.append(ReviewFocusEntry(
                        id: segment.id + "-live",
                        title: activeTimer.taskTitle,
                        startMinute: minuteOfDay(segment.start, on: date, calendar: calendar),
                        endMinute: minuteOfDay(segment.end, on: date, calendar: calendar, clampToMidnight: true),
                        minutes: segment.seconds / 60,
                        isLive: true
                    ))
                }
            } else {
                activeGameSeconds = onDate
                for segment in activeSegments(activeTimer, on: date, now: now, calendar: calendar) {
                    gameEntries.append(ReviewEntertainmentEntry(
                        id: segment.id + "-live",
                        label: "游戏娱乐",
                        startMinute: minuteOfDay(segment.start, on: date, calendar: calendar),
                        endMinute: minuteOfDay(segment.end, on: date, calendar: calendar, clampToMidnight: true),
                        minutes: segment.seconds / 60,
                        isLive: true
                    ))
                }
            }
        }
        focusEntries.sort { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
        gameEntries.sort { ($0.startMinute ?? 10_000, $0.id) < ($1.startMinute ?? 10_000, $1.id) }
        let focusValue: Int? = (focusSeconds + activeFocusSeconds) > 0
            ? (focusSeconds + activeFocusSeconds) / 60 : nil

        var trainingEntries: [ReviewTrainingEntry] = []
        var setsDone = 0
        var hasTrainingRecord = false
        for plan in workouts where plan.date == date && plan.status != .cancelled {
            let planDone = plan.exercises.reduce(0) { $0 + $1.sets.filter(\.isDone).count }
            if planDone > 0 || plan.status == .completed {
                hasTrainingRecord = true
                setsDone += planDone
            }
            for exercise in plan.exercises {
                let done = exercise.sets.filter(\.isDone).count
                if done > 0 {
                    trainingEntries.append(ReviewTrainingEntry(
                        id: exercise.id, planName: plan.name, exerciseName: exercise.name,
                        doneSets: done, plannedSets: exercise.sets.count
                    ))
                }
            }
            if plan.status == .completed && planDone == 0 {
                trainingEntries.append(ReviewTrainingEntry(
                    id: plan.id + "-completed", planName: plan.name, exerciseName: plan.name,
                    doneSets: 0, plannedSets: 0, completedWithoutSets: true
                ))
            }
        }
        let trainingValue: Int? = hasTrainingRecord ? setsDone : nil

        let actualMeals = meals.filter { $0.date == date && $0.kind == .actual }
        var mealEntries: [ReviewMealEntry] = []
        for type in MealType.allCases {
            let rows = actualMeals.filter { $0.mealType == type }
            guard !rows.isEmpty else { continue }
            let foods = rows.map(\.food).filter { !$0.isEmpty }
            mealEntries.append(ReviewMealEntry(
                id: "meal-\(type.rawValue)", mealType: type, foods: foods,
                timeMinute: rows.compactMap(\.timeMinute).min()
            ))
        }
        let mealValue: Int? = mealEntries.isEmpty ? nil : mealEntries.count

        let dayWater = water.filter { $0.date == date }
            .sorted { ($0.timeMinute ?? 10_000) < ($1.timeMinute ?? 10_000) }
        let waterEntries = dayWater.map {
            ReviewWaterEntry(id: $0.id, timeMinute: $0.timeMinute, ml: $0.ml)
        }
        let waterValue: Int? = dayWater.isEmpty ? nil : dayWater.reduce(0) { $0 + $1.ml }

        let savedGame = EntertainmentMath.usedMinutes(on: date, sessions: sessions, manual: manualEntertainment)
        let usedGame = savedGame + activeGameSeconds / 60
        let hasGame = !gameEntries.isEmpty
        let gameValue: Int? = hasGame ? usedGame : nil
        let budget = budgets.budget(for: date, calendar: calendar)

        return ReviewDay(
            date: date,
            values: [taskValue, focusValue, trainingValue, mealValue, waterValue, gameValue],
            taskMarkers: markers,
            focusEntries: focusEntries,
            trainingEntries: trainingEntries,
            mealEntries: mealEntries,
            waterEntries: waterEntries,
            entertainmentEntries: gameEntries,
            gameBudgetMinutes: budget
        )
    }

    public static func period(from start: LocalDate, to end: LocalDate,
                              calendar: AppCalendar,
                              tasks: [TaskItem], sessions: [FocusSession],
                              workouts: [WorkoutPlan], meals: [MealEntry],
                              water: [WaterEntry],
                              manualEntertainment: [EntertainmentManualEntry],
                              activeTimer: ActiveTimer?, now: Date,
                              budgets: EntertainmentBudgets) -> [ReviewDay] {
        guard end >= start else { return [] }
        var result: [ReviewDay] = []
        var cursor = start
        var guardCount = 0
        while cursor <= end && guardCount < 4000 {
            guardCount += 1
            result.append(day(on: cursor, calendar: calendar, tasks: tasks, sessions: sessions,
                              workouts: workouts, meals: meals, water: water,
                              manualEntertainment: manualEntertainment,
                              activeTimer: activeTimer, now: now, budgets: budgets))
            cursor = cursor.adding(days: 1, calendar: calendar)
        }
        return result
    }

    public static func aggregate(_ days: [ReviewDay]) -> [Int?] {
        (0..<ReviewMetric.allCases.count).map { index in
            let values = days.compactMap { $0.values[index] }
            return values.isEmpty ? nil : values.reduce(0, +)
        }
    }

    private static func activeSegments(_ timer: ActiveTimer, on date: LocalDate,
                                       now: Date, calendar: AppCalendar) -> [TimeSegment] {
        var segments = timer.closedSegments
        if timer.phase == .running, let start = timer.segmentStart {
            segments.append(contentsOf: SegmentSplitter.split(start: start, end: max(start, now),
                                                               calendar: calendar))
        }
        return segments.filter { $0.localDate == date && $0.seconds > 0 }
    }

    private static func minuteOfDay(_ instant: Date, on date: LocalDate,
                                    calendar: AppCalendar, clampToMidnight: Bool = false) -> Int {
        let start = calendar.startOfDay(for: date)
        let raw = Int(instant.timeIntervalSince(start).rounded() / 60)
        return min(clampToMidnight ? 1440 : 1439, max(0, raw))
    }
}
