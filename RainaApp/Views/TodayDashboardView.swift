import SwiftUI

struct TodayDashboardView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var plannedMealTime = Date()
    @State private var workOffTime = Date()
    @State private var showWorkOffPicker = false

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

                    // 起床后 30 分钟内主动询问卡片（需求5）
                    if coordinator.shouldShowWakeupMealPrompt {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("早安！检测到刚起床不久", systemImage: "sunrise.fill")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text("今天计划几点开始吃第一顿饭呢？我会据此计算 8 小时进食窗。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            HStack {
                                DatePicker("计划首餐", selection: $plannedMealTime, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                                Spacer()
                                Button("确认计划") {
                                    coordinator.nutritionEngine.setPlannedFirstMeal(time: plannedMealTime)
                                    coordinator.shouldShowWakeupMealPrompt = false
                                    if let deadline = coordinator.nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                                        Task {
                                            await coordinator.reminderOrchestrator.scheduleEatingWindowDeadlineReminder(
                                                deadline: deadline,
                                                settings: coordinator.store.settings
                                            )
                                        }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.orange)
                            }
                        }
                        .padding()
                        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                    }

                    // 睡眠 & 8小时进食窗摘要卡片
                    HStack(spacing: 12) {
                        sleepSummaryCard
                        eatingWindowCard
                    }

                    // 下班确认与洗澡提醒卡片（需求6）
                    workOffCard

                    // 今日日程时间轴
                    todayScheduleCard

                    // 23:00 日报预览卡片（需求3）
                    dailyReportPreviewCard
                }
                .padding()
            }
            .navigationTitle("Raina 今日")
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
                .foregroundStyle(.indigo)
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

    private var eatingWindowCard: some View {
        let plan = coordinator.nutritionEngine.todayPlan()
        let deadline = plan.eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours)
        let deficit = coordinator.nutritionEngine.calorieDeficit(on: Date())
        return VStack(alignment: .leading, spacing: 6) {
            Label("8h 进食窗", systemImage: "fork.knife")
                .font(.caption.bold())
                .foregroundStyle(.teal)
            if let deadline {
                Text("截止 \(formatTime(deadline))")
                    .font(.title2.bold())
            } else {
                Text("未开始")
                    .font(.title2.bold())
                    .foregroundStyle(.secondary)
            }
            Text("今日热量缺口 \(deficit) kcal")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var workOffCard: some View {
        let todayWorkOff = coordinator.store.workOffRecords.first { Calendar.current.isDateInToday($0.date) }
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("下班与洗漱提醒", systemImage: "briefcase.fill")
                    .font(.headline)
                if let record = todayWorkOff {
                    Text("已于 \(formatTime(record.workOffTime)) 下班 · \(formatTime(record.showerReminderTime)) 提醒洗澡")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("确认下班后，\(coordinator.store.settings.showerDelayMinutesAfterWorkOff) 分钟后自动提醒洗澡")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(todayWorkOff == nil ? "我下班了" : "修改") {
                workOffTime = Date()
                showWorkOffPicker = true
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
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
                            coordinator.scheduleManager.toggleComplete(id: item.id)
                        } label: {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isCompleted ? .green : .secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .strikethrough(item.isCompleted)
                                .font(.subheadline.weight(.medium))
                            Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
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
            Label("每日 23:00 总结日报预览", systemImage: "moon.stars.fill")
                .font(.headline)
                .foregroundStyle(.purple)
            Text(report)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}
