import Foundation
import EventKit
import UserNotifications
import UIKit

/// 统一提醒调度器（需求2、3、5、6：App弹窗通知 / 苹果日历 / 闹钟计时器 + 主动消息）
public final class ReminderOrchestrator {
    private let eventStore = EKEventStore()
    private let notificationCenter = UNUserNotificationCenter.current()

    public init() {}

    // MARK: - 权限请求

    public func requestNotificationPermission() async -> Bool {
        do {
            return try await notificationCenter.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    public func requestCalendarPermission() async -> Bool {
        do {
            return try await eventStore.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    // MARK: - 日程提醒调度（三种方式 + 工作日/周末/单条覆盖）

    public func scheduleReminder(for item: ScheduleItem, settings: AppSettings) async -> String? {
        guard settings.enableScheduleDueReminder, !item.isCompleted else { return item.appleCalendarEventId }

        let mode = item.reminderModeOverride ?? settings.defaultReminderMode
        let leadMinutes = item.leadMinutesOverride ?? settings.defaultLeadMinutes(for: item.startDate)
        let sound = item.soundOverride ?? settings.selectedSound
        let triggerDate = item.startDate.addingTimeInterval(-TimeInterval(leadMinutes * 60))

        switch mode {
        case .appNotification:
            await scheduleLocalNotification(
                identifier: "schedule-\(item.id.uuidString)",
                title: "即将开始：\(item.title)",
                body: leadMinutes > 0 ? "还有 \(leadMinutes) 分钟开始，请提前准备。" : "现在开始！",
                triggerDate: max(Date().addingTimeInterval(3), triggerDate),
                settings: settings,
                soundOverride: sound,
                timeSensitive: false
            )
            return item.appleCalendarEventId

        case .appleCalendar:
            return await upsertAppleCalendarEvent(item: item, leadMinutes: leadMinutes)

        case .alarmTimer:
            // 闹钟/计时器模式：使用 TimeSensitive 高优通知 + 若处于近期则提示快捷指令联动系统闹钟
            await scheduleLocalNotification(
                identifier: "alarm-\(item.id.uuidString)",
                title: "⏰ 闹钟提醒：\(item.title)",
                body: leadMinutes > 0 ? "距离开始还有 \(leadMinutes) 分钟" : "时间到了！",
                triggerDate: max(Date().addingTimeInterval(3), triggerDate),
                settings: settings,
                soundOverride: sound,
                timeSensitive: true
            )
            return item.appleCalendarEventId
        }
    }

    public func cancelScheduleReminder(for item: ScheduleItem) {
        let ids = ["schedule-\(item.id.uuidString)", "alarm-\(item.id.uuidString)"]
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)

        if let eventId = item.appleCalendarEventId,
           let event = eventStore.event(withIdentifier: eventId) {
            try? eventStore.remove(event, span: .thisEvent, commit: true)
        }
    }

    /// 通过 Apple Shortcuts 快捷指令联动系统原生闹钟（可选辅助）
    @MainActor
    public func triggerSystemAlarmShortcut(title: String, date: Date) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let timeStr = formatter.string(from: date)
        let payload = "\(timeStr)|\(title)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "shortcuts://run-shortcut?name=RainaSetAlarm&input=text&text=\(payload)") {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - 主动消息调度（需求3、5、6）

    /// 安排每日固定主动消息（中午12点早餐询问、每日23点情绪价值日报+睡觉提醒）
    public func scheduleDailyProactiveMessages(settings: AppSettings, reportText: String) async {
        // 1. 中午 12:00 询问早餐时间与食物
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-noon-breakfast"])
        if settings.enableNoonBreakfastAsk {
            await scheduleDailyRepeatingNotification(
                identifier: "proactive-noon-breakfast",
                title: "午安呀 ☀️",
                body: "中午 12 点啦！早上几点吃的早餐、吃了些什么呢？告诉我，我帮你记下热量和 8 小时进食窗~",
                hour: 12,
                minute: 0,
                settings: settings
            )
        }

        // 2. 每日 23:00 总结日报 + 上床睡觉提醒（附带情绪价值）
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-23pm-report"])
        if settings.enableDailyReport23PM {
            await scheduleDailyRepeatingNotification(
                identifier: "proactive-23pm-report",
                title: "🌙 今日 23 点总结与晚安提醒",
                body: reportText,
                hour: settings.dailyReportHour,
                minute: settings.dailyReportMinute,
                settings: settings
            )
        }
    }

    /// 起床后 30 分钟内询问今日计划用餐时间（需求5）
    public func scheduleWakeupMealAsk(wakeTime: Date, settings: AppSettings) async {
        guard settings.enableWakeupMealAsk else { return }
        let askDate = wakeTime.addingTimeInterval(20 * 60) // 起床后 20 分钟（在 30 分钟窗口内）
        guard askDate > Date() else { return }
        await scheduleLocalNotification(
            identifier: "proactive-wakeup-meal",
            title: "早安，新的一天开始啦 🌤️",
            body: "检测到你刚起床不久，今天计划几点开始吃第一顿饭呢？告诉我，我帮你计算 8 小时进食窗。",
            triggerDate: askDate,
            settings: settings,
            soundOverride: nil,
            timeSensitive: false
        )
    }

    /// 安排 8 小时进食时间窗截止提醒（需求5）
    public func scheduleEatingWindowDeadlineReminder(deadline: Date, settings: AppSettings) async {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-eating-deadline", "proactive-eating-warning"])
        guard settings.enableEatingWindowDeadlineReminder, deadline > Date() else { return }

        // 提前 30 分钟温馨提示
        let warningDate = deadline.addingTimeInterval(-1800)
        if warningDate > Date() {
            await scheduleLocalNotification(
                identifier: "proactive-eating-warning",
                title: "⏳ 进食时间窗还有 30 分钟",
                body: "8 小时进食窗即将结束，还需要补充一点水分或轻食吗？",
                triggerDate: warningDate,
                settings: settings,
                soundOverride: nil,
                timeSensitive: false
            )
        }

        await scheduleLocalNotification(
            identifier: "proactive-eating-deadline",
            title: "🍽️ 今日 8 小时进食窗已截止",
            body: "辛苦啦！现在开始进入轻断食休息阶段，晚上记得多喝温水哦。",
            triggerDate: deadline,
            settings: settings,
            soundOverride: nil,
            timeSensitive: false
        )
    }

    /// 安排下班后 40 分钟洗澡提醒（需求6）
    public func scheduleShowerReminder(workOffRecord: WorkOffRecord, settings: AppSettings) async {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-shower"])
        guard settings.enableWorkOffAndShower, workOffRecord.showerReminderTime > Date() else { return }

        await scheduleLocalNotification(
            identifier: "proactive-shower",
            title: "🛁 下班 40 分钟啦，该去洗个热水澡了",
            body: "洗去一天的疲惫，换上舒服的睡衣好好放松一下吧。",
            triggerDate: workOffRecord.showerReminderTime,
            settings: settings,
            soundOverride: nil,
            timeSensitive: true
        )
    }

    // MARK: - Private Implementations

    private func upsertAppleCalendarEvent(item: ScheduleItem, leadMinutes: Int) async -> String? {
        let granted = await requestCalendarPermission()
        guard granted else { return item.appleCalendarEventId }

        let event: EKEvent
        if let existingId = item.appleCalendarEventId, let found = eventStore.event(withIdentifier: existingId) {
            event = found
        } else {
            event = EKEvent(eventStore: eventStore)
            event.calendar = eventStore.defaultCalendarForNewEvents
        }

        event.title = item.title
        event.startDate = item.startDate
        event.endDate = item.endDate
        event.notes = item.notes
        event.alarms = [EKAlarm(relativeOffset: -TimeInterval(leadMinutes * 60))]

        if let ekRecurrence = mapRecurrenceRule(item.recurrence) {
            event.recurrenceRules = [ekRecurrence]
        } else {
            event.recurrenceRules = nil
        }

        do {
            try eventStore.save(event, span: .thisEvent, commit: true)
            return event.eventIdentifier
        } catch {
            return item.appleCalendarEventId
        }
    }

    private func mapRecurrenceRule(_ rule: RecurrenceRule) -> EKRecurrenceRule? {
        switch rule {
        case .none:
            return nil
        case .daily:
            return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekdays:
            let days: [EKRecurrenceDayOfWeek] = [.init(.monday), .init(.tuesday), .init(.wednesday), .init(.thursday), .init(.friday)]
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days, daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekends:
            let days: [EKRecurrenceDayOfWeek] = [.init(.saturday), .init(.sunday)]
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days, daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekly:
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
        case .monthly:
            return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
        }
    }

    private func scheduleLocalNotification(
        identifier: String,
        title: String,
        body: String,
        triggerDate: Date,
        settings: AppSettings,
        soundOverride: SoundOption?,
        timeSensitive: Bool
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }

        let isMuted = SoundAndHapticManager.shared.isDeviceOutputMutedOrSilent(settings: settings, overrideSound: soundOverride)
        content.sound = isMuted ? nil : .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: triggerDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await notificationCenter.add(request)
    }

    private func scheduleDailyRepeatingNotification(
        identifier: String,
        title: String,
        body: String,
        hour: Int,
        minute: Int,
        settings: AppSettings
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let isMuted = SoundAndHapticManager.shared.isDeviceOutputMutedOrSilent(settings: settings)
        content.sound = isMuted ? nil : .default

        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await notificationCenter.add(request)
    }
}
