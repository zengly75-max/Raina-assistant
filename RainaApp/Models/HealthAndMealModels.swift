import Foundation

/// 苹果健康睡眠汇总（需求4：纯本地读取与保存）
public struct SleepSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// 归属日期（通常以起床当天零点表示）
    public var date: Date
    public var bedTime: Date?
    public var wakeTime: Date?
    public var deepSleepMinutes: Int
    public var lightSleepMinutes: Int
    public var remSleepMinutes: Int
    public var awakeMinutes: Int

    public var totalSleepMinutes: Int {
        deepSleepMinutes + lightSleepMinutes + remSleepMinutes
    }

    public init(
        id: UUID = UUID(),
        date: Date,
        bedTime: Date? = nil,
        wakeTime: Date? = nil,
        deepSleepMinutes: Int = 0,
        lightSleepMinutes: Int = 0,
        remSleepMinutes: Int = 0,
        awakeMinutes: Int = 0
    ) {
        self.id = id
        self.date = Calendar.current.startOfDay(for: date)
        self.bedTime = bedTime
        self.wakeTime = wakeTime
        self.deepSleepMinutes = deepSleepMinutes
        self.lightSleepMinutes = lightSleepMinutes
        self.remSleepMinutes = remSleepMinutes
        self.awakeMinutes = awakeMinutes
    }
}

/// 餐次类型
public enum MealType: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast = "breakfast"
    case lunch = "lunch"
    case dinner = "dinner"
    case snack = "snack"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .breakfast: return "早餐"
        case .lunch: return "午餐"
        case .dinner: return "晚餐"
        case .snack: return "加餐/饮品"
        }
    }
}

/// 单次饮食记录（需求5）
public struct MealRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var mealType: MealType
    public var foodDescription: String
    public var estimatedCalories: Int
    public var timestamp: Date

    public init(
        id: UUID = UUID(),
        mealType: MealType,
        foodDescription: String,
        estimatedCalories: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.mealType = mealType
        self.foodDescription = foodDescription
        self.estimatedCalories = estimatedCalories
        self.timestamp = timestamp
    }
}

/// 每日饮食与 8 小时进食窗状态（需求5）
public struct DailyNutritionPlan: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// 当天零点
    public var date: Date
    /// 计划首餐时间（起床后30分钟内询问并记录）
    public var plannedFirstMealTime: Date?
    /// 实际首餐时间（用于精确计算 8 小时进食截止时间）
    public var actualFirstMealTime: Date?
    /// 计划后续用餐时间备注
    public var plannedMealsNote: String

    public init(
        id: UUID = UUID(),
        date: Date,
        plannedFirstMealTime: Date? = nil,
        actualFirstMealTime: Date? = nil,
        plannedMealsNote: String = ""
    ) {
        self.id = id
        self.date = Calendar.current.startOfDay(for: date)
        self.plannedFirstMealTime = plannedFirstMealTime
        self.actualFirstMealTime = actualFirstMealTime
        self.plannedMealsNote = plannedMealsNote
    }

    /// 8 小时进食时间窗截止时间（优先依据实际首餐时间，其次计划首餐时间）
    public func eatingWindowDeadline(windowHours: Double = 8.0) -> Date? {
        guard let anchor = actualFirstMealTime ?? plannedFirstMealTime else { return nil }
        return anchor.addingTimeInterval(windowHours * 3600)
    }
}

/// 下班与洗漱记录（需求6）
public struct WorkOffRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var date: Date
    public var workOffTime: Date
    public var showerReminderTime: Date
    public var showerCompleted: Bool

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        workOffTime: Date,
        showerDelayMinutes: Int = 40,
        showerCompleted: Bool = false
    ) {
        self.id = id
        self.date = Calendar.current.startOfDay(for: date)
        self.workOffTime = workOffTime
        self.showerReminderTime = workOffTime.addingTimeInterval(TimeInterval(showerDelayMinutes * 60))
        self.showerCompleted = showerCompleted
    }
}

/// 单日热量汇总项
public struct DailyCalorieEntry: Identifiable, Equatable, Sendable {
    public var id: Date { date }
    public let date: Date
    public let calories: Int

    public init(date: Date, calories: Int) {
        self.date = date
        self.calories = calories
    }
}

/// 周热量统计结果
public struct WeeklyCalorieStats: Equatable, Sendable {
    public let totalCalories: Int
    public let averageDailyCalories: Int
    public let recordedDaysCount: Int
    public let dailyTotals: [DailyCalorieEntry]
}
