import SwiftUI

struct SettingsView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showWipeConfirm = false

    var body: some View {
        @Bindable var store = coordinator.store

        NavigationStack {
            Form {
                Section("提醒方式与音效（支持语音修改）") {
                    Button("🔔 5 秒后测试响铃弹窗（点完可锁屏测试）") {
                        Task {
                            await coordinator.reminderOrchestrator.sendTestNotificationIn5Seconds(settings: store.settings)
                        }
                    }
                    .foregroundStyle(.indigo)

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
                }

                Section("作息默认提前提醒时长") {
                    Stepper("工作日默认提前 \(store.settings.weekdayLeadMinutes) 分钟", value: $store.settings.weekdayLeadMinutes, in: 0...120, step: 5)
                    Stepper("周末默认提前 \(store.settings.weekendLeadMinutes) 分钟", value: $store.settings.weekendLeadMinutes, in: 0...120, step: 5)
                }

                Section("主动消息管理（多余推送可关闭）") {
                    Toggle("日程到期提醒", isOn: $store.settings.enableScheduleDueReminder)
                    Toggle("起床后 30 分钟内询问用餐计划", isOn: $store.settings.enableWakeupMealAsk)
                    Toggle("中午 12:00 询问早餐与食物", isOn: $store.settings.enableNoonBreakfastAsk)
                    Toggle("8 小时进食时间窗截止提醒", isOn: $store.settings.enableEatingWindowDeadlineReminder)
                    Toggle("下班确认与 40 分钟后洗澡提醒", isOn: $store.settings.enableWorkOffAndShowerReminder)
                    Toggle("每日 23:00 总结日报与晚安提醒", isOn: $store.settings.enableDailyReport23PM)
                    Toggle("其余额外鼓励性推送", isOn: $store.settings.enableExtraProactiveMessages)
                }

                Section("健康与作息参数") {
                    Stepper("每日热量下限 \(store.settings.dailyCalorieMin) 大卡", value: $store.settings.dailyCalorieMin, in: 800...3000, step: 50)
                    Stepper("每日热量上限 \(store.settings.dailyCalorieMax) 大卡", value: $store.settings.dailyCalorieMax, in: 900...3500, step: 50)
                    Stepper("默认日程时长 \(store.settings.defaultDurationMinutes) 分钟", value: $store.settings.defaultDurationMinutes, in: 5...240, step: 5)
                    Stepper("进食时间窗 \(Int(store.settings.eatingWindowHours)) 小时", value: $store.settings.eatingWindowHours, in: 4...16, step: 1)
                    Stepper("下班后洗澡提醒间隔 \(store.settings.showerDelayMinutesAfterWorkOff) 分钟", value: $store.settings.showerDelayMinutesAfterWorkOff, in: 10...120, step: 5)
                }

                Section("离线与隐私安全") {
                    Toggle("优先设备端全离线语音识别", isOn: $store.settings.preferOnDeviceSpeechRecognition)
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
            .onChange(of: store.settings) { _, _ in
                store.saveSettings()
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
