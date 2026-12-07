import Foundation
import AudioToolbox
import AVFoundation
import UIKit

/// 提示音与震动反馈管理（支持 6 首 10 秒自定义长铃声 + 静音连续震动 3 次）
public final class SoundAndHapticManager {
    public static let shared = SoundAndHapticManager()
    private var previewPlayer: AVAudioPlayer?

    private init() {}

    /// 判断用户是否在应用设置中关闭了音效或选了静音（系统硬件静音键由 iOS 自动转为震动）
    public func isDeviceOutputMutedOrSilent(settings: AppSettings, overrideSound: SoundOption? = nil) -> Bool {
        let effectiveSound = overrideSound ?? settings.selectedSound
        return !settings.soundEnabled || effectiveSound == .muted
    }

    /// 播放提醒（自动适配静音多次连续震动）
    public func playReminderFeedback(settings: AppSettings, overrideSound: SoundOption? = nil) {
        let effectiveSound = overrideSound ?? settings.selectedSound
        let shouldMute = isDeviceOutputMutedOrSilent(settings: settings, overrideSound: overrideSound)

        if shouldMute || !settings.soundEnabled || effectiveSound == .muted {
            if settings.autoVibrateWhenSilent {
                triggerVibration(times: max(1, settings.silentVibrationCount))
            }
            return
        }

        previewSound(effectiveSound)
        triggerLightHaptic()
    }

    /// 试听 10 秒自定义铃声（若选静音则触发 3 次连续震动）
    public func previewSound(_ option: SoundOption) {
        previewPlayer?.stop()
        previewPlayer = nil

        guard option != .muted else {
            triggerVibration(times: 3)
            return
        }

        if let fileName = option.bundleSoundFileName {
            let nameNoExt = (fileName as NSString).deletingPathExtension
            let ext = (fileName as NSString).pathExtension
            if let url = Bundle.main.url(forResource: nameNoExt, withExtension: ext)
                ?? Bundle.main.url(forResource: nameNoExt, withExtension: ext, subdirectory: "Sounds")
                ?? Bundle.main.url(forResource: nameNoExt, withExtension: ext, subdirectory: "Resources/Sounds") {
                do {
                    try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
                    try AVAudioSession.sharedInstance().setActive(true)
                    let player = try AVAudioPlayer(contentsOf: url)
                    player.prepareToPlay()
                    player.play()
                    previewPlayer = player
                    return
                } catch {
                    // 回退系统音效
                }
            }
        }

        if let soundID = option.systemSoundID {
            AudioServicesPlaySystemSound(soundID)
        } else {
            triggerVibration(times: 3)
        }
    }

    public func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
    }

    /// 强力明显震动（长马达 + 重击最大强度连发，放桌上也能清晰感受到）
    public func triggerVibration(times: Int = 3) {
        let count = min(10, max(1, times))
        for i in 0..<count {
            let baseDelay = Double(i) * 0.90
            DispatchQueue.main.asyncAfter(deadline: .now() + baseDelay) {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                let heavy = UIImpactFeedbackGenerator(style: .heavy)
                heavy.prepare()
                heavy.impactOccurred(intensity: 1.0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    heavy.impactOccurred(intensity: 1.0)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                    let notif = UINotificationFeedbackGenerator()
                    notif.prepare()
                    notif.notificationOccurred(.error)
                }
            }
        }
    }

    public func triggerLightHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }
}
