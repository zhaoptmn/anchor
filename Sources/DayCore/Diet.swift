import Foundation

public enum MealType: String, Codable, CaseIterable, Sendable, Identifiable {
    case breakfast
    case lunch
    case dinner
    case snack

    public var id: String { rawValue }

    public var text: String {
        switch self {
        case .breakfast: return "早餐"
        case .lunch: return "午餐"
        case .dinner: return "晚餐"
        case .snack: return "加餐"
        }
    }

    public var order: Int {
        switch self {
        case .breakfast: return 0
        case .lunch: return 1
        case .dinner: return 2
        case .snack: return 3
        }
    }
}

public enum MealKind: String, Codable, CaseIterable, Sendable {
    case planned
    case actual

    public var text: String {
        switch self {
        case .planned: return "计划"
        case .actual: return "实际"
        }
    }
}

public struct MealEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var date: LocalDate
    public var mealType: MealType
    public var kind: MealKind
    public var food: String
    public var timeMinute: Int?
    public var servings: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, date: LocalDate, mealType: MealType,
                kind: MealKind, food: String, timeMinute: Int? = nil,
                servings: Int = 1, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.date = date
        self.mealType = mealType
        self.kind = kind
        self.food = food
        self.timeMinute = timeMinute
        self.servings = servings
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct WaterEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var date: LocalDate
    public var timeMinute: Int?
    public var ml: Int
    public var createdAt: Date

    public init(id: String = UUID().uuidString, date: LocalDate, timeMinute: Int? = nil,
                ml: Int, createdAt: Date) {
        self.id = id
        self.date = date
        self.timeMinute = timeMinute
        self.ml = ml
        self.createdAt = createdAt
    }
}

public struct CommonFood: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var createdAt: Date

    public init(id: String = UUID().uuidString, name: String, createdAt: Date) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

public struct MealPreviewItem: Equatable, Sendable, Identifiable {
    public var id: String { "\(mealType.rawValue)-\(food)-\(servings)" }
    public var mealType: MealType
    public var food: String
    public var servings: Int
    public var sourceDate: LocalDate

    public init(mealType: MealType, food: String, servings: Int = 1, sourceDate: LocalDate) {
        self.mealType = mealType
        self.food = food
        self.servings = servings
        self.sourceDate = sourceDate
    }
}

public enum DietValidationError: Error, Equatable, LocalizedError {
    case emptyFood
    case invalidWaterAmount
    case invalidGoal
    case emptyCommonFood
    case invalidServings

    public var errorDescription: String? {
        switch self {
        case .emptyFood: return "食物内容不能为空"
        case .invalidWaterAmount: return "饮水量必须为正整数"
        case .invalidGoal: return "饮水目标必须为正整数"
        case .emptyCommonFood: return "常用食物名称不能为空"
        case .invalidServings: return "份数必须在 1 到 99 之间"
        }
    }
}

public enum DietMath {
    /// A clamped 0...1 value for the water progress bar. A missing or zero
    /// goal means there is nothing meaningful to fill.
    public static func waterFraction(total: Int, goal: Int?) -> Double {
        guard let goal, goal > 0 else { return 0 }
        return min(1, max(0, Double(total) / Double(goal)))
    }

    public static func waterRemaining(total: Int, goal: Int?) -> Int? {
        guard let goal, goal > 0 else { return nil }
        return max(0, goal - total)
    }

    public static func totalWater(_ entries: [WaterEntry], on date: LocalDate) -> Int {
        entries.filter { $0.date == date }.reduce(0) { $0 + $1.ml }
    }

    public static func actualMealTypes(_ meals: [MealEntry], on date: LocalDate) -> [MealType] {
        let types = meals.filter { $0.date == date && $0.kind == .actual }
            .map(\.mealType)
        return MealType.allCases.filter { types.contains($0) }
    }

    public static func meals(_ meals: [MealEntry], on date: LocalDate, kind: MealKind) -> [MealEntry] {
        meals.filter { $0.date == date && $0.kind == kind }
            .sorted { ($0.mealType.order, $0.timeMinute ?? 0) < ($1.mealType.order, $1.timeMinute ?? 0) }
    }
}
