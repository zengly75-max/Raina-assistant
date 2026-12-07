import Foundation
import Observation

/// 待用户决策的日程冲突请求
public struct PendingScheduleConflictResolution: Identifiable {
    public let id = UUID()
    public let candidate: ScheduleItem
    public let conflicts: [ScheduleConflict]
    public let suggestedStartDate: Date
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
    /// 保留兼容字段
    public var shouldShowWakeupMealPrompt: Bool = false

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
                        // 知道了，按原计划时间按时开始：立即停止后续连环震动/提醒，不改时间
                        self.reminderOrchestrator.stopBurstRemindersOnly(for: uuid)
                        self.showToast("👌 收到，保持「\(item.title)」按原计划时间开始")
                    case "ACTION_TIMED_START":
                        self.reminderOrchestrator.stopBurstRemindersOnly(for: uuid)
                        self.startTimedTask(id: uuid)
                    case "ACTION_SNOOZE_CUSTOM":
                        let mins = max(1, Int(userInputText ?? "") ?? 15)
                        if let updated = self.scheduleManager.postponeSchedule(id: uuid, delaySeconds: TimeInterval(mins * 60), newStartDate: nil) {
                            _ = await self.reminderOrchestrator.scheduleReminder(for: updated, settings: self.store.settings)
                        }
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
                self.shouldShowMorningGreetingModal = true
            } else if identifier.contains("shower") || identifier.contains("23pm") {
                self.shouldShowBathReportModal = true
            } else if identifier.contains("workoff") {
                self.shouldShowEveningCaloriePrompt = true
            }
        }
    }

    // MARK: - 启动初始化

    @MainActor
    public func onAppAppear() async {
        _ = await reminderOrchestrator.requestNotificationPermission()
        _ = await reminderOrchestrator.requestCalendarPermission()
        await syncHealthSleepData()
        await refreshDailyProactiveSchedules()
        checkAutoPresentMorningOrEveningModal()
    }

    /// 打开 App 时按时段自动弹出晨间问候或晚间男友风晚报（无需用户手动找按钮点）
    @MainActor
    private func checkAutoPresentMorningOrEveningModal() {
        let hour = Calendar.current.component(.hour, from: Date())
        let todayKey = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .none)
        if store.settings.enableWakeupMealAsk,
           (5...12).contains(hour),
           nutritionEngine.todayPlan().plannedFirstMealTime == nil {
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

            if let todaySleep = summaries.first,
               nutritionEngine.todayPlan().plannedFirstMealTime == nil {
                shouldShowMorningGreetingModal = true
                if let wake = todaySleep.wakeTime {
                    await reminderOrchestrator.scheduleWakeupMealAsk(wakeTime: wake, settings: store.settings)
                }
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
        await reminderOrchestrator.scheduleDailyProactiveMessages(settings: store.settings, reportText: report)
    }

    // MARK: - 执行语音或文本指令

    @MainActor
    public func handleCommand(_ text: String) async {
        let intent = VoiceCommandParser.parse(text, defaultDurationMinutes: store.settings.defaultDurationMinutes)
        switch intent {
        case .createSchedules(let items):
            await processNewSchedules(items)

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
            if let updated = scheduleManager.postponeSchedule(id: target.id, delaySeconds: delaySeconds, newStartDate: newDate) {
                reminderOrchestrator.cancelScheduleReminder(for: target)
                let newId = await reminderOrchestrator.scheduleReminder(for: updated, settings: store.settings)
                if let newId {
                    var copy = updated
                    copy.appleCalendarEventId = newId
                    scheduleManager.updateSchedule(copy)
                }
                let fmt = DateFormatter()
                fmt.dateFormat = "MM-dd HH:mm"
                let verb = (delaySeconds ?? 1) < 0 ? "提前" : "推迟"
                assistantFeedback = "✅ 已将「\(updated.title)」\(verb)到 \(fmt.string(from: updated.startDate))，并同步苹果日历。"
            }

        case .editSchedule(let keyword, let newTitle, let newDate, let newDurationSeconds):
            guard var target = scheduleManager.findSchedule(matching: keyword, fullText: text) else {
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
            let conflicts = scheduleManager.detectConflicts(for: target, excludingId: target.id)
            if conflicts.isEmpty {
                scheduleManager.updateSchedule(target)
                _ = await reminderOrchestrator.scheduleReminder(for: target, settings: store.settings)
                assistantFeedback = "✅ 已更新日程「\(target.title)」（计划时长 \(target.plannedDurationMinutes) 分钟）。"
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
            shouldShowWakeupMealPrompt = false
            if let deadline = nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: store.settings.eatingWindowHours) {
                await reminderOrchestrator.scheduleEatingWindowDeadlineReminder(deadline: deadline, settings: store.settings)
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                assistantFeedback = "已记录今日计划首餐时间 \(fmt.string(from: time))，8 小时进食窗预计截止到 \(fmt.string(from: deadline))。"
            }

        case .logMeal(let mealType, let foodDesc, let timestamp):
            let record = nutritionEngine.logMeal(mealType: mealType, foodDescription: foodDesc, timestamp: timestamp)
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

    /// 计时任务：记录实际开始时间（用于统计任务真实耗时与效率）
    @MainActor
    public func startTimedTask(id: UUID) {
        guard let idx = store.schedules.firstIndex(where: { $0.id == id }) else { return }
        store.schedules[idx].actualStartTime = Date()
        store.schedules[idx].actualEndTime = nil
        store.schedules[idx].updatedAt = Date()
        store.saveSchedules()
        SoundAndHapticManager.shared.triggerLightHaptic()
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "▶️ 「\(store.schedules[idx].title)」已于 \(fmt.string(from: Date())) 开始计时，加油！"
    }

    /// 切换日程完成状态：清除锁屏未读旧提醒、同步苹果日历打勾 ✅，并弹出 5 秒完成反馈
    @MainActor
    public func toggleScheduleComplete(id: UUID) async {
        scheduleManager.toggleComplete(id: id)
        if let idx = store.schedules.firstIndex(where: { $0.id == id }) {
            let now = Date()
            if store.schedules[idx].isCompleted {
                if store.schedules[idx].kind == .timedTask {
                    if store.schedules[idx].actualStartTime == nil {
                        store.schedules[idx].actualStartTime = min(store.schedules[idx].startDate, now)
                    }
                    store.schedules[idx].actualEndTime = now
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
                showToast("✅ 已完成「\(updated.title)」\(calNote)", durationSeconds: 5.0)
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
            let defLead = Double(store.settings.defaultLeadMinutes(for: item.startDate))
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

        let report = DailyReportGenerator.generateTodayReport(
            store: store,
            scheduleManager: scheduleManager,
            nutritionEngine: nutritionEngine
        )
        await reminderOrchestrator.scheduleShowerReminder(workOffRecord: record, reportText: report, settings: store.settings)
        shouldShowEveningCaloriePrompt = true
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        assistantFeedback = "辛苦啦宝贝！已记录 \(fmt.string(from: time)) 下班，将在 \(fmt.string(from: record.showerReminderTime)) 提醒你洗澡并送上男友风晚报。"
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
