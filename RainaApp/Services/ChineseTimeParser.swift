import Foundation

/// 纯本地中文时间、时长与重复规则解析器（需求1、7）
public enum ChineseTimeParser {
    public struct ParsedDateTime: Equatable, Sendable {
        public let date: Date
        public let hasExplicitDay: Bool
        public let hasExplicitTime: Bool
        public let isRelativeCountdown: Bool
        public let matchedSubstrings: [String]
    }

    /// 解析文本中的日期时间（支持继承上下文日期、相对倒计时、模糊时段）
    public static func parseDateTime(
        from text: String,
        referenceDate: Date = Date(),
        inheritedDay: Date? = nil,
        calendar: Calendar = .current
    ) -> ParsedDateTime? {
        // 0. 相对倒计时时间：如“3分钟后”、“五分钟之后”、“半小时以后”、“过5分钟”
        if (text.contains("后") || text.contains("过")),
           let relMatch = firstMatch(pattern: "(?:过\\s*)?(半个?小时|[0-9一二两三四五六七八九十]{1,3}\\s*(?:分钟|分|个?小时|天))\\s*(?:之?后|以后)?", in: text),
           let secs = parseDurationSeconds(from: relMatch.groups[1]) {
            return ParsedDateTime(
                date: referenceDate.addingTimeInterval(secs),
                hasExplicitDay: true,
                hasExplicitTime: true,
                isRelativeCountdown: true,
                matchedSubstrings: [relMatch.full]
            )
        }

        var matched: [String] = []
        var targetDay = inheritedDay ?? calendar.startOfDay(for: referenceDate)
        var hasExplicitDay = false

        // 1a. 解析具体年月日 / 月日：如“2027年1月5日”、“明年1月5号”、“12月31号”、“十二月三十一日”、“12/31”
        if let mdMatch = firstMatch(pattern: "(?:(明年|后年|\\d{4}年)\\s*)?([0-9一二三四五六七八九十]{1,2})\\s*[月/\\-]\\s*([0-9一二三四五六七八九十]{1,3})\\s*(?:日|号)?", in: text),
           let month = parseChineseOrArabicNumber(mdMatch.groups[2]),
           let day = parseChineseOrArabicNumber(mdMatch.groups[3]),
           (1...12).contains(month), (1...31).contains(day) {
            let yearPrefix = mdMatch.groups[1]
            let todayStart = calendar.startOfDay(for: referenceDate)
            var year = calendar.component(.year, from: referenceDate)
            if yearPrefix == "明年" {
                year += 1
            } else if yearPrefix == "后年" {
                year += 2
            } else if yearPrefix.hasSuffix("年"), let explicitYear = Int(yearPrefix.dropLast()) {
                year = explicitYear
            }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            if var candidate = calendar.date(from: comps) {
                // 未明确指定年份且今年该日期已过时，自动顺延到明年
                if yearPrefix.isEmpty && candidate < todayStart {
                    comps.year = year + 1
                    candidate = calendar.date(from: comps) ?? candidate
                }
                targetDay = calendar.startOfDay(for: candidate)
                hasExplicitDay = true
                matched.append(mdMatch.full)
            }
        }

        // 1b. 解析“下个月15号 / 本月20日 / 每月5号 / 31号”
        if !hasExplicitDay,
           let dayOnlyMatch = firstMatch(pattern: "(下个月|下月|这个月|本月|每月|每个月)?\\s*([0-9一二三四五六七八九十]{1,3})\\s*(?:日|号)", in: text),
           let day = parseChineseOrArabicNumber(dayOnlyMatch.groups[2]),
           (1...31).contains(day) {
            let monthPrefix = dayOnlyMatch.groups[1]
            let todayStart = calendar.startOfDay(for: referenceDate)
            var baseMonthDate = todayStart
            if monthPrefix == "下个月" || monthPrefix == "下月" {
                baseMonthDate = calendar.date(byAdding: .month, value: 1, to: todayStart) ?? todayStart
            }
            var comps = calendar.dateComponents([.year, .month], from: baseMonthDate)
            comps.day = day
            if var candidate = calendar.date(from: comps) {
                if (monthPrefix.isEmpty || monthPrefix == "每月" || monthPrefix == "每个月") && candidate < todayStart {
                    if let nextMonth = calendar.date(byAdding: .month, value: 1, to: baseMonthDate) {
                        var nextComps = calendar.dateComponents([.year, .month], from: nextMonth)
                        nextComps.day = day
                        candidate = calendar.date(from: nextComps) ?? candidate
                    }
                }
                targetDay = calendar.startOfDay(for: candidate)
                hasExplicitDay = true
                matched.append(dayOnlyMatch.full)
            }
        }

        // 1c. 解析相对日期
        if !hasExplicitDay {
            let dayKeywords: [(pattern: String, offsetDays: Int)] = [
                ("大后天", 3), ("后天", 2), ("明天", 1), ("明日", 1), ("今天", 0), ("今日", 0), ("今晚", 0)
            ]
            for item in dayKeywords {
                if text.contains(item.pattern) {
                    targetDay = calendar.date(byAdding: .day, value: item.offsetDays, to: calendar.startOfDay(for: referenceDate)) ?? targetDay
                    hasExplicitDay = true
                    matched.append(item.pattern)
                    break
                }
            }
        }

        // 2. 解析星期（本周X / 下周X / 周X）
        if !hasExplicitDay, let weekdayMatch = firstMatch(pattern: "(下周|本周|这周|星期|周)([一二三四五六日天])", in: text) {
            let prefix = weekdayMatch.groups[1]
            let dayChar = weekdayMatch.groups[2]
            if let targetWeekday = chineseWeekdayToCalendarWeekday(dayChar) {
                let currentWeekday = calendar.component(.weekday, from: referenceDate)
                var delta = targetWeekday - currentWeekday
                if prefix == "下周" {
                    delta += 7
                } else if delta < 0 && prefix != "本周" && prefix != "这周" {
                    delta += 7
                }
                targetDay = calendar.date(byAdding: .day, value: delta, to: calendar.startOfDay(for: referenceDate)) ?? targetDay
                hasExplicitDay = true
                matched.append(weekdayMatch.full)
            }
        }

        // 3. 解析具体时间（HH:mm 或 中文上午/下午/晚上 X点Y分/半/一刻）
        var hour: Int?
        var minute: Int = 0
        var hasExplicitTime = false

        // 3a. 匹配数字冒号格式（兼容苹果语音自动转写的“晚上9:30”、“下午3:15”、14:30、9:05）
        if let colonMatch = firstMatch(pattern: "(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|今晚)?\\s*(\\d{1,2})[:：](\\d{1,2})", in: text),
           var h = Int(colonMatch.groups[2]), let m = Int(colonMatch.groups[3]),
           (0...23).contains(h), (0...59).contains(m) {
            let period = colonMatch.groups[1]
            if (period == "下午" || period == "傍晚" || period == "晚上" || period == "今晚") && h < 12 {
                h += 12
            } else if period == "中午" && h < 11 {
                h += 12
            } else if period == "凌晨" && h == 12 {
                h = 0
            } else if period.isEmpty && (1...11).contains(h) {
                if (1...6).contains(h) {
                    h += 12
                } else if calendar.isDate(targetDay, inSameDayAs: referenceDate) {
                    let curHour = calendar.component(.hour, from: referenceDate)
                    let curMin = calendar.component(.minute, from: referenceDate)
                    let alreadyPassed = (h < curHour) || (h == curHour && m <= curMin)
                    if alreadyPassed && (h + 12) <= 23 {
                        h += 12
                    }
                }
            }
            hour = h
            minute = m
            hasExplicitTime = true
            matched.append(colonMatch.full)
        }
        // 3b. 匹配中文点分格式 e.g. 下午3点半 / 早上8点15分 / 20点 / 九点一刻
        else if let cnTimeMatch = firstMatch(pattern: "(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|今晚)?\\s*([0-9一二两三四五六七八九十]{1,3})\\s*[点时](半|一刻|三刻|[0-9一二三四五六七八九十]{1,2}分?)?", in: text) {
            let period = cnTimeMatch.groups[1]
            let hourStr = cnTimeMatch.groups[2]
            let minStr = cnTimeMatch.groups[3]

            if var parsedHour = parseChineseOrArabicNumber(hourStr) {
                // 时段修正与 12 小时制智能上下文推断
                if (period == "下午" || period == "傍晚" || period == "晚上" || period == "今晚") && parsedHour < 12 {
                    parsedHour += 12
                } else if period == "中午" && parsedHour < 11 {
                    parsedHour += 12
                } else if period == "凌晨" && parsedHour == 12 {
                    parsedHour = 0
                } else if period.isEmpty && (1...11).contains(parsedHour) {
                    // 未明确说上午/下午/晚上时的 12H 口述智能推断：
                    // 1) 1点~6点默认指下午 13:00~18:00（极少凌晨1~6点安排常规日程）
                    if (1...6).contains(parsedHour) {
                        parsedHour += 12
                    } else if calendar.isDate(targetDay, inSameDayAs: referenceDate) {
                        // 2) 如果是今天（如当前已 19:50，口述“9点”），上午 9 点已过而 21 点未到，自动推断为 21:00
                        let curHour = calendar.component(.hour, from: referenceDate)
                        let curMin = calendar.component(.minute, from: referenceDate)
                        let alreadyPassed = (parsedHour < curHour) || (parsedHour == curHour && minute <= curMin)
                        if alreadyPassed && (parsedHour + 12) <= 23 {
                            parsedHour += 12
                        }
                    }
                }
                if (0...23).contains(parsedHour) {
                    hour = parsedHour
                    if minStr == "半" {
                        minute = 30
                    } else if minStr == "一刻" {
                        minute = 15
                    } else if minStr == "三刻" {
                        minute = 45
                    } else if !minStr.isEmpty {
                        let cleanMin = minStr.replacingOccurrences(of: "分", with: "")
                        minute = parseChineseOrArabicNumber(cleanMin) ?? 0
                    }
                    hasExplicitTime = true
                    matched.append(cnTimeMatch.full)
                }
            }
        }
        // 3c. 仅说了模糊时段（如“下午健身”、“晚上看书”）
        else {
            let fuzzyPeriods: [(String, Int, Int)] = [
                ("凌晨", 1, 0), ("早上", 8, 30), ("早晨", 8, 30), ("上午", 9, 30),
                ("中午", 12, 0), ("下午", 15, 0), ("傍晚", 18, 0), ("晚上", 20, 0), ("今晚", 20, 0)
            ]
            for (kw, fh, fm) in fuzzyPeriods {
                if text.contains(kw) {
                    hour = fh
                    minute = fm
                    hasExplicitTime = true
                    matched.append(kw)
                    break
                }
            }
        }

        guard hasExplicitDay || hasExplicitTime else {
            return nil
        }

        var components = calendar.dateComponents([.year, .month, .day], from: targetDay)
        if let h = hour {
            components.hour = h
            components.minute = minute
        } else {
            // 仅指定了日期未指定时刻时，默认上午 9:00
            components.hour = 9
            components.minute = 0
        }
        components.second = 0

        guard var finalDate = calendar.date(from: components) else {
            return nil
        }
        // 如果用户没有明确说“今天/今日/今晚”，且算出来的时刻已经过去（如 23:30 说“晚上9点半”），自动顺延到明天同一时刻
        let explicitlyToday = text.contains("今天") || text.contains("今日") || text.contains("今晚")
        if !hasExplicitDay && !explicitlyToday && hasExplicitTime && finalDate < referenceDate {
            if let nextDayDate = calendar.date(byAdding: .day, value: 1, to: finalDate) {
                finalDate = nextDayDate
            }
        }
        return ParsedDateTime(
            date: finalDate,
            hasExplicitDay: hasExplicitDay,
            hasExplicitTime: hasExplicitTime,
            isRelativeCountdown: false,
            matchedSubstrings: matched
        )
    }

