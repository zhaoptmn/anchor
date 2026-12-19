import Foundation

/// A calendar date without time, interpreted in the app's local calendar.
/// Stored as `yyyy-MM-dd` so that SQLite ordering is chronological.
public struct LocalDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month) else { return nil }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = calendar.date(from: components) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public init(validating text: String) {
        let parts = text.split(separator: "-").map(String.init)
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              let parsed = LocalDate(year: y, month: m, day: d) else {
            preconditionFailure("Invalid LocalDate string: \(text)")
        }
        self = parsed
    }

    public init(_ date: Date, calendar appCalendar: AppCalendar) {
        let comps = appCalendar.calendar.dateComponents([.year, .month, .day], from: date)
        self = LocalDate(year: comps.year ?? 1970, month: comps.month ?? 1, day: comps.day ?? 1)!
    }

    public static func today(clock: Clock, calendar: AppCalendar) -> LocalDate {
        LocalDate(clock.now, calendar: calendar)
    }

    /// ISO order string, e.g. 2026-12-13.
    public var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var description: String { isoString }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var isValid: Bool { LocalDate(year: year, month: month, day: day) != nil }

    public func adding(days: Int, calendar: AppCalendar) -> LocalDate {
        let date = calendar.date(from: self, minute: 12 * 60)
        let next = calendar.calendar.date(byAdding: .day, value: days, to: date) ?? date
        return LocalDate(next, calendar: calendar)
    }

    public func adding(months: Int, calendar: AppCalendar) -> LocalDate {
        let date = calendar.date(from: self, minute: 12 * 60)
        let next = calendar.calendar.date(byAdding: .month, value: months, to: date) ?? date
        return LocalDate(next, calendar: calendar)
    }

    /// Number of days from `self` to `other` (positive when other is later).
    public func days(until other: LocalDate, calendar: AppCalendar) -> Int {
        let a = calendar.startOfDay(calendar.date(from: self, minute: 0))
        let b = calendar.startOfDay(calendar.date(from: other, minute: 0))
        return calendar.calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// 0 = Monday ... 6 = Sunday.
    public func weekdayIndex(calendar: AppCalendar) -> Int {
        let weekday = calendar.calendar.component(.weekday, from: calendar.date(from: self, minute: 12 * 60))
        // Foundation: 1 = Sunday ... 7 = Saturday. Convert to Monday-first index.
        return (weekday + 5) % 7
    }

    public func isWeekend(calendar: AppCalendar) -> Bool {
        weekdayIndex(calendar: calendar) >= 5
    }

    public var chineseShort: String { "\(month)月\(day)日" }
    public var chineseFull: String { "\(year)年\(month)月\(day)日" }
}

public extension LocalDate {
    static func parse(_ text: String) -> LocalDate? {
        let parts = text.split(separator: "-").map(String.init)
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else {
            return nil
        }
        return LocalDate(year: y, month: m, day: d)
    }
}

/// Well-defined local calendar used for every date conversion.
/// A fixed time zone makes tests deterministic; production uses the Mac's current zone.
public struct AppCalendar: Sendable {
    public var timeZone: TimeZone
    public var locale: Locale
    public var calendar: Calendar

    public init(timeZone: TimeZone = .current, locale: Locale = Locale(identifier: "zh_Hans_CN")) {
        self.timeZone = timeZone
        self.locale = locale
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.locale = locale
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        self.calendar = cal
    }

    public func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// Date for a local date at a given minute after midnight.
    public func date(from localDate: LocalDate, minute: Int = 0) -> Date {
        let dayStart = calendar.date(
            from: DateComponents(year: localDate.year, month: localDate.month, day: localDate.day)
        ) ?? Date(timeIntervalSince1970: 0)
        return dayStart.addingTimeInterval(TimeInterval(minute * 60))
    }

    /// The instant at the start of the given day. Used to split segments at midnight.
    public func startOfDay(for localDate: LocalDate) -> Date {
        date(from: localDate, minute: 0)
    }

    public func localDate(for date: Date) -> LocalDate {
        LocalDate(date, calendar: self)
    }

    /// Monday of the week containing the date.
    public func startOfWeek(containing localDate: LocalDate) -> LocalDate {
        localDate.adding(days: -localDate.weekdayIndex(calendar: self), calendar: self)
    }

    public func weekDates(containing localDate: LocalDate) -> [LocalDate] {
        let start = startOfWeek(containing: localDate)
        return (0..<7).map { start.adding(days: $0, calendar: self) }
    }

    public func startOfMonth(containing localDate: LocalDate) -> LocalDate {
        LocalDate(year: localDate.year, month: localDate.month, day: 1)!
    }

    public func endOfMonth(containing localDate: LocalDate) -> LocalDate {
        let next = startOfMonth(containing: localDate).adding(months: 1, calendar: self)
        return next.adding(days: -1, calendar: self)
    }

    public func monthDates(containing localDate: LocalDate) -> [LocalDate] {
        let first = startOfMonth(containing: localDate)
        let last = endOfMonth(containing: localDate)
        let count = first.days(until: last, calendar: self) + 1
        return (0..<count).map { first.adding(days: $0, calendar: self) }
    }

    public func dates(from start: LocalDate, to end: LocalDate) -> [LocalDate] {
        guard start <= end else { return [] }
        let count = start.days(until: end, calendar: self) + 1
        return (0..<count).map { start.adding(days: $0, calendar: self) }
    }

    public var weekdayNames: [String] { ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"] }
    public var weekdayShortNames: [String] { ["一", "二", "三", "四", "五", "六", "日"] }

    public func weekdayName(_ localDate: LocalDate) -> String {
        weekdayNames[localDate.weekdayIndex(calendar: self)]
    }

    public func weekdayShort(_ index: Int) -> String {
        weekdayShortNames[((index % 7) + 7) % 7]
    }

    /// "12月14日 星期一"
    public func headerTitle(for localDate: LocalDate) -> String {
        "\(localDate.chineseShort) \(weekdayName(localDate))"
    }

    public func timeText(minute: Int?) -> String? {
        guard let minute else { return nil }
        let normalized = ((minute % (24 * 60)) + 24 * 60) % (24 * 60)
        return String(format: "%02d:%02d", normalized / 60, normalized % 60)
    }

    public func timeRangeText(start: Int?, end: Int?) -> String? {
        guard let start else { return nil }
        if let end { return "\(timeText(minute: start)!) – \(timeText(minute: end)!)" }
        return timeText(minute: start)
    }
}
