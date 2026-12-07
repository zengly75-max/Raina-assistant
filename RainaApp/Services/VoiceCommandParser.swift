import Foundation

/// 语音/文本指令意图分类（覆盖需求1、5、6、8）
public enum VoiceIntent: Equatable, Sendable {
    /// 新建一条或多条日程（长语音自动拆分）
    case createSchedules([ScheduleItem])
    /// 查看日程（指定日期或全部）
    case viewSchedules(targetDay: Date?)
    /// 推迟日程（按关键词匹配，指定推迟秒数或具体新时间）
    case postponeSchedule(keyword: String, delaySeconds: TimeInterval?, newDate: Date?)
    /// 编辑日程（按关键词修改标题、开始时间、时长或单条提前提醒分钟）
    case editSchedule(keyword: String, newTitle: String?, newDate: Date?, newDurationSeconds: TimeInterval?, newLeadMinutes: Int?)
    /// 删除日程（按关键词匹配）
    case deleteSchedule(keyword: String)
    /// 记录计划用餐时间（需求5）
    case setPlannedFirstMeal(time: Date, note: String)
    /// 记录实际饮食与食物内容（需求5）
    case logMeal(mealType: MealType, foodDescription: String, timestamp: Date)
    /// 确认下班时间（需求6）
    case confirmWorkOff(time: Date)
    /// 修改系统设置（需求8：语音修改全部设置）
    case updateSetting(SettingUpdate)
    /// 无法识别的指令
    case unknown(rawText: String)
}

/// 语音修改设置的具体变更项（需求8）
public enum SettingUpdate: Equatable, Sendable {
    case reminderMode(ReminderMode)
    case soundEnabled(Bool)
    case selectedSound(SoundOption)
    case autoVibrateWhenSilent(Bool)
    case weekdayLeadMinutes(Int)
    case weekendLeadMinutes(Int)
    case toggleProactive(ProactiveSettingKey, Bool)
    case dailyCalorieTarget(Int)
    case eatingWindowHours(Double)
    case defaultWorkOffTime(hour: Int, minute: Int)
    case showerDelayMinutes(Int)
    case dailyReportTime(hour: Int, minute: Int)
    case preferOnDeviceSpeech(Bool)
}

public enum ProactiveSettingKey: String, Equatable, Sendable {
    case scheduleDue
    case wakeupMealAsk
    case noonBreakfastAsk
    case eatingWindowDeadline
    case workOffAndShower
    case dailyReport23PM
    case extraProactiveMessages
}

/// 全离线自然语言指令解析器（需求1、5、6、7、8）
public enum VoiceCommandParser {

    /// 主解析入口
    public static func parse(
        _ rawText: String,
        referenceDate: Date = Date(),
        defaultDurationMinutes: Int = 30,
        calendar: Calendar = .current
    ) -> VoiceIntent {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .unknown(rawText: rawText) }

        // 1. 优先识别“设置修改”指令（需求8）
        if let settingUpdate = parseSettingUpdate(from: text, referenceDate: referenceDate, calendar: calendar) {
            return .updateSetting(settingUpdate)
        }

