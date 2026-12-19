import Foundation

/// 今日任务完成分布与晚报统计（用于 23 点后饼图与一句话建议）
public struct DailyTaskBreakdown: Sendable {
    public let total: Int
    public let onTime: Int
    public let early: Int
    public let delayed: Int
    public let overdue: Int
    public let waterCount: Int
    public let conciseTomorrowTip: String
}

/// 男友口吻晨间问候、明日饮食微调与洗澡总结晚报生成器（需求3、5、6）
public enum DailyReportGenerator {

    /// 计算今日任务分布（准时/提前/延迟/逾期）+ 喝水次数 + 一句话简洁明日日程与饮食建议
    public static func computeTaskBreakdown(
        store: LocalDataStore,
        scheduleManager: ScheduleManager,
        nutritionEngine: NutritionAndCalorieEngine,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> DailyTaskBreakdown {
        let items = scheduleManager.schedules(on: date)
        let now = Date()
        var onTime = 0
        var early = 0
        var delayed = 0
        var overdue = 0

        for item in items {
            if item.delayCount > 0 {
                delayed += 1
            } else if item.isCompleted {
                if let actualEnd = item.actualEndTime, actualEnd < item.endDate.addingTimeInterval(-120) {
                    early += 1
                } else {
                    onTime += 1
                }
            } else if item.isRolledOverPending || item.overdueMinutes(at: now) != nil || now > item.endDate {
                overdue += 1
            } else {
                onTime += 1
            }
        }

        let water = RainaAssistantCoordinator.waterCount(on: date)
        let intake = nutritionEngine.totalCalories(on: date)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
        let tomorrowFirst = scheduleManager.schedules(on: tomorrow).first

        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        let scheduleTip: String
        if let first = tomorrowFirst {
            scheduleTip = "明早首项 \(fmt.string(from: first.startDate))「\(first.title)」"
        } else {
            scheduleTip = "明天暂无早起硬安排，可轻松留白"
        }

        let dietTip: String
        if intake == 0 {
            dietTip = "饮食记得均衡补蛋白"
        } else if intake > store.settings.dailyCalorieMax {
            dietTip = "今日略超标(\(intake)大卡)，明早清淡点"
        } else if intake < store.settings.dailyCalorieMin {
            dietTip = "今日偏少(\(intake)大卡)，明天多补优质蛋白"
        } else {
            dietTip = "今日 \(intake) 大卡很稳，明天继续保持"
        }

        return DailyTaskBreakdown(
            total: items.count,
            onTime: onTime,
            early: early,
            delayed: delayed,
            overdue: overdue,
            waterCount: water,
            conciseTomorrowTip: "\(scheduleTip)；\(dietTip)。"
        )
    }

    /// 晨间睡眠问候（每天执行，不分周末）
    public static func generateMorningGreeting(sleep: SleepSummary?) -> String {
        guard let sleep else {
            return "早安宝贝 ☀️ 新的一天开始啦！昨晚睡得好吗？告诉我今天计划几点吃第一顿饭，我帮你算好 8 小时进食窗～"
        }
        let hours = String(format: "%.1f", Double(sleep.totalSleepMinutes) / 60.0)
        if sleep.totalSleepMinutes >= 420 {
            return "早安宝贝 ☀️ 看到你昨晚睡了足足 \(hours) 小时（深睡 \(sleep.deepSleepMinutes) 分钟），精力充沛的一天开始啦！今天计划几点开始第一顿饭呢？"
        } else {
            return "早安宝贝 💛 昨晚只睡了 \(hours) 小时，稍微有点少哦，今天别太累着自己，中午有机会眯一会儿～今天打算几点吃第一顿饭呢？"
        }
    }

    /// 依据 1300-1400 大卡目标区间生成第二天饮食微调建议
    public static func nextDayDietAdvice(intake: Int, settings: AppSettings) -> String {
        let minC = settings.dailyCalorieMin
        let maxC = settings.dailyCalorieMax
        if intake == 0 {
            let wd = Calendar.current.component(.weekday, from: Date())
            let isWeekend = (wd == 1 || wd == 7)
            let whenText = isWeekend ? "晚上" : "下班后"
            return "今天还没记录饮食哦，\(whenText)语音跟我说说大概吃了什么，我帮你估算一下是否在 \(minC)-\(maxC) 大卡区间内～"
        }
        if intake < minC {
            return "今天大概摄入 \(intake) 大卡，比 \(minC)-\(maxC) 大卡稍微少了点哦，心疼你饿着，明天记得多补点优质蛋白和一口好碳水！"
        }
        if intake <= maxC {
            return "今天大概摄入 \(intake) 大卡，稳稳落在 \(minC)-\(maxC) 大卡黄金区间，宝贝你也太自律了吧！明天继续保持这个舒服的节奏就好～"
        }
        let over = intake - maxC
        return "今天大概摄入 \(intake) 大卡，比 \(maxC) 多了一点点（+\(over) 大卡），开心吃顿好的完全没关系！明天早餐清淡点、晚餐少两口主食就轻松平衡回来啦～"
    }

    /// 洗澡提醒 + 男友口吻总结晚报
    public static func generateTodayReport(
        store: LocalDataStore,
        scheduleManager: ScheduleManager,
        nutritionEngine: NutritionAndCalorieEngine,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let todaySchedules = scheduleManager.schedules(on: date)
        let completedCount = todaySchedules.filter(\.isCompleted).count
        let totalCount = todaySchedules.count
        let intake = nutritionEngine.totalCalories(on: date)
        let advice = nextDayDietAdvice(intake: intake, settings: store.settings)
        let workOff = store.workOffRecords.first { calendar.isDate($0.date, inSameDayAs: date) }

        let wd = calendar.component(.weekday, from: date)
        let isWeekend = (wd == 1 || wd == 7)
        var lines: [String] = []
        lines.append(isWeekend ? "宝贝，周末过得开心吗？好好享受休息时光 💛" : "宝贝，忙碌了一整天辛苦啦 💛")

        if totalCount > 0 {
            let praise = completedCount == totalCount ? "每一件都稳稳拿下，你也太棒了吧！" : "没做完的咱放明天，你已经足够努力啦。"
            let timedCompleted = todaySchedules.filter { $0.isCompleted && $0.kind == .timedTask }
            let totalFocusMins = timedCompleted.compactMap(\.actualDurationMinutes).reduce(0, +)
            if totalFocusMins > 0 {
                lines.append("📋 今天完成了 \(completedCount)/\(totalCount) 件安排，计时任务累计专注 \(totalFocusMins) 分钟，\(praise)")
            } else {
                lines.append("📋 今天完成了 \(completedCount)/\(totalCount) 件安排，\(praise)")
            }
        } else {
            lines.append("📋 今天节奏舒缓，好好照顾自己就是最重要的日程。")
        }

        let water = RainaAssistantCoordinator.waterCount(on: date)
        if water > 0 {
            lines.append("💧 今天累计喝水 \(water) 次，补水习惯超棒！")
        }
        lines.append("🥗 \(advice)")

        if !isWeekend, let workOff {
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            lines.append("🛁 从 \(fmt.string(from: workOff.workOffTime)) 下班到现在已经放松一会儿啦，快去洗个热乎乎的澡，把一天的疲惫全冲掉，换上软软的睡衣早点钻被窝，晚安抱抱 🌙")
        } else {
            lines.append("🛁 快去舒舒服服洗个热水澡吧，洗完早点放下手机钻进被窝，我在手机本地一直陪着你，晚安 🌙")
        }

        return lines.joined(separator: "\n\n")
    }
}
