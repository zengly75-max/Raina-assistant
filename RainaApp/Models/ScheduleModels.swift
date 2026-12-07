import Foundation

/// 提醒方式（需求2）
public enum ReminderMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// App 弹窗通知
    case appNotification = "app_notification"
    /// 苹果日程日历的通知（写入 EventKit 日历）
    case appleCalendar = "apple_calendar"
    /// 闹钟 / 计时器风格提醒（连续强提醒 + 可联动系统快捷指令闹钟）
    case alarmTimer = "alarm_timer"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appNotification: return "App 弹窗通知"
        case .appleCalendar: return "苹果日历通知"
        case .alarmTimer: return "闹钟/计时器提醒"
        }
    }
}

/// 提醒音效选项（支持 6 首 10 秒自定义长铃声 + 静音连续震动 3 次）
public enum SoundOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case defaultChime = "default_chime"
    case crispMarimba = "crisp_marimba"
    case morningBird = "morning_bird"
    case gentleBell = "gentle_bell"
    case crystalBox = "crystal_box"
    case urgentAlarm = "urgent_alarm"
    case muted = "muted"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .defaultChime: return "清脆风铃（10秒）"
        case .crispMarimba: return "轻快木琴（10秒）"
        case .morningBird: return "晨间竖琴（10秒）"
        case .gentleBell: return "温柔钢琴（10秒）"
        case .crystalBox: return "水晶八音盒（10秒）"
        case .urgentAlarm: return "紧急清亮闹铃（10秒）"
        case .muted: return "静音（震动3次）"
        }
    }

    /// App Bundle 内置 10 秒 WAV 铃声文件名
    public var bundleSoundFileName: String? {
        switch self {
        case .defaultChime: return "chime_10s.wav"
        case .crispMarimba: return "marimba_10s.wav"
        case .morningBird: return "morning_10s.wav"
        case .gentleBell: return "piano_10s.wav"
        case .crystalBox: return "crystal_10s.wav"
        case .urgentAlarm: return "urgent_alarm_10s.wav"
        case .muted: return nil
        }
    }

    /// 系统兜底音效 ID
    public var systemSoundID: UInt32? {
        switch self {
        case .defaultChime: return 1007
        case .gentleBell: return 1013
        case .crispMarimba: return 1020
        case .morningBird: return 1025
        case .crystalBox: return 1016
        case .urgentAlarm: return 1005
        case .muted: return nil
        }
    }
}

/// 重复日程规则（需求1）
public enum RecurrenceRule: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "none"
    case daily = "daily"
    case everyNDays = "every_n_days"
    case weekdays = "weekdays"
    case weekends = "weekends"
    case weekly = "weekly"
    case monthly = "monthly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "不重复"
        case .daily: return "每天"
        case .everyNDays: return "每隔几天"
        case .weekdays: return "每个工作日"
        case .weekends: return "每个周末"
        case .weekly: return "每周"
        case .monthly: return "每月"
        }
    }
}

/// 日程类型：瞬间提醒 vs 计时任务
public enum ScheduleKind: String, Codable, CaseIterable, Identifiable, Sendable {
    /// 瞬间行为（如拿外卖、喝水、吃药、打卡）：提醒后点“即刻执行”直接标完成，不二次打扰
    case instant = "instant"
    /// 计时任务（如开会、健身、写方案、学习）：记录实际开始与完成时间，统计耗时与效率
    case timedTask = "timed_task"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .instant: return "⚡ 瞬间提醒"
        case .timedTask: return "⏱️ 计时任务"
        }
    }
}

