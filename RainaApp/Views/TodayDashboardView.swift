import SwiftUI

struct TodayDashboardView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var plannedMealTime = Date()
    @State private var workOffTime = Date()
    @State private var showWorkOffPicker = false
    @State private var editingScheduleItem: ScheduleItem?
    @State private var swipedOverdueItemId: UUID?
    @State private var relaxIdeaIndex: Int = Calendar.current.component(.day, from: Date()) % 8

    private let relaxIdeas: [String] = [
        "点上香薰泡个 15 分钟热水澡，放空大脑 🛁",
        "做 10 分钟肩颈拉伸 + 靠墙站立，卸掉一天紧绷 🧘‍♀️",
        "敷一片补水面膜，配一杯温热洋甘菊花茶 🍵",
        "听几首慵懒爵士乐，窝在沙发看半集轻松下饭剧 🎵",
        "出门散步 15 分钟吹吹晚风，顺便看看夜色 🌙",
        "用热水泡泡脚 15 分钟，提前准备软乎乎入睡 🫧",
        "翻几页喜欢的闲书，给眼睛和情绪放个小假 📖",
        "整理一下明天要穿的衣服，然后早点钻被窝 ✨"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 离线隐私状态条 + 每日莫兰迪主题色名
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(RainaTheme.sageGreen)
                        Text("全离线隐私")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Menu {
                            Button("✨ 恢复每日自动轮换（9天不重复）") {
                                coordinator.store.settings.manualThemeIndex = nil
                                RainaTheme.manualOverrideIndex = nil
                                coordinator.store.saveSettings()
                                coordinator.showToast("🎨 已恢复 9 天自动换肤：\(RainaTheme.todayPalette.name)", durationSeconds: 4.0)
                            }
                            Divider()
                            ForEach(RainaTheme.allPalettes) { p in
                                Button("\(p.emoji) \(p.id + 1). \(p.name)") {
                                    coordinator.store.settings.manualThemeIndex = p.id
                                    RainaTheme.manualOverrideIndex = p.id
                                    coordinator.store.saveSettings()
                                    coordinator.showToast("\(p.emoji) 已切换主题：\(p.name)", durationSeconds: 4.0)
                                }
                            }
                        } label: {
                            Text("\(RainaTheme.todayPalette.emoji) \(RainaTheme.todayPalette.name) ▾")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(RainaTheme.primary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // 今日公历 · 星期 · 农历 · 二十四节气 · 老黄历宜忌卡片
                    dailyAlmanacCard

                    // 睡眠 & 8小时进食窗摘要卡片（点击分别直达睡眠统计 / 热量统计）
                    HStack(spacing: 12) {
                        sleepSummaryCard
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                            .onTapGesture {
                                SoundAndHapticManager.shared.triggerLightHaptic()
                                coordinator.openHealthSection(.sleepStats)
                            }
                        eatingWindowCard
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                            .onTapGesture {
                                SoundAndHapticManager.shared.triggerLightHaptic()
                                coordinator.openHealthSection(.calorieStats)
                            }
                    }

                    // 全时段智能状态栏：09-21上班中 / 21后努力加班 / 确认下班后花样放松 / 23点后夜深了+饼图简洁晚报
                    workOffCard

                    // 今日日程时间轴
                    todayScheduleCard
                }
                .padding()
                .padding(.bottom, 76)
            }
            .background(RainaTheme.pageBackgroundGradient.ignoresSafeArea())
            .navigationTitle("Raina 今日")
            .sheet(item: $editingScheduleItem) { item in
                ScheduleEditorSheet(initialItem: item) { updated in
                    Task {
                        await coordinator.updateScheduleAndSync(updated)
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

    private var dailyAlmanacCard: some View {
        let info = ChineseAlmanacHelper.info(for: Date())
        let palette = RainaTheme.todayPalette
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Text(palette.mascot)
                    .font(.system(size: 28))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(RainaTheme.primary.opacity(0.22), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(info.solarDateText)
                            .font(.headline.bold())
                            .foregroundStyle(.primary)
                        Text(info.weekdayText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RainaTheme.primary)
                    }
                    Text(info.lunarText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(info.solarTermText)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(RainaTheme.primary.opacity(0.14), in: Capsule())
                        .foregroundStyle(RainaTheme.primary)
                    Text("\(palette.sticker) 黄历·\(info.jianChuName)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Divider().opacity(0.5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    Text("宜")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(RainaTheme.sageGreen, in: Circle())
                    Text(info.yiText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                }
                HStack(alignment: .top, spacing: 6) {
                    Text("忌")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(RainaTheme.warmAccent, in: Circle())
                    Text(info.jiText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(RainaTheme.cardBorder, lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [RainaTheme.primary, RainaTheme.warmAccent],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 3.5)
                .padding(.vertical, 14)
                .padding(.leading, 4)
        }
    }

    private var sleepSummaryCard: some View {
        let latestSleep = coordinator.store.sleepSummaries.first
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("昨晚睡眠", systemImage: "bed.double.fill")
                    .font(.caption.bold())
                    .foregroundStyle(RainaTheme.secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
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
                Text("点击查看睡眠统计与检测")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(RainaTheme.cardBorder, lineWidth: 1)
        )
    }

    private var isWeekendToday: Bool {
        let wd = Calendar.current.component(.weekday, from: Date())
        return wd == 1 || wd == 7
    }

    private var eatingWindowCard: some View {
        let plan = coordinator.nutritionEngine.todayPlan()
        let deadline = plan.eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours)
        let intake = coordinator.nutritionEngine.totalCalories(on: Date())
        let windowHoursInt = Int(coordinator.store.settings.eatingWindowHours)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("\(windowHoursInt)h 进食窗", systemImage: "fork.knife")
                    .font(.caption.bold())
                    .foregroundStyle(RainaTheme.sageGreen)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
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
        .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(RainaTheme.cardBorder, lineWidth: 1)
        )
    }

    private var workOffCard: some View {
        let todayWorkOff = coordinator.store.workOffRecords.first { Calendar.current.isDateInToday($0.date) }
        let curHour = Calendar.current.component(.hour, from: Date())
        let waterCount = coordinator.todayWaterCount

        // 23:00 及之后（或凌晨 00:00~08:59）切换为「夜深了 · 简洁饼图晚报」
        if curHour >= 23 || curHour < 9 {
            let breakdown = DailyReportGenerator.computeTaskBreakdown(
                store: coordinator.store,
                scheduleManager: coordinator.scheduleManager,
                nutritionEngine: coordinator.nutritionEngine
            )
            return AnyView(
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("🌙 夜深了 · 今日简洁晚报", systemImage: "moon.stars.fill")
                            .font(.headline)
                            .foregroundStyle(RainaTheme.primary)
                        Spacer()
                        Button("详情") {
                            coordinator.shouldShowBathReportModal = true
                        }
                        .font(.caption.bold())
                        .foregroundStyle(RainaTheme.primary)
                    }

                    HStack(spacing: 16) {
                        DailyBreakdownPieChart(breakdown: breakdown)
                            .frame(width: 82, height: 82)

                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 12) {
                                legendDot(color: Color(red: 0.18, green: 0.62, blue: 0.46), text: "准时 \(breakdown.onTime)")
                                legendDot(color: Color(red: 0.12, green: 0.64, blue: 0.69), text: "提前 \(breakdown.early)")
                            }
                            HStack(spacing: 12) {
                                legendDot(color: Color(red: 0.88, green: 0.48, blue: 0.18), text: "延迟 \(breakdown.delayed)")
                                legendDot(color: Color(red: 0.84, green: 0.27, blue: 0.31), text: "逾期 \(breakdown.overdue)")
                            }
                            Text("💧 今日喝水 \(breakdown.waterCount) 次 · 共 \(breakdown.total) 项日程")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    Text("💡 \(breakdown.conciseTomorrowTip)")
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RainaTheme.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                }
                .padding()
                .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(RainaTheme.cardBorder, lineWidth: 1)
                )
            )
        }

        // 仅工作日已确认下班（且在 23 点前）：显示「下班啦～推荐花样放松活动」
        if !isWeekendToday, let record = todayWorkOff {
            let idea = relaxIdeas[relaxIdeaIndex % relaxIdeas.count]
            return AnyView(
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("🎉 下班啦～好好放松一下", systemImage: "sparkles")
                            .font(.headline)
                            .foregroundStyle(RainaTheme.primary)
                        Spacer()
                        Button("换一个 🎲") {
                            relaxIdeaIndex = (relaxIdeaIndex + 1) % relaxIdeas.count
                            SoundAndHapticManager.shared.triggerLightHaptic()
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                        .tint(RainaTheme.primary)
                    }
                    Text("推荐放松：\(idea)")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text("已于 \(formatTime(record.workOffTime)) 下班 · 💧 今日已喝水 \(waterCount) 次")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(RainaTheme.cardBorder, lineWidth: 1)
                )
            )
        }

        // 09:00 ~ 20:59 默认「上班中」；21:00 ~ 22:59 未下班为「努力加班中」；周末始终「周末慢享时光」
        let isOvertimeWork = !isWeekendToday && curHour >= 21
        let titleText = isWeekendToday ? "🌿 周末慢享时光" : (isOvertimeWork ? "🔥 努力加班中" : "💼 上班中")
        let subText = isWeekendToday
            ? "周末好好充电，记得多喝温水哦 · 今日已喝 \(waterCount) 次"
            : (isOvertimeWork
                ? "21 点后还在坚持的你辛苦啦！记得补水 · 今日已喝 \(waterCount) 次"
                : "9:00-21:00 专注时段，累了喝口水歇一歇 · 今日已喝 \(waterCount) 次")

        return AnyView(
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(titleText)
                            .font(.headline)
                            .foregroundStyle(isOvertimeWork ? RainaTheme.warmAccent : .primary)
                        Text(subText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button {
                        coordinator.incrementTodayWaterCount()
                    } label: {
                        Label("喝水 +1（\(waterCount)）", systemImage: "drop.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(RainaTheme.sageGreen)

                    if !isWeekendToday {
                        Button {
                            workOffTime = Date()
                            showWorkOffPicker = true
                        } label: {
                            Label("我下班了", systemImage: "figure.walk")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(RainaTheme.primary)
                    }
                    Spacer()
                }
            }
            .padding()
            .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(RainaTheme.cardBorder, lineWidth: 1)
            )
        )
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption2).foregroundStyle(.primary)
        }
    }

    private var todayScheduleCard: some View {
        let items = coordinator.scheduleManager.schedules(on: Date())
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("今日日程 (\(items.count))", systemImage: "checklist")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    CompletedHistoryView()
                } label: {
                    HStack(spacing: 3) {
                        Text("历史已完成")
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(RainaTheme.primary)
                }
            }
            if items.isEmpty {
                Text("今天暂无日程，点击右下角麦克风说出安排吧~")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(items) { item in
                    let now = Date()
                    let isPendingRollover = item.isRolledOverPending && !item.isCompleted
                    let overdueMins = item.overdueMinutes(at: now)
                    let isOverdueNotStarted = !item.isCompleted && item.actualStartTime == nil && (overdueMins != nil) && !isPendingRollover
                    let isInProgress = !item.isCompleted && item.actualStartTime != nil
                    let isNotStartedOnTime = !item.isCompleted && item.actualStartTime == nil && !isPendingRollover && !isOverdueNotStarted
                    let overtimeMins = item.overtimeMinutes(at: now)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Button {
                                Task { await coordinator.toggleScheduleComplete(id: item.id) }
                            } label: {
                                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isCompleted ? RainaTheme.sageGreen : .secondary)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    let catRGB = item.category.rgbTuple
                                    let catColor = Color(red: catRGB.r, green: catRGB.g, blue: catRGB.b)
                                    Circle()
                                        .fill(catColor)
                                        .frame(width: 7, height: 7)
                                    Text(item.title)
                                        .strikethrough(item.isCompleted)
                                        .font(.subheadline.weight(.medium))
                                    Text(item.category.displayName)
                                        .font(.system(size: 10, weight: .medium))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(catColor.opacity(0.15), in: Capsule())
                                        .foregroundStyle(catColor)
                                    if let recText = item.recurrenceBadgeText {
                                        Text("🔁 \(recText)")
                                            .font(.caption2)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(RainaTheme.primary.opacity(0.14), in: Capsule())
                                            .foregroundStyle(RainaTheme.primary)
                                    }
                                    if item.delayCount > 0 {
                                        Text("已延迟\(item.delayCount)次")
                                            .font(.caption2)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.orange.opacity(0.16), in: Capsule())
                                            .foregroundStyle(.orange)
                                    }
                                }

                                if item.isCompleted {
                                    if item.kind == .timedTask, let actualMins = item.actualDurationMinutes {
                                        let overText = overtimeMins.map { " · 超时\($0)m" } ?? ""
                                        Text("✅ 已完成 · 实耗 \(actualMins)m（计划 \(item.plannedDurationMinutes)m）\(overText) · 点击修正耗时")
                                            .font(.caption)
                                            .foregroundStyle(overtimeMins != nil ? RainaTheme.warmAccent : RainaTheme.sageGreen)
                                    } else {
                                        Text("✅ 已完成 · 点击修正记录")
                                            .font(.caption)
                                            .foregroundStyle(RainaTheme.sageGreen)
                                    }
                                } else if isPendingRollover {
                                    let origStr = formatTime(item.initialPlannedStartDate ?? item.startDate)
                                    Text("📌 昨日逾期待处理（原 \(origStr)→今日00:00）")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.red)
                                } else if let overStart = overdueMins, isOverdueNotStarted {
                                    if let orig = item.initialPlannedStartDate, abs(orig.timeIntervalSince(item.startDate)) >= 60 {
                                        Text("⏰ 逾期 \(overStart) 分钟未开始，\(formatTime(orig))→\(formatTime(item.startDate))")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.red)
                                    } else {
                                        Text("⏰ 逾期 \(overStart) 分钟未开始（原 \(formatTime(item.startDate))）")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.red)
                                    }
                                } else if let startedAt = item.actualStartTime {
                                    if let overEnd = overtimeMins {
                                        Text("⚠️ 进行中 · 已超时 \(overEnd) 分钟（\(formatTime(startedAt)) 开始）")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.red)
                                    } else {
                                        Text("▶️ 进行中（\(formatTime(startedAt)) 开始）· 计划 \(item.plannedDurationMinutes)m")
                                            .font(.caption)
                                            .foregroundStyle(RainaTheme.warmAccent)
                                    }
                                } else if item.kind == .instant {
                                    if let orig = item.initialPlannedStartDate, abs(orig.timeIntervalSince(item.startDate)) >= 60 {
                                        Text("⚡ 提醒 \(formatTime(item.startDate))（原 \(formatTime(orig))→\(formatTime(item.startDate))）")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("⚡ 提醒时间 \(formatTime(item.startDate))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                } else {
                                    if let orig = item.initialPlannedStartDate, abs(orig.timeIntervalSince(item.startDate)) >= 60 {
                                        Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))（原 \(formatTime(orig))→\(formatTime(item.startDate))）")
                                            .font(.caption)
                                            .foregroundStyle(RainaTheme.warmAccent)
                                    } else {
                                        Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))（计划 \(item.plannedDurationMinutes)m）")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingScheduleItem = item
                            }
                            Spacer()

                            if isInProgress {
                                Button("完成") {
                                    Task { await coordinator.toggleScheduleComplete(id: item.id) }
                                }
                                .font(.caption2.bold())
                                .buttonStyle(.borderedProminent)
                                .tint(RainaTheme.sageGreen)
                            }

                            if !item.isCompleted && !coordinator.scheduleManager.detectConflicts(for: item, excludingId: item.id).isEmpty {
                                Text("并行")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.orange.opacity(0.15), in: Capsule())
                                    .fixedSize()
                            }
                        }

                        // 状态 1：未开始（未逾期）→ 即刻开始 / 延后（左滑可删除）
                        if isNotStartedOnTime {
                            let effectiveMode = item.reminderModeOverride ?? coordinator.store.settings.defaultReminderMode
                            let hasAlarm = (effectiveMode == .alarmTimer)
                            HStack(spacing: 8) {
                                if item.kind == .instant {
                                    Button {
                                        Task { await coordinator.toggleScheduleComplete(id: item.id) }
                                    } label: {
                                        Label("即刻完成", systemImage: "checkmark.circle.fill")
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(RainaTheme.sageGreen.opacity(0.14), in: Capsule())
                                            .foregroundStyle(RainaTheme.sageGreen)
                                    }
                                } else {
                                    Button {
                                        coordinator.startTimedTask(id: item.id)
                                    } label: {
                                        Label("即刻开始", systemImage: "play.fill")
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(RainaTheme.primary.opacity(0.14), in: Capsule())
                                            .foregroundStyle(RainaTheme.primary)
                                    }
                                }

                                Menu {
                                    Button("延后 15 分钟") { shiftTodaySchedule(item, seconds: 900, label: "延后 15 分钟") }
                                    Button("延后 30 分钟") { shiftTodaySchedule(item, seconds: 1800, label: "延后 30 分钟") }
                                    Button("延后 1 小时") { shiftTodaySchedule(item, seconds: 3600, label: "延后 1 小时") }
                                    Button("延后 1 天") { shiftTodaySchedule(item, seconds: 86400, label: "延后 1 天") }
                                } label: {
                                    Label("延后", systemImage: "forward.fill")
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(RainaTheme.warmAccent.opacity(0.14), in: Capsule())
                                        .foregroundStyle(RainaTheme.warmAccent)
                                }

                                if hasAlarm {
                                    Button {
                                        coordinator.reminderOrchestrator.triggerSystemAlarmShortcut(title: item.title, date: item.startDate)
                                    } label: {
                                        Label("闹钟", systemImage: "alarm.fill")
                                            .font(.caption2.weight(.medium))
                                            .lineLimit(1)
                                            .fixedSize()
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(RainaTheme.sand.opacity(0.22), in: Capsule())
                                            .foregroundStyle(RainaTheme.warmAccent)
                                    }
                                }

                                Spacer()
                            }
                            .padding(.leading, 26)
                        }
                        // 状态 2：昨日 0 点平移待处理 或 今日逾期未开始 → 现在开始 / 延后 / 已完成(填耗时)（左滑可删除）
                        else if isPendingRollover || isOverdueNotStarted {
                            HStack(spacing: 8) {
                                Button {
                                    coordinator.startTimedTask(id: item.id)
                                } label: {
                                    Label("现在开始", systemImage: "play.fill")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(RainaTheme.primary.opacity(0.16), in: Capsule())
                                        .foregroundStyle(RainaTheme.primary)
                                }

                                Menu {
                                    Button("延后到 15 分钟后") { postponeToNowPlus(item, minutes: 15) }
                                    Button("延后到 30 分钟后") { postponeToNowPlus(item, minutes: 30) }
                                    Button("延后到 1 小时后") { postponeToNowPlus(item, minutes: 60) }
                                    Button("延后到 2 小时后") { postponeToNowPlus(item, minutes: 120) }
                                    Button("延后到明天此时") { shiftTodaySchedule(item, seconds: 86400, label: "延后到明天") }
                                    Button("自选新计划时间…") { editingScheduleItem = item }
                                } label: {
                                    Label("延后", systemImage: "forward.fill")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(RainaTheme.warmAccent.opacity(swipedOverdueItemId == item.id ? 0.30 : 0.16), in: Capsule())
                                        .foregroundStyle(RainaTheme.warmAccent)
                                }

                                Button {
                                    var copy = item
                                    copy.isCompleted = true
                                    editingScheduleItem = copy
                                } label: {
                                    Label("已完成(填耗时)", systemImage: "checkmark.circle")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(RainaTheme.sageGreen.opacity(0.16), in: Capsule())
                                        .foregroundStyle(RainaTheme.sageGreen)
                                }

                                Spacer()
                            }
                            .padding(.leading, 26)
                        }
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RainaTheme.cardBackground)
                    .offset(x: swipedOverdueItemId == item.id ? -74 : 0)
                    .overlay(alignment: .trailing) {
                        if swipedOverdueItemId == item.id {
                            Button(role: .destructive) {
                                withAnimation(.spring(response: 0.25)) {
                                    swipedOverdueItemId = nil
                                }
                                coordinator.cancelSchedulePlan(id: item.id)
                            } label: {
                                VStack(spacing: 3) {
                                    Image(systemName: "trash.fill")
                                        .font(.subheadline)
                                    Text("删除")
                                        .font(.caption2.bold())
                                }
                                .foregroundStyle(.white)
                                .frame(width: 68)
                                .frame(maxHeight: .infinity)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .clipped()
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onEnded { val in
                                if val.translation.width < -35 {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        swipedOverdueItemId = item.id
                                    }
                                    SoundAndHapticManager.shared.triggerLightHaptic()
                                } else if val.translation.width > 25 && swipedOverdueItemId == item.id {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        swipedOverdueItemId = nil
                                    }
                                }
                            }
                    )
                }
            }
        }
        .padding()
        .background(RainaTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(RainaTheme.cardBorder, lineWidth: 1)
        )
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

    private func postponeToNowPlus(_ item: ScheduleItem, minutes: Int) {
        let newStart = Date().addingTimeInterval(TimeInterval(minutes * 60))
        Task {
            if let updated = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: nil, newStartDate: newStart) {
                swipedOverdueItemId = nil
                await coordinator.updateScheduleAndSync(updated, showBriefToast: false, forceSyncAlarm: true)
                coordinator.showToast("⏰ 已将「\(updated.title)」延后至 \(formatTime(updated.startDate))（累计延迟 \(updated.delayCount) 次）", durationSeconds: 5.0)
            }
        }
    }

    private func shiftTodaySchedule(_ item: ScheduleItem, seconds: TimeInterval, label: String) {
        Task {
            if let updated = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: seconds, newStartDate: nil) {
                swipedOverdueItemId = nil
                await coordinator.updateScheduleAndSync(updated, showBriefToast: false, forceSyncAlarm: true)
                let delayTip = updated.delayCount > 0 ? "（已延迟 \(updated.delayCount) 次）" : ""
                coordinator.showToast("✅ 已将「\(updated.title)」\(label)\(delayTip)，并同步苹果日历", durationSeconds: 5.0)
            }
        }
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}

