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

/// 提醒音效选项（需求2）
public enum SoundOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case defaultChime = "default_chime"
    case gentleBell = "gentle_bell"
    case crispMarimba = "crisp_marimba"
    case morningBird = "morning_bird"
    case muted = "muted"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .defaultChime: return "默认清脆提示"
        case .gentleBell: return "柔和风铃"
        case .crispMarimba: return "轻快木琴"
        case .morningBird: return "晨间鸟鸣"
        case .muted: return "静音（仅震动）"
        }
    }

    /// 对应系统或 Bundle 音效文件名，nil 表示使用系统默认，muted 表示无声
    public var systemSoundID: UInt32? {
        switch self {
        case .defaultChime: return 1007
        case .gentleBell: return 1013
        case .crispMarimba: return 1020
        case .morningBird: return 1025
        case .muted: return nil
        }
    }
}

/// 重复日程规则（需求1）
public enum RecurrenceRule: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "none"
    case daily = "daily"
    case weekdays = "weekdays"
    case weekends = "weekends"
    case weekly = "weekly"
    case monthly = "monthly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "不重复"
        case .daily: return "每天"
        case .weekdays: return "每个工作日"
        case .weekends: return "每个周末"
        case .weekly: return "每周"
        case .monthly: return "每月"
        }
    }
}

/// 日程实体（全离线本地保存）
public struct ScheduleItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var recurrence: RecurrenceRule
    public var notes: String
    public var isCompleted: Bool

    /// 单条日程覆盖设置（nil 表示使用全局默认设置）
    public var reminderModeOverride: ReminderMode?
    public var leadMinutesOverride: Int?
    public var soundOverride: SoundOption?

    /// 如果同步到苹果日历，记录对应的 EKEventIdentifier 以便更新/删除
    public var appleCalendarEventId: String?

    /// 用户是否明确确认允许与其它日程并行重叠
    public var allowOverlapConfirmed: Bool

    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        startDate: Date,
        endDate: Date? = nil,
        recurrence: RecurrenceRule = .none,
        notes: String = "",
        isCompleted: Bool = false,
        reminderModeOverride: ReminderMode? = nil,
        leadMinutesOverride: Int? = nil,
        soundOverride: SoundOption? = nil,
        appleCalendarEventId: String? = nil,
        allowOverlapConfirmed: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate ?? startDate.addingTimeInterval(3600)
        self.recurrence = recurrence
        self.notes = notes
        self.isCompleted = isCompleted
        self.reminderModeOverride = reminderModeOverride
        self.leadMinutesOverride = leadMinutesOverride
        self.soundOverride = soundOverride
        self.appleCalendarEventId = appleCalendarEventId
        self.allowOverlapConfirmed = allowOverlapConfirmed
        self.createdAt = createdAt
        self.updatedAt = updatedAt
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
