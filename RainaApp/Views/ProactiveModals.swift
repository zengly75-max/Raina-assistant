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
                    Text("✅ 确认进食起点（即刻安排 8h 窗）")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)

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
                    .tint(.purple)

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

/// 日程到计划结束时间的主动确认弹窗（已完成 / 自定义推迟完成时间 / 取消计划）
struct ScheduleEndCheckSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    let item: ScheduleItem
    @State private var extraMinutes = 15

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("📋 「\(item.title)」到计划结束时间啦")
                        .font(.headline)
                    Text("这个计划完成了吗？完成会自动在桌面日历打上 ✅，没完成可以灵活推迟或直接取消。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))

                Button {
                    Task {
                        if !item.isCompleted {
                            await coordinator.toggleScheduleComplete(id: item.id)
                        }
                        dismiss()
                    }
                } label: {
                    Text("✅ 完成了！（同步桌面日历加 ✅）")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                HStack {
                    Text("没完成，推迟")
                    TextField("15", value: $extraMinutes, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 60)
                        .textFieldStyle(.roundedBorder)
                    Text("分钟")
                    Spacer()
                    Button("⏰ 推迟") {
                        Task {
                            await coordinator.postponeScheduleEndTime(id: item.id, extraMinutes: max(1, extraMinutes))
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

                Spacer()
            }
            .padding()
            .navigationTitle("计划完成确认")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
