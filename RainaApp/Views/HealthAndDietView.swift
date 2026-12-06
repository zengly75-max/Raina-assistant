import SwiftUI

struct HealthAndDietView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showMealSheet = false
    @State private var selectedMealType: MealType = .breakfast
    @State private var foodText = ""
    @State private var mealTime = Date()

    var body: some View {
        NavigationStack {
            List {
                // 1. 苹果健康睡眠区块（需求4）
                Section {
                    if coordinator.store.sleepSummaries.isEmpty {
                        HStack {
                            Text("尚未同步到苹果健康睡眠记录")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("立即同步") {
                                Task { await coordinator.syncHealthSleepData() }
                            }
                        }
                    } else {
                        ForEach(coordinator.store.sleepSummaries.prefix(5)) { sleep in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(formatDate(sleep.date))
                                        .font(.headline)
                                    Spacer()
                                    Text(String(format: "总睡眠 %.1f h", Double(sleep.totalSleepMinutes) / 60.0))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.indigo)
                                }
                                if let bed = sleep.bedTime, let wake = sleep.wakeTime {
                                    Text("入睡 \(formatTime(bed)) · 起床 \(formatTime(wake))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text("深睡 \(sleep.deepSleepMinutes)m · 浅睡 \(sleep.lightSleepMinutes)m · REM \(sleep.remSleepMinutes)m")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    HStack {
                        Text("苹果健康睡眠（纯本地留存）")
                        Spacer()
                        Button("刷新") {
                            Task { await coordinator.syncHealthSleepData() }
                        }
                        .font(.caption)
                    }
                }

                // 2. 今日热量与 8 小时进食窗（需求5）
                Section("今日饮食与 8 小时进食窗") {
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
                            Label("8 小时进食截止时间", systemImage: "timer")
                            Spacer()
                            Text(formatTime(deadline))
                                .bold()
                                .foregroundStyle(.teal)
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
                            Text(meal.foodDescription)
                            Spacer()
                            Text("\(meal.estimatedCalories) kcal")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        foodText = ""
                        mealTime = Date()
                        showMealSheet = true
                    } label: {
                        Label("记录一餐（自动估算热量）", systemImage: "plus.circle.fill")
                    }
                }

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
                    ForEach(stats.dailyTotals, id: \.date) { item in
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
            .navigationTitle("健康与饮食")
            .sheet(isPresented: $showMealSheet) {
                NavigationStack {
                    Form {
                        Picker("餐次", selection: $selectedMealType) {
                            ForEach(MealType.allCases) { type in
                                Text(type.displayName).tag(type)
                            }
                        }
                        TextField("吃了什么？（如：两个水煮蛋和一杯无糖豆浆）", text: $foodText, axis: .vertical)
                        DatePicker("进食时间", selection: $mealTime, displayedComponents: [.date, .hourAndMinute])
                        if !foodText.isEmpty {
                            let est = coordinator.nutritionEngine.estimateCalories(for: foodText)
                            Text("本地预估热量：约 \(est) 千卡")
                                .font(.footnote)
                                .foregroundStyle(.teal)
                        }
                    }
                    .navigationTitle("记录饮食")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") {
                                _ = coordinator.nutritionEngine.logMeal(
                                    mealType: selectedMealType,
                                    foodDescription: foodText.isEmpty ? "常规简餐" : foodText,
                                    timestamp: mealTime
                                )
                                if let deadline = coordinator.nutritionEngine.todayPlan(for: mealTime).eatingWindowDeadline(windowHours: coordinator.store.settings.eatingWindowHours) {
                                    Task {
                                        await coordinator.reminderOrchestrator.scheduleEatingWindowDeadlineReminder(
                                            deadline: deadline,
                                            settings: coordinator.store.settings
                                        )
                                    }
                                }
                                showMealSheet = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showMealSheet = false }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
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
