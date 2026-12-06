import Foundation

/// 每日 23:00 总结日报与情绪价值问候生成器（需求3、6）
public enum DailyReportGenerator {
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
        let deficit = nutritionEngine.calorieDeficit(on: date)
        let latestSleep = store.sleepSummaries.first { calendar.isDate($0.date, inSameDayAs: date) } ?? store.sleepSummaries.first
        let workOff = store.workOffRecords.first { calendar.isDate($0.date, inSameDayAs: date) }

        var lines: [String] = []

        // 1. 日程完成度
        if totalCount > 0 {
            lines.append("📋 今日完成了 \(completedCount)/\(totalCount) 项日程。")
        } else {
            lines.append("📋 今天日程轻松留白，也是一种很好的休息。")
        }

        // 2. 饮食与热量缺口
        if intake > 0 {
            if deficit >= 0 {
                lines.append("🥗 今日摄入 \(intake) 千卡，制造了 \(deficit) 千卡热量缺口，自律得很棒！")
            } else {
                lines.append("🥗 今日摄入 \(intake) 千卡（超出目标 \(-deficit) 千卡），偶尔吃顿好的也是能量补给，明天轻盈回来就好~")
            }
        }

        // 3. 睡眠与下班洗漱
        if let sleep = latestSleep {
            let hours = String(format: "%.1f", Double(sleep.totalSleepMinutes) / 60.0)
            lines.append("😴 昨晚睡了 \(hours) 小时（深睡 \(sleep.deepSleepMinutes) 分钟）。")
        }
        if let workOff {
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            let status = workOff.showerCompleted ? "已完成洗漱放松" : "记得去舒舒服服洗个澡"
            lines.append("💼 今日 \(fmt.string(from: workOff.workOffTime)) 下班，\(status)。")
        }

        // 4. 情绪价值与 23 点晚安睡觉提醒
        let emotionalClosing = pickEmotionalClosing(completedCount: completedCount, totalCount: totalCount, deficit: deficit)
        lines.append("🌙 \(emotionalClosing)")

        return lines.joined(separator: "\n")
    }

    private static func pickEmotionalClosing(completedCount: Int, totalCount: Int, deficit: Int) -> String {
        if totalCount > 0 && completedCount == totalCount {
            return "今天把计划都稳稳拿下了，你真的超可靠！23 点啦，放下手机，安心钻进被窝睡个好觉，晚安 ✨"
        } else if deficit >= 200 {
            return "忙碌了一天还坚持照顾好自己的饮食节奏，已经非常了不起了。23 点啦，允许自己彻底关机休息，明天会更好，晚安 💛"
        } else {
            return "不管今天有没有按计划走完，认真生活到现在的你已经很棒啦。23 点了，早点上床睡觉，把烦恼留给明天，晚安 🌙"
        }
    }
}
