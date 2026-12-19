import Foundation

public enum Priority: Int, Codable, CaseIterable, Sendable {
    case none = 0
    case low = 1
    case normal = 2
    case high = 3

    public var text: String {
        switch self {
        case .none: return "无"
        case .low: return "低"
        case .normal: return "中"
        case .high: return "高"
        }
    }
}

public struct TaskCategory: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var colorHex: String
    public var sortOrder: Int

    public init(id: String = UUID().uuidString, name: String, colorHex: String = "#2F7BF5", sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

public struct Subtask: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var taskID: String
    public var title: String
    public var isDone: Bool
    public var sortOrder: Int

    public init(id: String = UUID().uuidString, taskID: String, title: String,
                isDone: Bool = false, sortOrder: Int = 0) {
        self.id = id
        self.taskID = taskID
        self.title = title
        self.isDone = isDone
        self.sortOrder = sortOrder
    }
}

public struct TaskItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var notes: String
    public var date: LocalDate
    public var startMinute: Int?
    public var endMinute: Int?
    public var categoryID: String?
    public var priority: Priority
    public var completedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var seriesID: String?
    public var occurrenceDate: LocalDate?
    public var workoutPlanID: String?
    public var memoID: String?
    public var deferredAt: Date?
    public var movedFromDate: LocalDate?
    /// Manual ordering inside one priority group. Ties fall back to created_at.
    public var sortOrder: Int
    public var subtasks: [Subtask]

    public init(id: String = UUID().uuidString, title: String, notes: String = "",
                date: LocalDate, startMinute: Int? = nil, endMinute: Int? = nil,
                categoryID: String? = nil, priority: Priority = .none,
                completedAt: Date? = nil, createdAt: Date, updatedAt: Date,
                seriesID: String? = nil, occurrenceDate: LocalDate? = nil,
                workoutPlanID: String? = nil, memoID: String? = nil,
                deferredAt: Date? = nil, movedFromDate: LocalDate? = nil,
                sortOrder: Int = 0, subtasks: [Subtask] = []) {
        self.id = id
        self.title = title
        self.notes = notes
        self.date = date
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.categoryID = categoryID
        self.priority = priority
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.seriesID = seriesID
        self.occurrenceDate = occurrenceDate
        self.workoutPlanID = workoutPlanID
        self.memoID = memoID
        self.deferredAt = deferredAt
        self.movedFromDate = movedFromDate
        self.sortOrder = sortOrder
        self.subtasks = subtasks
    }

    public var isCompleted: Bool { completedAt != nil }
    public var isRecurring: Bool { seriesID != nil }
    public var hasTime: Bool { startMinute != nil }
    public var isScheduled: Bool { startMinute != nil }

    public var completedSubtasks: Int { subtasks.filter(\.isDone).count }
}

/// A durable edit instruction for recurring tasks.
public enum RecurrenceEditScope: String, Codable, Sendable {
    case onlyThis
    case thisAndFollowing
}

public struct RecurrenceRule: Codable, Equatable, Sendable {
    public enum Frequency: String, Codable, CaseIterable, Sendable {
        case daily
        case weekly

        public var text: String {
            switch self {
            case .daily: return "每天"
            case .weekly: return "每周"
            }
        }
    }

    public var frequency: Frequency
    /// 0 = Monday ... 6 = Sunday. Only used for weekly rules.
    public var weekdays: Set<Int>
    public var startDate: LocalDate
    public var endDate: LocalDate?

    public init(frequency: Frequency, weekdays: Set<Int> = [], startDate: LocalDate, endDate: LocalDate? = nil) {
        self.frequency = frequency
        self.weekdays = weekdays
        self.startDate = startDate
        self.endDate = endDate
    }

    public func occurs(on date: LocalDate, calendar: AppCalendar) -> Bool {
        guard date >= startDate else { return false }
        if let endDate, date > endDate { return false }
        switch frequency {
        case .daily:
            return true
        case .weekly:
            return weekdays.contains(date.weekdayIndex(calendar: calendar))
        }
    }

    public func dates(from start: LocalDate, to end: LocalDate, calendar: AppCalendar) -> [LocalDate] {
        guard start <= end else { return [] }
        let lower = max(start, startDate)
        let upper = min(end, endDate ?? end)
        guard lower <= upper else { return [] }
        return calendar.dates(from: lower, to: upper).filter { occurs(on: $0, calendar: calendar) }
    }

    public func summary(calendar: AppCalendar) -> String {
        switch frequency {
        case .daily:
            return "每天"
        case .weekly:
            let names = weekdays.sorted().map { calendar.weekdayShort($0) }
            return names.isEmpty ? "每周" : "每周" + names.joined(separator: "、")
        }
    }
}

