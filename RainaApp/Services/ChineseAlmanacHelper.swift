import Foundation

/// 全离线中国公历、农历（天干地支）、二十四节气与老黄历宜忌推算引擎
public struct DailyAlmanacInfo: Sendable {
    public let solarDateText: String      // 如 "2026年12月8日"
    public let weekdayText: String        // 如 "星期二"
    public let lunarText: String          // 如 "丙午年 十月三十"
    public let solarTermText: String      // 如 "🌿 距冬至还有 14 天" 或 "🌿 今日节气 · 大雪"
    public let jianChuName: String        // 十二建除日，如 "成日"
    public let yiText: String             // 宜：...
    public let jiText: String             // 忌：...
}

public enum ChineseAlmanacHelper {
    private static let heavenlyStems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let earthlyBranches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let zodiacAnimals = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]
    private static let lunarMonths = ["", "正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    private static let lunarDays = [
        "", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    /// 十二建除老黄历宜忌表（融合传统老黄历与现代生活节奏）
    private static let jianChuTable: [(name: String, yi: String, ji: String)] = [
        ("建日", "定计划 · 开启新项目 · 出行 · 运动", "熬夜 · 犹豫不决 · 盲目跟风"),
        ("除日", "断舍离 · 大扫除 · 清理待办 · 护肤", "堆砌杂物 · 暴饮暴食 · 拖延"),
        ("满日", "复盘总结 · 聚餐会友 · 签约 · 采买", "过度消耗 · 熬夜加班 · 急躁"),
        ("平日", "日常专注 · 整理资料 · 轻断食 · 散步", "大额冲动消费 · 熬夜刷手机"),
        ("定日", "敲定方案 · 重要决策 · 约会 · 健身", "临时反悔 · 情绪化争执"),
        ("执日", "执行落地 · 写报告 · 攻克难题 · 读书", "半途而废 · 过度焦虑"),
        ("破日", "打破旧习 · 纠偏改错 · 深度休息", "开启高风险事务 · 勉强自己"),
        ("危日", "谨慎复核 · 备份资料 · 早睡养神", "赶时间冒险 · 过度劳累"),
        ("成日", "收尾交付 · 打卡目标 · 庆祝小成就", "拖延收尾 · 暴躁沟通"),
        ("收日", "收纳归档 · 记账理财 · 沉淀复盘", "铺张浪费 · 透支精力"),
        ("开日", "社交破冰 · 学习新技能 · 换个好心情", "封闭自我 · 钻牛角尖"),
        ("闭日", "静心独处 · 泡澡放松 · 冥想早睡", "剧烈折腾 · 无效社交")
    ]

    /// 二十四节气近似公历日期（月, 日, 名称）
    private static let solarTerms: [(month: Int, day: Int, name: String)] = [
        (1, 5, "小寒"), (1, 20, "大寒"),
        (2, 4, "立春"), (2, 19, "雨水"),
        (3, 5, "惊蛰"), (3, 20, "春分"),
        (4, 4, "清明"), (4, 20, "谷雨"),
        (5, 5, "立夏"), (5, 21, "小满"),
        (6, 5, "芒种"), (6, 21, "夏至"),
        (7, 7, "小暑"), (7, 22, "大暑"),
        (8, 7, "立秋"), (8, 23, "处暑"),
        (9, 7, "白露"), (9, 23, "秋分"),
        (10, 8, "寒露"), (10, 23, "霜降"),
        (11, 7, "立冬"), (11, 22, "小雪"),
        (12, 7, "大雪"), (12, 22, "冬至")
    ]

    public static func info(for date: Date = Date()) -> DailyAlmanacInfo {
        let gregorian = Calendar(identifier: .gregorian)
        let chinese = Calendar(identifier: .chinese)

        // 1. 公历与星期
        let gComps = gregorian.dateComponents([.year, .month, .day, .weekday], from: date)
        let year = gComps.year ?? 2026
        let month = gComps.month ?? 1
        let day = gComps.day ?? 1
        let solarDateText = "\(year)年\(month)月\(day)日"
        let weekdayNames = ["", "星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
        let wd = gComps.weekday ?? 1
        let weekdayText = (1...7).contains(wd) ? weekdayNames[wd] : "星期日"

        // 2. 苹果原生农历精准推算（天干地支 + 生肖 + 农历月日）
        let cComps = chinese.dateComponents([.year, .month, .day, .isLeapMonth], from: date)
        let cycleYear = (cComps.year ?? 1) - 1
        let stem = heavenlyStems[(cycleYear % 10 + 10) % 10]
        let branch = earthlyBranches[(cycleYear % 12 + 12) % 12]
        let animal = zodiacAnimals[(cycleYear % 12 + 12) % 12]
        let lMonthIdx = max(1, min(12, cComps.month ?? 1))
        let lDayIdx = max(1, min(30, cComps.day ?? 1))
        let leapPrefix = (cComps.isLeapMonth == true) ? "闰" : ""
        let lunarText = "\(stem)\(branch)\(animal)年 · \(leapPrefix)\(lunarMonths[lMonthIdx])\(lunarDays[lDayIdx])"

        // 3. 二十四节气（当天节气或距下一个节气天数）
        let solarTermText = computeSolarTermText(for: date, calendar: gregorian, year: year)

        // 4. 老黄历十二建除宜忌
        let dayOrdinal = gregorian.ordinality(of: .day, in: .era, for: date) ?? 1
        let jc = jianChuTable[abs(dayOrdinal) % jianChuTable.count]

        return DailyAlmanacInfo(
            solarDateText: solarDateText,
            weekdayText: weekdayText,
            lunarText: lunarText,
            solarTermText: solarTermText,
            jianChuName: jc.name,
            yiText: jc.yi,
            jiText: jc.ji
        )
    }

    private static func computeSolarTermText(for date: Date, calendar: Calendar, year: Int) -> String {
        let todayStart = calendar.startOfDay(for: date)
        var nextTerm: (name: String, days: Int)? = nil

        for y in [year, year + 1] {
            for t in solarTerms {
                var comps = DateComponents()
                comps.year = y
                comps.month = t.month
                comps.day = t.day
                guard let termDate = calendar.date(from: comps) else { continue }
                let diff = calendar.dateComponents([.day], from: todayStart, to: termDate).day ?? 999
                if diff == 0 {
                    return "🌿 今日节气 · \(t.name)"
                } else if diff > 0 {
                    if nextTerm == nil || diff < nextTerm!.days {
                        nextTerm = (t.name, diff)
                    }
                }
            }
        }
        if let next = nextTerm {
            return "🌿 距\(next.name)还有 \(next.days) 天"
        }
        return "🌿 岁时安好"
    }
}
