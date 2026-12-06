import SwiftUI

struct ContentView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var showVoiceSheet = false

    var body: some View {
        @Bindable var bindableCoordinator = coordinator

        ZStack(alignment: .bottomTrailing) {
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

            // 全局一键离线语音悬浮按钮
            Button {
                showVoiceSheet = true
            } label: {
                Image(systemName: "mic.fill")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(
                        LinearGradient(
                            colors: [.indigo, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Circle())
                    .shadow(color: .indigo.opacity(0.35), radius: 8, x: 0, y: 4)
            }
            .padding(.trailing, 20)
            .padding(.bottom, 72)
            .accessibilityLabel("语音指令")
        }
        .sheet(isPresented: $showVoiceSheet) {
            VoiceAssistantSheet()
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
