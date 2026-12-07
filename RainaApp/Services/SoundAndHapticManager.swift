import Foundation
import AudioToolbox
import AVFoundation
import UIKit

/// 提示音与震动反馈管理（需求2：支持开关/切换/静音，静音模式下自动改为震动提醒）
public final class SoundAndHapticManager {
    public static let shared = SoundAndHapticManager()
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

        if let soundID = effectiveSound.systemSoundID {
            AudioServicesPlaySystemSound(soundID)
        }
        triggerLightHaptic()
    }

    /// 试听音效
    public func previewSound(_ option: SoundOption) {
        if let soundID = option.systemSoundID {
            AudioServicesPlaySystemSound(soundID)
        } else {
            triggerVibration(times: 3)
        }
    }

    public func triggerVibration(times: Int = 3) {
        let count = min(10, max(1, times))
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.55) {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                let generator = UINotificationFeedbackGenerator()
                generator.prepare()
                generator.notificationOccurred(.warning)
            }
        }
    }

    public func triggerLightHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }
}
