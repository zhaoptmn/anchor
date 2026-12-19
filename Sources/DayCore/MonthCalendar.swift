import Foundation

/// A fixed six-week grid for a month. The grid is Monday-first so it lines up
/// with the app's weekday labels (0 = Monday).
public struct MonthCalendar: Equatable, Sendable {
    public let monthStart: LocalDate
    /// 42 cells: leading/trailing `nil` padding plus every day of the month.
    public let days: [LocalDate?]

    public init(containing date: LocalDate, calendar: AppCalendar) {
        let start = calendar.startOfMonth(containing: date)
        monthStart = start
        let monthDates = calendar.monthDates(containing: date)
        let leading = start.weekdayIndex(calendar: calendar)
        var cells: [LocalDate?] = Array(repeating: nil, count: leading)
        cells.append(contentsOf: monthDates.map { Optional($0) })
        while cells.count < 42 { cells.append(nil) }
        days = Array(cells.prefix(42))
    }

    public var weeks: [[LocalDate?]] {
        stride(from: 0, to: 42, by: 7).map { Array(days[$0..<($0 + 7)]) }
    }

    public var monthTitle: String { "\(monthStart.year)年\(monthStart.month)月" }

    public func monthStart(offset: Int, calendar: AppCalendar) -> LocalDate {
        monthStart.adding(months: offset, calendar: calendar)
    }
}

public enum CalendarMarkKind: Int, Comparable, Sendable {
    case none = 0
    case planned = 1
    case done = 2

    public static func < (lhs: CalendarMarkKind, rhs: CalendarMarkKind) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    static func combine(_ values: [CalendarMarkKind]) -> CalendarMarkKind {
        values.max() ?? .none
    }
}

public enum CalendarMarks {
    /// Completed wins over merely planned on the same day.
    public static func workouts(_ plans: [WorkoutPlan]) -> [LocalDate: CalendarMarkKind] {
        var marks: [LocalDate: CalendarMarkKind] = [:]
        for plan in plans where plan.status != .cancelled {
            let mark: CalendarMarkKind = plan.status == .completed ? .done : .planned
            marks[plan.date] = CalendarMarkKind.combine([marks[plan.date] ?? .none, mark])
        }
        return marks
    }

    public static func diet(meals: [MealEntry], water: [WaterEntry]) -> [LocalDate: CalendarMarkKind] {
        var marks: [LocalDate: CalendarMarkKind] = [:]
        for meal in meals {
            let mark: CalendarMarkKind = meal.kind == .actual ? .done : .planned
            marks[meal.date] = CalendarMarkKind.combine([marks[meal.date] ?? .none, mark])
        }
        for entry in water {
            marks[entry.date] = CalendarMarkKind.combine([marks[entry.date] ?? .none, .done])
        }
        return marks
    }
}