        // 2. 识别“下班”打卡/确认（需求6）
        if text.contains("下班") && !text.contains("设置") && !text.contains("默认") {
            let parsed = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)
            return .confirmWorkOff(time: parsed?.date ?? referenceDate)
        }

        // 3. 识别“饮食/用餐/早饭/午饭/晚饭”（需求5）
        if let mealIntent = parseMealIntent(from: text, referenceDate: referenceDate, calendar: calendar) {
            return mealIntent
        }

        // 4. 识别日程操作：删除、单条修改提前提醒、推迟/提前、编辑、查看
        if text.hasPrefix("删除") || text.contains("取消") && text.contains("日程") || text.contains("删掉") {
            let keyword = extractTargetKeyword(from: text, actionWords: ["删除", "删掉", "取消", "日程", "提醒", "事项", "任务", "的"])
            return .deleteSchedule(keyword: keyword)
        }

        // 4.1 单条修改提前提醒时长（如“这个事项提前1分钟提醒我就可以了”、“把大扫除改成提前2分钟提醒”）
        // 如果同时包含新的具体时刻（如“今晚9点洗澡提前1分钟提醒我”），则走新建日程逻辑
        if let leadOverride = ChineseTimeParser.extractLeadMinutesOverride(from: text) {
            let textWithoutLead = text.replacingOccurrences(of: leadOverride.matched, with: "")
            let hasNewScheduleTime = ChineseTimeParser.parseDateTime(from: textWithoutLead, referenceDate: referenceDate, calendar: calendar) != nil
            let isModifyingExisting = text.contains("这个") || text.contains("那个") || text.contains("刚才") || text.contains("事项") || text.contains("日程") || text.contains("改") || !hasNewScheduleTime
            if isModifyingExisting && !hasNewScheduleTime {
                let kw = extractTargetKeyword(
                    from: textWithoutLead,
                    actionWords: ["把", "将", "这个", "那个", "刚才的", "刚才", "待会的", "待会", "事项", "任务", "日程", "计划", "改成", "改为", "修改", "设置", "提醒我", "提醒", "就可以了", "就可以", "就行", "就好", "的", "我"]
                )
                return .editSchedule(keyword: kw, newTitle: nil, newDate: nil, newDurationSeconds: nil, newLeadMinutes: leadOverride.minutes)
            }
        }

        // 4.2 推迟 / 延后（优先于单纯“提前”判断，防止“待会的XX事项提前延后一天”被误判为提前！）
        let postponeTriggers = ["推迟", "延后", "顺延", "延迟", "晚点", "晚了", "往后挪", "后延"]
        if postponeTriggers.contains(where: { text.contains($0) }) {
            let delay = ChineseTimeParser.parseDurationSeconds(from: text)
            let newDate = delay == nil ? ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)?.date : nil
            let keyword = extractPostponeKeyword(from: text)
            return .postponeSchedule(keyword: keyword, delaySeconds: delay, newDate: newDate)
        }

        // 4.3 提前开始时间（如“把开会提前30分钟 / 提前一天 / 提前到2点”，排除“提前X分钟提醒”）
        if text.contains("提前")
            && !text.contains("默认")
            && !text.contains("设置")
            && !text.contains("提醒时长")
            && ChineseTimeParser.extractLeadMinutesOverride(from: text) == nil {
            let advanceSecs = ChineseTimeParser.parseDurationSeconds(from: text)
            let newDate = advanceSecs == nil ? ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)?.date : nil
            let keyword = extractPostponeKeyword(from: text.replacingOccurrences(of: "提前", with: "推迟"))
            return .postponeSchedule(keyword: keyword, delaySeconds: advanceSecs.map { -$0 }, newDate: newDate)
        }

        if (text.contains("修改") || text.contains("改到") || text.contains("改成") || text.contains("改为")) && !text.contains("设置") {
            let newDuration = ChineseTimeParser.parseDurationSeconds(from: text)
            let newDate = newDuration == nil ? ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)?.date : nil
            let keyword = extractTargetKeyword(from: text, actionWords: ["把", "将", "待会的", "待会", "修改", "日程", "事项", "任务", "时长", "改到", "改成", "改为", "的"])
            return .editSchedule(keyword: keyword, newTitle: nil, newDate: newDate, newDurationSeconds: newDuration, newLeadMinutes: nil)
        }

        if text.contains("查看") || text.contains("有什么日程") || text.contains("什么安排") || text.contains("日程表") {
            let parsed = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)
            return .viewSchedules(targetDay: parsed?.date)
        }

        // 4.5 复杂条件周期语音：同时包含“工作日”和“周末”不同时间/时长分支
        if text.contains("工作日") && text.contains("周末") {
            let conditionalItems = parseConditionalWeekdayWeekendSchedule(
                from: text,
                referenceDate: referenceDate,
                defaultDurationMinutes: defaultDurationMinutes,
                calendar: calendar
            )
            if !conditionalItems.isEmpty {
                return .createSchedules(conditionalItems)
            }
        }

        // 4.6 多星期重复语音：如“每周三周日提醒我大扫除 19点开始”、“每周一三五晚上8点健身”
        let multiWeekdays = ChineseTimeParser.extractAllWeekdays(from: text)
        if multiWeekdays.count >= 2 {
            let leadOverride = ChineseTimeParser.extractLeadMinutesOverride(from: text)?.minutes
            let parsedFull = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)
            let timeComps = parsedFull.map { calendar.dateComponents([.hour, .minute], from: $0.date) }
            let hour = timeComps?.hour ?? 9
            let minute = timeComps?.minute ?? 0
            let isWeekly = text.contains("每")
            let matchedTimes = parsedFull?.matchedSubstrings ?? []
            let cleanTitle = ChineseTimeParser.cleanScheduleTitle(from: text, matchedTimeStrings: matchedTimes)
            let (kind, durationSecs) = inferKindAndDuration(from: text, title: cleanTitle, defaultMinutes: defaultDurationMinutes)
            let category = inferCategory(from: text, title: cleanTitle, kind: kind)

            var multiItems: [ScheduleItem] = []
            for wd in multiWeekdays {
                let targetDay = ChineseTimeParser.nextDate(forWeekday: wd.weekday, from: referenceDate, calendar: calendar)
                var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
                comps.hour = hour
                comps.minute = minute
                comps.second = 0
                let startDate = calendar.date(from: comps) ?? targetDay
                multiItems.append(ScheduleItem(
                    title: cleanTitle,
                    startDate: startDate,
                    endDate: startDate.addingTimeInterval(durationSecs),
                    kind: kind,
                    category: category,
                    recurrence: isWeekly ? .weekly : .none,
                    reminderModeOverride: category == .priority ? .alarmTimer : nil,
                    leadMinutesOverride: leadOverride
                ))
            }
            if !multiItems.isEmpty {
                return .createSchedules(multiItems)
            }
        }

        // 5. 长语音自动拆成多条日程（需求1）
        let schedules = splitAndParseSchedules(
            from: text,
            referenceDate: referenceDate,
            defaultDurationMinutes: defaultDurationMinutes,
            calendar: calendar
        )
        if !schedules.isEmpty {
            return .createSchedules(schedules)
        }

        // 6. 兜底待办（未提时间时安排在30分钟后）
        if text.count >= 2 {
            let fallbackStart = referenceDate.addingTimeInterval(30 * 60)
            let title = ChineseTimeParser.cleanScheduleTitle(from: text, matchedTimeStrings: [])
            let (kind, durationSecs) = inferKindAndDuration(from: text, title: title, defaultMinutes: defaultDurationMinutes)
            let category = inferCategory(from: text, title: title, kind: kind)
            let fallbackItem = ScheduleItem(
                title: title,
                startDate: fallbackStart,
                endDate: fallbackStart.addingTimeInterval(durationSecs),
                kind: kind,
                category: category,
                notes: "（未指定具体时间，已默认安排在30分钟后）"
            )
            return .createSchedules([fallbackItem])
        }

        return .unknown(rawText: rawText)
    }

    // MARK: - 长语音拆分为多条日程（需求1）

    public static func splitAndParseSchedules(
        from text: String,
        referenceDate: Date = Date(),
        defaultDurationMinutes: Int = 30,
        calendar: Calendar = .current
    ) -> [ScheduleItem] {
        // 先保护“五分钟之后/半小时以后”不被“之后”误切分
        var normalized = text
        for unit in ["分钟", "分", "小时", "天"] {
            normalized = normalized.replacingOccurrences(of: "\(unit)之后", with: "\(unit)后")
            normalized = normalized.replacingOccurrences(of: "\(unit)以后", with: "\(unit)后")
        }
        let separators = ["再然后", "然后", "接着", "另外", "还有", "；", ";", "。", "\n", "，", ","]
        for sep in separators {
            normalized = normalized.replacingOccurrences(of: sep, with: "|")
        }

        let rawSegments = normalized
            .split(separator: "|")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // 合并保护：如果某段只有时间或只有“提前X分钟提醒”没有事件标题，合并回前一段，避免拆散
        var segments: [String] = []
        for seg in rawSegments {
            if let prev = segments.last {
                let isLeadOnly = ChineseTimeParser.extractLeadMinutesOverride(from: seg) != nil
                    && ChineseTimeParser.cleanScheduleTitle(from: seg, matchedTimeStrings: []) == "待办日程"
                let isTimeOnly: Bool = {
                    if let timeOnly = ChineseTimeParser.parseDateTime(from: seg, referenceDate: referenceDate, calendar: calendar) {
                        return ChineseTimeParser.cleanScheduleTitle(from: seg, matchedTimeStrings: timeOnly.matchedSubstrings) == "待办日程"
                    }
                    return false
                }()
                if isLeadOnly || isTimeOnly {
                    segments[segments.count - 1] = "\(prev) \(seg)"
                    continue
                }
            }
            segments.append(seg)
        }

        var results: [ScheduleItem] = []
        var inheritedDay: Date? = nil

        for segment in segments {
            let leadOverride = ChineseTimeParser.extractLeadMinutesOverride(from: segment)
            let parseSource = leadOverride.map { segment.replacingOccurrences(of: $0.matched, with: "") } ?? segment
            guard let parsedTime = ChineseTimeParser.parseDateTime(
                from: parseSource,
                referenceDate: referenceDate,
                inheritedDay: inheritedDay,
                calendar: calendar
            ) else {
                continue
            }

            if parsedTime.hasExplicitDay {
                inheritedDay = calendar.startOfDay(for: parsedTime.date)
            }

            let recurrence = ChineseTimeParser.parseRecurrenceRule(from: parseSource)
            let intervalDays = ChineseTimeParser.parseEveryNDaysInterval(from: parseSource)
            let title = ChineseTimeParser.cleanScheduleTitle(from: parseSource, matchedTimeStrings: parsedTime.matchedSubstrings)
            let (kind, durationSecs) = inferKindAndDuration(from: parseSource, title: title, defaultMinutes: defaultDurationMinutes)
            let category = inferCategory(from: parseSource, title: title, kind: kind)
            let effectiveLead = leadOverride?.minutes ?? (parsedTime.isRelativeCountdown ? 0 : nil)
            let item = ScheduleItem(
                title: title,
                startDate: parsedTime.date,
                endDate: parsedTime.date.addingTimeInterval(durationSecs),
                kind: kind,
                category: category,
                recurrence: recurrence,
                recurrenceIntervalDays: intervalDays,
                reminderModeOverride: category == .priority ? .alarmTimer : nil,
                leadMinutesOverride: effectiveLead
            )
            results.append(item)
        }

        return results
    }

    /// 解析“如果工作日 X 点做 A 分钟，如果是周末 Y 点做 B 分钟”条件分支复合周期计划
    private static func parseConditionalWeekdayWeekendSchedule(
        from text: String,
        referenceDate: Date,
        defaultDurationMinutes: Int,
        calendar: Calendar
    ) -> [ScheduleItem] {
        guard let wdRange = text.range(of: "工作日"),
              let weRange = text.range(of: "周末") else {
            return []
        }

        let firstBranchStart = min(wdRange.lowerBound, weRange.lowerBound)
        var commonPrefix = String(text[..<firstBranchStart])
        for stop in ["如果", "当天", "是", "帮我", "设置", "安排", "计划", "每周", "每月", "周期", "，", ",", "；", ";", "：", ":"] {
            commonPrefix = commonPrefix.replacingOccurrences(of: stop, with: "")
        }
        commonPrefix = commonPrefix.trimmingCharacters(in: .whitespacesAndNewlines)

        let wdSegment: String
        let weSegment: String
        if wdRange.lowerBound < weRange.lowerBound {
            wdSegment = String(text[wdRange.lowerBound..<weRange.lowerBound])
            weSegment = String(text[weRange.lowerBound...])
        } else {
            weSegment = String(text[weRange.lowerBound..<wdRange.lowerBound])
            wdSegment = String(text[wdRange.lowerBound...])
        }

        var items: [ScheduleItem] = []

        if let wdParsed = ChineseTimeParser.parseDateTime(from: wdSegment, referenceDate: referenceDate, calendar: calendar) {
            let baseTitle = commonPrefix.isEmpty ? ChineseTimeParser.cleanScheduleTitle(from: wdSegment, matchedTimeStrings: wdParsed.matchedSubstrings) : commonPrefix
            let (kind, dur) = inferKindAndDuration(from: wdSegment, title: baseTitle, defaultMinutes: defaultDurationMinutes)
            let cat = inferCategory(from: text, title: baseTitle, kind: kind)
            items.append(ScheduleItem(
                title: "\(baseTitle)（工作日）",
                startDate: wdParsed.date,
                endDate: wdParsed.date.addingTimeInterval(dur),
                kind: kind,
                category: cat,
                recurrence: .weekdays,
                notes: "由复合周期语音自动拆分（工作日分支）",
                reminderModeOverride: cat == .priority ? .alarmTimer : nil
            ))
        }

        if let weParsed = ChineseTimeParser.parseDateTime(from: weSegment, referenceDate: referenceDate, calendar: calendar) {
            let baseTitle = commonPrefix.isEmpty ? ChineseTimeParser.cleanScheduleTitle(from: weSegment, matchedTimeStrings: weParsed.matchedSubstrings) : commonPrefix
            let (kind, dur) = inferKindAndDuration(from: weSegment, title: baseTitle, defaultMinutes: defaultDurationMinutes)
            let cat = inferCategory(from: text, title: baseTitle, kind: kind)
            items.append(ScheduleItem(
                title: "\(baseTitle)（周末）",
                startDate: weParsed.date,
                endDate: weParsed.date.addingTimeInterval(dur),
                kind: kind,
                category: cat,
                recurrence: .weekends,
                notes: "由复合周期语音自动拆分（周末分支）",
                reminderModeOverride: cat == .priority ? .alarmTimer : nil
            ))
        }

        return items
    }

    /// 智能识别瞬间提醒 vs 计时任务，并自动推断合理时长
    public static func inferKindAndDuration(from rawSegment: String, title: String, defaultMinutes: Int) -> (ScheduleKind, TimeInterval) {
        let combined = "\(rawSegment) \(title)"

        // 1. 瞬间行为关键词（拿外卖、喝水、吃药、打卡、取快递、发消息等）
        let instantKeywords = [
            "外卖", "快递", "喝水", "吃药", "维生素", "打卡", "签到", "签收",
            "关火", "关灯", "关门", "缴费", "水电", "还款", "回消息", "回复",
            "发邮件", "寄", "拿", "取", "领", "叫车", "抢票", "抢券", "喂猫", "浇花"
        ]
        if instantKeywords.contains(where: { combined.contains($0) }) {
            return (.instant, 5 * 60)
        }

        // 2. 如果句子里明确说了耗时（避开“X分钟后”这种开始延迟词）
        let withoutLeadDelay = rawSegment.replacingOccurrences(of: "分钟后", with: "")
            .replacingOccurrences(of: "小时后", with: "")
            .replacingOccurrences(of: "分钟之后", with: "")
            .replacingOccurrences(of: "小时之后", with: "")
        if let explicitSecs = ChineseTimeParser.parseDurationSeconds(from: withoutLeadDelay), explicitSecs >= 300 {
            return (.timedTask, explicitSecs)
        }

        // 3. 常见计时任务智能默认时长
        let longTasks90 = ["方案", "报告", "PPT", "ppt", "代码", "开发", "学习", "复习", "写作", "大扫除", "电影"]
        if longTasks90.contains(where: { combined.contains($0) }) {
            return (.timedTask, 90 * 60)
        }
        let mediumTasks60 = ["开会", "会议", "健身", "跑步", "运动", "瑜伽", "见客户", "面试", "约会", "上课", "聚餐", "复盘"]
        if mediumTasks60.contains(where: { combined.contains($0) }) {
            return (.timedTask, 60 * 60)
        }
        let shortTasks45 = ["看书", "阅读", "做饭", "洗澡", "整理", "收拾", "午休", "冥想"]
        if shortTasks45.contains(where: { combined.contains($0) }) {
            return (.timedTask, 45 * 60)
        }

        return (.timedTask, TimeInterval(max(5, defaultMinutes) * 60))
    }

    /// 智能识别 6 大日程分类（工作/学习/运动/生活/瞬间/重要，用于高区分度分色）
    public static func inferCategory(from rawSegment: String, title: String, kind: ScheduleKind) -> ScheduleCategory {
        let combined = "\(rawSegment) \(title)"
        let urgentKeywords = ["重要", "紧急", "必须", "千万", "截止", "答辩", "面试", "飞机", "高铁", "火车", "航班", "闹钟"]
        if urgentKeywords.contains(where: { combined.contains($0) }) {
            return .priority
        }
        if kind == .instant {
            return .instant
        }
        let sportKeywords = ["健身", "跑步", "运动", "瑜伽", "游泳", "拉伸", "跳绳", "散步", "骑车", "打球", "锻炼", "帕梅拉", "普拉提"]
        if sportKeywords.contains(where: { combined.contains($0) }) {
            return .sport
        }
        let studyKeywords = ["学习", "复习", "看书", "阅读", "上课", "背单词", "刷题", "论文", "考试", "英语", "课程", "笔记", "自习"]
        if studyKeywords.contains(where: { combined.contains($0) }) {
            return .study
        }
        let workKeywords = ["开会", "会议", "方案", "报告", "PPT", "ppt", "代码", "开发", "客户", "复盘", "工作", "汇报", "项目", "邮件", "加班", "需求"]
        if workKeywords.contains(where: { combined.contains($0) }) {
            return .work
        }
        return .life
    }

    // MARK: - 饮食意图解析（需求5）

    private static func parseMealIntent(
        from text: String,
        referenceDate: Date,
        calendar: Calendar
    ) -> VoiceIntent? {
        if text.contains("计划") && (text.contains("吃") || text.contains("用餐") || text.contains("早饭") || text.contains("早餐")) {
            if let parsed = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar) {
                return .setPlannedFirstMeal(time: parsed.date, note: text)
            }
        }

        let mealTriggers = ["吃了", "吃过", "喝了", "早餐", "早饭", "午餐", "午饭", "中饭", "晚餐", "晚饭", "加餐", "夜宵"]
        guard mealTriggers.contains(where: { text.contains($0) }) else {
            return nil
        }

        let mealType: MealType
        if text.contains("早") {
            mealType = .breakfast
        } else if text.contains("午") || text.contains("中饭") {
            mealType = .lunch
        } else if text.contains("晚") {
            mealType = .dinner
        } else {
            mealType = .snack
        }

        let parsedTime = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar)
        var foodDesc = text
        if let matched = parsedTime?.matchedSubstrings {
            for s in matched { foodDesc = foodDesc.replacingOccurrences(of: s, with: "") }
        }
        for prefix in ["我", "今天", "早餐", "早饭", "午餐", "午饭", "晚餐", "晚饭", "吃了", "喝了", "吃", "喝"] {
            foodDesc = foodDesc.replacingOccurrences(of: prefix, with: "")
        }
        foodDesc = foodDesc.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        if foodDesc.isEmpty { foodDesc = text }

        return .logMeal(
            mealType: mealType,
            foodDescription: foodDesc,
            timestamp: parsedTime?.date ?? referenceDate
        )
    }

    // MARK: - 语音修改全部设置（需求8）

    private static func parseSettingUpdate(
        from text: String,
        referenceDate: Date,
        calendar: Calendar
    ) -> SettingUpdate? {
        // 1. 提醒方式
        if text.contains("提醒方式") || text.contains("日历通知") || text.contains("苹果日历") || text.contains("闹钟提醒") || text.contains("弹窗通知") {
            if text.contains("苹果日历") || text.contains("日历") {
                return .reminderMode(.appleCalendar)
            }
            if text.contains("闹钟") || text.contains("计时器") {
                return .reminderMode(.alarmTimer)
            }
            if text.contains("弹窗") || text.contains("通知") {
                return .reminderMode(.appNotification)
            }
        }

        // 2. 音效与静音震动
        if text.contains("静音") && text.contains("震动") {
            return .autoVibrateWhenSilent(!(text.contains("关闭") || text.contains("取消")))
        }
        if text.contains("提示音") || text.contains("音效") {
            if text.contains("关闭") || text.contains("关掉") {
                return .soundEnabled(false)
            }
            if text.contains("开启") || text.contains("打开") {
                return .soundEnabled(true)
            }
            if text.contains("风铃") { return .selectedSound(.gentleBell) }
            if text.contains("木琴") { return .selectedSound(.crispMarimba) }
            if text.contains("鸟") { return .selectedSound(.morningBird) }
            if text.contains("静音") { return .selectedSound(.muted) }
            if text.contains("默认") || text.contains("清脆") { return .selectedSound(.defaultChime) }
        }

        // 3. 工作日 / 周末默认提前提醒时长
        if text.contains("提前") && (text.contains("分钟") || text.contains("分")) {
            if let mins = extractFirstInt(in: text) {
                if text.contains("周末") {
                    return .weekendLeadMinutes(mins)
                }
                if text.contains("工作日") {
                    return .weekdayLeadMinutes(mins)
                }
            }
        }

        // 4. 主动推送开关
        let isEnable = text.contains("开启") || text.contains("打开")
        let isDisable = text.contains("关闭") || text.contains("关掉") || text.contains("取消")
        if isEnable || isDisable {
            let flag = isEnable && !isDisable
            if text.contains("多余推送") || text.contains("多余消息") {
                return .toggleProactive(.extraProactiveMessages, flag)
            }
            if text.contains("日报") || text.contains("23点") || text.contains("睡觉提醒") {
                return .toggleProactive(.dailyReport23PM, flag)
            }
            if text.contains("起床") && text.contains("询问") {
                return .toggleProactive(.wakeupMealAsk, flag)
            }
            if text.contains("早餐") || text.contains("12点") || text.contains("进食提醒") {
                return .toggleProactive(.noonBreakfastAsk, flag)
            }
            if text.contains("进食窗") || text.contains("截止提醒") {
                return .toggleProactive(.eatingWindowDeadline, flag)
            }
            if text.contains("洗澡") || text.contains("下班提醒") {
                return .toggleProactive(.workOffAndShower, flag)
            }
            if text.contains("日程提醒") || text.contains("到期提醒") {
                return .toggleProactive(.scheduleDue, flag)
            }
        }

        // 5. 每日目标热量
        if text.contains("目标热量") || text.contains("基础热量") || text.contains("消耗目标") {
            if let kcal = extractFirstInt(in: text), kcal >= 800 {
                return .dailyCalorieTarget(kcal)
            }
        }

        // 6. 进食时间窗
        if text.contains("进食窗") || text.contains("进食时间窗") {
            if let hours = extractFirstInt(in: text), (4...16).contains(hours) {
                return .eatingWindowHours(Double(hours))
            }
        }

        // 7. 默认下班时间 & 洗澡间隔
        if text.contains("默认下班") || (text.contains("下班时间") && (text.contains("设为") || text.contains("改成"))) {
            if let parsed = ChineseTimeParser.parseDateTime(from: text, referenceDate: referenceDate, calendar: calendar) {
                let comps = calendar.dateComponents([.hour, .minute], from: parsed.date)
                if let h = comps.hour, let m = comps.minute {
                    return .defaultWorkOffTime(hour: h, minute: m)
                }
            }
        }
        if text.contains("洗澡") && (text.contains("分钟") || text.contains("后")) && (text.contains("设为") || text.contains("改成")) {
            if let mins = extractFirstInt(in: text) {
                return .showerDelayMinutes(mins)
            }
        }

        // 8. 离线语音开关
        if text.contains("离线语音") || text.contains("离线识别") {
            if isEnable { return .preferOnDeviceSpeech(true) }
            if isDisable { return .preferOnDeviceSpeech(false) }
        }

        return nil
    }

    // MARK: - String Helpers

    private static func extractFirstInt(in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: "\\d+"),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let range = Range(match.range, in: text) else {
            return nil
        }
        return Int(text[range])
    }

    private static func extractTargetKeyword(from text: String, actionWords: [String]) -> String {
        var result = text
        for word in actionWords {
            result = result.replacingOccurrences(of: word, with: "")
        }
        return result.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private static func extractPostponeKeyword(from text: String) -> String {
        var result = text
        let triggers = ["推迟", "延后", "顺延", "延迟", "晚点", "晚了", "往后挪", "后延"]
        for t in triggers {
            if let range = result.range(of: t) {
                result = String(result[..<range.lowerBound])
                break
            }
        }
        for w in [
            "待会的", "待会", "等下的", "等会的", "等下", "等会", "一会儿的", "一会儿",
            "接下来的", "接下来", "刚才的", "刚才", "那个", "这个",
            "事项", "任务", "计划", "日程", "提醒", "安排",
            "把", "将", "我的", "给", "帮我", "请", "提前"
        ] {
            result = result.replacingOccurrences(of: w, with: "")
        }
        return result.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }
}