    /// 解析推迟时长（返回秒数），如“半小时”、“30分钟”、“2小时”、“一天”
    public static func parseDurationSeconds(from text: String) -> TimeInterval? {
        if text.contains("半小时") || text.contains("半个小时") {
            return 1800
        }
        if let minMatch = firstMatch(pattern: "([0-9一二两三四五六七八九十]{1,3})\\s*(分钟|分)", in: text),
           let mins = parseChineseOrArabicNumber(minMatch.groups[1]) {
            return TimeInterval(mins * 60)
        }
        if let hourMatch = firstMatch(pattern: "([0-9一二两三四五六七八九十]{1,2})\\s*(个?小时)", in: text),
           let hours = parseChineseOrArabicNumber(hourMatch.groups[1]) {
            return TimeInterval(hours * 3600)
        }
        if let dayMatch = firstMatch(pattern: "([0-9一二两三四五六七八九十]{1,2})\\s*天", in: text),
           let days = parseChineseOrArabicNumber(dayMatch.groups[1]) {
            return TimeInterval(days * 86400)
        }
        return nil
    }

    /// 提取重复规则（支持每周、每月、工作日、周末以及每隔 N 天）
    public static func parseRecurrenceRule(from text: String) -> RecurrenceRule {
        if parseEveryNDaysInterval(from: text) != nil {
            return .everyNDays
        }
        if text.contains("每个工作日") || text.contains("工作日重复") || text.contains("工作日") {
            return .weekdays
        }
        if text.contains("每个周末") || text.contains("周末重复") || text.contains("周末") {
            return .weekends
        }
        if text.contains("每天") || text.contains("每日") {
            return .daily
        }
        if text.contains("每周") || text.contains("每星期") {
            return .weekly
        }
        if text.contains("每月") || text.contains("每个月") {
            return .monthly
        }
        return .none
    }

