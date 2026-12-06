import Foundation
import AVFoundation
import Speech
import Observation

/// 全离线优先语音识别服务（需求7：优先设备端离线识别，不上传音频）
@Observable
public final class OfflineSpeechRecognizer {
    public var isRecording: Bool = false
    public var transcript: String = ""
    public var isUsingOnDeviceModel: Bool = false
    public var errorMessage: String?
    public var permissionGranted: Bool = false

    private let speechRecognizer: SFSpeechRecognizer?
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    public init(localeIdentifier: String = "zh-CN") {
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
    }

    /// 请求麦克风与语音识别权限
    public func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            await MainActor.run {
                self.errorMessage = "未获得语音识别权限，请在系统设置中开启。"
                self.permissionGranted = false
            }
            return false
        }

        let micGranted = await AVAudioApplication.requestRecordPermission()
        await MainActor.run {
            self.permissionGranted = micGranted
            if !micGranted {
                self.errorMessage = "未获得麦克风权限，请在系统设置中开启。"
            }
        }
        return micGranted
    }

    /// 开始离线语音识别
    public func startRecording(preferOnDevice: Bool = true) {
        errorMessage = nil
        transcript = ""

        if audioEngine.isRunning {
            stopRecording()
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "当前语音识别服务不可用。"
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true

            // 优先开启全离线端侧识别
            if preferOnDevice && recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
                isUsingOnDeviceModel = true
            } else {
                request.requiresOnDeviceRecognition = false
                isUsingOnDeviceModel = false
            }

            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                self?.recognitionRequest?.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    DispatchQueue.main.async {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if result.isFinal {
                        DispatchQueue.main.async {
                            self.stopRecording()
                        }
                    }
                }
                if let error {
                    DispatchQueue.main.async {
                        if self.isRecording {
                            self.errorMessage = "语音识别中断：\(error.localizedDescription)"
                            self.stopRecording()
                        }
                    }
                }
            }
        } catch {
            errorMessage = "启动录音失败：\(error.localizedDescription)"
            stopRecording()
        }
    }

    /// 停止录音
    public func stopRecording() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
