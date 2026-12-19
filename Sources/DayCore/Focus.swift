import Foundation

public enum TimerKind: String, Codable, Sendable {
    case focus
    case entertainment
}

public enum FocusMode: String, Codable, CaseIterable, Sendable {
    case stopwatch
    case countdown
    case pomodoro

    public var text: String {
        switch self {
        case .stopwatch: return "正计时"
        case .countdown: return "倒计时"
        case .pomodoro: return "番茄钟"
        }
    }
}

public enum TimerPhase: String, Codable, Sendable {
    case running
    case paused
    case confirming
}

/// One contiguous active interval, attributed to the local day it started in.
/// A single real interval crossing midnight is split into several segments.
public struct TimeSegment: Codable, Equatable, Sendable, Identifiable {
    public var start: Date
    public var end: Date
    public var seconds: Int
    public var localDate: LocalDate

    public var id: String {
        "\(Int(start.timeIntervalSince1970))-\(Int(end.timeIntervalSince1970))"
    }

    public init(start: Date, end: Date, seconds: Int, localDate: LocalDate) {
        self.start = start
        self.end = end
        self.seconds = seconds
        self.localDate = localDate
    }
}

public enum SegmentSplitter {
    /// Split an interval at local midnights. Total seconds always equals the whole interval.
    public static func split(start: Date, end: Date, calendar: AppCalendar) -> [TimeSegment] {
        guard end > start else { return [] }
        var result: [TimeSegment] = []
        var cursor = start
        var guardCount = 0
        while cursor < end && guardCount < 10_000 {
            guardCount += 1
            let day = calendar.localDate(for: cursor)
            let nextMidnight = calendar.startOfDay(for: day.adding(days: 1, calendar: calendar))
            let segmentEnd = min(end, nextMidnight > cursor ? nextMidnight : end)
            let seconds = Int(segmentEnd.timeIntervalSince(cursor).rounded())
            if seconds > 0 {
                result.append(TimeSegment(start: cursor, end: segmentEnd, seconds: seconds, localDate: day))
            }
            if segmentEnd <= cursor { break }
            cursor = segmentEnd
        }
        return result
    }
}

public struct FocusSession: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var taskID: String?
    public var taskTitle: String
    public var kind: TimerKind
    public var mode: FocusMode
    public var plannedSeconds: Int?
    public var startedAt: Date
    public var endedAt: Date
    public var segments: [TimeSegment]
    public var nextStep: String
    public var createdAt: Date

    public init(id: String = UUID().uuidString, taskID: String?, taskTitle: String,
                kind: TimerKind = .focus, mode: FocusMode, plannedSeconds: Int? = nil,
                startedAt: Date, endedAt: Date, segments: [TimeSegment],
                nextStep: String = "", createdAt: Date) {
        self.id = id
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.kind = kind
        self.mode = mode
        self.plannedSeconds = plannedSeconds
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.segments = segments
        self.nextStep = nextStep
        self.createdAt = createdAt
    }

    public var totalSeconds: Int { segments.reduce(0) { $0 + $1.seconds } }

    public func seconds(on date: LocalDate) -> Int {
        segments.filter { $0.localDate == date }.reduce(0) { $0 + $1.seconds }
    }
}

