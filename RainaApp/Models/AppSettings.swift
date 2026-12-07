import Foundation

/// 全局应用设置（需求2、3、5、6、8：全部支持语音修改）
public struct AppSettings: Codable, Equatable, Sendable {
    // MARK: - 提醒方式与音效（需求2）
    public var defaultReminderMode: ReminderMode = .appleCalendar
    public var soundEnabled: Bool = true
    public var selectedSound: SoundOption = .defaultChime
    /// 手机处于静音状态时自动改为震动提醒
    public var autoVibrateWhenSilent: Bool = true
    /// 静音模式连续震动次数（默认连震 4 次，可自由设置 1~10 次）
    public var silentVibrationCount: Int = 4

    // MARK: - 工作日 / 周末默认提前提醒时长（分钟）
    public var weekdayLeadMinutes: Int = 15
    public var weekendLeadMinutes: Int = 30

    // MARK: - 主动消息开关（需求3）
    /// 日程到期提醒
    public var enableScheduleDueReminder: Bool = true
    /// 日程到结束时间时主动弹窗确认是否完成（可推迟或取消计划）
    public var enableScheduleEndCheck: Bool = true
    /// 起床后 30 分钟内询问今日计划用餐时间
    public var enableWakeupMealAsk: Bool = true
    /// 中午 12 点询问早餐时间与食物
    public var enableNoonBreakfastAsk: Bool = true
    /// 8 小时进食时间窗截止提醒
    public var enableEatingWindowDeadlineReminder: Bool = true
    /// 下班时间确认与下班后 40 分钟洗澡提醒
    public var enableWorkOffAndShowerReminder: Bool = true
    /// 每日 23:00 情绪价值日报 + 睡觉提醒
    public var enableDailyReport23PM: Bool = true
    /// 其余多余/鼓励性主动推送（可按需关闭）
    public var enableExtraProactiveMessages: Bool = false

    // MARK: - 健康与热量参数（需求5、6）
    /// 每日目标摄入热量区间下限/上限（默认 1300-1400 大卡）
    public var dailyCalorieMin: Int = 1300
    public var dailyCalorieMax: Int = 1400
    /// 兼容保留：每日参考消耗目标
    public var dailyCalorieExpenditureTarget: Int = 1400
    /// 默认日程时长（分钟，默认 30 分钟）
    public var defaultDurationMinutes: Int = 30
    /// 轻断食进食时间窗（小时，默认 8 小时）
    public var eatingWindowHours: Double = 8.0
    /// 工作日开始主动询问下班的小时（默认 21 点，每小时问一次）
    public var workOffAskStartHour: Int = 21
    /// 默认下班时间（小时、分钟）
    public var defaultWorkOffHour: Int = 21
    public var defaultWorkOffMinute: Int = 0
    /// 下班后多久提醒洗澡（分钟，默认 40 分钟）
    public var showerDelayMinutesAfterWorkOff: Int = 40
    /// 每日晨间问候与进食起点弹窗时间（默认 08:30）
    public var morningGreetingHour: Int = 8
    public var morningGreetingMinute: Int = 30
    /// 每日日报与晚安提醒时间（默认 23:00）
    public var dailyReportHour: Int = 23
    public var dailyReportMinute: Int = 0

    // MARK: - 离线与隐私（需求7）
    /// 强制优先使用设备端离线语音识别
    public var preferOnDeviceSpeechRecognition: Bool = true

    public init() {}

    /// 根据日期自动判断工作日/周末默认提前提醒时长
    public func defaultLeadMinutes(for date: Date, calendar: Calendar = .current) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        // 1 = 周日, 7 = 周六
        let isWeekend = (weekday == 1 || weekday == 7)
        return isWeekend ? weekendLeadMinutes : weekdayLeadMinutes
    }
}