/// 日程分类（6 类高区分度专属色：工作/学习/运动/生活/瞬间/重要，同步到苹果日历自动分色）
public enum ScheduleCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case work = "work"
    case study = "study"
    case sport = "sport"
    case life = "life"
    case instant = "instant"
    case priority = "priority"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .work: return "💼 工作"
        case .study: return "📚 学习"
        case .sport: return "🏃‍♀️ 运动"
        case .life: return "🌿 生活"
        case .instant: return "⚡ 瞬间提醒"
        case .priority: return "🌟 重要优先"
        }
    }

    public var calendarTitle: String {
        switch self {
        case .work: return "Raina · 工作"
        case .study: return "Raina · 学习"
        case .sport: return "Raina · 运动"
        case .life: return "Raina · 生活"
        case .instant: return "Raina · 瞬间提醒"
        case .priority: return "Raina · 重要优先"
        }
    }

    /// 6 类高区分度 RGB（蓝 / 紫 / 橙 / 绿 / 青 / 红）
    public var rgbTuple: (r: Double, g: Double, b: Double) {
        switch self {
        case .work:     return (0.180, 0.427, 0.643) // 靛海深蓝 #2E6DA4
        case .study:    return (0.482, 0.369, 0.655) // 薰衣草紫 #7B5EA7
        case .sport:    return (0.878, 0.478, 0.184) // 活力琥珀橙 #E07A2F
        case .life:     return (0.180, 0.620, 0.459) // 清新薄荷绿 #2E9E75
        case .instant:  return (0.122, 0.639, 0.694) // 湖水青蓝 #1FA3B1
        case .priority: return (0.839, 0.271, 0.314) // 珊瑚绯红 #D64550
        }
    }
}

