import Foundation
import Observation

/// 待用户决策的日程冲突请求
public struct PendingScheduleConflictResolution: Identifiable {
    public let id = UUID()
    public let candidate: ScheduleItem
    public let conflicts: [ScheduleConflict]
    public let suggestedStartDate: Date
}

/// 语音识别后待用户核对微调的日程预填表单草稿
public struct PendingVoiceScheduleDraft: Identifiable {
    public let id = UUID()
    public let originalText: String
    public var items: [ScheduleItem]
}

/// 健康页快捷定位区域（主页点击睡眠/热量卡片跳转用）
public enum HealthSectionTarget: String, Equatable {
    case sleepStats
    case calorieStats
}

/// Raina 中央协调器：串联离线语音、日程冲突、提醒、健康与饮食（需求1-8）
@Observable
public final class RainaAssistantCoordinator {
    public let store: LocalDataStore
    public let scheduleManager: ScheduleManager
    public let nutritionEngine: NutritionAndCalorieEngine
    public let sleepService: HealthKitSleepService
    public let reminderOrchestrator: ReminderOrchestrator
    public let speechRecognizer: OfflineSpeechRecognizer

    /// 冲突弹窗队列（检测到时间重叠时主动提醒用户）
    public var pendingConflict: PendingScheduleConflictResolution?
    private var conflictQueue: [PendingScheduleConflictResolution] = []

    /// 语音/操作反馈消息（更新时自动触发顶部灵动反馈横幅）
    public var assistantFeedback: String = "你好，我是 Raina。所有语音、日程与健康数据均在本地离线处理。" {
        didSet {
            if assistantFeedback != oldValue && !assistantFeedback.isEmpty {
                let msg = assistantFeedback
                Task { @MainActor [weak self] in
                    self?.showToast(msg, durationSeconds: 20.0)
                }
            }
        }
    }
    /// 全局顶部灵动反馈横幅文本
    public var toastMessage: String?
    private var toastHideTask: Task<Void, Never>?