public struct RecurringSeries: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var notes: String
    public var categoryID: String?
    public var priority: Priority
    public var startMinute: Int?
    public var endMinute: Int?
    public var subtaskTitles: [String]
    public var rule: RecurrenceRule
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, title: String, notes: String = "",
                categoryID: String? = nil, priority: Priority = .none,
                startMinute: Int? = nil, endMinute: Int? = nil,
                subtaskTitles: [String] = [], rule: RecurrenceRule,
                createdAt: Date, updatedAt: Date) {
        self.id = id
        self.title = title
        self.notes = notes
        self.categoryID = categoryID
        self.priority = priority
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.subtaskTitles = subtaskTitles
        self.rule = rule
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct TaskDraft: Equatable, Sendable {
    public var title: String
    public var notes: String
    public var date: LocalDate
    public var startMinute: Int?
    public var endMinute: Int?
    public var categoryID: String?
    public var priority: Priority
    public var subtaskTitles: [String]
    public var recurrence: RecurrenceRule?
    /// Store IDs aligned with `subtaskTitles` while editing an existing task.
    /// A `nil` entry represents a subtask added during this edit session.
    public var subtaskIDs: [String?]

    public init(title: String, notes: String = "", date: LocalDate,
                startMinute: Int? = nil, endMinute: Int? = nil,
                categoryID: String? = nil, priority: Priority = .none,
                subtaskTitles: [String] = [], recurrence: RecurrenceRule? = nil,
                subtaskIDs: [String?] = []) {
        self.title = title
        self.notes = notes
        self.date = date
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.categoryID = categoryID
        self.priority = priority
        self.subtaskTitles = subtaskTitles
        self.recurrence = recurrence
        self.subtaskIDs = subtaskIDs
    }

    public mutating func appendSubtask(_ title: String) {
        normalizeSubtaskIDs()
        subtaskTitles.append(title)
        subtaskIDs.append(nil)
    }

    public mutating func removeSubtask(at index: Int) {
        guard subtaskTitles.indices.contains(index) else { return }
        normalizeSubtaskIDs()
        subtaskTitles.remove(at: index)
        subtaskIDs.remove(at: index)
    }

    private mutating func normalizeSubtaskIDs() {
        if subtaskIDs.count < subtaskTitles.count {
            subtaskIDs.append(contentsOf: Array(repeating: nil, count: subtaskTitles.count - subtaskIDs.count))
        } else if subtaskIDs.count > subtaskTitles.count {
            subtaskIDs.removeLast(subtaskIDs.count - subtaskTitles.count)
        }
    }
}

public enum TaskTimeEditing {
    /// Keep an existing valid end, otherwise default to a 45-minute block
    /// clamped to the end of the day. Used by the time wheel.
    public static func normalizedEnd(after start: Int, currentEnd: Int?) -> Int {
        if let currentEnd, currentEnd > start {
            return min(currentEnd, 24 * 60 - 1)
        }
        return min(start + 45, 24 * 60 - 1)
    }
}

public enum TaskValidationError: Error, Equatable, LocalizedError {
    case emptyTitle
    case invalidTimeRange
    case invalidMinute
    case emptyWeekdays

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: return "标题不能为空"
        case .invalidTimeRange: return "结束时间必须晚于开始时间"
        case .invalidMinute: return "时间格式不正确"
        case .emptyWeekdays: return "每周重复至少选择一天"
        }
    }
}

public enum TaskValidator {
    public static func normalizedTitle(_ title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func validate(_ draft: TaskDraft) throws {
        guard normalizedTitle(draft.title) != nil else { throw TaskValidationError.emptyTitle }
        try validateTimes(start: draft.startMinute, end: draft.endMinute)
        if let recurrence = draft.recurrence {
            if recurrence.frequency == .weekly && recurrence.weekdays.isEmpty {
                throw TaskValidationError.emptyWeekdays
            }
        }
    }

    public static func validateTimes(start: Int?, end: Int?) throws {
        for minute in [start, end].compactMap({ $0 }) {
            if minute < 0 || minute >= 24 * 60 { throw TaskValidationError.invalidMinute }
        }
        if let start, let end, end <= start {
            throw TaskValidationError.invalidTimeRange
        }
    }

    /// Returns the first task overlapping the proposed interval on the same date.
    public static func firstOverlap(start: Int?, end: Int?, in tasks: [TaskItem], excluding id: String?) -> TaskItem? {
        guard let start, let end else { return nil }
        return tasks.first { other in
            guard other.id != id, !other.isCompleted,
                  let otherStart = other.startMinute,
                  let otherEnd = other.endMinute ?? other.startMinute else { return false }
            return start < otherEnd && otherStart < end
        }
    }
}
