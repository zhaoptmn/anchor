import Foundation

public struct Memo: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date
    public var convertedTaskID: String?

    public init(id: String = UUID().uuidString, body: String, createdAt: Date,
                updatedAt: Date, convertedTaskID: String? = nil) {
        self.id = id
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.convertedTaskID = convertedTaskID
    }

    public var isConverted: Bool { convertedTaskID != nil }
}

/// What the single hero card on the home screen should show, in priority order.
public enum HomeCardKind: Equatable, Sendable {
    case activeTimer
    case deferred
    case scheduled
    case unscheduledOnly
    case noTasks
    case allComplete
}

public struct HomeCard: Equatable, Sendable {
    public var kind: HomeCardKind
    public var task: TaskItem?
    public var nextStep: String
    public var elapsedSeconds: Int
    public var activeTimer: ActiveTimer?

    public init(kind: HomeCardKind, task: TaskItem? = nil, nextStep: String = "",
                elapsedSeconds: Int = 0, activeTimer: ActiveTimer? = nil) {
        self.kind = kind
        self.task = task
        self.nextStep = nextStep
        self.elapsedSeconds = elapsedSeconds
        self.activeTimer = activeTimer
    }
}

public struct FocusTotals: Equatable, Sendable {
    /// Total focus seconds per task id.
    public var byTask: [String: Int]
    /// Latest "next step" sentence per task id.
    public var lastNextStep: [String: String]

    public init(byTask: [String: Int] = [:], lastNextStep: [String: String] = [:]) {
        self.byTask = byTask
        self.lastNextStep = lastNextStep
    }
}

public enum HomeSelector {
    public static func select(today: LocalDate, tasks: [TaskItem], activeTimer: ActiveTimer?,
                              totals: FocusTotals) -> HomeCard {
        let todays = tasks.filter { $0.date == today }
        if let timer = activeTimer {
            let task = todays.first(where: { $0.id == timer.taskID }) ?? tasks.first(where: { $0.id == timer.taskID })
            return HomeCard(kind: .activeTimer, task: task, nextStep: timer.nextStep,
                            elapsedSeconds: timer.elapsedSeconds(at: timer.lastHeartbeat),
                            activeTimer: timer)
        }
        let incomplete = todays.filter { !$0.isCompleted }
        if let deferred = incomplete
            .filter({ $0.deferredAt != nil })
            .sorted(by: { ($0.deferredAt ?? .distantPast) > ($1.deferredAt ?? .distantPast) })
            .first {
            let elapsed = totals.byTask[deferred.id] ?? 0
            let next = totals.lastNextStep[deferred.id] ?? ""
            return HomeCard(kind: .deferred, task: deferred, nextStep: next, elapsedSeconds: elapsed)
        }
        if let earliest = incomplete
            .filter({ $0.startMinute != nil })
            .sorted(by: { ($0.startMinute ?? .max, $0.createdAt) < ($1.startMinute ?? .max, $1.createdAt) })
            .first {
            let elapsed = totals.byTask[earliest.id] ?? 0
            return HomeCard(kind: .scheduled, task: earliest, elapsedSeconds: elapsed)
        }
        if let firstUnscheduled = incomplete.first {
            let elapsed = totals.byTask[firstUnscheduled.id] ?? 0
            let next = totals.lastNextStep[firstUnscheduled.id] ?? ""
            return HomeCard(kind: .unscheduledOnly, task: firstUnscheduled,
                            nextStep: next, elapsedSeconds: elapsed)
        }
        if todays.isEmpty {
            return HomeCard(kind: .noTasks)
        }
        return HomeCard(kind: .allComplete)
    }
}