    @MainActor
    public func showToast(_ message: String, durationSeconds: Double = 20.0) {
        toastMessage = message
        SoundAndHapticManager.shared.triggerLightHaptic()
        toastHideTask?.cancel()
        toastHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.toastMessage == message {
                    self?.toastMessage = nil
                }
            }
        }
    }
    /// 是否弹出每日晨间睡眠问候与进食起点确认弹窗
    public var shouldShowMorningGreetingModal: Bool = false
    /// 是否弹出下班后语音记热量引导弹窗
    public var shouldShowEveningCaloriePrompt: Bool = false
    /// 是否弹出男友风洗澡晚报弹窗
    public var shouldShowBathReportModal: Bool = false
    /// 待用户确认是否完成的“到结束时间”日程
    public var pendingEndCheckItem: ScheduleItem?
    /// 待用户操作的“到点开始/瞬间行为”提醒弹窗
    public var pendingStartActionItem: ScheduleItem?
    /// 语音识别后的预填表单草稿（供用户核对/微调闹钟、震动、提前分钟、重复后再正式创建）
    public var pendingVoiceDraft: PendingVoiceScheduleDraft?
    /// 每日状态版本号（喝水打卡 / 进食完成 / 起床 / 下班切换时递增以即时刷新界面）
    public var dailyStatusVersion: Int = 0
    /// 当前激活的底部 Tab（0今日 / 1日程 / 2健康饮食 / 3设置）
    public var selectedTab: Int = 0
    /// 跳转健康页时自动滚动定位的目标区域（睡眠统计 / 热量统计）
    public var healthSectionTarget: HealthSectionTarget?
    /// 保留兼容字段
    public var shouldShowWakeupMealPrompt: Bool = false

    /// 从主页卡片一键跳转到健康饮食页的指定统计模块
    @MainActor
    public func openHealthSection(_ target: HealthSectionTarget) {
        healthSectionTarget = target
        selectedTab = 2
    }

    public init(store: LocalDataStore = LocalDataStore()) {
        self.store = store
        self.scheduleManager = ScheduleManager(store: store)
        self.nutritionEngine = NutritionAndCalorieEngine(store: store)
        self.sleepService = HealthKitSleepService()
        self.reminderOrchestrator = ReminderOrchestrator()
        self.speechRecognizer = OfflineSpeechRecognizer()

        self.reminderOrchestrator.onNotificationAction = { [weak self] identifier, actionId, userInputText in
            guard let self else { return }
            if identifier.hasPrefix("schedule-") || identifier.hasPrefix("alarm-") {
                let prefix = identifier.hasPrefix("schedule-") ? "schedule-" : "alarm-"
                let rawTail = String(identifier.dropFirst(prefix.count))
                let uuidStr = rawTail.components(separatedBy: "-burst-").first ?? rawTail
                guard let uuid = UUID(uuidString: uuidStr),
                      let item = self.store.schedules.first(where: { $0.id == uuid }) else { return }
                Task { @MainActor in
                    switch actionId {
                    case "ACTION_INSTANT_DONE":
                        if !item.isCompleted {
                            await self.toggleScheduleComplete(id: uuid)
                        }
                    case "ACTION_ACK_ON_TIME":
                        // 按原计划准时开始：立即清除旧提醒并直接同步为进行中（记录 actualStartTime = startDate）
                        self.acknowledgeStartOnTime(id: uuid)
                    case "ACTION_TIMED_START":
                        self.reminderOrchestrator.stopBurstRemindersOnly(for: uuid)
                        self.startTimedTask(id: uuid)
                    case "ACTION_SNOOZE_CUSTOM":
                        let mins = max(1, Int(userInputText ?? "") ?? 15)
                        await self.postponeFromReminder(id: uuid, delayMinutes: mins)
                    case "ACTION_EXECUTE":
                        if item.kind == .instant {
                            if !item.isCompleted { await self.toggleScheduleComplete(id: uuid) }
                        } else {
                            self.startTimedTask(id: uuid)
                        }
                    default:
                        self.pendingStartActionItem = item
                    }
                }
                return
            }
            if identifier.hasPrefix("end-check-") {
                let uuidStr = String(identifier.dropFirst("end-check-".count))
                guard let uuid = UUID(uuidString: uuidStr),
                      let item = self.store.schedules.first(where: { $0.id == uuid }) else { return }
                Task { @MainActor in
                    switch actionId {
                    case "ACTION_COMPLETE":
                        if !item.isCompleted {
                            await self.toggleScheduleComplete(id: uuid)
                        }
                    case "ACTION_POSTPONE_END_CUSTOM":
                        let mins = max(1, Int(userInputText ?? "") ?? 15)
                        await self.postponeScheduleEndTime(id: uuid, extraMinutes: mins)
                    case "ACTION_CANCEL_PLAN":
                        self.cancelSchedulePlan(id: uuid)
                    default:
                        self.pendingEndCheckItem = item
                    }
                }
                return
            }
            if identifier.contains("morning") || identifier.contains("wakeup") {
                if !self.isTodayWakeupConfirmed {
                    self.shouldShowMorningGreetingModal = true
                } else {
                    Task { @MainActor in
                        self.openHealthSection(.sleepStats)
                    }
                }
            } else if identifier.contains("shower") || identifier.contains("23pm") {
                self.shouldShowBathReportModal = true
            } else if identifier.contains("workoff") {
                let wd = Calendar.current.component(.weekday, from: Date())
                let isWeekend = (wd == 1 || wd == 7)
                if !isWeekend && !self.isTodayWorkOffConfirmed && !self.isTodayAllMealsConfirmed {
                    self.shouldShowEveningCaloriePrompt = true
                }
            }
        }
    }

    // MARK: - 启动初始化

    @MainActor
    public func onAppAppear() async {
        _ = await reminderOrchestrator.requestNotificationPermission()
        _ = await reminderOrchestrator.requestCalendarPermission()
        let rolledCount = scheduleManager.rolloverOverduePastSchedulesToTodayMidnight()
        if rolledCount > 0 {
            showToast("📌 昨日有 \(rolledCount) 项未完成日程已自动平移到今日 00:00 待处理", durationSeconds: 6.0)
        }
        await syncHealthSleepData()
        await refreshDailyProactiveSchedules()
        checkAutoPresentMorningOrEveningModal()
    }

    /// 打开 App 时按时段自动弹出晨间问候或晚间男友风晚报（无需用户手动找按钮点）
    @MainActor
    private func checkAutoPresentMorningOrEveningModal() {
        let hour = Calendar.current.component(.hour, from: Date())
        let todayKey = Self.todayDateKey()
        if store.settings.enableWakeupMealAsk,
           (5...12).contains(hour),
           !isTodayWakeupConfirmed {
            shouldShowMorningGreetingModal = true
        } else if store.settings.enableDailyReport23PM,
                  hour >= 22,
                  UserDefaults.standard.string(forKey: "raina_last_evening_modal_day") != todayKey {
            UserDefaults.standard.set(todayKey, forKey: "raina_last_evening_modal_day")
            shouldShowBathReportModal = true
        }
    }

    /// 接收苹果「快捷指令」传来的真实 Apple Health 睡眠数据：raina://sleep?bed=23:30&wake=07:15&deep=90&light=280&rem=80
    @MainActor
    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "raina" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (comps?.queryItems ?? []).compactMap { item in
            item.value.map { (item.name, $0) }
        })
        if url.host == "alarm-done" {
            let title = query["title"] ?? "日程"
            let time = query["time"] ?? ""
            showToast("⏰ 已成功写入 iPhone 原生系统闹钟：\(title)（\(time)）", durationSeconds: 6.0)
            return
        }
        if url.host == "sleep" || query["wake"] != nil || query["deep"] != nil {
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            let deep = Int(query["deep"] ?? "90") ?? 90
            let light = Int(query["light"] ?? "280") ?? 280
            let rem = Int(query["rem"] ?? "80") ?? 80
            let summary = SleepSummary(
                date: today,
                bedTime: parseHHMM(query["bed"]) ?? cal.date(bySettingHour: 23, minute: 30, second: 0, of: today),
                wakeTime: parseHHMM(query["wake"]) ?? cal.date(bySettingHour: 7, minute: 30, second: 0, of: today),
                deepSleepMinutes: deep,
                lightSleepMinutes: light,
                remSleepMinutes: rem
            )
            store.sleepSummaries.removeAll { cal.isDate($0.date, inSameDayAs: today) }
            store.sleepSummaries.insert(summary, at: 0)
            store.saveSleepSummaries()
            shouldShowMorningGreetingModal = true
        }
    }

    private func parseHHMM(_ str: String?) -> Date? {
        guard let str else { return nil }
        let parts = str.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date())
    }

    @MainActor
    public func syncHealthSleepData() async {
        let granted = await sleepService.requestAuthorization()
        guard granted else { return }
        let summaries = await sleepService.fetchRecentSleepSummaries(days: 7)
        if !summaries.isEmpty {
            store.sleepSummaries = summaries
            store.saveSleepSummaries()

            // 仅在今日尚未确认起床/未设置首餐时，才安排一次起床后 20 分钟问首餐通知
            if let todaySleep = summaries.first,
               !isTodayWakeupConfirmed,
               let wake = todaySleep.wakeTime {
                await reminderOrchestrator.scheduleWakeupMealAsk(wakeTime: wake, settings: store.settings)
            }
        }
    }

    @MainActor
    public func refreshDailyProactiveSchedules() async {
        let report = DailyReportGenerator.generateTodayReport(
            store: store,
            scheduleManager: scheduleManager,
            nutritionEngine: nutritionEngine
        )
        await reminderOrchestrator.scheduleDailyProactiveMessages(
            settings: store.settings,
            reportText: report,
            isTodayWakeupConfirmed: isTodayWakeupConfirmed,
            isTodayWorkOffConfirmed: isTodayWorkOffConfirmed
        )
        // 如果当天已有进食起点，修改进食窗小时数后也自动重算并刷新停止进食提醒
        if let deadline = nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: store.settings.eatingWindowHours) {
            await reminderOrchestrator.scheduleEatingWindowDeadlineReminder(deadline: deadline, settings: store.settings)
        }
    }

    // MARK: - 执行语音或文本指令

    @MainActor
    public func handleCommand(_ text: String) async {
        let intent = VoiceCommandParser.parse(text, defaultDurationMinutes: store.settings.defaultDurationMinutes)
        switch intent {
        case .createSchedules(let items):
            // 读取同类历史任务的平均用时，自动作为本次新任务的默认建议时长
            let enrichedItems: [ScheduleItem] = items.map { rawItem in
                var item = rawItem
                if item.kind == .timedTask,
                   let avgMins = scheduleManager.averageDurationMinutes(forTitle: item.title),
                   ChineseTimeParser.parseDurationSeconds(from: text) == nil {
                    item.endDate = item.startDate.addingTimeInterval(TimeInterval(avgMins * 60))
                    let hint = "已按历史平均用时 \(avgMins) 分钟自动建议"
                    item.notes = item.notes.isEmpty ? hint : "\(item.notes) · \(hint)"
                }
                return item
            }
            // 弹出语音智能填单确认表单，让用户核对/微调标题、时间、时长、重复、闹钟、静音震动与提前分钟后再正式创建
            pendingVoiceDraft = PendingVoiceScheduleDraft(originalText: text, items: enrichedItems)

        case .viewSchedules(let targetDay):
            let day = targetDay ?? Date()
            let list = scheduleManager.schedules(on: day)
            if list.isEmpty {
                assistantFeedback = "那天暂时没有安排日程，可以好好放松~"
            } else {
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                let summary = list.map { "• \(fmt.string(from: $0.startDate)) \($0.title)" }.joined(separator: "\n")
                assistantFeedback = "为你查到以下日程：\n\(summary)"
            }

        case .postponeSchedule(let keyword, let delaySeconds, let newDate):
            guard let target = scheduleManager.findSchedule(matching: keyword, fullText: text) else {
                assistantFeedback = "没有找到可调整时间的待办日程。"
                return
            }
            var resolvedNewDate = newDate
            // 如果用户只说了“延后到明天/后天”而没说具体几点，保留原日程的时分，避免被改成早上9点
            if delaySeconds == nil, let nd = newDate {
                let parsedCheck = ChineseTimeParser.parseDateTime(from: text)
                if parsedCheck?.hasExplicitTime == false {
                    let cal = Calendar.current
                    let origHM = cal.dateComponents([.hour, .minute], from: target.startDate)
                    var targetComps = cal.dateComponents([.year, .month, .day], from: nd)
                    targetComps.hour = origHM.hour
                    targetComps.minute = origHM.minute
                    targetComps.second = 0
                    resolvedNewDate = cal.date(from: targetComps) ?? nd
                }
            }
            if let updated = scheduleManager.postponeSchedule(id: target.id, delaySeconds: delaySeconds, newStartDate: resolvedNewDate) {
                await updateScheduleAndSync(updated, showBriefToast: false, forceSyncAlarm: true)
                let fmt = DateFormatter()
                fmt.dateFormat = "MM-dd HH:mm"
                let verb = (delaySeconds ?? 1) < 0 ? "提前" : "推迟"
                assistantFeedback = "✅ 已将「\(updated.title)」\(verb)到 \(fmt.string(from: updated.startDate))，已同步日历与提醒。"
            }

        case .editSchedule(let keyword, let newTitle, let newDate, let newDurationSeconds, let newLeadMinutes):
            let foundTarget: ScheduleItem? = {
                if keyword.isEmpty, newLeadMinutes != nil {
                    return store.schedules.filter { !$0.isCompleted }.max(by: { $0.createdAt < $1.createdAt })
                }
                return scheduleManager.findSchedule(matching: keyword, fullText: text)
            }()
            guard var target = foundTarget else {
                assistantFeedback = "没有找到需要修改的日程“\(keyword)”。"
                return
            }
            if let newTitle, !newTitle.isEmpty { target.title = newTitle }
            if let newDurationSeconds, newDurationSeconds >= 60 {
                target.kind = .timedTask
                target.endDate = target.startDate.addingTimeInterval(newDurationSeconds)
            }
            if let newDate {
                let dur = target.endDate.timeIntervalSince(target.startDate)
                target.startDate = newDate
                target.endDate = newDate.addingTimeInterval(dur)
            }
            if let newLeadMinutes {
                target.leadMinutesOverride = max(0, newLeadMinutes)
            }
            let conflicts = (newDate != nil || newDurationSeconds != nil)
                ? scheduleManager.detectConflicts(for: target, excludingId: target.id)
                : []
            if conflicts.isEmpty {
                await updateScheduleAndSync(target, showBriefToast: false)
                if let lead = newLeadMinutes {
                    let leadDesc = lead == 0 ? "准点提醒（不提前）" : "提前 \(lead) 分钟提醒"
                    assistantFeedback = "✅ 已将「\(target.title)」改为\(leadDesc)，并已同步通知与苹果日历。"
                } else {
                    assistantFeedback = "✅ 已更新日程「\(target.title)」（计划时长 \(target.plannedDurationMinutes) 分钟），已同步苹果日历。"
                }
            } else {
                let suggested = scheduleManager.suggestNextAvailableStart(
                    after: target.startDate,
                    duration: target.endDate.timeIntervalSince(target.startDate)
                )
                enqueueConflict(PendingScheduleConflictResolution(candidate: target, conflicts: conflicts, suggestedStartDate: suggested))
                assistantFeedback = "修改后的时间与现有日程重叠，请确认是否调整。"
            }

        case .deleteSchedule(let keyword):
            guard let target = scheduleManager.findSchedule(matching: keyword, fullText: text) else {
                assistantFeedback = "没有找到要删除的日程“\(keyword)”。"
                return
            }
            reminderOrchestrator.cancelScheduleReminder(for: target)
            scheduleManager.deleteSchedule(id: target.id)
            assistantFeedback = "已删除日程「\(target.title)」。"

        case .setPlannedFirstMeal(let time, let note):
            nutritionEngine.setPlannedFirstMeal(time: time, note: note)
            markTodayWakeupConfirmed()
            if let deadline = nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: store.settings.eatingWindowHours) {
                await reminderOrchestrator.scheduleEatingWindowDeadlineReminder(deadline: deadline, settings: store.settings)
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                assistantFeedback = "已记录今日计划首餐时间 \(fmt.string(from: time))，\(Int(store.settings.eatingWindowHours)) 小时进食窗预计截止到 \(fmt.string(from: deadline))。"
            }

        case .logMeal(let mealType, let foodDesc, let timestamp):
            let record = nutritionEngine.logMeal(mealType: mealType, foodDescription: foodDesc, timestamp: timestamp)
            if Calendar.current.isDateInToday(timestamp) {
                markTodayWakeupConfirmed()
            }
            if let deadline = nutritionEngine.todayPlan(for: timestamp).eatingWindowDeadline(windowHours: store.settings.eatingWindowHours) {
                await reminderOrchestrator.scheduleEatingWindowDeadlineReminder(deadline: deadline, settings: store.settings)
            }
            let todayTotal = nutritionEngine.totalCalories(on: timestamp)
            let advice = DailyReportGenerator.nextDayDietAdvice(intake: todayTotal, settings: store.settings)
            assistantFeedback = "已记录\(mealType.displayName)：\(record.foodDescription)（约 \(record.estimatedCalories) 大卡）。今日累计约 \(todayTotal) 大卡。\n💡 \(advice)"

        case .confirmWorkOff(let time):
            await confirmWorkOff(at: time)

        case .updateSetting(let update):
            applySettingUpdate(update)
            await refreshDailyProactiveSchedules()

        case .unknown(let raw):
            assistantFeedback = "我听到你说：“\(raw)”。你可以试试说“明天上午9点开会，然后下午3点健身”、“把周末提前提醒改成20分钟”或“我下班了”。"
        }
    }

    /// 统一更新日程并同步通知与苹果日历（方案 B：若带闹钟日程修改了开始时间或刚开启闹钟，自动同步写入新系统闹钟）
    @MainActor
    public func updateScheduleAndSync(_ updated: ScheduleItem, showBriefToast: Bool = true, forceSyncAlarm: Bool = false) async {
        let oldItem = store.schedules.first(where: { $0.id == updated.id })
        let previousStart = oldItem?.startDate
        let previousMode = oldItem.map { $0.reminderModeOverride ?? store.settings.defaultReminderMode }
        var working = updated
        scheduleManager.updateSchedule(working)
        if let eventId = await reminderOrchestrator.scheduleReminder(for: working, settings: store.settings),
           eventId != working.appleCalendarEventId {
            working.appleCalendarEventId = eventId
            scheduleManager.updateSchedule(working)
        }
        if showBriefToast {
            let calNote = reminderOrchestrator.hasCalendarFullAccess ? "，已同步苹果日历" : ""
            showToast("✅ 已更新「\(working.title)」（\(working.plannedDurationMinutes)分钟）\(calNote)", durationSeconds: 5.0)
        }
        // 方案 B：若该日程启用了闹钟（或重要优先）且开始时间发生变化/刚切到闹钟模式，自动联动快捷指令写入新时间系统闹钟
        let effectiveMode = working.reminderModeOverride ?? store.settings.defaultReminderMode
        let isAlarmTracked = (effectiveMode == .alarmTimer || working.category == .priority)
        let timeChanged = forceSyncAlarm || (previousStart.map { abs(working.startDate.timeIntervalSince($0)) >= 30 } ?? false)
        let newlyEnabledAlarm = (previousMode != .alarmTimer && effectiveMode == .alarmTimer)
        if isAlarmTracked, !working.isCompleted, (timeChanged || newlyEnabledAlarm) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self.reminderOrchestrator.triggerSystemAlarmShortcut(title: working.title, date: working.startDate)
            }
        }
    }

    /// 从预备弹窗/锁屏通知回复延迟：移动时间、清除旧提醒、避免在原计划时间重复提醒并同步苹果日历与系统闹钟
    @MainActor
    public func postponeFromReminder(id: UUID, delayMinutes: Int) async {
        let mins = max(1, delayMinutes)
        guard let oldItem = store.schedules.first(where: { $0.id == id }) else { return }
        let oldStart = oldItem.startDate
        guard var updated = scheduleManager.postponeSchedule(id: id, delaySeconds: TimeInterval(mins * 60), newStartDate: nil) else { return }

        // 如果推迟后减去默认提前分钟，新提醒时间仍落在原计划时间附近或已经过去，则本次改为准点提醒，避免原计划时间重复弹窗
        let currentLead = updated.leadMinutesOverride ?? store.settings.defaultLeadMinutes(for: updated.startDate, category: updated.category)
        let candidateTrigger = updated.startDate.addingTimeInterval(-TimeInterval(currentLead * 60))
        if candidateTrigger <= oldStart.addingTimeInterval(60) || candidateTrigger <= Date().addingTimeInterval(60) {
            updated.leadMinutesOverride = 0
            scheduleManager.updateSchedule(updated)
        }

        if let eventId = await reminderOrchestrator.scheduleReminder(for: updated, settings: store.settings),
           eventId != updated.appleCalendarEventId {
            updated.appleCalendarEventId = eventId
            scheduleManager.updateSchedule(updated)
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        showToast("⏰ 已延迟 \(mins) 分钟至 \(fmt.string(from: updated.startDate))，原时间不再重复提醒", durationSeconds: 5.0)

        let effectiveMode = updated.reminderModeOverride ?? store.settings.defaultReminderMode
        if effectiveMode == .alarmTimer && !updated.isCompleted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self.reminderOrchestrator.triggerSystemAlarmShortcut(title: updated.title, date: updated.startDate)
            }
        }
    }

    /// 弹窗选「按原计划准时开始」：清除旧提醒并写入 actualStartTime = startDate，让 App 立刻同步为进行中
    @MainActor
    public func acknowledgeStartOnTime(id: UUID) {
        guard let idx = store.schedules.firstIndex(where: { $0.id == id }) else { return }
        reminderOrchestrator.stopBurstRemindersOnly(for: id)
        store.schedules[idx].actualStartTime = store.schedules[idx].startDate
        store.schedules[idx].actualEndTime = nil
        store.schedules[idx].isRolledOverPending = false
        store.schedules[idx].updatedAt = Date()
        store.saveSchedules()
        SoundAndHapticManager.shared.triggerLightHaptic()
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        showToast("▶️ 「\(store.schedules[idx].title)」已同步为进行中（\(fmt.string(from: store.schedules[idx].startDate)) 准时开始）", durationSeconds: 5.0)
    }

    /// 计时任务：记录实际开始时间，并立即清除通知中心里前面已弹出的旧开始/连环提醒
    @MainActor
    public func startTimedTask(id: UUID) {
        guard let idx = store.schedules.firstIndex(where: { $0.id == id }) else { return }
        reminderOrchestrator.stopBurstRemindersOnly(for: id)
        store.schedules[idx].actualStartTime = Date()
        store.schedules[idx].actualEndTime = nil
        store.schedules[idx].isRolledOverPending = false
        store.schedules[idx].updatedAt = Date()
        store.saveSchedules()
        SoundAndHapticManager.shared.triggerLightHaptic()
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "▶️ 「\(store.schedules[idx].title)」已于 \(fmt.string(from: Date())) 开始计时，旧提醒已自动清除！"
    }

    /// 切换日程完成状态：支持指定实际完成时间（默认刚刚完成），清除锁屏未读旧提醒、同步苹果日历打勾 ✅，并弹出 5 秒完成反馈
    @MainActor
    public func toggleScheduleComplete(id: UUID, completedAt: Date? = nil) async {
        scheduleManager.toggleComplete(id: id)
        if let idx = store.schedules.firstIndex(where: { $0.id == id }) {
            let finishTime = completedAt ?? Date()
            if store.schedules[idx].isCompleted {
                store.schedules[idx].isRolledOverPending = false
                if store.schedules[idx].kind == .timedTask {
                    if store.schedules[idx].actualStartTime == nil {
                        store.schedules[idx].actualStartTime = min(store.schedules[idx].startDate, finishTime)
                    }
                    store.schedules[idx].actualEndTime = max(store.schedules[idx].actualStartTime ?? finishTime, finishTime)
                    store.saveSchedules()
                }
            } else {
                store.schedules[idx].actualEndTime = nil
                store.saveSchedules()
            }
            let updated = store.schedules[idx]
            await reminderOrchestrator.syncCompletionToAppleCalendar(item: updated)
            if !updated.isCompleted {
                _ = await reminderOrchestrator.scheduleReminder(for: updated, settings: store.settings)
                showToast("已恢复未完成：「\(updated.title)」", durationSeconds: 5.0)
            } else {
                let calNote = reminderOrchestrator.hasCalendarFullAccess ? "，日历已同步 ✅" : ""
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                let timeNote = completedAt != nil ? "（\(fmt.string(from: finishTime)) 完成）" : ""
                showToast("✅ 已完成「\(updated.title)」\(timeNote)\(calNote)", durationSeconds: 5.0)
            }
        }
    }

    /// 没完成时：自定义推迟完成（结束）时间，同步更新苹果日历并在新结束时间再次确认
    @MainActor
    public func postponeScheduleEndTime(id: UUID, extraMinutes: Int) async {
        guard var item = store.schedules.first(where: { $0.id == id }) else { return }
        let base = max(Date(), item.endDate)
        item.endDate = base.addingTimeInterval(TimeInterval(max(1, extraMinutes) * 60))
        scheduleManager.updateSchedule(item)
        if let eventId = await reminderOrchestrator.scheduleReminder(for: item, settings: store.settings) {
            item.appleCalendarEventId = eventId
            scheduleManager.updateSchedule(item)
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "⏰ 已将「\(item.title)」的完成时间推迟到 \(fmt.string(from: item.endDate))，届时会再次向你确认。"
    }

    /// 取消计划：从 Raina 日程和苹果日历中同步移除
    @MainActor
    public func cancelSchedulePlan(id: UUID) {
        guard let item = store.schedules.first(where: { $0.id == id }) else { return }
        reminderOrchestrator.cancelScheduleReminder(for: item)
        scheduleManager.deleteSchedule(id: id)
        assistantFeedback = "🗑️ 已取消计划「\(item.title)」，并同步从日历移除。"
    }

    // MARK: - 日程添加与冲突队列（需求1）

    @MainActor
    public func processNewSchedules(_ items: [ScheduleItem]) async {
        var addedCount = 0
        let now = Date()
        for var item in items {
            // 短时倒计时双保险：距离现在不到默认提前时长时自动准点提醒（0分钟）
            let minsUntil = item.startDate.timeIntervalSince(now) / 60.0
            let defLead = Double(store.settings.defaultLeadMinutes(for: item.startDate, category: item.category))
            if item.leadMinutesOverride == nil && minsUntil > 0 && minsUntil <= defLead {
                item.leadMinutesOverride = 0
            }

            let conflicts = scheduleManager.detectConflicts(for: item)
            if conflicts.isEmpty || item.allowOverlapConfirmed {
                var savedItem = item
                scheduleManager.addSchedule(savedItem)
                if let eventId = await reminderOrchestrator.scheduleReminder(for: savedItem, settings: store.settings) {
                    savedItem.appleCalendarEventId = eventId
                    scheduleManager.updateSchedule(savedItem)
                }
                addedCount += 1
            } else {
                let suggested = scheduleManager.suggestNextAvailableStart(
                    after: item.startDate,
                    duration: item.endDate.timeIntervalSince(item.startDate)
                )
                enqueueConflict(PendingScheduleConflictResolution(candidate: item, conflicts: conflicts, suggestedStartDate: suggested))
            }
        }

        if addedCount > 0 && pendingConflict == nil {
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            let summary = items.map { "「\($0.title)」(\(fmt.string(from: $0.startDate)))" }.joined(separator: "、")
            let calTip = reminderOrchestrator.hasCalendarFullAccess
                ? "📅 已同步苹果日历"
                : "⚠️ 未开启日历完全访问，请去 iPhone 设置→Raina→日历选「完全访问」"
            assistantFeedback = "✅ 已创建 \(addedCount) 条日程：\(summary)\n\(calTip)"
        } else if pendingConflict != nil {
            assistantFeedback = "检测到日程时间重叠，请在弹窗中选择调整时间或保留并行日程。"
        }
    }

    private func enqueueConflict(_ resolution: PendingScheduleConflictResolution) {
        if pendingConflict == nil {
            pendingConflict = resolution
        } else {
            conflictQueue.append(resolution)
        }
    }

    /// 用户选择：保留并行重叠日程（直接接收 conflict 参数，避免 SwiftUI alert 关闭时序导致竞态丢失）
    @MainActor
    public func resolveConflictKeepParallel(_ conflict: PendingScheduleConflictResolution? = nil) async {
        guard let current = conflict ?? pendingConflict else { return }
        var item = current.candidate
        item.allowOverlapConfirmed = true
        scheduleManager.addSchedule(item)
        advanceConflictQueue()
        if let eventId = await reminderOrchestrator.scheduleReminder(for: item, settings: store.settings) {
            item.appleCalendarEventId = eventId
            scheduleManager.updateSchedule(item)
        }
        assistantFeedback = "✅ 已按你的选择保留并行日程「\(item.title)」，并已同步苹果日历与提醒。"
    }

    /// 用户选择：按建议的空闲时间自动调整
    @MainActor
    public func resolveConflictUseSuggestedTime(_ conflict: PendingScheduleConflictResolution? = nil) async {
        guard let current = conflict ?? pendingConflict else { return }
        var item = current.candidate
        let duration = item.endDate.timeIntervalSince(item.startDate)
        item.startDate = current.suggestedStartDate
        item.endDate = current.suggestedStartDate.addingTimeInterval(duration)
        scheduleManager.addSchedule(item)
        advanceConflictQueue()
        if let eventId = await reminderOrchestrator.scheduleReminder(for: item, settings: store.settings) {
            item.appleCalendarEventId = eventId
            scheduleManager.updateSchedule(item)
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "✅ 已将「\(item.title)」调整至 \(fmt.string(from: item.startDate))，并已同步苹果日历。"
    }

    /// 用户选择：取消该日程
    @MainActor
    public func resolveConflictCancel() {
        assistantFeedback = "已取消该冲突日程。"
        advanceConflictQueue()
    }

    private func advanceConflictQueue() {
        if conflictQueue.isEmpty {
            pendingConflict = nil
        } else {
            pendingConflict = conflictQueue.removeFirst()
        }
    }

    public static func todayDateKey(for date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    /// 今日是否已确认起床（点过晨间确认 / 已设首餐 / 已记第一餐，均视为已起床，当天不再反复询问）
    public var isTodayWakeupConfirmed: Bool {
        let _ = dailyStatusVersion
        let todayKey = Self.todayDateKey()
        if UserDefaults.standard.string(forKey: "raina_wakeup_confirmed_day") == todayKey {
            return true
        }
        let plan = nutritionEngine.todayPlan()
        return plan.plannedFirstMealTime != nil || plan.actualFirstMealTime != nil
    }

    /// 今日是否已确认下班
    public var isTodayWorkOffConfirmed: Bool {
        let _ = dailyStatusVersion
        return store.workOffRecords.contains { Calendar.current.isDateInToday($0.date) }
    }

    /// 标记今日已起床：立刻取消今天剩余的早安起床与首餐询问推送，杜绝重复打扰
    @MainActor
    public func markTodayWakeupConfirmed() {
        UserDefaults.standard.set(Self.todayDateKey(), forKey: "raina_wakeup_confirmed_day")
        shouldShowMorningGreetingModal = false
        shouldShowWakeupMealPrompt = false
        dailyStatusVersion += 1
        reminderOrchestrator.cancelTodayMorningReminders()
    }

    /// 今日是否已确认「完成全部进食」（确认后当天不再反复弹窗询问今天吃了什么）
    public var isTodayAllMealsConfirmed: Bool {
        let _ = dailyStatusVersion
        let todayKey = Self.todayDateKey()
        return UserDefaults.standard.string(forKey: "raina_all_meals_done_day") == todayKey
    }

    /// 标记今日已完成全部进食，今天不再反复弹窗询问
    @MainActor
    public func markTodayAllMealsDone() {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let todayKey = fmt.string(from: Date())
        UserDefaults.standard.set(todayKey, forKey: "raina_all_meals_done_day")
        shouldShowEveningCaloriePrompt = false
        dailyStatusVersion += 1
        showToast("✅ 已标记今日完成全部进食（误点可再点一下恢复记录）", durationSeconds: 5.0)
    }

    /// 误点恢复：取消今日「已完成全部进食」标记，恢复持续记录
    @MainActor
    public func unmarkTodayAllMealsDone() {
        UserDefaults.standard.removeObject(forKey: "raina_all_meals_done_day")
        dailyStatusVersion += 1
        showToast("↩️ 已恢复今日持续记录进食～", durationSeconds: 4.0)
    }

    /// 今日喝水累计次数（按天本地持久化，汇总到 23 点晚报）
    public var todayWaterCount: Int {
        let _ = dailyStatusVersion
        return Self.waterCount(on: Date())
    }

    public static func waterCount(on date: Date) -> Int {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let key = "raina_water_count_\(fmt.string(from: date))"
        return UserDefaults.standard.integer(forKey: key)
    }

    /// 上班/加班时点击喝水打卡 +1
    @MainActor
    public func incrementTodayWaterCount() {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let key = "raina_water_count_\(fmt.string(from: Date()))"
        let next = UserDefaults.standard.integer(forKey: key) + 1
        UserDefaults.standard.set(next, forKey: key)
        dailyStatusVersion += 1
        SoundAndHapticManager.shared.triggerLightHaptic()
        showToast("💧 今日喝水 +1（累计已喝 \(next) 次）", durationSeconds: 3.5)
    }

    // MARK: - 下班确认（需求6）

    @MainActor
    public func confirmWorkOff(at time: Date = Date()) async {
        let record = WorkOffRecord(
            workOffTime: time,
            showerDelayMinutes: store.settings.showerDelayMinutesAfterWorkOff
        )
        store.workOffRecords.removeAll { Calendar.current.isDate($0.date, inSameDayAs: record.date) }
        store.workOffRecords.insert(record, at: 0)
        store.saveWorkOffRecords()
        dailyStatusVersion += 1

        // 立刻取消今天剩余的 21/22/23 点「下班了吗」定时询问通知
        reminderOrchestrator.cancelTodayWorkOffReminders()

        let report = DailyReportGenerator.generateTodayReport(
            store: store,
            scheduleManager: scheduleManager,
            nutritionEngine: nutritionEngine
        )
        await reminderOrchestrator.scheduleDailyProactiveMessages(
            settings: store.settings,
            reportText: report,
            isTodayWakeupConfirmed: isTodayWakeupConfirmed,
            isTodayWorkOffConfirmed: true
        )
        await reminderOrchestrator.scheduleShowerReminder(workOffRecord: record, reportText: report, settings: store.settings)
        if !isTodayAllMealsConfirmed {
            shouldShowEveningCaloriePrompt = true
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "辛苦啦宝贝！已记录 \(fmt.string(from: time)) 下班，今日不再重复询问下班，将在 \(fmt.string(from: record.showerReminderTime)) 提醒你洗澡并送上男友风晚报。"
    }

    // MARK: - 应用语音设置修改（需求8）

    private func applySettingUpdate(_ update: SettingUpdate) {
        switch update {
        case .reminderMode(let mode):
            store.settings.defaultReminderMode = mode
            assistantFeedback = "已将默认提醒方式切换为：\(mode.displayName)。"
        case .soundEnabled(let enabled):
            store.settings.soundEnabled = enabled
            assistantFeedback = enabled ? "已开启提醒音效。" : "已关闭提醒音效。"
        case .selectedSound(let sound):
            store.settings.selectedSound = sound
            SoundAndHapticManager.shared.previewSound(sound)
            assistantFeedback = "已将提示音切换为：\(sound.displayName)。"
        case .autoVibrateWhenSilent(let enabled):
            store.settings.autoVibrateWhenSilent = enabled
            assistantFeedback = enabled ? "已开启静音模式自动震动。" : "已关闭静音模式自动震动。"
        case .weekdayLeadMinutes(let mins):
            store.settings.weekdayLeadMinutes = mins
            assistantFeedback = "已将工作日默认提前提醒设为 \(mins) 分钟。"
        case .weekendLeadMinutes(let mins):
            store.settings.weekendLeadMinutes = mins
            assistantFeedback = "已将周末默认提前提醒设为 \(mins) 分钟。"
        case .toggleProactive(let key, let flag):
            switch key {
            case .scheduleDue: store.settings.enableScheduleDueReminder = flag
            case .wakeupMealAsk: store.settings.enableWakeupMealAsk = flag
            case .noonBreakfastAsk: store.settings.enableNoonBreakfastAsk = flag
            case .eatingWindowDeadline: store.settings.enableEatingWindowDeadlineReminder = flag
            case .workOffAndShower: store.settings.enableWorkOffAndShowerReminder = flag
            case .dailyReport23PM: store.settings.enableDailyReport23PM = flag
            case .extraProactiveMessages: store.settings.enableExtraProactiveMessages = flag
            }
            assistantFeedback = "已\(flag ? "开启" : "关闭")对应的主动提醒设置。"
        case .dailyCalorieTarget(let kcal):
            store.settings.dailyCalorieExpenditureTarget = kcal
            assistantFeedback = "已将每日目标消耗热量设为 \(kcal) 千卡。"
        case .eatingWindowHours(let hours):
            store.settings.eatingWindowHours = hours
            assistantFeedback = "已将进食时间窗设为 \(Int(hours)) 小时。"
        case .defaultWorkOffTime(let hour, let minute):
            store.settings.defaultWorkOffHour = hour
            store.settings.defaultWorkOffMinute = minute
            assistantFeedback = String(format: "已将默认下班时间设为 %02d:%02d。", hour, minute)
        case .showerDelayMinutes(let mins):
            store.settings.showerDelayMinutesAfterWorkOff = mins
            assistantFeedback = "已将下班后洗澡提醒间隔设为 \(mins) 分钟。"
        case .dailyReportTime(let hour, let minute):
            store.settings.dailyReportHour = hour
            store.settings.dailyReportMinute = minute
            assistantFeedback = String(format: "已将每日总结日报时间设为 %02d:%02d。", hour, minute)
        case .preferOnDeviceSpeech(let prefer):
            store.settings.preferOnDeviceSpeechRecognition = prefer
            assistantFeedback = prefer ? "已开启全离线设备端语音识别优先。" : "已允许在必要时回退系统语音识别。"
        }
        store.saveSettings()
    }
}