/// The single unprocessed timer. Persisted so a crash or quit can be reconciled.
public struct ActiveTimer: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var kind: TimerKind
    public var mode: FocusMode
    public var plannedSeconds: Int?
    public var taskID: String?
    public var taskTitle: String
    public var startedAt: Date
    public var phase: TimerPhase
    public var closedSegments: [TimeSegment]
    public var segmentStart: Date?
    public var pauseStartedAt: Date?
    public var lastHeartbeat: Date
    public var nextStep: String
    public var targetReached: Bool
    public var needsReconciliation: Bool
    /// Number of manual pauses in this timer. Kept with the persisted timer so
    /// a quit/reopen cannot reset the pomodoro nudge.
    public var pauseCount: Int
    /// Completed pause time inside this timer, before the current pause.
    public var completedPauseSeconds: Int

    public init(id: String = UUID().uuidString, kind: TimerKind = .focus, mode: FocusMode,
                plannedSeconds: Int? = nil, taskID: String?, taskTitle: String,
                startedAt: Date, phase: TimerPhase = .running,
                closedSegments: [TimeSegment] = [], segmentStart: Date? = nil,
                pauseStartedAt: Date? = nil, lastHeartbeat: Date, nextStep: String = "",
                targetReached: Bool = false, needsReconciliation: Bool = false,
                pauseCount: Int = 0, completedPauseSeconds: Int = 0) {
        self.id = id
        self.kind = kind
        self.mode = mode
        self.plannedSeconds = plannedSeconds
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.startedAt = startedAt
        self.phase = phase
        self.closedSegments = closedSegments
        self.segmentStart = segmentStart
        self.pauseStartedAt = pauseStartedAt
        self.lastHeartbeat = lastHeartbeat
        self.nextStep = nextStep
        self.targetReached = targetReached
        self.needsReconciliation = needsReconciliation
        self.pauseCount = pauseCount
        self.completedPauseSeconds = completedPauseSeconds
    }

    public var accumulatedSeconds: Int {
        closedSegments.reduce(0) { $0 + $1.seconds }
    }

    /// Total time spent paused in this timer, including an ongoing pause.
    public func totalPausedSeconds(at now: Date) -> Int {
        var total = max(0, completedPauseSeconds)
        if phase == .paused, let pauseStartedAt {
            total += Int(max(0, now.timeIntervalSince(pauseStartedAt)).rounded())
        }
        return total
    }

    public func elapsedSeconds(at now: Date) -> Int {
        var raw = accumulatedSeconds
        if phase == .running, let segmentStart {
            raw += Int(max(0, now.timeIntervalSince(segmentStart)).rounded())
        }
        if mode != .stopwatch, let plannedSeconds {
            return min(raw, max(0, plannedSeconds))
        }
        return max(0, raw)
    }

    /// Seconds of this timer that belong to a specific local day, including the open segment.
    public func seconds(on date: LocalDate, at now: Date, calendar: AppCalendar) -> Int {
        var total = closedSegments.filter { $0.localDate == date }.reduce(0) { $0 + $1.seconds }
        if phase == .running, let segmentStart {
            total += SegmentSplitter.split(start: segmentStart, end: max(now, segmentStart), calendar: calendar)
                .filter { $0.localDate == date }
                .reduce(0) { $0 + $1.seconds }
        }
        return total
    }

    public func remainingSeconds(at now: Date) -> Int? {
        guard mode != .stopwatch, let plannedSeconds else { return nil }
        return max(0, plannedSeconds - elapsedSeconds(at: now))
    }

    /// Progress 0...1 for countdown/pomodoro.
    public func progress(at now: Date) -> Double? {
        guard mode != .stopwatch, let plannedSeconds, plannedSeconds > 0 else { return nil }
        return min(1, Double(elapsedSeconds(at: now)) / Double(plannedSeconds))
    }

    private func targetReachedNow(at now: Date) -> Bool {
        guard mode != .stopwatch, let plannedSeconds else { return false }
        return elapsedSeconds(at: now) >= plannedSeconds
    }

    /// Close an open running segment, capped at the target for countdown modes.
    private mutating func closeOpenSegment(at now: Date, calendar: AppCalendar, capAtTarget: Bool) {
        guard phase == .running, let segmentStart else { return }
        var end = max(now, segmentStart)
        if capAtTarget, mode != .stopwatch, let plannedSeconds {
            let remaining = max(0, plannedSeconds - accumulatedSeconds)
            end = min(end, segmentStart.addingTimeInterval(TimeInterval(remaining)))
        }
        let parts = SegmentSplitter.split(start: segmentStart, end: end, calendar: calendar)
        closedSegments.append(contentsOf: parts)
        self.segmentStart = nil
    }

    public mutating func pause(at now: Date, calendar: AppCalendar) {
        if targetReachedNow(at: now) {
            beginConfirmation(at: now, calendar: calendar)
            return
        }
        closeOpenSegment(at: now, calendar: calendar, capAtTarget: false)
        phase = .paused
        pauseStartedAt = now
        pauseCount += 1
        lastHeartbeat = now
    }

    public mutating func resume(at now: Date) {
        guard phase == .paused else { return }
        if let pauseStartedAt {
            completedPauseSeconds += Int(max(0, now.timeIntervalSince(pauseStartedAt)).rounded())
        }
        phase = .running
        segmentStart = now
        pauseStartedAt = nil
        lastHeartbeat = now
    }

    /// Periodic heartbeat. Returns true when the planned target has just been reached.
    @discardableResult
    public mutating func heartbeat(at now: Date, calendar: AppCalendar) -> Bool {
        lastHeartbeat = now
        guard phase == .running else { return false }
        if targetReachedNow(at: now) {
            closeOpenSegment(at: now, calendar: calendar, capAtTarget: true)
            phase = .confirming
            targetReached = true
            return true
        }
        return false
    }

    /// "结束" or automatic stop. Opening the confirmation screen never keeps accumulating.
    public mutating func beginConfirmation(at now: Date, calendar: AppCalendar) {
        let reached = targetReachedNow(at: now)
        closeOpenSegment(at: now, calendar: calendar, capAtTarget: reached)
        phase = .confirming
        targetReached = reached
        lastHeartbeat = now
    }

    /// "返回计时" from the confirmation screen: paused, nothing added.
    public mutating func returnToPaused(at now: Date) {
        phase = .paused
        segmentStart = nil
        pauseStartedAt = now
        targetReached = false
        lastHeartbeat = now
    }

    public mutating func setNextStep(_ text: String) {
        nextStep = text
    }

    public func makeSession(endedAt now: Date, calendar: AppCalendar) -> FocusSession {
        var segments = closedSegments
        if phase == .running, let segmentStart {
            segments.append(contentsOf: SegmentSplitter.split(start: segmentStart,
                                                              end: max(now, segmentStart),
                                                              calendar: calendar))
        }
        if mode != .stopwatch, let plannedSeconds {
            // Safety net: never persist more than the planned target.
            var remaining = plannedSeconds
            var capped: [TimeSegment] = []
            for segment in segments {
                guard remaining > 0 else { break }
                if segment.seconds <= remaining {
                    capped.append(segment)
                    remaining -= segment.seconds
                } else {
                    let end = segment.start.addingTimeInterval(TimeInterval(remaining))
                    capped.append(TimeSegment(start: segment.start, end: end,
                                              seconds: remaining, localDate: segment.localDate))
                    remaining = 0
                }
            }
            segments = capped
        }
        let ended = segments.last?.end ?? now
        return FocusSession(id: id, taskID: taskID, taskTitle: taskTitle, kind: kind,
                            mode: mode, plannedSeconds: plannedSeconds,
                            startedAt: startedAt, endedAt: ended, segments: segments,
                            nextStep: nextStep, createdAt: now)
    }

    /// Called on launch for a persisted timer. The time while the app was not running is excluded.
    public mutating func recoverInterrupted(at now: Date, calendar: AppCalendar) {
        if phase == .running {
            let cutoff = min(now, lastHeartbeat)
            closeOpenSegment(at: cutoff, calendar: calendar, capAtTarget: false)
            phase = .paused
            pauseStartedAt = now
        }
        needsReconciliation = true
        lastHeartbeat = now
    }
}

