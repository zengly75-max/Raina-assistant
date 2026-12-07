import Foundation

/// 男友口吻晨间问候、明日饮食微调与洗澡总结晚报生成器（需求3、5、6）
public enum DailyReportGenerator {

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
            return "今天还没记录饮食哦，下班后语音跟我说说大概吃了什么，我帮你估算一下是否在 \(minC)-\(maxC) 大卡区间内～"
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

        var lines: [String] = []
        lines.append("宝贝，忙碌了一整天辛苦啦 💛")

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

        lines.append("🥗 \(advice)")

        if let workOff {
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            lines.append("🛁 从 \(fmt.string(from: workOff.workOffTime)) 下班到现在已经放松一会儿啦，快去洗个热乎乎的澡，把一天的疲惫全冲掉，换上软软的睡衣早点钻被窝，晚安抱抱 🌙")
        } else {
            lines.append("🛁 快去舒舒服服洗个热水澡吧，洗完早点放下手机钻进被窝，我在手机本地一直陪着你，晚安 🌙")
        }

        return lines.joined(separator: "\n\n")
    }
}
