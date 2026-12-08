import Foundation

/// 离线饮食记录、热量估算与 8 小时进食窗计算引擎（需求5）
public final class NutritionAndCalorieEngine {
    private let store: LocalDataStore
    private let calendar: Calendar

    /// 本地内置常见食物热量词典（单位：千卡 / 常见一份）
    public static let localFoodCalorieTable: [(keyword: String, calories: Int)] = [
        // 蛋奶豆浆
        ("水煮蛋", 75), ("煎蛋", 120), ("荷包蛋", 120), ("鸡蛋", 78), ("茶叶蛋", 80),
        ("无糖豆浆", 65), ("豆浆", 110), ("牛奶", 150), ("脱脂牛奶", 90), ("酸奶", 140),
        // 主食
        ("燕麦", 180), ("全麦面包", 130), ("吐司", 140), ("面包", 220), ("包子", 210),
        ("饺子", 360), ("馄饨", 320), ("米饭", 230), ("半碗米饭", 115), ("杂粮饭", 200),
        ("面条", 350), ("牛肉面", 520), ("拌面", 480), ("红薯", 160), ("玉米", 140),
        ("三明治", 320), ("汉堡", 550), ("披萨", 600), ("粥", 120), ("小米粥", 110),
        // 肉蛋鱼菜
        ("鸡胸肉", 165), ("牛肉", 250), ("牛排", 380), ("猪排", 420), ("排骨", 360),
        ("三文鱼", 260), ("鱼", 200), ("虾", 130), ("鸡腿", 280), ("炸鸡", 480),
        ("沙拉", 180), ("蔬菜", 70), ("西兰花", 55), ("青菜", 60), ("豆腐", 110),
        // 水果与零食饮品
        ("苹果", 85), ("香蕉", 105), ("蓝莓", 60), ("草莓", 50), ("牛油果", 160),
        ("美式", 15), ("黑咖啡", 10), ("拿铁", 160), ("奶茶", 380), ("无糖茶", 0),
        ("可乐", 140), ("坚果", 170), ("蛋糕", 350), ("饼干", 200)
    ]

    public init(store: LocalDataStore, calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
    }

    // MARK: - 离线食物热量估算

    /// 根据自然语言描述离线估算总热量（千卡）
    public func estimateCalories(for description: String) -> Int {
        var total = 0
        var remaining = description

        // 优先匹配较长关键词，避免“无糖豆浆”被“豆浆”抢先匹配
        let sortedTable = Self.localFoodCalorieTable.sorted { $0.keyword.count > $1.keyword.count }

        for entry in sortedTable {
            if let range = remaining.range(of: entry.keyword) {
                let prefixStart = remaining.index(range.lowerBound, offsetBy: -4, limitedBy: remaining.startIndex) ?? remaining.startIndex
                let prefix = String(remaining[prefixStart..<range.lowerBound])
                let multiplier = extractQuantityMultiplier(from: prefix)
                total += Int(Double(entry.calories) * multiplier)
                remaining.removeSubrange(range)
            }
        }

        // 若完全未命中词典，给一个温和的常规单餐兜底估算
        return total > 0 ? total : 250
    }

    private func extractQuantityMultiplier(from prefix: String) -> Double {
        if prefix.contains("半") { return 0.5 }
        if prefix.contains("两") || prefix.contains("2") { return 2.0 }
        if prefix.contains("三") || prefix.contains("3") { return 3.0 }
        if prefix.contains("四") || prefix.contains("4") { return 4.0 }
        return 1.0
    }

    // MARK: - 计划与进食窗

    public func todayPlan(for date: Date = Date()) -> DailyNutritionPlan {
        let day = calendar.startOfDay(for: date)
        if let existing = store.nutritionPlans.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
            return existing
        }
        return DailyNutritionPlan(date: day)
    }

    public func setPlannedFirstMeal(time: Date, note: String = "") {
        let day = calendar.startOfDay(for: time)
        var plan = todayPlan(for: day)
        plan.plannedFirstMealTime = time
        if !note.isEmpty { plan.plannedMealsNote = note }
        upsertPlan(plan)
    }

    /// 手动修改今日首餐/进食起点时间：同步覆盖实际与计划首餐时间，确保停止进食截止时间立即重算
    public func overrideFirstMealTime(_ time: Date, note: String = "") {
        let day = calendar.startOfDay(for: time)
        var plan = todayPlan(for: day)
        plan.plannedFirstMealTime = time
        plan.actualFirstMealTime = time
        if !note.isEmpty { plan.plannedMealsNote = note }
        upsertPlan(plan)
    }

    @discardableResult
    public func logMeal(mealType: MealType, foodDescription: String, timestamp: Date = Date(), manualCalories: Int? = nil) -> MealRecord {
        let kcal = manualCalories ?? estimateCalories(for: foodDescription)
        let record = MealRecord(
            mealType: mealType,
            foodDescription: foodDescription,
            estimatedCalories: kcal,
            timestamp: timestamp
        )
        store.mealRecords.append(record)
        store.mealRecords.sort { $0.timestamp > $1.timestamp }
        store.saveMealRecords()

        // 若当天尚无实际首餐时间，则以本次最早进食时间为准更新 8 小时进食窗起点
        let day = calendar.startOfDay(for: timestamp)
        var plan = todayPlan(for: day)
        if let currentFirst = plan.actualFirstMealTime {
            if timestamp < currentFirst {
                plan.actualFirstMealTime = timestamp
                upsertPlan(plan)
            }
        } else {
            plan.actualFirstMealTime = timestamp
            upsertPlan(plan)
        }

        return record
    }

    private func upsertPlan(_ plan: DailyNutritionPlan) {
        if let idx = store.nutritionPlans.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: plan.date) }) {
            store.nutritionPlans[idx] = plan
        } else {
            store.nutritionPlans.append(plan)
        }
        store.saveNutritionPlans()
    }

    // MARK: - 热量与缺口统计（需求5）

    public func meals(on date: Date) -> [MealRecord] {
        store.mealRecords.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }
    }

    public func totalCalories(on date: Date) -> Int {
        meals(on: date).reduce(0) { $0 + $1.estimatedCalories }
    }

    /// 热量缺口 = 每日目标消耗 - 当日摄入（正数代表有热量缺口，负数代表超出）
    public func calorieDeficit(on date: Date) -> Int {
        store.settings.dailyCalorieExpenditureTarget - totalCalories(on: date)
    }

    /// 查询最近 7 天（含今天）的周总热量与日均热量
    public func weeklyStats(endingAt endDate: Date = Date()) -> WeeklyCalorieStats {
        let todayStart = calendar.startOfDay(for: endDate)
        var dailyTotals: [DailyCalorieEntry] = []
        var total = 0
        var recordedDays = 0

        for offset in (0..<7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            let dayMeals = meals(on: day)
            let dayTotal = dayMeals.reduce(0) { $0 + $1.estimatedCalories }
            dailyTotals.append(DailyCalorieEntry(date: day, calories: dayTotal))
            total += dayTotal
            if !dayMeals.isEmpty {
                recordedDays += 1
            }
        }

        let avg = recordedDays > 0 ? total / recordedDays : 0
        return WeeklyCalorieStats(
            totalCalories: total,
            averageDailyCalories: avg,
            recordedDaysCount: recordedDays,
            dailyTotals: dailyTotals
        )
    }
}
