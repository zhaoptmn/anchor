import Foundation

/// Injectable clock: production uses the system clock, tests use a controllable one.
public protocol Clock: AnyObject {
    var now: Date { get }
}

public final class SystemClock: Clock {
    public init() {}
    public var now: Date { Date() }
}

/// Test clock. The real computer clock is never touched by tests.
public final class TestClock: Clock {
    public private(set) var current: Date

    public init(_ date: Date) {
        self.current = date
    }

    public convenience init(year: Int, month: Int, day: Int, hour: Int = 9, minute: Int = 0, second: Int = 0,
                            timeZone: TimeZone = TimeZone(identifier: "Asia/Shanghai")!) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day,
                                                      hour: hour, minute: minute, second: second))!
        self.init(date)
    }

    public var now: Date { current }

    public func advance(seconds: Int) {
        current = current.addingTimeInterval(TimeInterval(seconds))
    }

    public func advance(minutes: Int) {
        advance(seconds: minutes * 60)
    }

    public func set(_ date: Date) {
        current = date
    }
}

public enum DurationText {
    /// "6 分 18 秒", "1 小时 0 分", "8 秒"
    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let hours = s / 3600
        let minutes = (s % 3600) / 60
        let secs = s % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// "8 分 18 秒" for summaries.
    public static func chinese(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let hours = s / 3600
        let minutes = (s % 3600) / 60
        let secs = s % 60
        if hours > 0 {
            return secs > 0 ? "\(hours) 小时 \(minutes) 分 \(secs) 秒" : "\(hours) 小时 \(minutes) 分"
        }
        if minutes > 0 {
            return secs > 0 ? "\(minutes) 分 \(secs) 秒" : "\(minutes) 分钟"
        }
        return "\(secs) 秒"
    }

    /// "65 分钟"
    public static func minutes(_ minutes: Int) -> String {
        let m = max(0, minutes)
        let hours = m / 60
        let rest = m % 60
        if hours > 0 {
            return rest > 0 ? "\(hours) 小时 \(rest) 分钟" : "\(hours) 小时"
        }
        return "\(m) 分钟"
    }
}

public enum DateText {
    public static func iso(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    public static func parseISO(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }

    /// 20261213-193000, used in backup file names.
    public static func compactStamp(_ date: Date, calendar: AppCalendar) -> String {
        let comps = calendar.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d%02d%02d-%02d%02d%02d",
                      comps.year ?? 0, comps.month ?? 0, comps.day ?? 0,
                      comps.hour ?? 0, comps.minute ?? 0, comps.second ?? 0)
    }

    public static func time(_ date: Date, calendar: AppCalendar) -> String {
        let comps = calendar.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
    }

    public static func fullStamp(_ date: Date, calendar: AppCalendar) -> String {
        let comps = calendar.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d:%02d",
                      comps.year ?? 0, comps.month ?? 0, comps.day ?? 0,
                      comps.hour ?? 0, comps.minute ?? 0, comps.second ?? 0)
    }
}
