import Foundation
import EventKit
import UserNotifications
import UIKit

/// 统一提醒调度器（需求2、3、5、6：App弹窗通知 / 苹果日历 / 闹钟计时器 + 主动消息）
public final class ReminderOrchestrator: NSObject, UNUserNotificationCenterDelegate {
    private let eventStore = EKEventStore()
    private let notificationCenter = UNUserNotificationCenter.current()

    /// 点击系统通知后的回调（identifier, actionIdentifier, userInputText）
    public var onNotificationAction: ((String, String, String?) -> Void)?
    /// 兼容旧回调
    public var onNotificationTapped: ((String) -> Void)?

    public override init() {
        super.init()
        notificationCenter.delegate = self
    }

    // 前台时也强制弹出通知横幅与声音，不被系统吞掉（周末自动静默拦截任何残留的下班询问通知）
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let id = notification.request.identifier
        let wd = Calendar.current.component(.weekday, from: Date())
        let isWeekend = (wd == 1 || wd == 7)
        if isWeekend && id.contains("workoff") {
            completionHandler([])
            return
        }
        completionHandler([.banner, .sound, .list, .badge])
    }

    // 处理通知上的「推迟 15 分钟」快捷按钮
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = response.notification.request.identifier
        let actionId = response.actionIdentifier
        let inputText = (response as? UNTextInputNotificationResponse)?.userText.trimmingCharacters(in: .whitespacesAndNewlines)

        if actionId == "ACTION_SNOOZE_CUSTOM" && !id.hasPrefix("schedule-") && !id.hasPrefix("alarm-") {
            let mins = max(1, Int(inputText ?? "") ?? 15)
            let old = response.notification.request.content
            let content = UNMutableNotificationContent()
            content.title = old.title
            content.body = "（已推迟 \(mins) 分钟）\(old.body)"
            content.sound = .default
            content.categoryIdentifier = old.categoryIdentifier
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(mins * 60), repeats: false)
            let req = UNNotificationRequest(identifier: "snooze-\(UUID().uuidString)", content: content, trigger: trigger)
            center.add(req)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onNotificationAction?(id, actionId, inputText)
                self?.onNotificationTapped?(id)
            }
        }
        completionHandler()
    }

    /// 5 秒后发送测试通知，用于立即验证手机提醒是否正常响铃弹窗
    public func sendTestNotificationIn5Seconds(settings: AppSettings) async {
        _ = await requestNotificationPermission()
        let content = UNMutableNotificationContent()
        content.title = "🔔 Raina 提醒测试成功！"
        content.body = "太好了，你的 iPhone 本地弹窗和声音提醒已经 100% 正常工作啦~"
        content.categoryIdentifier = "RAINA_REMINDER"
        content.interruptionLevel = .timeSensitive
        content.sound = resolvedNotificationSound(settings: settings, overrideSound: nil)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let req = UNNotificationRequest(identifier: "raina-test-5s", content: content, trigger: trigger)
        try? await notificationCenter.add(req)
    }

    // MARK: - 权限请求

    public func requestNotificationPermission() async -> Bool {
        registerNotificationCategories()
        do {
            return try await notificationCenter.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    private func registerNotificationCategories() {
        let executeAction = UNNotificationAction(identifier: "ACTION_EXECUTE", title: "✅ 即刻执行", options: [])
        let customSnoozeAction = UNTextInputNotificationAction(
            identifier: "ACTION_SNOOZE_CUSTOM",
            title: "⏰ 自定义推迟(输入分钟)",
            options: [],
            textInputButtonTitle: "确认推迟",
            textInputPlaceholder: "输入分钟数，如 10 或 25"
        )
        let reminderCategory = UNNotificationCategory(
            identifier: "RAINA_REMINDER",
            actions: [executeAction, customSnoozeAction],
            intentIdentifiers: [],
            options: []
        )

        let instantDoneAction = UNNotificationAction(identifier: "ACTION_INSTANT_DONE", title: "✅ 即刻完成", options: [])
        let instantCategory = UNNotificationCategory(
            identifier: "RAINA_INSTANT",
            actions: [instantDoneAction, customSnoozeAction],
            intentIdentifiers: [],
            options: []
        )

        let ackOnTimeAction = UNNotificationAction(identifier: "ACTION_ACK_ON_TIME", title: "👌 知道了，按时开始", options: [])
        let timedStartAction = UNNotificationAction(identifier: "ACTION_TIMED_START", title: "▶️ 现在开始", options: [])
        let timedStartCategory = UNNotificationCategory(
            identifier: "RAINA_TIMED_START",
            actions: [ackOnTimeAction, timedStartAction, customSnoozeAction],
            intentIdentifiers: [],
            options: []
        )
        // 已逾期/已延迟/准点开始任务：去掉“按时开始”，只保留“现在开始”与“自定义推迟”
        let timedOverdueCategory = UNNotificationCategory(
            identifier: "RAINA_TIMED_OVERDUE",
            actions: [timedStartAction, customSnoozeAction],
            intentIdentifiers: [],
            options: []
        )

        let completeAction = UNNotificationAction(identifier: "ACTION_COMPLETE", title: "✅ 已完成", options: [])
        let postponeEndCustomAction = UNTextInputNotificationAction(
            identifier: "ACTION_POSTPONE_END_CUSTOM",
            title: "⏰ 没完成，自定义推迟",
            options: [],
            textInputButtonTitle: "推迟完成",
            textInputPlaceholder: "输入推迟分钟数，如 20"
        )
        let cancelPlanAction = UNNotificationAction(identifier: "ACTION_CANCEL_PLAN", title: "🗑️ 取消计划", options: [.destructive])
        let endCheckCategory = UNNotificationCategory(
            identifier: "RAINA_END_CHECK",
            actions: [completeAction, postponeEndCustomAction, cancelPlanAction],
            intentIdentifiers: [],
            options: []
        )

        notificationCenter.setNotificationCategories([reminderCategory, instantCategory, timedStartCategory, timedOverdueCategory, endCheckCategory])
    }

    /// 检查是否拥有苹果日历完全访问权限
    public var hasCalendarFullAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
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
        let leadMinutes = item.leadMinutesOverride ?? settings.defaultLeadMinutes(for: item.startDate, category: item.category)
        // 无论提醒开关状态如何，只要未完成就始终优先把最新计划时间同步更新到苹果日历
        let syncedCalendarEventId: String? = item.isCompleted
            ? item.appleCalendarEventId
            : await upsertAppleCalendarEvent(item: item, leadMinutes: leadMinutes)

        guard settings.enableScheduleDueReminder, !item.isCompleted else {
            return syncedCalendarEventId
        }

        let mode = item.reminderModeOverride ?? settings.defaultReminderMode
        let sound = item.soundOverride ?? settings.selectedSound
        let triggerDate = item.startDate.addingTimeInterval(-TimeInterval(leadMinutes * 60))

        // 1. 先彻底清理该日程所有旧的待发通知与锁屏未读旧弹窗（含旧开始提醒、连环提醒、旧结束提醒），避免重复轰炸
        cancelPendingBurstNotifications(for: item.id)

        // 2. 仅对“计时任务”安排结束时间主动确认弹窗；“瞬间提醒”点即刻执行直接完成，不二次打扰
        if item.kind == .timedTask && settings.enableScheduleEndCheck && item.endDate > Date() {
            await scheduleEndCheckNotification(for: item, settings: settings, soundOverride: sound)
        }

        // 如果开始时间已经过去（比如任务进行中只修改了结束时长），不再重发过期的开始提醒
        let now = Date()
        guard item.startDate > now.addingTimeInterval(-30) else {
            return syncedCalendarEventId
        }

        let isUrgentAlarm = (item.category == .priority || mode == .alarmTimer)
        let isDelayedOrOnTime = item.delayCount > 0 || item.isRolledOverPending || leadMinutes == 0
        let notifCategory = item.kind == .instant
            ? "RAINA_INSTANT"
            : (isDelayedOrOnTime ? "RAINA_TIMED_OVERDUE" : "RAINA_TIMED_START")
        let notifTitle: String
        if isUrgentAlarm {
            notifTitle = leadMinutes > 0 ? "🚨 重要提醒：\(item.title)" : "🚨 重要日程「\(item.title)」开始啦！"
        } else if item.kind == .instant {
            notifTitle = "⚡ 提醒：\(item.title)"
        } else {
            notifTitle = leadMinutes > 0 ? "⏱️ 准备开始：\(item.title)" : "🔔 「\(item.title)」开始啦！"
        }
        let notifBody = item.kind == .instant
            ? "长按可直接「即刻完成」或输入分钟推迟。"
            : (leadMinutes > 0 ? "还有 \(leadMinutes) 分钟开始，长按可「按时开始」「开始计时」或自定义推迟。" : "日程开始啦，长按可「开始计时」或自定义推迟。")

        let baseTrigger = max(now.addingTimeInterval(2), triggerDate)

        // 如果是周期性重复任务（每天/每周/工作日/周末/每月），额外注册系统级循环重复通知，确保每周/每天都能准点自动响铃
        if item.recurrence != .none && item.recurrence != .everyNDays {
            await scheduleRecurringCalendarNotifications(
                for: item,
                triggerDate: triggerDate,
                title: notifTitle,
                body: notifBody,
                categoryIdentifier: notifCategory,
                settings: settings,
                soundOverride: sound
            )
        }

        if isUrgentAlarm {
            // 紧急事项/闹钟模式：1 分钟内密集连环 8 波强响铃/强震动提醒（每 8 秒一次，持续约 1 分钟）
            let burstOffsets: [TimeInterval] = [0, 8, 16, 24, 32, 40, 48, 56]
            for (idx, offset) in burstOffsets.enumerated() {
                let id = idx == 0 ? "schedule-\(item.id.uuidString)" : "schedule-\(item.id.uuidString)-burst-\(idx)"
                await scheduleLocalNotification(
                    identifier: id,
                    title: idx == 0 ? notifTitle : "🚨 紧急闹钟(\(idx + 1)/8)：\(item.title)",
                    body: notifBody,
                    triggerDate: baseTrigger.addingTimeInterval(offset),
                    settings: settings,
                    soundOverride: sound,
                    timeSensitive: true,
                    categoryIdentifier: notifCategory
                )
            }
        } else {
            await scheduleLocalNotification(
                identifier: "schedule-\(item.id.uuidString)",
                title: notifTitle,
                body: notifBody,
                triggerDate: baseTrigger,
                settings: settings,
                soundOverride: sound,
                timeSensitive: true,
                categoryIdentifier: notifCategory
            )
            // 如果用户设置了静音多次震动（>=2次），紧凑 2 秒间隔连续震动（0s/+2s/+4s...），震感最明显
            if settings.autoVibrateWhenSilent && settings.silentVibrationCount >= 2 {
                let extraCount = min(5, settings.silentVibrationCount - 1)
                for idx in 1...extraCount {
                    await scheduleLocalNotification(
                        identifier: "schedule-\(item.id.uuidString)-burst-\(idx)",
                        title: notifTitle,
                        body: "（持续提醒 \(idx + 1)）\(notifBody)",
                        triggerDate: baseTrigger.addingTimeInterval(TimeInterval(idx * 2)),
                        settings: settings,
                        soundOverride: sound,
                        timeSensitive: true,
                        categoryIdentifier: notifCategory
                    )
                }
            }
        }
        return syncedCalendarEventId
    }

    /// 安排日程结束时间的主动确认弹窗通知
    public func scheduleEndCheckNotification(for item: ScheduleItem, settings: AppSettings, soundOverride: SoundOption?) async {
        let content = UNMutableNotificationContent()
        content.title = "📋 「\(item.title)」到计划结束时间啦，完成了吗？"
        content.body = "点开或长按选择：已完成、推迟完成时间，或取消计划。"
        content.categoryIdentifier = "RAINA_END_CHECK"
        content.interruptionLevel = .timeSensitive
        content.sound = resolvedNotificationSound(settings: settings, overrideSound: soundOverride)

        let interval = max(2.0, item.endDate.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: "end-check-\(item.id.uuidString)", content: content, trigger: trigger)
        try? await notificationCenter.add(request)
    }

    /// 停止该日程的所有开始/连环提醒（同时清除通知中心里前面已经弹出的旧开始弹窗，保留结束确认通知与苹果日历）
    public func stopBurstRemindersOnly(for id: UUID) {
        let burstIds = (1...10).map { "schedule-\(id.uuidString)-burst-\($0)" }
        let allStartIds = ["schedule-\(id.uuidString)", "alarm-\(id.uuidString)"] + burstIds
        notificationCenter.removePendingNotificationRequests(withIdentifiers: allStartIds)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: allStartIds)
    }

    /// 彻底清除该日程所有待发通知 + 锁屏/通知中心里已弹出未读的旧弹窗
    private func cancelPendingBurstNotifications(for id: UUID) {
        var ids = [
            "schedule-\(id.uuidString)",
            "alarm-\(id.uuidString)",
            "end-check-\(id.uuidString)",
            "schedule-\(id.uuidString)-rec"
        ]
        for idx in 1...10 {
            ids.append("schedule-\(id.uuidString)-burst-\(idx)")
        }
        for wd in 1...7 {
            ids.append("schedule-\(id.uuidString)-rec-\(wd)")
        }
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// 为每天/每周/工作日/周末/每月日程注册真正的系统级循环重复通知
    private func scheduleRecurringCalendarNotifications(
        for item: ScheduleItem,
        triggerDate: Date,
        title: String,
        body: String,
        categoryIdentifier: String,
        settings: AppSettings,
        soundOverride: SoundOption?
    ) async {
        let cal = Calendar.current
        let hm = cal.dateComponents([.hour, .minute, .weekday, .day], from: triggerDate)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = categoryIdentifier
        content.interruptionLevel = .timeSensitive
        content.sound = resolvedNotificationSound(settings: settings, overrideSound: soundOverride)

        switch item.recurrence {
        case .daily:
            var comps = DateComponents()
            comps.hour = hm.hour
            comps.minute = hm.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            try? await notificationCenter.add(UNNotificationRequest(identifier: "schedule-\(item.id.uuidString)-rec", content: content, trigger: trigger))
        case .weekly:
            var comps = DateComponents()
            comps.weekday = hm.weekday
            comps.hour = hm.hour
            comps.minute = hm.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            try? await notificationCenter.add(UNNotificationRequest(identifier: "schedule-\(item.id.uuidString)-rec", content: content, trigger: trigger))
        case .weekdays:
            for wd in 2...6 {
                var comps = DateComponents()
                comps.weekday = wd
                comps.hour = hm.hour
                comps.minute = hm.minute
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                try? await notificationCenter.add(UNNotificationRequest(identifier: "schedule-\(item.id.uuidString)-rec-\(wd)", content: content, trigger: trigger))
            }
        case .weekends:
            for wd in [1, 7] {
                var comps = DateComponents()
                comps.weekday = wd
                comps.hour = hm.hour
                comps.minute = hm.minute
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                try? await notificationCenter.add(UNNotificationRequest(identifier: "schedule-\(item.id.uuidString)-rec-\(wd)", content: content, trigger: trigger))
            }
        case .monthly:
            var comps = DateComponents()
            comps.day = hm.day
            comps.hour = hm.hour
            comps.minute = hm.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            try? await notificationCenter.add(UNNotificationRequest(identifier: "schedule-\(item.id.uuidString)-rec", content: content, trigger: trigger))
        default:
            break
        }
    }

    /// 同步完成状态到苹果日历（完成后在日历标题前加 ✅ 便于桌面小组件直观查看，取消完成则还原）
    public func syncCompletionToAppleCalendar(item: ScheduleItem) async {
        if item.isCompleted {
            cancelPendingBurstNotifications(for: item.id)
        }
        guard let eventId = item.appleCalendarEventId,
              let event = eventStore.event(withIdentifier: eventId) else {
            return
        }
        let cleanTitle = item.title.replacingOccurrences(of: "✅ ", with: "")
        event.title = item.isCompleted ? "✅ \(cleanTitle)" : cleanTitle
        if item.isCompleted {
            event.alarms = nil
        }
        try? eventStore.save(event, span: .thisEvent, commit: true)
    }

    public func cancelScheduleReminder(for item: ScheduleItem) {
        cancelPendingBurstNotifications(for: item.id)

        if let eventId = item.appleCalendarEventId,
           let event = eventStore.event(withIdentifier: eventId) {
            let span: EKSpan = item.recurrence == .none ? .thisEvent : .futureEvents
            try? eventStore.remove(event, span: span, commit: true)
        }
    }

    /// 通过 Apple Shortcuts x-callback-url 联动系统原生闹钟，建好后自动返回 Raina 并提示成功
    @MainActor
    public func triggerSystemAlarmShortcut(title: String, date: Date) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let timeStr = formatter.string(from: date)
        let payload = "\(timeStr)|\(title)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let encodedTitle = title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let callbackURL = "raina://alarm-done?title=\(encodedTitle)&time=\(timeStr)"
        let encodedCallback = callbackURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = "shortcuts://x-callback-url/run-shortcut?name=RainaSetAlarm&input=text&text=\(payload)&x-success=\(encodedCallback)&x-cancel=\(encodedCallback)"
        if let url = URL(string: urlStr) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - 主动消息调度（需求3、5、6）

    /// 安排每日固定主动系统弹窗（未来 7 天按日单次精准调度：晨间问候 + 工作日21/22/23点问下班 + 每日23点男友风晚报）
    /// 若今日已确认起床或已确认下班，自动跳过今日后续询问，杜绝重复打扰
    public func scheduleDailyProactiveMessages(
        settings: AppSettings,
        reportText: String,
        isTodayWakeupConfirmed: Bool = false,
        isTodayWorkOffConfirmed: Bool = false
    ) async {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)

        // 先彻底清理所有历史及未来待发的晨间/下班主动通知（含旧版 repeats: true 的通知）
        let pending = await notificationCenter.pendingNotificationRequests()
        let staleIds = pending.map(\.identifier).filter {
            $0.hasPrefix("proactive-morning") || $0.hasPrefix("proactive-workoff")
        }
        if !staleIds.isEmpty {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: staleIds)
        }
        let todayWeekday = cal.component(.weekday, from: now)
        let isTodayWeekend = (todayWeekday == 1 || todayWeekday == 7)
        if isTodayWakeupConfirmed {
            cancelTodayMorningReminders()
        }
        if isTodayWorkOffConfirmed || isTodayWeekend {
            cancelTodayWorkOffReminders()
        }

        let isMuted = SoundAndHapticManager.shared.isDeviceOutputMutedOrSilent(settings: settings)

        // 0. 未来 7 天晨间问候（按具体日期单次触发；若今日已确认起床/已设首餐则跳过今天）
        if settings.enableWakeupMealAsk {
            for dayOffset in 0..<7 {
                if dayOffset == 0 && isTodayWakeupConfirmed { continue }
                guard let targetDay = cal.date(byAdding: .day, value: dayOffset, to: todayStart) else { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
                comps.hour = settings.morningGreetingHour
                comps.minute = settings.morningGreetingMinute
                comps.second = 0
                guard let fireDate = cal.date(from: comps), fireDate > now else { continue }

                let content = UNMutableNotificationContent()
                content.title = "☀️ 早安宝贝，起床了吗？"
                content.body = "点我看看昨晚睡眠问候，并确认今天的进食起点，我帮你算好 \(Int(settings.eatingWindowHours)) 小时进食窗～"
                content.categoryIdentifier = "RAINA_REMINDER"
                content.interruptionLevel = .timeSensitive
                content.sound = isMuted ? nil : .default

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(
                    identifier: "proactive-morning-\(dayKey(for: targetDay))",
                    content: content,
                    trigger: trigger
                )
                try? await notificationCenter.add(req)
            }
        }

        // 1. 未来 7 天内的工作日（周一~周五）21:00 / 22:00 / 23:00 询问下班；若今日已确认下班则彻底跳过今天
        if settings.enableWorkOffAndShowerReminder {
            for dayOffset in 0..<7 {
                if dayOffset == 0 && isTodayWorkOffConfirmed { continue }
                guard let targetDay = cal.date(byAdding: .day, value: dayOffset, to: todayStart) else { continue }
                let weekday = cal.component(.weekday, from: targetDay)
                guard (2...6).contains(weekday) else { continue }

                for hour in [21, 22, 23] {
                    var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
                    comps.hour = hour
                    comps.minute = 0
                    comps.second = 0
                    guard let fireDate = cal.date(from: comps), fireDate > now else { continue }

                    let content = UNMutableNotificationContent()
                    content.title = "💼 宝贝，\(hour) 点了，下班了吗？"
                    content.body = "点开确认下班，\(settings.showerDelayMinutesAfterWorkOff) 分钟后喊你去洗个热水澡，顺便听你说说今天吃了什么~"
                    content.categoryIdentifier = "RAINA_REMINDER"
                    content.sound = isMuted ? nil : .default

                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let req = UNNotificationRequest(
                        identifier: "proactive-workoff-\(dayKey(for: targetDay))-\(hour)",
                        content: content,
                        trigger: trigger
                    )
                    try? await notificationCenter.add(req)
                }
            }
        }

        // 2. 每日 23:00 男友口吻总结晚报 + 晚安睡觉提醒
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-23pm-report"])
        if settings.enableDailyReport23PM {
            await scheduleDailyRepeatingNotification(
                identifier: "proactive-23pm-report",
                title: "🌙 宝贝，23 点晚安总结来啦",
                body: reportText,
                hour: settings.dailyReportHour,
                minute: settings.dailyReportMinute,
                settings: settings
            )
        }
    }

    /// 立即取消今天剩余的「下班了吗」询问通知（含锁屏未读旧弹窗与旧版周期通知）
    public func cancelTodayWorkOffReminders() {
        let today = Date()
        let key = dayKey(for: today)
        let weekday = Calendar.current.component(.weekday, from: today)
        var ids = [21, 22, 23].map { "proactive-workoff-\(key)-\($0)" }
        ids += [21, 22, 23].map { "proactive-workoff-\(weekday)-\($0)" }
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// 立即取消今天的「早安起床了吗 / 起床后问首餐」通知（含锁屏未读旧弹窗与旧版周期通知）
    public func cancelTodayMorningReminders() {
        let key = dayKey(for: Date())
        let ids = [
            "proactive-morning-\(key)",
            "proactive-morning-greeting",
            "proactive-wakeup-meal"
        ]
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func dayKey(for date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    /// 起床后 30 分钟内询问今日计划用餐时间（需求5）
    public func scheduleWakeupMealAsk(wakeTime: Date, settings: AppSettings) async {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-wakeup-meal"])
        guard settings.enableWakeupMealAsk else { return }
        let askDate = wakeTime.addingTimeInterval(20 * 60) // 起床后 20 分钟（在 30 分钟窗口内）
        guard askDate > Date() else { return }
        await scheduleLocalNotification(
            identifier: "proactive-wakeup-meal",
            title: "早安，新的一天开始啦 🌤️",
            body: "检测到你刚起床不久，今天计划几点开始吃第一顿饭呢？告诉我，我帮你计算 \(Int(settings.eatingWindowHours)) 小时进食窗。",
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

    /// 安排下班后 40 分钟洗澡提醒 + 男友口吻晚报（需求3、6）
    public func scheduleShowerReminder(workOffRecord: WorkOffRecord, reportText: String, settings: AppSettings) async {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["proactive-shower"])
        guard settings.enableWorkOffAndShowerReminder, workOffRecord.showerReminderTime > Date() else { return }

        await scheduleLocalNotification(
            identifier: "proactive-shower",
            title: "🛁 宝贝，该去洗个热水澡啦 · 今日晚报",
            body: reportText,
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

        eventStore.refreshSourcesIfNecessary()
        let targetCalendar = calendarForCategory(item.category)
            ?? eventStore.defaultCalendarForNewEvents
            ?? eventStore.calendars(for: .event).first(where: { $0.allowsContentModifications })
        guard let targetCalendar else { return item.appleCalendarEventId }

        func populate(_ ev: EKEvent) {
            ev.calendar = targetCalendar
            ev.title = item.title
            ev.startDate = item.startDate
            ev.endDate = (item.kind == .instant) ? item.startDate.addingTimeInterval(60) : max(item.startDate.addingTimeInterval(60), item.endDate)
            if item.delayCount > 0, let orig = item.initialPlannedStartDate {
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                let delayNote = "原计划 \(fmt.string(from: orig))→最新 \(fmt.string(from: item.startDate))（已延迟 \(item.delayCount) 次）"
                ev.notes = item.notes.isEmpty ? delayNote : "\(item.notes)\n\(delayNote)"
            } else {
                ev.notes = item.notes
            }
            ev.alarms = [EKAlarm(relativeOffset: -TimeInterval(leadMinutes * 60))]
            if let ekRecurrence = mapRecurrenceRule(item.recurrence, intervalDays: item.recurrenceIntervalDays) {
                ev.recurrenceRules = [ekRecurrence]
            } else {
                ev.recurrenceRules = nil
            }
        }

        let span: EKSpan = item.recurrence == .none ? .thisEvent : .futureEvents

        if let existingId = item.appleCalendarEventId,
           let found = eventStore.event(withIdentifier: existingId) {
            // 若跨子日历变更分类，或原地保存抛错（iCloud/CalDAV 限制），自动删旧建新确保 100% 写入新时间
            if found.calendar.calendarIdentifier != targetCalendar.calendarIdentifier {
                try? eventStore.remove(found, span: span, commit: true)
            } else {
                populate(found)
                if (try? eventStore.save(found, span: span, commit: true)) != nil {
                    return found.eventIdentifier
                }
                try? eventStore.remove(found, span: span, commit: true)
            }
        }

        let freshEvent = EKEvent(eventStore: eventStore)
        populate(freshEvent)
        do {
            try eventStore.save(freshEvent, span: .thisEvent, commit: true)
            return freshEvent.eventIdentifier
        } catch {
            return item.appleCalendarEventId
        }
    }

    /// 按分类获取或自动创建不同莫兰迪颜色的苹果专属子日历
    private func calendarForCategory(_ category: ScheduleCategory) -> EKCalendar? {
        let title = category.calendarTitle
        if let existing = eventStore.calendars(for: .event).first(where: { $0.title == title && $0.allowsContentModifications }) {
            return existing
        }
        guard let source = eventStore.defaultCalendarForNewEvents?.source
                ?? eventStore.sources.first(where: { $0.sourceType == .calDAV || $0.sourceType == .local }) else {
            return nil
        }
        let newCal = EKCalendar(for: .event, eventStore: eventStore)
        newCal.title = title
        newCal.source = source
        let rgb = category.rgbTuple
        newCal.cgColor = UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0).cgColor
        do {
            try eventStore.saveCalendar(newCal, commit: true)
            return newCal
        } catch {
            return nil
        }
    }

    private func mapRecurrenceRule(_ rule: RecurrenceRule, intervalDays: Int? = nil) -> EKRecurrenceRule? {
        switch rule {
        case .none:
            return nil
        case .daily:
            return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .everyNDays:
            return EKRecurrenceRule(recurrenceWith: .daily, interval: max(2, intervalDays ?? 2), end: nil)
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
        timeSensitive: Bool,
        categoryIdentifier: String = "RAINA_REMINDER"
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = categoryIdentifier
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }

        content.sound = resolvedNotificationSound(settings: settings, overrideSound: soundOverride)

        // 统一使用 UNTimeIntervalNotificationTrigger（与 5 秒测试通知同通道，最精准可靠）
        let interval = max(2.0, triggerDate.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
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
        content.categoryIdentifier = "RAINA_REMINDER"
        content.interruptionLevel = .timeSensitive
        let isMuted = SoundAndHapticManager.shared.isDeviceOutputMutedOrSilent(settings: settings)
        content.sound = isMuted ? nil : .default

        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await notificationCenter.add(request)
    }

    /// 解析通知铃声：优先使用 App 内置 10 秒自定义 WAV 铃声，静音模式返回 nil（由系统/连发触发震动）
    private func resolvedNotificationSound(settings: AppSettings, overrideSound: SoundOption?) -> UNNotificationSound? {
        if SoundAndHapticManager.shared.isDeviceOutputMutedOrSilent(settings: settings, overrideSound: overrideSound) {
            return nil
        }
        let effective = overrideSound ?? settings.selectedSound
        if let fileName = effective.bundleSoundFileName {
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: fileName))
        }
        return .default
    }
}