/// 日程实体（全离线本地保存）
public struct ScheduleItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var kind: ScheduleKind
    public var category: ScheduleCategory
    public var recurrence: RecurrenceRule
    /// 当 recurrence == .everyNDays 时使用（例如 2 表示每 2 天，3 表示每 3 天）
    public var recurrenceIntervalDays: Int?
    public var notes: String
    public var isCompleted: Bool

    /// 实际开始与实际完成时间（用于计时任务统计真实时长与效率）
    public var actualStartTime: Date?
    public var actualEndTime: Date?

    /// 单条日程覆盖设置（nil 表示使用全局默认设置）
    public var reminderModeOverride: ReminderMode?
    public var leadMinutesOverride: Int?
    public var soundOverride: SoundOption?

    /// 如果同步到苹果日历，记录对应的 EKEventIdentifier 以便更新/删除
    public var appleCalendarEventId: String?

    /// 用户是否明确确认允许与其它日程并行重叠
    public var allowOverlapConfirmed: Bool
    /// 在初次计划上延迟的次数
    public var delayCount: Int
    /// 初次计划开始时间（用于对比延迟历史）
    public var initialPlannedStartDate: Date?
    /// 是否为跨过 0 点从昨日逾期平移到今日 00:00 的待处理事项
    public var isRolledOverPending: Bool

    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        startDate: Date,
        endDate: Date? = nil,
        kind: ScheduleKind = .timedTask,
        category: ScheduleCategory? = nil,
        recurrence: RecurrenceRule = .none,
        recurrenceIntervalDays: Int? = nil,
        notes: String = "",
        isCompleted: Bool = false,
        actualStartTime: Date? = nil,
        actualEndTime: Date? = nil,
        reminderModeOverride: ReminderMode? = nil,
        leadMinutesOverride: Int? = nil,
        soundOverride: SoundOption? = nil,
        appleCalendarEventId: String? = nil,
        allowOverlapConfirmed: Bool = false,
        delayCount: Int = 0,
        initialPlannedStartDate: Date? = nil,
        isRolledOverPending: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate ?? startDate.addingTimeInterval(kind == .instant ? 300 : 1800)
        self.kind = kind
        self.category = category ?? (kind == .instant ? .instant : .life)
        self.recurrence = recurrence
        self.recurrenceIntervalDays = recurrenceIntervalDays
        self.notes = notes
        self.isCompleted = isCompleted
        self.actualStartTime = actualStartTime
        self.actualEndTime = actualEndTime
        self.reminderModeOverride = reminderModeOverride
        self.leadMinutesOverride = leadMinutesOverride
        self.soundOverride = soundOverride
        self.appleCalendarEventId = appleCalendarEventId
        self.allowOverlapConfirmed = allowOverlapConfirmed
        self.delayCount = delayCount
        self.initialPlannedStartDate = initialPlannedStartDate ?? startDate
        self.isRolledOverPending = isRolledOverPending
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 实际耗时（分钟），仅对已开始并完成的计时任务有效
    public var actualDurationMinutes: Int? {
        guard let start = actualStartTime, let end = actualEndTime else { return nil }
        return max(1, Int(end.timeIntervalSince(start) / 60))
    }

    /// 计划耗时（分钟）
    public var plannedDurationMinutes: Int {
        max(1, Int(endDate.timeIntervalSince(startDate) / 60))
    }

    /// 清晰的重复周期标注（如“每周三”、“每2天”、“工作日”、“每月15日”）
    public var recurrenceBadgeText: String? {
        let cal = Calendar.current
        switch recurrence {
        case .none:
            return nil
        case .daily:
            return "每天"
        case .everyNDays:
            return "每\(max(2, recurrenceIntervalDays ?? 2))天"
        case .weekdays:
            return "每个工作日"
        case .weekends:
            return "每个周末"
        case .weekly:
            let names = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            let wd = cal.component(.weekday, from: startDate)
            let dayName = (1...7).contains(wd) ? names[wd] : "每周"
            return "每\(dayName)"
        case .monthly:
            let day = cal.component(.day, from: startDate)
            return "每月\(day)日"
        }
    }

    /// 结束时间超时分钟数（进行中已超过计划结束，或完成后实际结束晚于计划结束）
    public func overtimeMinutes(at now: Date = Date()) -> Int? {
        guard kind == .timedTask else { return nil }
        if isCompleted, let actualEnd = actualEndTime {
            let diff = Int(actualEnd.timeIntervalSince(endDate) / 60)
            return diff > 0 ? diff : nil
        }
        if !isCompleted, actualStartTime != nil, now > endDate {
            let diff = Int(now.timeIntervalSince(endDate) / 60)
            return diff > 0 ? diff : nil
        }
        return nil
    }

    /// 逾期未开始分钟数（已过计划开始时间，但尚未开始且未完成）
    public func overdueMinutes(at now: Date = Date()) -> Int? {
        guard !isCompleted, actualStartTime == nil, now > startDate else { return nil }
        let diff = Int(now.timeIntervalSince(startDate) / 60)
        return diff >= 1 ? diff : nil
    }

    enum CodingKeys: String, CodingKey {
        case id, title, startDate, endDate, kind, category, recurrence, recurrenceIntervalDays, notes, isCompleted
        case actualStartTime, actualEndTime
        case reminderModeOverride, leadMinutesOverride, soundOverride
        case appleCalendarEventId, allowOverlapConfirmed, delayCount, initialPlannedStartDate, isRolledOverPending, createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        startDate = try c.decode(Date.self, forKey: .startDate)
        endDate = try c.decode(Date.self, forKey: .endDate)
        let decodedKind = try c.decodeIfPresent(ScheduleKind.self, forKey: .kind) ?? .timedTask
        kind = decodedKind
        category = try c.decodeIfPresent(ScheduleCategory.self, forKey: .category) ?? (decodedKind == .instant ? .instant : .life)
        recurrence = try c.decodeIfPresent(RecurrenceRule.self, forKey: .recurrence) ?? .none
        recurrenceIntervalDays = try c.decodeIfPresent(Int.self, forKey: .recurrenceIntervalDays)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        actualStartTime = try c.decodeIfPresent(Date.self, forKey: .actualStartTime)
        actualEndTime = try c.decodeIfPresent(Date.self, forKey: .actualEndTime)
        reminderModeOverride = try c.decodeIfPresent(ReminderMode.self, forKey: .reminderModeOverride)
        leadMinutesOverride = try c.decodeIfPresent(Int.self, forKey: .leadMinutesOverride)
        soundOverride = try c.decodeIfPresent(SoundOption.self, forKey: .soundOverride)
        appleCalendarEventId = try c.decodeIfPresent(String.self, forKey: .appleCalendarEventId)
        allowOverlapConfirmed = try c.decodeIfPresent(Bool.self, forKey: .allowOverlapConfirmed) ?? false
        delayCount = try c.decodeIfPresent(Int.self, forKey: .delayCount) ?? 0
        initialPlannedStartDate = try c.decodeIfPresent(Date.self, forKey: .initialPlannedStartDate) ?? startDate
        isRolledOverPending = try c.decodeIfPresent(Bool.self, forKey: .isRolledOverPending) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// 日程冲突描述
public struct ScheduleConflict: Identifiable, Equatable, Sendable {
    public var id: UUID { existingItem.id }
    public let existingItem: ScheduleItem
    public let overlapStart: Date
    public let overlapEnd: Date

    public var overlapMinutes: Int {
        max(1, Int(overlapEnd.timeIntervalSince(overlapStart) / 60))
    }
}
