import Foundation
import AudioToolbox
import AVFoundation
import UIKit

/// 提示音与震动反馈管理（需求2：支持开关/切换/静音，静音模式下自动改为震动提醒）
public final class SoundAndHapticManager {
    public static let shared = SoundAndHapticManager()
    private init() {}

    /// 判断当前是否应走静音震动策略
    public func isDeviceOutputMutedOrSilent(settings: AppSettings, overrideSound: SoundOption? = nil) -> Bool {
        let effectiveSound = overrideSound ?? settings.selectedSound
        if !settings.soundEnabled || effectiveSound == .muted {
            return true
        }
        // 在 iOS 上，当系统侧边静音开关打开且 AVAudioSession 为 ambient 时，系统声音会自动静音；
        // 同时检查当前输出音量是否为 0
        let outputVolume = AVAudioSession.sharedInstance().outputVolume
        return outputVolume <= 0.01
    }

    /// 播放提醒（自动适配静音震动）
    public func playReminderFeedback(settings: AppSettings, overrideSound: SoundOption? = nil) {
        let effectiveSound = overrideSound ?? settings.selectedSound
        let shouldMute = isDeviceOutputMutedOrSilent(settings: settings, overrideSound: overrideSound)

        if shouldMute || !settings.soundEnabled || effectiveSound == .muted {
            if settings.autoVibrateWhenSilent {
                triggerVibration()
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
            triggerVibration()
        }
    }

    public func triggerVibration() {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.warning)
    }

    public func triggerLightHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }
}
