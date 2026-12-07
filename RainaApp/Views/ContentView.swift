import SwiftUI

struct ContentView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var selectedTab = 0
    @State private var showVoiceSheet = false
    @State private var isHoldingToSpeak = false
    @State private var editableVoiceDraft = ""
    @State private var showEditableConfirmBar = false

    var body: some View {
        @Bindable var bindableCoordinator = coordinator

        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                TodayDashboardView()
                    .tabItem {
                        Label("今日", systemImage: "sun.max.fill")
                    }
                    .tag(0)

                ScheduleListView()
                    .tabItem {
                        Label("日程", systemImage: "calendar")
                    }
                    .tag(1)

                HealthAndDietView()
                    .tabItem {
                        Label("健康饮食", systemImage: "heart.text.square.fill")
                    }
                    .tag(2)

                SettingsView()
                    .tabItem {
                        Label("设置", systemImage: "gearshape.fill")
                    }
                    .tag(3)
            }
            .tint(RainaTheme.primary)

            // 设置页自动隐藏悬浮语音条，绝不遮挡设置项与底部操作
            if selectedTab != 3 {
            VStack(spacing: 10) {
                // 实时录音悬浮转写条
                if isHoldingToSpeak {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(RainaTheme.warmAccent)
                                .frame(width: 8, height: 8)
                            Text("正在离线聆听，松开即可编辑或确认…")
                                .font(.caption.bold())
                                .foregroundStyle(RainaTheme.warmAccent)
                        }
                        Text(coordinator.speechRecognizer.transcript.isEmpty ? "请直接开口说话…" : coordinator.speechRecognizer.transcript)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(RainaTheme.warmAccent.opacity(0.45), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 松手后弹出：可随时编辑修改识别文字再确认执行
                if showEditableConfirmBar && !isHoldingToSpeak {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("✏️ 确认或修改识别内容")
                                .font(.caption.bold())
                                .foregroundStyle(RainaTheme.primary)
                            Spacer()
                            Button("取消") {
                                showEditableConfirmBar = false
                                editableVoiceDraft = ""
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        TextField("可修改识别出的文字…", text: $editableVoiceDraft, axis: .vertical)
                            .lineLimit(1...4)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 10) {
                            Button {
                                let finalCmd = editableVoiceDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                showEditableConfirmBar = false
                                editableVoiceDraft = ""
                                if !finalCmd.isEmpty {
                                    Task { await coordinator.handleCommand(finalCmd) }
                                }
                            } label: {
                                Text("✅ 确认执行")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(RainaTheme.primary)
                            .disabled(editableVoiceDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button("助手面板") {
                                showEditableConfirmBar = false
                                showVoiceSheet = true
                            }
                            .font(.subheadline)
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(14)
                    .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(RainaTheme.primary.opacity(0.35), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 底部唯一超大号「按住说话」主按钮（高质感知性莫兰迪配色）
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: isHoldingToSpeak ? "waveform" : "mic.fill")
                            .font(.title3.bold())
                        Text(isHoldingToSpeak ? "松开发送 / 修改…" : "按住直接说话（松手可改字）")
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if isHoldingToSpeak {
                            RainaTheme.warmAccent
                        } else {
                            RainaTheme.primaryGradient
                        }
                    }
                    .clipShape(Capsule())
                    .shadow(color: RainaTheme.primary.opacity(0.32), radius: 10, x: 0, y: 4)
                    .scaleEffect(isHoldingToSpeak ? 0.97 : 1.0)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { _ in
                                guard !isHoldingToSpeak else { return }
                                isHoldingToSpeak = true
                                showEditableConfirmBar = false
                                SoundAndHapticManager.shared.triggerLightHaptic()
                                Task {
                                    let ok = await coordinator.speechRecognizer.requestPermissions()
                                    if ok && isHoldingToSpeak {
                                        coordinator.speechRecognizer.startRecording(
                                            preferOnDevice: coordinator.store.settings.preferOnDeviceSpeechRecognition
                                        )
                                    }
                                }
                            }
                            .onEnded { _ in
                                guard isHoldingToSpeak else { return }
                                isHoldingToSpeak = false
                                let spoken = coordinator.speechRecognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                                coordinator.speechRecognizer.stopRecording()
                                SoundAndHapticManager.shared.triggerLightHaptic()
                                if !spoken.isEmpty {
                                    editableVoiceDraft = spoken
                                    showEditableConfirmBar = true
                                } else {
                                    showVoiceSheet = true
                                }
                            }
                    )

                    // 右侧小键盘图标：随时打开文字输入与快捷示例面板
                    Button {
                        showVoiceSheet = true
                    } label: {
                        Image(systemName: "keyboard")
                            .font(.headline)
                            .foregroundStyle(RainaTheme.primary)
                            .frame(width: 48, height: 52)
                            .background(.ultraThickMaterial, in: Circle())
                            .overlay(Circle().stroke(RainaTheme.primary.opacity(0.25), lineWidth: 1))
                    }
                    .accessibilityLabel("文字输入与指令面板")
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 62)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: isHoldingToSpeak)
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: showEditableConfirmBar)
            }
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
        .sheet(item: $bindableCoordinator.pendingStartActionItem) { item in
            ScheduleStartActionSheet(item: item)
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
