import Foundation

/// 全局应用设置（默认 0 分钟准点提醒、重要事项默认提前 3 分钟，全部可修改）
public struct AppSettings: Codable, Equatable, Sendable {
    // MARK: - 提醒方式与音效
    public var defaultReminderMode: ReminderMode = .appleCalendar
    public var soundEnabled: Bool = true
    public var selectedSound: SoundOption = .defaultChime
    /// 手机处于静音状态时自动改为震动提醒
    public var autoVibrateWhenSilent: Bool = true
    /// 静音模式连续震动次数（默认震动 3 次，可自由设置 1~10 次）
    public var silentVibrationCount: Int = 3

    // MARK: - 默认提前提醒时长（分钟）
    /// 普通事项工作日默认提前分钟（默认 0 = 准点开始提醒）
    public var weekdayLeadMinutes: Int = 0
    /// 普通事项周末默认提前分钟（默认 0 = 准点开始提醒）
    public var weekendLeadMinutes: Int = 0
    /// 重要优先事项默认提前分钟（默认 3 分钟，可修改）
    public var priorityLeadMinutes: Int = 3

    // MARK: - 主动消息开关
    public var enableScheduleDueReminder: Bool = true
    public var enableScheduleEndCheck: Bool = true
    public var enableWakeupMealAsk: Bool = true
    public var enableNoonBreakfastAsk: Bool = true
    public var enableEatingWindowDeadlineReminder: Bool = true
    public var enableWorkOffAndShowerReminder: Bool = true
    public var enableDailyReport23PM: Bool = true
    public var enableExtraProactiveMessages: Bool = false

    // MARK: - 健康与热量参数
    public var dailyCalorieMin: Int = 1300
    public var dailyCalorieMax: Int = 1400
    public var dailyCalorieExpenditureTarget: Int = 1400
    public var defaultDurationMinutes: Int = 30
    public var eatingWindowHours: Double = 8.0
    public var workOffAskStartHour: Int = 21
    public var defaultWorkOffHour: Int = 21
    public var defaultWorkOffMinute: Int = 0
    public var showerDelayMinutesAfterWorkOff: Int = 40
    public var morningGreetingHour: Int = 8
    public var morningGreetingMinute: Int = 30
    public var dailyReportHour: Int = 23
    public var dailyReportMinute: Int = 0

    // MARK: - 离线与隐私 & 皮肤
    public var preferOnDeviceSpeechRecognition: Bool = true
    /// 手动选择的皮肤索引（0~15；nil 表示每天自动轮换 16 天不重复）
    public var manualThemeIndex: Int? = nil

    public init() {}

    /// 根据日期与分类返回默认提前提醒时长（重要优先默认提前 3 分钟，其余默认 0 分钟准点提醒）
    public func defaultLeadMinutes(for date: Date, category: ScheduleCategory = .life, calendar: Calendar = .current) -> Int {
        if category == .priority {
            return max(0, priorityLeadMinutes)
        }
        let weekday = calendar.component(.weekday, from: date)
        let isWeekend = (weekday == 1 || weekday == 7)
        return max(0, isWeekend ? weekendLeadMinutes : weekdayLeadMinutes)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultReminderMode = try c.decodeIfPresent(ReminderMode.self, forKey: .defaultReminderMode) ?? .appleCalendar
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        selectedSound = try c.decodeIfPresent(SoundOption.self, forKey: .selectedSound) ?? .defaultChime
        autoVibrateWhenSilent = try c.decodeIfPresent(Bool.self, forKey: .autoVibrateWhenSilent) ?? true
        silentVibrationCount = try c.decodeIfPresent(Int.self, forKey: .silentVibrationCount) ?? 3

        let decodedPriorityLead = try c.decodeIfPresent(Int.self, forKey: .priorityLeadMinutes)
        priorityLeadMinutes = decodedPriorityLead ?? 3
        let rawWeekday = try c.decodeIfPresent(Int.self, forKey: .weekdayLeadMinutes) ?? 0
        let rawWeekend = try c.decodeIfPresent(Int.self, forKey: .weekendLeadMinutes) ?? 0
        // 从 v3.x 升级到 v4.0 时，若尚未设置过 priorityLeadMinutes，平滑将旧默认(15/30)迁移为新的极简默认(0/0)
        if decodedPriorityLead == nil && rawWeekday == 15 && rawWeekend == 30 {
            weekdayLeadMinutes = 0
            weekendLeadMinutes = 0
        } else {
            weekdayLeadMinutes = rawWeekday
            weekendLeadMinutes = rawWeekend
        }

        enableScheduleDueReminder = try c.decodeIfPresent(Bool.self, forKey: .enableScheduleDueReminder) ?? true
        enableScheduleEndCheck = try c.decodeIfPresent(Bool.self, forKey: .enableScheduleEndCheck) ?? true
        enableWakeupMealAsk = try c.decodeIfPresent(Bool.self, forKey: .enableWakeupMealAsk) ?? true
        enableNoonBreakfastAsk = try c.decodeIfPresent(Bool.self, forKey: .enableNoonBreakfastAsk) ?? true
        enableEatingWindowDeadlineReminder = try c.decodeIfPresent(Bool.self, forKey: .enableEatingWindowDeadlineReminder) ?? true
        enableWorkOffAndShowerReminder = try c.decodeIfPresent(Bool.self, forKey: .enableWorkOffAndShowerReminder) ?? true
        enableDailyReport23PM = try c.decodeIfPresent(Bool.self, forKey: .enableDailyReport23PM) ?? true
        enableExtraProactiveMessages = try c.decodeIfPresent(Bool.self, forKey: .enableExtraProactiveMessages) ?? false

        dailyCalorieMin = try c.decodeIfPresent(Int.self, forKey: .dailyCalorieMin) ?? 1300
        dailyCalorieMax = try c.decodeIfPresent(Int.self, forKey: .dailyCalorieMax) ?? 1400
        dailyCalorieExpenditureTarget = try c.decodeIfPresent(Int.self, forKey: .dailyCalorieExpenditureTarget) ?? 1400
        defaultDurationMinutes = try c.decodeIfPresent(Int.self, forKey: .defaultDurationMinutes) ?? 30
        eatingWindowHours = try c.decodeIfPresent(Double.self, forKey: .eatingWindowHours) ?? 8.0
        workOffAskStartHour = try c.decodeIfPresent(Int.self, forKey: .workOffAskStartHour) ?? 21
        defaultWorkOffHour = try c.decodeIfPresent(Int.self, forKey: .defaultWorkOffHour) ?? 21
        defaultWorkOffMinute = try c.decodeIfPresent(Int.self, forKey: .defaultWorkOffMinute) ?? 0
        showerDelayMinutesAfterWorkOff = try c.decodeIfPresent(Int.self, forKey: .showerDelayMinutesAfterWorkOff) ?? 40
        morningGreetingHour = try c.decodeIfPresent(Int.self, forKey: .morningGreetingHour) ?? 8
        morningGreetingMinute = try c.decodeIfPresent(Int.self, forKey: .morningGreetingMinute) ?? 30
        dailyReportHour = try c.decodeIfPresent(Int.self, forKey: .dailyReportHour) ?? 23
        dailyReportMinute = try c.decodeIfPresent(Int.self, forKey: .dailyReportMinute) ?? 0
        preferOnDeviceSpeechRecognition = try c.decodeIfPresent(Bool.self, forKey: .preferOnDeviceSpeechRecognition) ?? true
        manualThemeIndex = try c.decodeIfPresent(Int.self, forKey: .manualThemeIndex)
    }
}
