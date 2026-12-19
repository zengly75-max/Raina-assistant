import SwiftUI

struct HealthAndDietView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showMealSheet = false
    @State private var editingMeal: MealRecord?
    @State private var showSleepSheet = false
    @State private var showEatingWindowSheet = false
    @State private var editFirstMealTime = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: Date()) ?? Date()
    @State private var sleepBedTime = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: Date()) ?? Date()
    @State private var sleepWakeTime = Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: Date()) ?? Date()
    @State private var sleepDeepMinutes = 90
    @State private var sleepLightMinutes = 280
    @State private var sleepRemMinutes = 80
    @State private var selectedMealType: MealType = .breakfast
    @State private var foodText = ""
    @State private var manualCaloriesText = ""
    @State private var mealTime = Date()

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    // 1. 睡眠统计与夜间静止自动测睡眠
                    Section {
                        if coordinator.store.sleepSummaries.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("自动通过 iPhone 夜间连续静止平放时段，精准检测你真正放下手机入睡与次日拿起手机醒来的时间（全离线，不依赖苹果健康）：")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Button("🌙 立即检测昨晚睡眠") {
                                        Task {
                                            await coordinator.syncHealthSleepData()
                                            if coordinator.store.sleepSummaries.isEmpty {
                                                coordinator.showToast("暂未检测到昨晚 ≥2 小时的连续静止记录，请确认已允许「运动与健身」权限或先手动录入", durationSeconds: 6.0)
                                            } else {
                                                coordinator.showToast("✅ 已根据手机夜间静止时段自动算好睡眠记录！", durationSeconds: 5.0)
                                            }
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(RainaTheme.primary)
                                    Spacer()
                                    Button("手动录入") { showSleepSheet = true }
                                        .buttonStyle(.bordered)
                                }
                            }
                        } else {
                            let recent = Array(coordinator.store.sleepSummaries.prefix(7))
                            let avgMins = recent.map(\.totalSleepMinutes).reduce(0, +) / max(1, recent.count)
                            let avgDeep = recent.map(\.deepSleepMinutes).reduce(0, +) / max(1, recent.count)
                            let goodDays = recent.filter { $0.totalSleepMinutes >= 420 }.count

                            // 近 7 天睡眠统计汇总条
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("近\(recent.count)天均睡")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(String(format: "%.1f h", Double(avgMins) / 60.0))
                                        .font(.headline.bold())
                                        .foregroundStyle(RainaTheme.primary)
                                }
                                Divider().frame(height: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("平均深睡")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text("\(avgDeep) 分钟")
                                        .font(.headline.bold())
                                        .foregroundStyle(RainaTheme.secondary)
                                }
                                Divider().frame(height: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("≥7h 达标")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text("\(goodDays)/\(recent.count) 天")
                                        .font(.headline.bold())
                                        .foregroundStyle(RainaTheme.sageGreen)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 4)

                            ForEach(recent) { sleep in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(formatDate(sleep.date))
                                            .font(.headline)
                                        Spacer()
                                        Text(String(format: "总睡眠 %.1f h", Double(sleep.totalSleepMinutes) / 60.0))
                                            .font(.subheadline.bold())
                                            .foregroundStyle(RainaTheme.primary)
                                    }
                                    if let bed = sleep.bedTime, let wake = sleep.wakeTime {
                                        Text("放下手机入睡 \(formatTime(bed)) · 拿起醒来 \(formatTime(wake))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    ProgressView(
                                        value: Double(min(sleep.totalSleepMinutes, 480)),
                                        total: 480.0
                                    )
                                    .tint(sleep.totalSleepMinutes >= 420 ? RainaTheme.sageGreen : RainaTheme.warmAccent)
                                    Text("估算深睡 \(sleep.deepSleepMinutes)m · 浅睡 \(sleep.lightSleepMinutes)m · REM \(sleep.remSleepMinutes)m")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    } header: {
                        HStack {
                            Text("睡眠统计与夜间静止监测（纯本地）")
                            Spacer()
                            Button("刷新检测") {
                                Task {
                                    await coordinator.syncHealthSleepData()
                                    coordinator.showToast("✅ 已刷新手机夜间静止睡眠检测", durationSeconds: 4.0)
                                }
                            }
                            .font(.caption)
                            Button("手动改") { showSleepSheet = true }
                                .font(.caption)
                        }
                    }
                    .id("sleep-stats-section")

                    // 2. 今日热量与进食窗（动态跟随设置小时数）
                    Section("今日热量统计与 \(Int(coordinator.store.settings.eatingWindowHours)) 小时进食窗") {
                        let todayIntake = coordinator.nutritionEngine.totalCalories(on: Date())
                        let deficit = coordinator.nutritionEngine.calorieDeficit(on: Date())
                        let plan = coordinator.nutritionEngine.todayPlan()

                        HStack {
                            VStack(alignment: .leading) {
                                Text("今日摄入")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(todayIntake) kcal")
                                    .font(.title3.bold())
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("热量缺口")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(deficit) kcal")
                                    .font(.title3.bold())
                                    .foregroundStyle(deficit >= 0 ? .green : .red)
                            }
                        }

                        if let deadline = plan.eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                            HStack {
                                Label("\(Int(coordinator.store.settings.eatingWindowHours)) 小时进食截止时间", systemImage: "timer")
                                Spacer()
                                Text(formatTime(deadline))
                                    .bold()
                                    .foregroundStyle(.teal)
                                Button("修改") {
                                    editFirstMealTime = plan.actualFirstMealTime ?? plan.plannedFirstMealTime ?? Date()
                                    showEatingWindowSheet = true
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)
                            }
                        } else {
                            Button {
                                editFirstMealTime = Date()
                                showEatingWindowSheet = true
                            } label: {
                                Label("🕒 手动设置今日首餐/进食起点时间", systemImage: "clock.badge.checkmark")
                                    .foregroundStyle(RainaTheme.primary)
                            }
                        }

                        let todayMeals = coordinator.nutritionEngine.meals(on: Date())
                        ForEach(todayMeals) { meal in
                            HStack {
                                Text(meal.mealType.displayName)
                                    .font(.caption)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.teal.opacity(0.15), in: Capsule())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(meal.foodDescription)
                                        .font(.subheadline)
                                    Text(formatTime(meal.timestamp))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                Text("\(meal.estimatedCalories) kcal")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingMeal = meal
                                selectedMealType = meal.mealType
                                foodText = meal.foodDescription
                                manualCaloriesText = "\(meal.estimatedCalories)"
                                mealTime = meal.timestamp
                                showMealSheet = true
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    coordinator.nutritionEngine.deleteMeal(id: meal.id)
                                    coordinator.showToast("🗑️ 已删除饮食记录「\(meal.foodDescription)」", durationSeconds: 3.0)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }

                        Button {
                            editingMeal = nil
                            selectedMealType = inferredMealTypeForNow()
                            foodText = ""
                            manualCaloriesText = ""
                            mealTime = Date()
                            showMealSheet = true
                        } label: {
                            Label("记录一餐（精准估算，可手动微调）", systemImage: "plus.circle.fill")
                        }

                        if coordinator.isTodayAllMealsConfirmed {
                            Button {
                                coordinator.unmarkTodayAllMealsDone()
                            } label: {
                                HStack {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundStyle(RainaTheme.sageGreen)
                                    Text("今日已完成全部进食 · 误点点此恢复持续记录")
                                        .font(.caption)
                                        .foregroundStyle(RainaTheme.sageGreen)
                                }
                            }
                        } else {
                            Button {
                                coordinator.markTodayAllMealsDone()
                            } label: {
                                Label("✅ 今日已完成全部进食（不再反复问我）", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(RainaTheme.sageGreen)
                            }
                        }
                    }
                    .id("calorie-stats-section")

                    // 3. 周总热量与日均热量（需求5）
                    Section("近 7 天热量统计") {
                        let stats = coordinator.nutritionEngine.weeklyStats()
                        HStack {
                            Text("周总摄入热量")
                            Spacer()
                            Text("\(stats.totalCalories) kcal")
                                .bold()
                        }
                        HStack {
                            Text("有记录日均热量")
                            Spacer()
                            Text("\(stats.averageDailyCalories) kcal/天")
                                .bold()
                                .foregroundStyle(.indigo)
                        }
                        ForEach(stats.dailyTotals) { item in
                            HStack {
                                Text(formatDate(item.date))
                                    .font(.caption)
                                    .frame(width: 72, alignment: .leading)
                                ProgressView(
                                    value: Double(min(item.calories, coordinator.store.settings.dailyCalorieExpenditureTarget)),
                                    total: Double(max(1, coordinator.store.settings.dailyCalorieExpenditureTarget))
                                )
                                .tint(.teal)
                                Text("\(item.calories)")
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                    }
                }
                .contentMargins(.bottom, 84)
                .onAppear {
                    scrollIfNeeded(using: proxy)
                }
                .onChange(of: coordinator.healthSectionTarget) { _, _ in
                    scrollIfNeeded(using: proxy)
                }
            }
            .navigationTitle("健康与饮食")
            .sheet(isPresented: $showSleepSheet) {
                NavigationStack {
                    Form {
                        DatePicker("入睡时间", selection: $sleepBedTime, displayedComponents: .hourAndMinute)
                        DatePicker("起床时间", selection: $sleepWakeTime, displayedComponents: .hourAndMinute)
                        HStack {
                            Text("深睡（分钟）")
                            Spacer()
                            TextField("90", value: $sleepDeepMinutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack {
                            Text("浅睡（分钟）")
                            Spacer()
                            TextField("280", value: $sleepLightMinutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack {
                            Text("REM（分钟）")
                            Spacer()
                            TextField("80", value: $sleepRemMinutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    .navigationTitle("记录今日睡眠")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") {
                                let today = Calendar.current.startOfDay(for: Date())
                                let summary = SleepSummary(
                                    date: today,
                                    bedTime: sleepBedTime,
                                    wakeTime: sleepWakeTime,
                                    deepSleepMinutes: max(0, sleepDeepMinutes),
                                    lightSleepMinutes: max(0, sleepLightMinutes),
                                    remSleepMinutes: max(0, sleepRemMinutes)
                                )
                                coordinator.store.sleepSummaries.removeAll { Calendar.current.isDate($0.date, inSameDayAs: today) }
                                coordinator.store.sleepSummaries.insert(summary, at: 0)
                                coordinator.store.saveSleepSummaries()
                                showSleepSheet = false
                                coordinator.showToast("✅ 已更新今日睡眠统计记录", durationSeconds: 4.0)
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showSleepSheet = false }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showEatingWindowSheet) {
                NavigationStack {
                    Form {
                        DatePicker("今日首餐 / 进食起点时间", selection: $editFirstMealTime, displayedComponents: .hourAndMinute)
                        let newDeadline = editFirstMealTime.addingTimeInterval(coordinator.store.settings.eatingWindowHours * 3600)
                        Text("预计 \(Int(coordinator.store.settings.eatingWindowHours)) 小时进食窗截止：\(formatTime(newDeadline))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .navigationTitle("修改进食时间")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") {
                                coordinator.nutritionEngine.overrideFirstMealTime(editFirstMealTime, note: "手动修改首餐时间")
                                coordinator.markTodayWakeupConfirmed()
                                if let deadline = coordinator.nutritionEngine.todayPlan().eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                                    Task {
                                        await coordinator.reminderOrchestrator.scheduleEatingWindowDeadlineReminder(
                                            deadline: deadline,
                                            settings: coordinator.store.settings
                                        )
                                    }
                                    coordinator.showToast("✅ 已更新首餐时间，新截止时间：\(formatTime(deadline))", durationSeconds: 5.0)
                                }
                                showEatingWindowSheet = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showEatingWindowSheet = false }
                        }
                    }
                }
                .presentationDetents([.height(260)])
            }
            .sheet(isPresented: $showMealSheet) {
                NavigationStack {
                    Form {
                        Picker("餐次", selection: $selectedMealType) {
                            ForEach(MealType.allCases) { type in
                                Text(type.displayName).tag(type)
                            }
                        }
                        TextField("吃了什么？（支持克重/个数，如：150g鸡胸肉、半碗米饭、2个水煮蛋）", text: $foodText, axis: .vertical)
                        DatePicker("进食时间", selection: $mealTime, displayedComponents: [.date, .hourAndMinute])

                        let breakdown = coordinator.nutritionEngine.estimateCaloriesDetailed(for: foodText)
                        if !breakdown.items.isEmpty {
                            Section("本地估算明细（约 \(breakdown.totalCalories) kcal）") {
                                ForEach(breakdown.items) { entry in
                                    HStack {
                                        Text("\(entry.name)（\(entry.detail)）")
                                            .font(.caption)
                                        Spacer()
                                        Text("\(entry.calories) kcal")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.teal)
                                    }
                                }
                            }
                        }

                        Section("最终热量（留空自动采用估算值，也可手动微调）") {
                            HStack {
                                Text("热量（kcal）")
                                Spacer()
                                TextField("\(breakdown.totalCalories)", text: $manualCaloriesText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 90)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                    }
                    .navigationTitle(editingMeal == nil ? "记录饮食" : "修改饮食记录")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") {
                                let finalFood = foodText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "常规简餐" : foodText.trimmingCharacters(in: .whitespacesAndNewlines)
                                let manualVal = Int(manualCaloriesText.trimmingCharacters(in: .whitespacesAndNewlines))
                                if var existing = editingMeal {
                                    existing.mealType = selectedMealType
                                    existing.foodDescription = finalFood
                                    existing.timestamp = mealTime
                                    existing.estimatedCalories = max(0, manualVal ?? coordinator.nutritionEngine.estimateCalories(for: finalFood))
                                    coordinator.nutritionEngine.updateMeal(existing)
                                    coordinator.showToast("✅ 已更新饮食记录：\(existing.foodDescription)（\(existing.estimatedCalories) kcal）", durationSeconds: 4.0)
                                } else {
                                    _ = coordinator.nutritionEngine.logMeal(
                                        mealType: selectedMealType,
                                        foodDescription: finalFood,
                                        timestamp: mealTime,
                                        manualCalories: manualVal
                                    )
                                    if Calendar.current.isDateInToday(mealTime) {
                                        coordinator.markTodayWakeupConfirmed()
                                    }
                                    if let deadline = coordinator.nutritionEngine.todayPlan(for: mealTime).eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                                        Task {
                                            await coordinator.reminderOrchestrator.scheduleEatingWindowDeadlineReminder(
                                                deadline: deadline,
                                                settings: coordinator.store.settings
                                            )
                                        }
                                    }
                                }
                                editingMeal = nil
                                showMealSheet = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") {
                                editingMeal = nil
                                showMealSheet = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    private func scrollIfNeeded(using proxy: ScrollViewProxy) {
        guard let target = coordinator.healthSectionTarget else { return }
        let anchorId = (target == .sleepStats) ? "sleep-stats-section" : "calorie-stats-section"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(anchorId, anchor: .top)
            }
            coordinator.healthSectionTarget = nil
        }
    }

    private func inferredMealTypeForNow() -> MealType {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return .breakfast
        case 11..<15: return .lunch
        case 15..<17: return .snack
        default: return .dinner
        }
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }

    private func formatDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MM月dd日"
        return fmt.string(from: date)
    }
}
