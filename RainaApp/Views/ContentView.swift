import SwiftUI

struct ContentView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showVoiceSheet = false

    var body: some View {
        @Bindable var bindableCoordinator = coordinator

        ZStack(alignment: .bottom) {
            TabView {
                TodayDashboardView()
                    .tabItem {
                        Label("今日", systemImage: "sun.max.fill")
                    }

                ScheduleListView()
                    .tabItem {
                        Label("日程", systemImage: "calendar")
                    }

                HealthAndDietView()
                    .tabItem {
                        Label("健康饮食", systemImage: "heart.text.square.fill")
                    }

                SettingsView()
                    .tabItem {
                        Label("设置", systemImage: "gearshape.fill")
                    }
            }

            // 底部唯一超大号居中离线语音主按钮（点一下直接说话，不用弹键盘）
            Button {
                showVoiceSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "mic.fill")
                        .font(.title3.bold())
                    Text("按住 / 点击离线语音录日程")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    LinearGradient(
                        colors: [.indigo, .purple],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shadow(color: .indigo.opacity(0.45), radius: 10, x: 0, y: 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 62)
            .accessibilityLabel("离线语音指令")
        }
        .sheet(isPresented: $showVoiceSheet) {
            VoiceAssistantSheet()
        }
        .sheet(isPresented: $bindableCoordinator.shouldShowMorningGreetingModal) {
            MorningGreetingSheet()
        }
        .sheet(isPresented: $bindableCoordinator.shouldShowBathReportModal) {
            BathAndBoyfriendReportSheet()
        }
        .sheet(item: $bindableCoordinator.pendingEndCheckItem) { item in
            ScheduleEndCheckSheet(item: item)
        }
        .alert("下班啦，语音说说今天吃了什么？", isPresented: $bindableCoordinator.shouldShowEveningCaloriePrompt) {
            Button("🎙️ 立刻语音记录热量") {
                showVoiceSheet = true
            }
            Button("稍后再记", role: .cancel) {}
        } message: {
            Text("目标是每天 \(coordinator.store.settings.dailyCalorieMin)-\(coordinator.store.settings.dailyCalorieMax) 大卡，大概说说吃了什么，我帮你估算并给出明天饮食微调建议～")
        }
        .alert(
            "检测到日程时间重叠",
            isPresented: Binding(
                get: { bindableCoordinator.pendingConflict != nil },
                set: { if !$0 { bindableCoordinator.resolveConflictCancel() } }
            ),
            presenting: bindableCoordinator.pendingConflict
        ) { conflictInfo in
            Button("调整到建议空闲时间 (\(formatTime(conflictInfo.suggestedStartDate)))") {
                Task { await coordinator.resolveConflictUseSuggestedTime() }
            }
            Button("保留并行重叠日程") {
                Task { await coordinator.resolveConflictKeepParallel() }
            }
            Button("取消新增", role: .cancel) {
                coordinator.resolveConflictCancel()
            }
        } message: { conflictInfo in
            let names = conflictInfo.conflicts.map(\.existingItem.title).joined(separator: "、")
            Text("「\(conflictInfo.candidate.title)」与「\(names)」时间重叠，是否需要自动调整时间，还是保留并行日程？")
        }
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}
