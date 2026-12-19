import SwiftUI
import UIKit

/// Raina 9 套高区分度时尚拼色主题（跨色环零重复 · 温和护眼 · 自动适配深浅色模式）
/// 默认按天自动轮换 9 天不重复，支持首页/设置页随时手动切换
public enum RainaTheme {
    public struct DailyPalette: Identifiable, Equatable {
        public let id: Int
        public let emoji: String
        public let mascot: String
        public let sticker: String
        public let name: String
        public let subtitle: String
        /// 主题主色（按钮/核心高亮）
        public let primary: Color
        /// 辅助柔和渐变色
        public let secondary: Color
        /// 时尚拼色/撞色点缀（进度条、标签、拼色圆点）
        public let warmAccent: Color
        /// 页面浅彩顶部/底部渐变底色（自动适配深浅色模式）
        public let pageBgTop: Color
        public let pageBgBottom: Color
        /// 象牙白/纸感卡片底色（自动适配深浅色模式）
        public let cardBackground: Color
        /// 精致极细卡片边框色
        public let cardBorder: Color
    }

    private static func adaptiveColor(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1.0)
            }
            return UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1.0)
        })
    }

    /// 9 套高区分度时尚拼色主题（粉 / 黄 / 天蓝 / 茶绿 / 丁香紫 / 珊瑚橘 / 薄荷青 / 摩卡棕 / 羊绒灰）
    public static let allPalettes: [DailyPalette] = [
        // 1. 玫瑰豆沙：烟粉 × 香槟金
        DailyPalette(
            id: 0, emoji: "🌹", mascot: "🩰", sticker: "🌹✨", name: "玫瑰豆沙", subtitle: "Rose Bean · Champagne",
            primary: Color(red: 0.839, green: 0.486, blue: 0.561),
            secondary: Color(red: 0.898, green: 0.627, blue: 0.682),
            warmAccent: Color(red: 0.875, green: 0.722, blue: 0.522),
            pageBgTop: adaptiveColor(light: (0.988, 0.937, 0.949), dark: (0.122, 0.094, 0.102)),
            pageBgBottom: adaptiveColor(light: (0.969, 0.867, 0.890), dark: (0.098, 0.075, 0.082)),
            cardBackground: adaptiveColor(light: (1.000, 0.984, 0.992), dark: (0.165, 0.129, 0.137)),
            cardBorder: adaptiveColor(light: (0.941, 0.800, 0.835), dark: (0.310, 0.215, 0.235))
        ),
        // 2. 奶油柠檬：鹅黄 × 牛仔蓝
        DailyPalette(
            id: 1, emoji: "🍋", mascot: "🌼", sticker: "🍋💙", name: "奶油柠檬", subtitle: "Lemon Cream · Denim",
            primary: Color(red: 0.875, green: 0.714, blue: 0.259),
            secondary: Color(red: 0.925, green: 0.796, blue: 0.427),
            warmAccent: Color(red: 0.357, green: 0.498, blue: 0.651),
            pageBgTop: adaptiveColor(light: (0.992, 0.969, 0.875), dark: (0.118, 0.110, 0.086)),
            pageBgBottom: adaptiveColor(light: (0.969, 0.922, 0.753), dark: (0.094, 0.086, 0.067)),
            cardBackground: adaptiveColor(light: (1.000, 0.992, 0.965), dark: (0.161, 0.149, 0.118)),
            cardBorder: adaptiveColor(light: (0.933, 0.859, 0.627), dark: (0.295, 0.255, 0.165))
        ),
        // 3. 晴空海盐：天蓝 × 蜜桃杏
        DailyPalette(
            id: 2, emoji: "☁️", mascot: "🐳", sticker: "🩵🍑", name: "晴空海盐", subtitle: "Sky Salt · Peach",
            primary: Color(red: 0.310, green: 0.588, blue: 0.808),
            secondary: Color(red: 0.482, green: 0.706, blue: 0.875),
            warmAccent: Color(red: 0.894, green: 0.608, blue: 0.478),
            pageBgTop: adaptiveColor(light: (0.910, 0.957, 0.988), dark: (0.082, 0.106, 0.125)),
            pageBgBottom: adaptiveColor(light: (0.831, 0.914, 0.973), dark: (0.063, 0.086, 0.106)),
            cardBackground: adaptiveColor(light: (0.976, 0.988, 1.000), dark: (0.118, 0.149, 0.173)),
            cardBorder: adaptiveColor(light: (0.761, 0.875, 0.957), dark: (0.195, 0.265, 0.320))
        ),
        // 4. 京都抹茶：茶绿 × 胡桃棕
        DailyPalette(
            id: 3, emoji: "🍵", mascot: "🎋", sticker: "🍵🪵", name: "京都抹茶", subtitle: "Kyoto Matcha · Walnut",
            primary: Color(red: 0.353, green: 0.580, blue: 0.408),
            secondary: Color(red: 0.502, green: 0.702, blue: 0.549),
            warmAccent: Color(red: 0.722, green: 0.537, blue: 0.361),
            pageBgTop: adaptiveColor(light: (0.918, 0.961, 0.925), dark: (0.086, 0.110, 0.094)),
            pageBgBottom: adaptiveColor(light: (0.843, 0.922, 0.851), dark: (0.067, 0.090, 0.075)),
            cardBackground: adaptiveColor(light: (0.976, 0.992, 0.976), dark: (0.122, 0.153, 0.129)),
            cardBorder: adaptiveColor(light: (0.769, 0.875, 0.788), dark: (0.205, 0.270, 0.220))
        ),
        // 5. 香芋丁香：丁香紫 × 樱花粉
        DailyPalette(
            id: 4, emoji: "🪻", mascot: "🌙", sticker: "💜🌸", name: "香芋丁香", subtitle: "Taro Lilac · Sakura",
            primary: Color(red: 0.541, green: 0.439, blue: 0.761),
            secondary: Color(red: 0.663, green: 0.580, blue: 0.839),
            warmAccent: Color(red: 0.890, green: 0.608, blue: 0.690),
            pageBgTop: adaptiveColor(light: (0.945, 0.925, 0.988), dark: (0.106, 0.094, 0.129)),
            pageBgBottom: adaptiveColor(light: (0.890, 0.851, 0.976), dark: (0.082, 0.071, 0.106)),
            cardBackground: adaptiveColor(light: (0.988, 0.976, 1.000), dark: (0.149, 0.133, 0.176)),
            cardBorder: adaptiveColor(light: (0.839, 0.788, 0.949), dark: (0.255, 0.220, 0.315))
        ),
        // 6. 落日珊瑚：珊瑚橘 × 雾海蓝
        DailyPalette(
            id: 5, emoji: "🌅", mascot: "🍊", sticker: "🧡🌊", name: "落日珊瑚", subtitle: "Sunset Coral · Sea Mist",
            primary: Color(red: 0.875, green: 0.478, blue: 0.345),
            secondary: Color(red: 0.925, green: 0.616, blue: 0.506),
            warmAccent: Color(red: 0.361, green: 0.522, blue: 0.600),
            pageBgTop: adaptiveColor(light: (0.992, 0.933, 0.910), dark: (0.125, 0.094, 0.086)),
            pageBgBottom: adaptiveColor(light: (0.976, 0.859, 0.816), dark: (0.102, 0.075, 0.067)),
            cardBackground: adaptiveColor(light: (1.000, 0.984, 0.976), dark: (0.169, 0.133, 0.122)),
            cardBorder: adaptiveColor(light: (0.949, 0.812, 0.761), dark: (0.315, 0.220, 0.195))
        ),
        // 7. 薄荷松石：松石青 × 暖沙金
        DailyPalette(
            id: 6, emoji: "🧊", mascot: "🐚", sticker: "🩵✨", name: "薄荷松石", subtitle: "Mint Turquoise · Sand",
            primary: Color(red: 0.231, green: 0.608, blue: 0.588),
            secondary: Color(red: 0.392, green: 0.718, blue: 0.698),
            warmAccent: Color(red: 0.831, green: 0.651, blue: 0.416),
            pageBgTop: adaptiveColor(light: (0.902, 0.965, 0.961), dark: (0.078, 0.114, 0.114)),
            pageBgBottom: adaptiveColor(light: (0.812, 0.929, 0.922), dark: (0.059, 0.094, 0.094)),
            cardBackground: adaptiveColor(light: (0.973, 0.992, 0.992), dark: (0.114, 0.157, 0.157)),
            cardBorder: adaptiveColor(light: (0.729, 0.886, 0.875), dark: (0.185, 0.275, 0.270))
        ),
        // 8. 焦糖摩卡：摩卡棕 × 冰川蓝
        DailyPalette(
            id: 7, emoji: "☕️", mascot: "🥐", sticker: "🤎❄️", name: "焦糖摩卡", subtitle: "Caramel Mocha · Glacier",
            primary: Color(red: 0.557, green: 0.373, blue: 0.243),
            secondary: Color(red: 0.682, green: 0.506, blue: 0.376),
            warmAccent: Color(red: 0.486, green: 0.655, blue: 0.769),
            pageBgTop: adaptiveColor(light: (0.961, 0.925, 0.894), dark: (0.118, 0.102, 0.090)),
            pageBgBottom: adaptiveColor(light: (0.918, 0.851, 0.792), dark: (0.094, 0.078, 0.067)),
            cardBackground: adaptiveColor(light: (1.000, 0.992, 0.984), dark: (0.161, 0.141, 0.125)),
            cardBorder: adaptiveColor(light: (0.875, 0.796, 0.725), dark: (0.285, 0.230, 0.188))
        ),
        // 9. 羊绒雾灰：银雾灰 × 玫瑰金
        DailyPalette(
            id: 8, emoji: "🥂", mascot: "🕊️", sticker: "🩶✨", name: "羊绒雾灰", subtitle: "Cashmere Mist · Rose Gold",
            primary: Color(red: 0.420, green: 0.439, blue: 0.478),
            secondary: Color(red: 0.553, green: 0.573, blue: 0.612),
            warmAccent: Color(red: 0.824, green: 0.635, blue: 0.557),
            pageBgTop: adaptiveColor(light: (0.937, 0.941, 0.953), dark: (0.094, 0.098, 0.106)),
            pageBgBottom: adaptiveColor(light: (0.882, 0.890, 0.914), dark: (0.071, 0.075, 0.086)),
            cardBackground: adaptiveColor(light: (0.988, 0.988, 0.996), dark: (0.137, 0.141, 0.153)),
            cardBorder: adaptiveColor(light: (0.831, 0.843, 0.875), dark: (0.240, 0.248, 0.270))
        )
    ]

    private static let manualIndexKey = "raina_manual_theme_index"

    /// 手动指定的皮肤索引（nil 表示按天自动 9 天轮换）
    public static var manualOverrideIndex: Int? {
        get {
            guard UserDefaults.standard.object(forKey: manualIndexKey) != nil else { return nil }
            let val = UserDefaults.standard.integer(forKey: manualIndexKey)
            return allPalettes.indices.contains(val) ? val : nil
        }
        set {
            if let idx = newValue, allPalettes.indices.contains(idx) {
                UserDefaults.standard.set(idx, forKey: manualIndexKey)
            } else {
                UserDefaults.standard.removeObject(forKey: manualIndexKey)
            }
        }
    }

    /// 自动轮换索引（基于年度第几天，9 天内绝不重复）
    public static var autoDailyIndex: Int {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return (dayOfYear - 1) % allPalettes.count
    }

    /// 当前生效的皮肤
    public static var todayPalette: DailyPalette {
        let idx = manualOverrideIndex ?? autoDailyIndex
        return allPalettes[idx]
    }

    public static var primary: Color { todayPalette.primary }
    public static var secondary: Color { todayPalette.secondary }
    public static var warmAccent: Color { todayPalette.warmAccent }
    /// 主题专属象牙白/纸感卡片底色
    public static var cardBackground: Color { todayPalette.cardBackground }
    /// 主题专属极细卡片边框色
    public static var cardBorder: Color { todayPalette.cardBorder }
    /// 低饱和鼠尾草绿（完成/健康状态）
    public static let sageGreen = Color(red: 0.420, green: 0.561, blue: 0.463)
    /// 柔和暖沙色底纹
    public static let sand = Color(red: 0.722, green: 0.624, blue: 0.510)
    /// 柔和卡片背景（兼容旧引用，统一走主题纸感卡片底色）
    public static var softCard: Color { todayPalette.cardBackground }
    /// 主按钮低饱和柔和渐变
    public static var primaryGradient: LinearGradient {
        LinearGradient(
            colors: [primary, secondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    /// 页面高级纸感时尚拼色渐变底色
    public static var pageBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [todayPalette.pageBgTop, todayPalette.pageBgBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
