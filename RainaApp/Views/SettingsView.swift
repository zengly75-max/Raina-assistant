import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showWipeConfirm = false

    var body: some View {
        @Bindable var store = coordinator.store

        NavigationStack {
            Form {
                Section("🎨 高级格调主题（9 套时尚拼色 · 自动轮换或手动切换）") {
                    Picker("当前主题皮肤", selection: $store.settings.manualThemeIndex) {
                        Text("✨ 自动每日轮换（9天不重复）").tag(Int?.none)
                        ForEach(RainaTheme.allPalettes) { p in
                            Text("\(p.emoji) \(p.id + 1). \(p.name)").tag(Int?.some(p.id))
                        }
                    }
                    .onChange(of: store.settings.manualThemeIndex) { _, newIdx in
                        RainaTheme.manualOverrideIndex = newIdx
                        store.saveSettings()
                        let p = RainaTheme.todayPalette
                        coordinator.showToast("\(p.emoji) 已切换主题：\(p.name)", durationSeconds: 4.0)
                    }

                    // 9 套时尚拼色一键点选双色圆环色板
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(RainaTheme.allPalettes) { p in
                                let isCurrent = RainaTheme.todayPalette.id == p.id
                                Button {
                                    store.settings.manualThemeIndex = p.id
                                    RainaTheme.manualOverrideIndex = p.id
                                    store.saveSettings()
                                } label: {
                                    VStack(spacing: 5) {
                                        ZStack {
                                            // 时尚双拼色圆盘（主色 + 拼色点缀）
                                            Circle()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [p.primary, p.warmAccent],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                                .frame(width: 36, height: 36)
                                            Circle()
                                                .fill(p.cardBackground)
                                                .frame(width: 24, height: 24)
                                            Text(p.emoji)
                                                .font(.system(size: 13))
                                        }
                                        .overlay(
                                            Circle()
                                                .stroke(isCurrent ? p.primary : Color.clear, lineWidth: 2)
                                                .padding(-3)
                                        )
                                        Text(p.name)
                                            .font(.system(size: 10, weight: isCurrent ? .semibold : .regular))
                                            .foregroundStyle(isCurrent ? p.primary : .secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 2)
                    }
                }

                Section("提醒方式与音效（支持语音修改）") {
                    Button("🔔 5 秒后测试响铃弹窗（点完可锁屏测试）") {
                        Task {
                            await coordinator.reminderOrchestrator.sendTestNotificationIn5Seconds(settings: store.settings)
                        }
                    }
                    .foregroundStyle(RainaTheme.primary)

                    HStack {
                        Text("苹果日历同步权限")
                        Spacer()
                        if coordinator.reminderOrchestrator.hasCalendarFullAccess {
                            Text("✅ 已授权完全访问")
                                .font(.caption)
                                .foregroundStyle(RainaTheme.sageGreen)
                        } else {
                            Button("去开启完全访问") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.caption.bold())
                            .foregroundStyle(RainaTheme.warmAccent)
                        }
                    }

                    Picker("默认提醒方式", selection: $store.settings.defaultReminderMode) {
                        ForEach(ReminderMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Toggle("开启提醒音效", isOn: $store.settings.soundEnabled)

                    Picker("提示音风格", selection: $store.settings.selectedSound) {
                        ForEach(SoundOption.allCases) { sound in
                            Text(sound.displayName).tag(sound)
                        }
                    }
                    .onChange(of: store.settings.selectedSound) { _, newValue in
                        SoundAndHapticManager.shared.previewSound(newValue)
                    }

                    Toggle("手机静音时自动改为震动提醒", isOn: $store.settings.autoVibrateWhenSilent)

                    if store.settings.autoVibrateWhenSilent {
                        HStack {
                            Text("静音连续震动次数")
                            Spacer()
                            TextField("4", value: $store.settings.silentVibrationCount, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 60)
                                .textFieldStyle(.roundedBorder)
                            Button("试震") {
                                SoundAndHapticManager.shared.triggerVibration(times: store.settings.silentVibrationCount)
                            }
                            .buttonStyle(.bordered)
                            .font(.caption)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("⏰ 联动 iPhone 原生系统闹钟")
                            .font(.subheadline.weight(.medium))
                        Text("因苹果系统限制，第三方 App 不能静默写系统时钟；可在「快捷指令」建一个叫 RainaSetAlarm 的指令（拆分文本 | → 创建闹钟），之后在日程里点「系统闹钟」即可一键写入真正响到关掉的苹果闹钟。不配时，Raina 闹钟模式也会连续 8 波强提醒 1 分钟。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("测试联动系统闹钟（+2 分钟）") {
                            coordinator.reminderOrchestrator.triggerSystemAlarmShortcut(
                                title: "Raina系统闹钟测试",
                                date: Date().addingTimeInterval(120)
                            )
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                        .tint(RainaTheme.warmAccent)
                    }
                    .padding(.vertical, 4)
                }

                Section("默认提前提醒时长（0=准点开始，可自由修改）") {
                    HStack {
                        Text("普通事项工作日提前（分钟）")
                        Spacer()
                        TextField("0", value: $store.settings.weekdayLeadMinutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("普通事项周末提前（分钟）")
                        Spacer()
                        TextField("0", value: $store.settings.weekendLeadMinutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("🌟 重要优先事项默认提前（分钟）")
                        Spacer()
                        TextField("3", value: $store.settings.priorityLeadMinutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Section("早晚主动弹窗时间") {
                    HStack {
                        Text("每日晨间问候（点：分）")
                        Spacer()
                        TextField("8", value: $store.settings.morningGreetingHour, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .textFieldStyle(.roundedBorder)
                        Text(":")
                        TextField("30", value: $store.settings.morningGreetingMinute, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("每日男友风晚报（点：分）")
                        Spacer()
                        TextField("23", value: $store.settings.dailyReportHour, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .textFieldStyle(.roundedBorder)
                        Text(":")
                        TextField("0", value: $store.settings.dailyReportMinute, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Section("主动消息管理（多余推送可关闭）") {
                    Toggle("日程到期提醒", isOn: $store.settings.enableScheduleDueReminder)
                    Toggle("日程到结束时间主动确认是否完成", isOn: $store.settings.enableScheduleEndCheck)
                    Toggle("起床后 30 分钟内询问用餐计划", isOn: $store.settings.enableWakeupMealAsk)
                    Toggle("中午 12:00 询问早餐与食物", isOn: $store.settings.enableNoonBreakfastAsk)
                    Toggle("8 小时进食时间窗截止提醒", isOn: $store.settings.enableEatingWindowDeadlineReminder)
                    Toggle("下班确认与 40 分钟后洗澡提醒", isOn: $store.settings.enableWorkOffAndShowerReminder)
                    Toggle("每日 23:00 总结日报与晚安提醒", isOn: $store.settings.enableDailyReport23PM)
                    Toggle("其余额外鼓励性推送", isOn: $store.settings.enableExtraProactiveMessages)
                }

                Section("健康与作息参数（自由输入）") {
                    HStack {
                        Text("每日热量下限（大卡）")
                        Spacer()
                        TextField("1300", value: $store.settings.dailyCalorieMin, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("每日热量上限（大卡）")
                        Spacer()
                        TextField("1400", value: $store.settings.dailyCalorieMax, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("默认日程时长（分钟）")
                        Spacer()
                        TextField("30", value: $store.settings.defaultDurationMinutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("进食时间窗（小时）")
                        Spacer()
                        TextField("8", value: $store.settings.eatingWindowHours, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("下班后洗澡间隔（分钟）")
                        Spacer()
                        TextField("40", value: $store.settings.showerDelayMinutesAfterWorkOff, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Section("离线与隐私安全") {
                    Toggle("优先设备端全离线语音识别", isOn: $store.settings.preferOnDeviceSpeechRecognition)
                    HStack {
                        Text("当前版本")
                        Spacer()
                        Text("v6.4 · 9套高格调拼色 & 精准热量历史版")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("本地数据存储路径")
                        Spacer()
                        Text("沙盒加密存储")
                            .foregroundStyle(.secondary)
                    }
                    Button("清空全部本地数据", role: .destructive) {
                        showWipeConfirm = true
                    }
                }
            }
            .navigationTitle("设置")
            .scrollDismissesKeyboard(.immediately)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            store.saveSettings()
                            coordinator.showToast("✅ 设置已全部保存生效！", durationSeconds: 5.0)
                            Task { await coordinator.refreshDailyProactiveSchedules() }
                        }
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(RainaTheme.primary)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: store.settings) { _, _ in
                store.saveSettings()
                coordinator.showToast("✅ 设置已保存生效", durationSeconds: 5.0)
                Task { await coordinator.refreshDailyProactiveSchedules() }
            }
            .confirmationDialog("确认清空全部本地日程、饮食、睡眠和设置？此操作不可恢复。", isPresented: $showWipeConfirm, titleVisibility: .visible) {
                Button("确认清空", role: .destructive) {
                    store.wipeAllLocalData()
                }
            }
        }
    }
}