    /// 解析“每隔 N 天 / 每两天 / 隔三天 / 每隔两三天”间隔天数
    public static func parseEveryNDaysInterval(from text: String) -> Int? {
        if text.contains("两三天") || text.contains("2、3天") || text.contains("2到3天") {
            return 2
        }
        if let m = firstMatch(pattern: "(?:每隔|每|隔)\\s*([0-9一二两三四五六七八九十]{1,2})\\s*天", in: text),
           let days = parseChineseOrArabicNumber(m.groups[1]),
           days >= 2 {
            return days
        }
        return nil
    }

    /// 提取文本中所有出现的星期（支持“每周三周日”、“每周一、三、五”、“周二和周四”等）
    public static func extractAllWeekdays(from text: String) -> [(weekday: Int, matched: String)] {
        var results: [(Int, String)] = []
        var seen = Set<Int>()

        // 1. 匹配 “每周/周/星期 + 连续多个星期字”，例如 “每周三周日”、“周三、周日”、“周一三五”、“每周六日”
        if let regex = try? NSRegularExpression(pattern: "(?:每?周|每?星期)([一二三四五六日天])(?:[、,，和与及\\s]*(?:每?周|每?星期)?([一二三四五六日天]))*") {
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            let matches = regex.matches(in: text, options: [], range: nsRange)
            for m in matches {
                guard let fullRange = Range(m.range, in: text) else { continue }
                let fullStr = String(text[fullRange])
                for ch in fullStr {
                    if let wd = chineseWeekdayToCalendarWeekday(String(ch)), !seen.contains(wd) {
                        seen.insert(wd)
                        results.append((wd, fullStr))
                    }
                }
            }
        }
        return results
    }

