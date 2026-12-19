import Foundation

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    public var text: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var appearance: Appearance
    public var defaultFocusMinutes: Int
    public var countdownMinutes: Int
    public var pomodoroMinutes: Int
    public var lastFocusMode: FocusMode
    public var reminderEnabled: Bool
    public var entertainmentReminderEnabled: Bool
    public var autoBackupEnabled: Bool
    public var waterGoalML: Int?

    public init(appearance: Appearance = .system,
                defaultFocusMinutes: Int = 25,
                countdownMinutes: Int = 25,
                pomodoroMinutes: Int = 25,
                lastFocusMode: FocusMode = .stopwatch,
                reminderEnabled: Bool = true,
                entertainmentReminderEnabled: Bool = true,
                autoBackupEnabled: Bool = true,
                waterGoalML: Int? = nil) {
        self.appearance = appearance
        self.defaultFocusMinutes = defaultFocusMinutes
        self.countdownMinutes = countdownMinutes
        self.pomodoroMinutes = pomodoroMinutes
        self.lastFocusMode = lastFocusMode
        self.reminderEnabled = reminderEnabled
        self.entertainmentReminderEnabled = entertainmentReminderEnabled
        self.autoBackupEnabled = autoBackupEnabled
        self.waterGoalML = waterGoalML
    }

    public func plannedMinutes(for mode: FocusMode) -> Int {
        switch mode {
        case .stopwatch: return defaultFocusMinutes
        case .countdown: return countdownMinutes
        case .pomodoro: return pomodoroMinutes
        }
    }
}

public enum PreferencesError: Error, Equatable, LocalizedError {
    case invalidMinutes
    case invalidWaterGoal
    case emptyCategoryName
    case duplicateCategoryName

    public var errorDescription: String? {
        switch self {
        case .invalidMinutes: return "时长必须在 1 到 600 分钟之间"
        case .invalidWaterGoal: return "饮水目标必须为正整数"
        case .emptyCategoryName: return "分类名称不能为空"
        case .duplicateCategoryName: return "分类名称已存在"
        }
    }
}

public enum PreferenceDefaults {
    public static let current = Preferences()
    public static let focusMinuteRange = 1...600
}
