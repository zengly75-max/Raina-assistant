import SwiftUI

struct ContentView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var selectedTab = 0
    @State private var showVoiceSheet = false
    @State private var isHoldingToSpeak = false
    @State private var isCancellingVoice = false
    @State private var pulsePhase = false
    @State private var editableVoiceDraft = ""
    @State private var showEditableConfirmBar = false

    var body: some View {
        @Bindable var bindableCoordinator = coordinator
        let _ = coordinator.store.settings.manualThemeIndex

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

            // 微信风格全屏柔和沉浸式发光暗幕 + 呼吸声波动画（按住说话时浮现，松手丝滑收起）
            if isHoldingToSpeak {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .transition(.opacity)

                    VStack(spacing: 24) {
                        Spacer()

                        // 实时离线转写大气泡
                        VStack(spacing: 10) {
                            Text(isCancellingVoice ? "松开手指，取消语音" : "正在离线聆听 · 上划取消")
                                .font(.caption.bold())
                                .foregroundStyle(isCancellingVoice ? Color.red : RainaTheme.warmAccent)
                            Text(isCancellingVoice ? "已取消本次语音录入" : (coordinator.speechRecognizer.transcript.isEmpty ? "请直接开口说话…" : coordinator.speechRecognizer.transcript))
                                .font(.title3.weight(.medium))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                        }
                        .padding(20)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 24))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke((isCancellingVoice ? Color.red : RainaTheme.warmAccent).opacity(0.55), lineWidth: 1.5)
                        )
                        .shadow(color: (isCancellingVoice ? Color.red : RainaTheme.warmAccent).opacity(0.25), radius: 18, x: 0, y: 6)
                        .padding(.horizontal, 28)

                        // 多层柔和莫兰迪发光呼吸光环 + 跳动声波柱
                        ZStack {
                            Circle()
                                .fill((isCancellingVoice ? Color.red : RainaTheme.warmAccent).opacity(0.16))
                                .frame(width: pulsePhase ? 168 : 116, height: pulsePhase ? 168 : 116)
                            Circle()
                                .fill((isCancellingVoice ? Color.red : RainaTheme.primary).opacity(0.22))
                                .frame(width: pulsePhase ? 132 : 96, height: pulsePhase ? 132 : 96)
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: isCancellingVoice ? [Color.red.opacity(0.85), Color.red.opacity(0.6)] : [RainaTheme.warmAccent, RainaTheme.primary],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 82, height: 82)
                                .shadow(color: (isCancellingVoice ? Color.red : RainaTheme.warmAccent).opacity(0.6), radius: pulsePhase ? 22 : 10)

                            if isCancellingVoice {
                                Image(systemName: "xmark")
                                    .font(.title.bold())
                                    .foregroundStyle(.white)
                            } else {
                                HStack(spacing: 5) {
                                    ForEach(0..<5, id: \.self) { idx in
                                        Capsule()
                                            .fill(.white)
                                            .frame(width: 4, height: pulsePhase ? [16, 30, 38, 26, 18][idx] : [26, 16, 20, 34, 22][idx])
                                    }
                                }
                            }
                        }
                        .onAppear {
                            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                                pulsePhase = true
                            }
                        }
                        .onDisappear {
                            pulsePhase = false
                        }

                        Text(isCancellingVoice ? "松开手指即可取消" : "松手确认 · 上划取消")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.bottom, 130)
                    }
                }
                .allowsHitTesting(false)
                .zIndex(10)
            }

            // 设置页自动隐藏悬浮语音条，绝不遮挡设置项与底部操作
            if selectedTab != 3 {
            VStack(spacing: 10) {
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
                                Text("✨ 识别并填表确认")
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
                        Text(isHoldingToSpeak ? (isCancellingVoice ? "松开取消语音" : "松手确认 · 上划取消") : "按住直接说话（松手可改字）")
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
                    .overlay(
                        Capsule()
                            .stroke(isHoldingToSpeak ? Color.white.opacity(0.75) : Color.clear, lineWidth: 2)
                    )
                    .shadow(color: (isHoldingToSpeak ? RainaTheme.warmAccent : RainaTheme.primary).opacity(isHoldingToSpeak ? 0.65 : 0.32), radius: isHoldingToSpeak ? 18 : 10, x: 0, y: 4)
                    .scaleEffect(isHoldingToSpeak ? 0.96 : 1.0)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if !isHoldingToSpeak {
                                    isHoldingToSpeak = true
                                    isCancellingVoice = false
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
                                } else {
                                    let shouldCancel = value.translation.height < -60
                                    if shouldCancel != isCancellingVoice {
                                        isCancellingVoice = shouldCancel
                                        SoundAndHapticManager.shared.triggerLightHaptic()
                                    }
                                }
                            }
                            .onEnded { _ in
                                guard isHoldingToSpeak else { return }
                                let cancelled = isCancellingVoice
                                isHoldingToSpeak = false
                                isCancellingVoice = false
                                SoundAndHapticManager.shared.triggerLightHaptic()
                                if cancelled {
                                    coordinator.speechRecognizer.stopRecording()
                                    coordinator.showToast("已取消本次语音输入", durationSeconds: 3.0)
                                    return
                                }
                                // 延迟 0.35 秒等系统把最后一个字识别完再停录，绝不丢尾字
                                Task { @MainActor in
                                    try? await Task.sleep(nanoseconds: 350_000_000)
                                    let spoken = coordinator.speechRecognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                                    coordinator.speechRecognizer.stopRecording()
                                    if !spoken.isEmpty {
                                        editableVoiceDraft = spoken
                                        showEditableConfirmBar = true
                                    } else {
                                        coordinator.showToast("未识别到语音，请按住稍久一点再说话，或点右侧键盘图标输入", durationSeconds: 5.0)
                                    }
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
            .zIndex(20)
            }

            // 全局顶部灵动反馈横幅（默认停留 20 秒，支持上划关闭或点 × 关闭）
            if let toast = coordinator.toastMessage {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RainaTheme.sageGreen)
                        Text(toast)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Button {
                            coordinator.toastMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                                .padding(6)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(RainaTheme.primary.opacity(0.35), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.14), radius: 12, x: 0, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onEnded { value in
                                if value.translation.height < -15 {
                                    coordinator.toastMessage = nil
                                }
                            }
                    )
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(50)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: coordinator.toastMessage)
        .onAppear {
            RainaTheme.manualOverrideIndex = coordinator.store.settings.manualThemeIndex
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
        .sheet(item: $bindableCoordinator.pendingVoiceDraft) { draft in
            VoiceScheduleConfirmSheet(
                draft: draft,
                defaultLeadMinutesProvider: { date in
                    coordinator.store.settings.defaultLeadMinutes(for: date)
                },
                onConfirm: { confirmedItems in
                    Task {
                        await coordinator.processNewSchedules(confirmedItems)
                    }
                }
            )
        }
        .alert("下班啦，语音说说今天吃了什么？", isPresented: $bindableCoordinator.shouldShowEveningCaloriePrompt) {
            Button("🎙️ 立刻语音记录热量") {
                showVoiceSheet = true
            }
            Button("✅ 已完成全部进食（今日不再问我）") {
                coordinator.markTodayAllMealsDone()
            }
            Button("稍后再记", role: .cancel) {}
        } message: {
            Text("目标是每天 \(coordinator.store.settings.dailyCalorieMin)-\(coordinator.store.settings.dailyCalorieMax) 大卡，大概说说吃了什么，我帮你估算并给出明天饮食微调建议～")
        }
        .alert(
            "检测到日程时间重叠",
            isPresented: Binding(
                get: { bindableCoordinator.pendingConflict != nil },
                set: { _ in }
            ),
            presenting: bindableCoordinator.pendingConflict
        ) { conflictInfo in
            Button("调整到建议空闲时间 (\(formatTime(conflictInfo.suggestedStartDate)))") {
                Task { await coordinator.resolveConflictUseSuggestedTime(conflictInfo) }
            }
            Button("保留并行重叠日程") {
                Task { await coordinator.resolveConflictKeepParallel(conflictInfo) }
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