    /// 计算从 referenceDate 起下一个指定 weekday 的零点日期
    public static func nextDate(forWeekday targetWeekday: Int, from referenceDate: Date, calendar: Calendar = .current) -> Date {
        let currentWeekday = calendar.component(.weekday, from: referenceDate)
        var delta = targetWeekday - currentWeekday
        if delta < 0 { delta += 7 }
        return calendar.date(byAdding: .day, value: delta, to: calendar.startOfDay(for: referenceDate)) ?? referenceDate
    }

    /// 提取单条日程的提前提醒时长（如“提前1分钟提醒我就可以了”、“提前10分钟通知”、“准点提醒”、“不用提前提醒”）
    public static func extractLeadMinutesOverride(from text: String) -> (minutes: Int, matched: String)? {
        if let zeroMatch = firstMatch(pattern: "(?:不用|不需要|不要|别)提前(?:提醒|通知|叫我)?|(?:准点|到点)(?:提醒|通知|叫我)我?", in: text) {
            return (0, zeroMatch.full)
        }
        if let m = firstMatch(pattern: "提前\\s*([0-9一二两三四五六七八九十]{1,3})\\s*(?:分钟|分)\\s*(?:提醒我?|通知我?|叫我|提示我?|闹钟|就?可以了?|就?行了?|就?好了?|即可)(?:就?可以了?|就?行了?|就?好了?|即可)?", in: text),
           let mins = parseChineseOrArabicNumber(m.groups[1]) {
            return (max(0, mins), m.full)
        }
        return nil
    }

