import SwiftUI

struct TodayDashboardView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var plannedMealTime = Date()
    @State private var workOffTime = Date()
    @State private var showWorkOffPicker = false
    @State private var editingScheduleItem: ScheduleItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 离线隐私状态条
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(.green)
                        Text("全离线隐私模式 · 数据仅存于本机")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // 睡眠 & 8小时进食窗摘要卡片
                    HStack(spacing: 12) {
                        sleepSummaryCard
                            .onTapGesture {
                                coordinator.shouldShowMorningGreetingModal = true
                            }
                        eatingWindowCard
                    }

                    // 仅工作日显示：18点前“努力搬砖中”，18点后“辛苦啦，下班了吗？”；周末自动隐藏
                    if !isWeekendToday {
                        workOffCard
                    }

                    // 今日日程时间轴
                    todayScheduleCard

                    // 男友口吻晚报预览卡片（需求3）
                    dailyReportPreviewCard
                }
                .padding()
                .padding(.bottom, 76)
            }
            .navigationTitle("Raina 今日")
            .sheet(item: $editingScheduleItem) { item in
                ScheduleEditorSheet(initialItem: item) { updated in
                    coordinator.scheduleManager.updateSchedule(updated)
                    Task {
                        _ = await coordinator.reminderOrchestrator.scheduleReminder(for: updated, settings: coordinator.store.settings)
                    }
                }
            }
            .sheet(isPresented: $showWorkOffPicker) {
                NavigationStack {
                    Form {
                        DatePicker("确认下班时间", selection: $workOffTime, displayedComponents: .hourAndMinute)
                    }
                    .navigationTitle("记录下班时间")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("确认") {
                                Task {
                                    await coordinator.confirmWorkOff(at: workOffTime)
                                    showWorkOffPicker = false
                                }
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showWorkOffPicker = false }
                        }
                    }
                }
                .presentationDetents([.height(260)])
            }
        }
    }

    private var sleepSummaryCard: some View {
        let latestSleep = coordinator.store.sleepSummaries.first
        return VStack(alignment: .leading, spacing: 6) {
            Label("昨晚睡眠", systemImage: "bed.double.fill")
                .font(.caption.bold())
                .foregroundStyle(RainaTheme.secondary)
            if let sleep = latestSleep {
                Text(String(format: "%.1f 小时", Double(sleep.totalSleepMinutes) / 60.0))
                    .font(.title2.bold())
                Text("深睡 \(sleep.deepSleepMinutes)m · 浅睡 \(sleep.lightSleepMinutes)m")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("暂无数据")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("点击健康页同步苹果健康")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var isWeekendToday: Bool {
        let wd = Calendar.current.component(.weekday, from: Date())
        return wd == 1 || wd == 7
    }

    private var eatingWindowCard: some View {
        let plan = coordinator.nutritionEngine.todayPlan()
        let deadline = plan.eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours)
        let intake = coordinator.nutritionEngine.totalCalories(on: Date())
        return VStack(alignment: .leading, spacing: 6) {
            Label("8h 进食窗", systemImage: "fork.knife")
                .font(.caption.bold())
                .foregroundStyle(RainaTheme.sageGreen)
            if let deadline {
                Text("截止 \(formatTime(deadline))")
                    .font(.title2.bold())
            } else {
                Text("未开始")
                    .font(.title2.bold())
                    .foregroundStyle(.secondary)
            }
            Text("今日约 \(intake) / \(coordinator.store.settings.dailyCalorieMin)-\(coordinator.store.settings.dailyCalorieMax) 大卡")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var workOffCard: some View {
        let todayWorkOff = coordinator.store.workOffRecords.first { Calendar.current.isDateInToday($0.date) }
        let curHour = Calendar.current.component(.hour, from: Date())
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                if curHour < 18 && todayWorkOff == nil {
                    Label("努力搬砖中 🧱", systemImage: "cup.and.saucer.fill")
                        .font(.headline)
                    Text("认真工作的宝贝最棒啦，记得多喝温水，18 点后再来看下班～")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Label("辛苦啦，下班了吗？", systemImage: "briefcase.fill")
                        .font(.headline)
                    if let record = todayWorkOff {
                        Text("已于 \(formatTime(record.workOffTime)) 下班 · \(formatTime(record.showerReminderTime)) 洗澡晚报")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("21:00 起每小时主动问下班，下班 \(coordinator.store.settings.showerDelayMinutesAfterWorkOff) 分钟后喊你洗澡")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if curHour < 18 && todayWorkOff == nil {
                Button("喝水打卡 💧") {
                    SoundAndHapticManager.shared.triggerLightHaptic()
                }
                .buttonStyle(.borderedProminent)
                .tint(RainaTheme.sageGreen)
            } else {
                Button(todayWorkOff == nil ? "我下班了" : "修改") {
                    workOffTime = Date()
                    showWorkOffPicker = true
                }
                .buttonStyle(.borderedProminent)
                .tint(RainaTheme.primary)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var todayScheduleCard: some View {
        let items = coordinator.scheduleManager.schedules(on: Date())
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("今日日程 (\(items.count))", systemImage: "checklist")
                    .font(.headline)
                Spacer()
            }
            if items.isEmpty {
                Text("今天暂无日程，点击右下角麦克风说出安排吧~")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(items) { item in
                    HStack {
                        Button {
                            Task { await coordinator.toggleScheduleComplete(id: item.id) }
                        } label: {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isCompleted ? .green : .secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.title)
                                    .strikethrough(item.isCompleted)
                                    .font(.subheadline.weight(.medium))
                                Text(item.kind == .instant ? "⚡ 瞬间" : "⏱️ 计时")
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background((item.kind == .instant ? RainaTheme.sageGreen : RainaTheme.primary).opacity(0.15), in: Capsule())
                            }
                            if item.isCompleted {
                                if item.kind == .timedTask, let actualMins = item.actualDurationMinutes {
                                    Text("✅ 已完成 · 实耗 \(actualMins)m（计划 \(item.plannedDurationMinutes)m）")
                                        .font(.caption)
                                        .foregroundStyle(RainaTheme.sageGreen)
                                } else {
                                    Text("✅ 已完成")
                                        .font(.caption)
                                        .foregroundStyle(RainaTheme.sageGreen)
                                }
                            } else if item.kind == .instant {
                                Text("提醒时间 \(formatTime(item.startDate))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else if let startedAt = item.actualStartTime {
                                Text("进行中（\(formatTime(startedAt)) 开始）· 计划 \(item.plannedDurationMinutes)m")
                                    .font(.caption)
                                    .foregroundStyle(RainaTheme.warmAccent)
                            } else {
                                Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))（计划 \(item.plannedDurationMinutes)m）")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingScheduleItem = item
                        }
                        Spacer()
                        if !item.isCompleted && item.kind == .timedTask && item.actualStartTime == nil {
                            Button("▶️ 开始") {
                                coordinator.startTimedTask(id: item.id)
                            }
                            .font(.caption2.bold())
                            .buttonStyle(.bordered)
                            .tint(RainaTheme.primary)
                        } else if !item.isCompleted && item.kind == .instant {
                            Button("即刻完成") {
                                Task { await coordinator.toggleScheduleComplete(id: item.id) }
                            }
                            .font(.caption2.bold())
                            .buttonStyle(.bordered)
                            .tint(RainaTheme.sageGreen)
                        }
                        if item.allowOverlapConfirmed {
                            Text("并行")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.orange.opacity(0.15), in: Capsule())
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var dailyReportPreviewCard: some View {
        let report = DailyReportGenerator.generateTodayReport(
            store: coordinator.store,
            scheduleManager: coordinator.scheduleManager,
            nutritionEngine: coordinator.nutritionEngine
        )
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("男友风洗澡晚报预览", systemImage: "moon.stars.fill")
                    .font(.headline)
                    .foregroundStyle(RainaTheme.warmAccent)
                Spacer()
                Button("弹窗查看") {
                    coordinator.shouldShowBathReportModal = true
                }
                .font(.caption)
                .foregroundStyle(RainaTheme.primary)
            }
            Text(report)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RainaTheme.sand.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}
