import SwiftUI

struct VoiceAssistantSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var manualInput = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // 离线标识
                HStack(spacing: 6) {
                    Image(systemName: "waveform.circle.fill")
                        .foregroundStyle(coordinator.speechRecognizer.isUsingOnDeviceModel ? .green : .indigo)
                    Text(coordinator.speechRecognizer.isUsingOnDeviceModel ? "设备端全离线语音识别中" : "本地优先语音助手")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 8)

                // 助手反馈气泡
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(coordinator.assistantFeedback)
                            .font(.body)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))

                        if !coordinator.speechRecognizer.transcript.isEmpty {
                            Text("识别内容：\(coordinator.speechRecognizer.transcript)")
                                .font(.callout)
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.indigo.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                        }

                        if let err = coordinator.speechRecognizer.errorMessage {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal)
                }

                // 快捷指令示例
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        quickSampleChip("明天上午9点开会，然后下午3点健身")
                        quickSampleChip("我下班了")
                        quickSampleChip("早餐吃了两个水煮蛋和一杯无糖豆浆")
                        quickSampleChip("把周末提前提醒改成20分钟")
                        quickSampleChip("关闭多余推送")
                    }
                    .padding(.horizontal)
                }

                // 文本兜底输入
                HStack {
                    TextField("也可以直接输入指令...", text: $manualInput)
                        .textFieldStyle(.roundedBorder)
                    Button("发送") {
                        let text = manualInput
                        manualInput = ""
                        Task { await coordinator.handleCommand(text) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(manualInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal)

                // 录音主按钮
                Button {
                    if coordinator.speechRecognizer.isRecording {
                        coordinator.speechRecognizer.stopRecording()
                        let spoken = coordinator.speechRecognizer.transcript
                        if !spoken.isEmpty {
                            Task { await coordinator.handleCommand(spoken) }
                        }
                    } else {
                        Task {
                            let ok = await coordinator.speechRecognizer.requestPermissions()
                            if ok {
                                coordinator.speechRecognizer.startRecording(
                                    preferOnDevice: coordinator.store.settings.preferOnDeviceSpeechRecognition
                                )
                            }
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: coordinator.speechRecognizer.isRecording ? "stop.fill" : "mic.fill")
                        Text(coordinator.speechRecognizer.isRecording ? "停止并执行" : "点击开始说话")
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(coordinator.speechRecognizer.isRecording ? Color.red : Color.indigo, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
            .navigationTitle("Raina 离线语音")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func quickSampleChip(_ text: String) -> some View {
        Button(text) {
            Task { await coordinator.handleCommand(text) }
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}