extension ActiveTimer {
    enum CodingKeys: String, CodingKey {
        case id, kind, mode, plannedSeconds, taskID, taskTitle, startedAt, phase
        case closedSegments, segmentStart, pauseStartedAt, lastHeartbeat, nextStep
        case targetReached, needsReconciliation, pauseCount, completedPauseSeconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        kind = try c.decodeIfPresent(TimerKind.self, forKey: .kind) ?? .focus
        mode = try c.decodeIfPresent(FocusMode.self, forKey: .mode) ?? .stopwatch
        plannedSeconds = try c.decodeIfPresent(Int.self, forKey: .plannedSeconds)
        taskID = try c.decodeIfPresent(String.self, forKey: .taskID)
        taskTitle = try c.decodeIfPresent(String.self, forKey: .taskTitle) ?? ""
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date.distantPast
        phase = try c.decodeIfPresent(TimerPhase.self, forKey: .phase) ?? .paused
        closedSegments = try c.decodeIfPresent([TimeSegment].self, forKey: .closedSegments) ?? []
        segmentStart = try c.decodeIfPresent(Date.self, forKey: .segmentStart)
        pauseStartedAt = try c.decodeIfPresent(Date.self, forKey: .pauseStartedAt)
        lastHeartbeat = try c.decodeIfPresent(Date.self, forKey: .lastHeartbeat) ?? startedAt
        nextStep = try c.decodeIfPresent(String.self, forKey: .nextStep) ?? ""
        targetReached = try c.decodeIfPresent(Bool.self, forKey: .targetReached) ?? false
        needsReconciliation = try c.decodeIfPresent(Bool.self, forKey: .needsReconciliation) ?? false
        pauseCount = try c.decodeIfPresent(Int.self, forKey: .pauseCount) ?? 0
        completedPauseSeconds = try c.decodeIfPresent(Int.self, forKey: .completedPauseSeconds) ?? 0
    }
}

public struct TimerFactory {
    public static func start(taskID: String?, taskTitle: String, kind: TimerKind = .focus,
                             mode: FocusMode, plannedSeconds: Int?, now: Date) -> ActiveTimer {
        ActiveTimer(kind: kind, mode: mode, plannedSeconds: plannedSeconds,
                    taskID: taskID, taskTitle: taskTitle, startedAt: now,
                    phase: .running, segmentStart: now, lastHeartbeat: now)
    }

    public static func plannedSeconds(mode: FocusMode, minutes: Int?) -> Int? {
        switch mode {
        case .stopwatch:
            return nil
        case .countdown, .pomodoro:
            return max(1, minutes ?? 25) * 60
        }
    }
}
