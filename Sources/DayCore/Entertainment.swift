import Foundation

public struct EntertainmentManualEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var date: LocalDate
    public var minutes: Int
    public var note: String
    public var createdAt: Date

    public init(id: String = UUID().uuidString, date: LocalDate, minutes: Int,
                note: String = "", createdAt: Date) {
        self.id = id
        self.date = date
        self.minutes = minutes
        self.note = note
        self.createdAt = createdAt
    }
}

public struct EntertainmentBudgets: Equatable, Sendable {
    /// nil means the user has never set a budget.
    public var weekdayMinutes: Int?
    public var weekendMinutes: Int?

    public init(weekdayMinutes: Int? = nil, weekendMinutes: Int? = nil) {
        self.weekdayMinutes = weekdayMinutes
        self.weekendMinutes = weekendMinutes
    }

    public func budget(for date: LocalDate, calendar: AppCalendar) -> Int? {
        date.isWeekend(calendar: calendar) ? weekendMinutes : weekdayMinutes
    }
}

public enum EntertainmentBudgetState: Equatable, Sendable {
    case unset
    case remaining(Int)
    case exactlyUsedUp
    case over(Int)

    public var text: String {
        switch self {
        case .unset: return "设置时间预算"
        case .remaining(let minutes): return "剩余 \(minutes) 分钟"
        case .exactlyUsedUp: return "已用完"
        case .over(let minutes): return "已超出 \(minutes) 分钟"
        }
    }

    public var isOver: Bool {
        if case .over = self { return true }
        return false
    }
}

public struct EntertainmentDay: Equatable, Sendable {
    public var date: LocalDate
    public var budgetMinutes: Int?
    public var usedMinutes: Int
    public var state: EntertainmentBudgetState

    public init(date: LocalDate, budgetMinutes: Int?, usedMinutes: Int, state: EntertainmentBudgetState) {
        self.date = date
        self.budgetMinutes = budgetMinutes
        self.usedMinutes = usedMinutes
        self.state = state
    }
}

public enum EntertainmentMath {
    public static func state(budget: Int?, used: Int) -> EntertainmentBudgetState {
        guard let budget else { return .unset }
        if used < budget { return .remaining(budget - used) }
        if used == budget { return .exactlyUsedUp }
        return .over(used - budget)
    }

    /// Used minutes are the sum of saved entertainment segments and manual entries.
    public static func usedMinutes(on date: LocalDate, sessions: [FocusSession],
                                   manual: [EntertainmentManualEntry]) -> Int {
        let seconds = sessions.filter { $0.kind == .entertainment }
            .reduce(0) { $0 + $1.seconds(on: date) }
        let manualMinutes = manual.filter { $0.date == date }.reduce(0) { $0 + $1.minutes }
        // Round down partial minutes so a running timer never inflates past the truth.
        return seconds / 60 + manualMinutes
    }

    public static func liveUsedMinutes(on date: LocalDate, sessions: [FocusSession],
                                       manual: [EntertainmentManualEntry],
                                       activeTimer: ActiveTimer?, now: Date,
                                       calendar: AppCalendar) -> Int {
        var used = usedMinutes(on: date, sessions: sessions, manual: manual)
        if let activeTimer, activeTimer.kind == .entertainment {
            used += activeTimer.seconds(on: date, at: now, calendar: calendar) / 60
        }
        return used
    }
}

public enum EntertainmentValidationError: Error, Equatable, LocalizedError {
    case invalidBudget
    case invalidMinutes

    public var errorDescription: String? {
        switch self {
        case .invalidBudget: return "预算必须为零或正整数"
        case .invalidMinutes: return "时长必须为正整数"
        }
    }
}

/// Copy used by the big entertainment status block. Kept in DayCore so the
/// unset/zero/used-up/over states are verifiable without a running view.
public struct EntertainmentPresentation: Equatable, Sendable {
    public let headline: String
    public let bigText: String
    public let unit: String
    public let detail: String
    public let isOver: Bool