    /// 去除时间与重复词后的标题清洗
    public static func cleanScheduleTitle(from raw: String, matchedTimeStrings: [String]) -> String {
        var title = raw
        if let lead = extractLeadMinutesOverride(from: title) {
            title = title.replacingOccurrences(of: lead.matched, with: "")
        }
        for sub in matchedTimeStrings {
            title = title.replacingOccurrences(of: sub, with: "")
        }
        // 清理残余的“每周X”、“周X”、“星期X”、“开始”等修饰词
        if let wdRegex = try? NSRegularExpression(pattern: "(?:每?周|每?星期)[一二三四五六日天]+(?:[、,，和与及\\s]*(?:每?周|每?星期)?[一二三四五六日天]+)*") {
            let range = NSRange(title.startIndex..<title.endIndex, in: title)
            title = wdRegex.stringByReplacingMatches(in: title, options: [], range: range, withTemplate: "")
        }
        let fillerPrefixes = [
            "帮我", "请", "提醒我", "安排", "新建日程", "添加日程", "记录", "我要", "去", "开始",
            "每天", "每日", "每个工作日", "每个周末", "每周", "每月", "每个月", "然后", "接着", "另外", "还有", "再"
        ]
        for prefix in fillerPrefixes {
            title = title.replacingOccurrences(of: prefix, with: "")
        }
        title = title.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        if title.hasPrefix("每") && title.count > 1 {
            title = String(title.dropFirst())
        }
        return title.isEmpty ? "待办日程" : title
    }

    // MARK: - Helpers

    public static func parseChineseOrArabicNumber(_ str: String) -> Int? {
        if let num = Int(str) { return num }
        let map: [Character: Int] = [
            "零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
            "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10
        ]
        if str.count == 1, let ch = str.first {
            return map[ch]
        }
        if str.hasPrefix("十") {
            let rest = String(str.dropFirst())
            if rest.isEmpty { return 10 }
            if let unit = parseChineseOrArabicNumber(rest) { return 10 + unit }
        }
        if str.contains("十") {
            let parts = str.split(separator: "十", omittingEmptySubsequences: false)
            if parts.count == 2,
               let tens = map[parts[0].first ?? "一"] {
                let unit = parts[1].isEmpty ? 0 : (parseChineseOrArabicNumber(String(parts[1])) ?? 0)
                return tens * 10 + unit
            }
        }
        return nil
    }

    private static func chineseWeekdayToCalendarWeekday(_ ch: String) -> Int? {
        switch ch {
        case "日", "天": return 1
        case "一": return 2
        case "二": return 3
        case "三": return 4
        case "四": return 5
        case "五": return 6
        case "六": return 7
        default: return nil
        }
    }

    private struct RegexMatch {
        let full: String
        let groups: [String]
    }

    private static func firstMatch(pattern: String, in text: String) -> RegexMatch? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange) else { return nil }
        var groups: [String] = []
        for idx in 0..<match.numberOfRanges {
            let range = match.range(at: idx)
            if range.location != NSNotFound, let swiftRange = Range(range, in: text) {
                groups.append(String(text[swiftRange]))
            } else {
                groups.append("")
            }
        }
        return RegexMatch(full: groups.first ?? "", groups: groups)
    }
}