/// 23 点后晚报专用：今日任务分布环形饼图（准时 / 提前 / 延迟 / 逾期）
private struct DailyBreakdownPieChart: View {
    let breakdown: DailyTaskBreakdown

    private var slices: [(value: Double, color: Color)] {
        [
            (Double(breakdown.onTime),  Color(red: 0.18, green: 0.62, blue: 0.46)),
            (Double(breakdown.early),   Color(red: 0.12, green: 0.64, blue: 0.69)),
            (Double(breakdown.delayed), Color(red: 0.88, green: 0.48, blue: 0.18)),
            (Double(breakdown.overdue), Color(red: 0.84, green: 0.27, blue: 0.31))
        ].filter { $0.value > 0 }
    }

    var body: some View {
        ZStack {
            if slices.isEmpty {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 12)
            } else {
                Canvas { context, size in
                    let total = slices.map(\.value).reduce(0, +)
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 7
                    var startAngle = -90.0

                    for slice in slices {
                        let sweep = (slice.value / max(1, total)) * 360.0
                        var path = Path()
                        path.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(startAngle),
                            endAngle: .degrees(startAngle + sweep),
                            clockwise: false
                        )
                        context.stroke(path, with: .color(slice.color), style: StrokeStyle(lineWidth: 12, lineCap: .butt))
                        startAngle += sweep
                    }
                }
            }
            VStack(spacing: 0) {
                Text("\(breakdown.total)")
                    .font(.headline.bold())
                Text("总计")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
