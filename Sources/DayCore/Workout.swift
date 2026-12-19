import Foundation

public enum WorkoutStatus: String, Codable, Sendable {
    case planned
    case completed
    case cancelled

    public var text: String {
        switch self {
        case .planned: return "待训练"
        case .completed: return "已完成"
        case .cancelled: return "已移除"
        }
    }
}

public struct WorkoutSet: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var exerciseID: String
    public var weightKg: Double?
    public var reps: Int?
    public var isDone: Bool
    public var sortOrder: Int

    public init(id: String = UUID().uuidString, exerciseID: String, weightKg: Double? = nil,
                reps: Int? = nil, isDone: Bool = false, sortOrder: Int = 0) {
        self.id = id
        self.exerciseID = exerciseID
        self.weightKg = weightKg
        self.reps = reps
        self.isDone = isDone
        self.sortOrder = sortOrder
    }
}

public struct WorkoutExercise: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var planID: String
    public var name: String
    public var sortOrder: Int
    public var sets: [WorkoutSet]

    public init(id: String = UUID().uuidString, planID: String, name: String,
                sortOrder: Int = 0, sets: [WorkoutSet] = []) {
        self.id = id
        self.planID = planID
        self.name = name
        self.sortOrder = sortOrder
        self.sets = sets
    }
}

public struct WorkoutPlan: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var date: LocalDate
    public var startMinute: Int?
    public var endMinute: Int?
    public var taskID: String?
    public var templateID: String?
    public var status: WorkoutStatus
    public var createdAt: Date
    public var updatedAt: Date
    public var exercises: [WorkoutExercise]

    public init(id: String = UUID().uuidString, name: String, date: LocalDate,
                startMinute: Int? = nil, endMinute: Int? = nil, taskID: String? = nil,
                templateID: String? = nil, status: WorkoutStatus = .planned,
                createdAt: Date, updatedAt: Date, exercises: [WorkoutExercise] = []) {
        self.id = id
        self.name = name
        self.date = date
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.taskID = taskID
        self.templateID = templateID
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.exercises = exercises
    }

    public var plannedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    public var completedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.isDone).count } }
    public var hasActualRecord: Bool { completedSetCount > 0 || status == .completed }
}

public struct TemplateSet: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var exerciseID: String
    public var weightKg: Double?
    public var reps: Int?
    public var sortOrder: Int

    public init(id: String = UUID().uuidString, exerciseID: String, weightKg: Double? = nil,
                reps: Int? = nil, sortOrder: Int = 0) {
        self.id = id
        self.exerciseID = exerciseID
        self.weightKg = weightKg
        self.reps = reps
        self.sortOrder = sortOrder
    }
}

public struct TemplateExercise: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var templateID: String
    public var name: String
    public var sortOrder: Int
    public var sets: [TemplateSet]

    public init(id: String = UUID().uuidString, templateID: String, name: String,
                sortOrder: Int = 0, sets: [TemplateSet] = []) {
        self.id = id
        self.templateID = templateID
        self.name = name
        self.sortOrder = sortOrder
        self.sets = sets
    }
}

public struct WorkoutTemplate: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var createdAt: Date
    public var exercises: [TemplateExercise]

    public init(id: String = UUID().uuidString, name: String, createdAt: Date,
                exercises: [TemplateExercise] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.exercises = exercises
    }
}

public struct BodyWeight: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var date: LocalDate
    public var kg: Double
    public var createdAt: Date

    public init(id: String = UUID().uuidString, date: LocalDate, kg: Double, createdAt: Date) {
        self.id = id
        self.date = date
        self.kg = kg
        self.createdAt = createdAt
    }
}

public struct WorkoutBrief: Equatable, Sendable {
    public var planID: String
    public var name: String
    public var startMinute: Int?
    public var endMinute: Int?
    public var status: WorkoutStatus
    public var plannedSetCount: Int
    public var completedSetCount: Int

    public init(planID: String, name: String, startMinute: Int?, endMinute: Int?,
                status: WorkoutStatus, plannedSetCount: Int, completedSetCount: Int) {
        self.planID = planID
        self.name = name
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.status = status
        self.plannedSetCount = plannedSetCount
        self.completedSetCount = completedSetCount
    }

    public var hasActualRecord: Bool {
        completedSetCount > 0 || status == .completed
    }

    /// Summary text used on home and review.
    public var statusText: String {
        if status == .completed {
            return completedSetCount > 0 ? "已完成 \(completedSetCount) 组" : "已完成，未记组数"
        }
        if status == .cancelled { return "已取消" }
        return "待训练"
    }
}

public enum WorkoutValidationError: Error, Equatable, LocalizedError {
    case emptyName
    case invalidSets
    case invalidWeight
    case minimumSets

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "训练名称不能为空"
        case .invalidSets: return "组数或次数必须为正整数"
        case .invalidWeight: return "重量必须为正数"
        case .minimumSets: return "每个动作至少保留一组"
        }
    }
}