    public static func make(day: EntertainmentDay, isToday: Bool) -> EntertainmentPresentation {
        let prefix = isToday ? "今天" : "这一天"
        switch day.state {
        case .unset:
            return EntertainmentPresentation(
                headline: "\(prefix)还可以玩", bigText: "不限", unit: "",
                detail: "已用 \(day.usedMinutes) 分钟 · 预算未设置", isOver: false)
        case .remaining(let remaining):
            return EntertainmentPresentation(
                headline: "\(prefix)还可以玩", bigText: "\(remaining)", unit: "分钟",
                detail: "已用 \(day.usedMinutes) 分钟 / 预算 \(day.budgetMinutes ?? 0) 分钟",
                isOver: false)
        case .exactlyUsedUp:
            return EntertainmentPresentation(
                headline: "\(prefix)的额度已用完", bigText: "0", unit: "分钟",
                detail: "已用 \(day.usedMinutes) 分钟 / 预算 \(day.budgetMinutes ?? 0) 分钟",
                isOver: false)
        case .over(let over):
            return EntertainmentPresentation(
                headline: "\(prefix)已超出", bigText: "\(over)", unit: "分钟",
                detail: "已用 \(day.usedMinutes) 分钟 / 预算 \(day.budgetMinutes ?? 0) 分钟",
                isOver: true)
        }
    }
}


/// Everything the entertainment page shows, derived from one shared timer and
/// one day's records. Times are exact seconds (not rounded minutes) so the
/// sandglass and the big number never disagree.
public struct EntertainmentClock: Equatable, Sendable {
    public let date: LocalDate
    public let budgetSeconds: Int?
    public let usedSeconds: Int
    public let activeElapsedSeconds: Int
    public let isActive: Bool
    public let isPaused: Bool
    public let statusText: String
    public let titleText: String
    public let mainText: String
    public let detailText: String
    public let usedText: String
    public let progressText: String
    public let progressFraction: Double
    public let isOver: Bool
    public let isUnset: Bool
    public let isLink: Bool

    public var upperSandFraction: Double { isUnset ? 0 : max(0, 1 - progressFraction) }
    public var lowerSandFraction: Double { isUnset ? 0 : progressFraction }

    public static func clockText(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    public static func make(date: LocalDate, budgetMinutes: Int?, sessions: [FocusSession],
                            manual: [EntertainmentManualEntry], activeTimer: ActiveTimer?,
                            at now: Date, calendar: AppCalendar) -> EntertainmentClock {
        let savedSeconds = sessions.filter { $0.kind == .entertainment }
            .reduce(0) { $0 + $1.seconds(on: date) }
        let manualSeconds = manual.filter { $0.date == date }
            .reduce(0) { $0 + max(0, $1.minutes) * 60 }
        let activeSeconds = activeTimer?.seconds(on: date, at: now, calendar: calendar) ?? 0
        let activeElapsed = activeTimer?.elapsedSeconds(at: now) ?? 0
        let used = savedSeconds + manualSeconds + activeSeconds
        let budget = budgetMinutes.map { max(0, $0) * 60 }

        let isActive = activeTimer != nil
        let isPaused = activeTimer?.phase != .running && isActive
        let status = isActive ? (isPaused ? "已暂停" : "计时中") : "未开始"

        let title: String
        let main: String
        var detail: String
        var isOver = false
        var isUnset = false
        var isLink = false

        if let budget {
            if used > budget {
                isOver = true
                title = "已超出预算"
                main = clockText(used - budget)
            } else if used == budget {
                title = "今日已用完"
                main = clockText(0)
            } else {
                title = "今日剩余"
                main = clockText(budget - used)
            }
            detail = isActive ? "本次已玩 \(clockText(activeElapsed))" : "今日已用 \(clockText(used))"
        } else {
            isUnset = true
            if isActive {
                title = "本次计时"
                main = clockText(activeElapsed)
                detail = "今日已用 \(clockText(used))"
            } else {
                title = "尚未设置预算"
                main = "设置时间预算"
                detail = "今日已用 \(clockText(used))"
                isLink = true
            }
        }

        let fraction: Double
        if let budget {
            fraction = budget == 0 ? 1 : min(1, Double(used) / Double(budget))
        } else {
            fraction = 0
        }

        let progress: String
        if budget == nil {
            progress = "未设置时间预算"
        } else if budget == 0, used == 0 {
            progress = "今日预算为 0 分钟"
        } else if isOver {
            progress = "已超出 \(clockText(used - (budget ?? 0)))"
        } else {
            let total = max(1, budget ?? 1)
            progress = "已用 \(Int(floor(Double(used) / Double(total) * 100)))%"
        }

        return EntertainmentClock(date: date, budgetSeconds: budget, usedSeconds: used,
                                  activeElapsedSeconds: activeElapsed,
                                  isActive: isActive, isPaused: isPaused, statusText: status,
                                  titleText: title, mainText: main, detailText: detail,
                                  usedText: clockText(used), progressText: progress,
                                  progressFraction: fraction, isOver: isOver,
                                  isUnset: isUnset, isLink: isLink)
    }
}
