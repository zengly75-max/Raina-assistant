import SwiftUI

/// 每日晨间睡眠问候与进食起点确认弹窗（带即刻确认 + 自定义分钟推迟）
struct MorningGreetingSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var firstMealTime = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: Date()) ?? Date()
    @State private var customPostponeMinutes = 20

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text(DailyReportGenerator.generateMorningGreeting(sleep: coordinator.store.sleepSummaries.first))
                    .font(.body)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))

                DatePicker("今日进食起点时间", selection: $firstMealTime, displayedComponents: .hourAndMinute)
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                Button {
                    coordinator.nutritionEngine.setPlannedFirstMeal(time: firstMealTime)
                    coordinator.markTodayWakeupConfirmed()
                    if let deadline = coordinator.nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                        Task {
                            await coordinator.reminderOrchestrator.scheduleEatingWindowDeadlineReminder(
                                deadline: deadline,
                                settings: coordinator.store.settings
                            )
                        }
                    }
                    dismiss()
                } label: {
                    Text("✅ 确认进食起点（即刻安排 \(Int(coordinator.store.settings.eatingWindowHours))h 窗）")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(RainaTheme.primary)

                Button {
                    coordinator.markTodayWakeupConfirmed()
                    coordinator.showToast("☀️ 早安！已标记起床，今日不再重复询问", durationSeconds: 4.0)
                    dismiss()
                } label: {
                    Text("☀️ 我已经起床啦（暂不定首餐，今日不再问）")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(RainaTheme.sageGreen)

                HStack {
                    Text("自定义推迟")
                    TextField("20", value: $customPostponeMinutes, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 60)
                        .textFieldStyle(.roundedBorder)
                    Text("分钟")
                    Spacer()
                    Button("⏰ 推迟") {
                        let mins = max(1, customPostponeMinutes)
                        Task {
                            await coordinator.reminderOrchestrator.scheduleWakeupMealAsk(
                                wakeTime: Date().addingTimeInterval(TimeInterval((mins - 20) * 60)),
                                settings: coordinator.store.settings
                            )
                        }
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                Spacer()
            }
            .padding()
            .navigationTitle("🌤️ 晨间问候")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// 男友口吻洗澡提醒与总结晚报弹窗（带即刻去洗澡 + 自定义分钟推迟）
struct BathAndBoyfriendReportSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var customPostponeMinutes = 15

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    let report = DailyReportGenerator.generateTodayReport(
                        store: coordinator.store,
                        scheduleManager: coordinator.scheduleManager,
                        nutritionEngine: coordinator.nutritionEngine
                    )

                    Text(report)
                        .font(.body)
                        .lineSpacing(6)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))

                    Button {
                        if let idx = coordinator.store.workOffRecords.firstIndex(where: { Calendar.current.isDateInToday($0.date) }) {
                            coordinator.store.workOffRecords[idx].showerCompleted = true
                            coordinator.store.saveWorkOffRecords()
                        }
                        SoundAndHapticManager.shared.triggerLightHaptic()
                        dismiss()
                    } label: {
                        Text("🛁 现在就去洗澡（即刻执行）")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(RainaTheme.warmAccent)

                    HStack {
                        Text("自定义推迟")
                        TextField("15", value: $customPostponeMinutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 60)
                            .textFieldStyle(.roundedBorder)
                        Text("分钟")
                        Spacer()
                        Button("⏰ 推迟") {
                            let mins = max(1, customPostponeMinutes)
                            let newRecord = WorkOffRecord(
                                workOffTime: Date(),
                                showerDelayMinutes: mins
                            )
                            Task {
                                await coordinator.reminderOrchestrator.scheduleShowerReminder(
                                    workOffRecord: newRecord,
                                    reportText: report,
                                    settings: coordinator.store.settings
                                )
                            }
                            dismiss()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                .padding()
            }
            .navigationTitle("🌙 男友风洗澡晚报")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// 日程到计划结束时间的主动确认弹窗（支持自选实际完成时间或默认刚刚完成 / 自定义推迟 / 取消计划）
struct ScheduleEndCheckSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    let item: ScheduleItem
    @State private var extraMinutesText = "15"
    @State private var completedAt = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("📋 「\(item.title)」到计划结束时间啦")
                            .font(.headline)
                        Text("这个计划完成了吗？如果不是刚刚完成的，可以在下方选实际完成时间，方便准确统计你的真实专注耗时～")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RainaTheme.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))

                    // 实际完成时间选择（默认刚刚完成 + 快捷选项）
                    VStack(alignment: .leading, spacing: 10) {
                        DatePicker("实际完成时间", selection: $completedAt, displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline.weight(.medium))

                        HStack(spacing: 8) {
                            quickFinishButton("刚刚") { completedAt = Date() }
                            quickFinishButton("原计划结束") { completedAt = item.endDate }
                            quickFinishButton("10分钟前") { completedAt = Date().addingTimeInterval(-600) }
                            quickFinishButton("30分钟前") { completedAt = Date().addingTimeInterval(-1800) }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                    Button {
                        Task {
                            if !item.isCompleted {
                                await coordinator.toggleScheduleComplete(id: item.id, completedAt: completedAt)
                            }
                            dismiss()
                        }
                    } label: {
                        Text("✅ 确认已完成（同步桌面日历 ✅）")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(RainaTheme.sageGreen)

                    HStack {
                        Text("没完成，推迟")
                        TextField("15", text: $extraMinutesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 60)
                            .textFieldStyle(.roundedBorder)
                        Text("分钟")
                        Spacer()
                        Button("⏰ 推迟") {
                            let mins = max(1, Int(extraMinutesText.trimmingCharacters(in: .whitespaces)) ?? 15)
                            Task {
                                await coordinator.postponeScheduleEndTime(id: item.id, extraMinutes: mins)
                                dismiss()
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                    Button(role: .destructive) {
                        coordinator.cancelSchedulePlan(id: item.id)
                        dismiss()
                    } label: {
                        Text("🗑️ 取消这个计划（从日程和日历移除）")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
            }
            .navigationTitle("计划完成确认")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func quickFinishButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RainaTheme.primary.opacity(0.12), in: Capsule())
            .foregroundStyle(RainaTheme.primary)
    }
}

/// 日程开始/瞬间行为提醒弹窗（瞬间：即刻完成/自定义推迟；计时：开始计时/自定义推迟/取消）
struct ScheduleStartActionSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    let item: ScheduleItem
    @State private var postponeText = "10"

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.kind == .instant ? "⚡ 瞬间提醒：\(item.title)" : "⏱️ 准备开始：\(item.title)")
                        .font(.headline)
                    Text(item.kind == .instant
                         ? "这是一个瞬间行为，点「即刻完成」将直接打勾并同步桌面日历。"
                         : "这是一个计时任务（计划 \(item.plannedDurationMinutes) 分钟），点「开始计时」记录真实开始时间。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RainaTheme.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))

                if item.kind == .instant {
                    Button {
                        Task {
                            if !item.isCompleted {
                                await coordinator.toggleScheduleComplete(id: item.id)
                            }
                            dismiss()
                        }
                    } label: {
                        Text("✅ 即刻完成（同步桌面日历 ✅）")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(RainaTheme.sageGreen)
                } else {
                    let isDelayedOrOverdue = item.delayCount > 0 || item.isRolledOverPending || Date() >= item.startDate
                    if !isDelayedOrOverdue {
                        Button {
                            coordinator.acknowledgeStartOnTime(id: item.id)
                            dismiss()
                        } label: {
                            Text("👌 知道了，按原计划按时开始")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(RainaTheme.sageGreen)
                    }

                    Button {
                        coordinator.reminderOrchestrator.stopBurstRemindersOnly(for: item.id)
                        coordinator.startTimedTask(id: item.id)
                        dismiss()
                    } label: {
                        Text("▶️ 现在开始计时")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(RainaTheme.primary)
                }

                HStack {
                    Text("推迟")
                    TextField("10", text: $postponeText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 60)
                        .textFieldStyle(.roundedBorder)
                    Text("分钟")
                    Spacer()
                    Button("⏰ 延迟") {
                        let mins = max(1, Int(postponeText.trimmingCharacters(in: .whitespaces)) ?? 10)
                        Task {
                            await coordinator.postponeFromReminder(id: item.id, delayMinutes: mins)
                        }
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .background(RainaTheme.softCard, in: RoundedRectangle(cornerRadius: 14))

                Button(role: .destructive) {
                    coordinator.cancelSchedulePlan(id: item.id)
                    dismiss()
                } label: {
                    Text("🗑️ 取消计划")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)

                Spacer()
            }
            .padding()
            .navigationTitle(item.kind == .instant ? "瞬间提醒" : "任务开始")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
