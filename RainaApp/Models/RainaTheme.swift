import SwiftUI
import UIKit

/// Raina 9 套高级格调·时尚拼色主题（法式轻奢 · 东方瓷釉 · 现代撞色美学）
/// 默认按天自动轮换 9 天不重复，支持首页/设置页随时手动切换
public enum RainaTheme {
    public struct DailyPalette: Identifiable, Equatable {
        public let id: Int
        public let emoji: String
        public let mascot: String
        public let sticker: String
        public let name: String
        public let subtitle: String
        /// 低饱和艺术主色（按钮/核心高亮）
        public let primary: Color
        /// 辅助柔和渐变色
        public let secondary: Color
        /// 时尚拼色/撞色点缀（用于进度条、标签、拼色圆点）
        public let warmAccent: Color
        /// 页面纸感浅彩顶部/底部渐变底色（自动适配深浅色模式）
        public let pageBgTop: Color
        public let pageBgBottom: Color
        /// 象牙白/宣纸感卡片底色（自动适配深浅色模式）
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

    /// 9 套高级格调·时尚拼色主题（温和护眼不刺眼，9 天轮换不重复）
    public static let allPalettes: [DailyPalette] = [
        // 1. 塞纳玫瑰茶：干枯玫瑰烟粉 × 香槟暖金
        DailyPalette(
            id: 0, emoji: "🥀", mascot: "🩰", sticker: "🌹✨", name: "塞纳玫瑰茶", subtitle: "Rose Thé · Paris",
            primary: Color(red: 0.659, green: 0.392, blue: 0.431),
            secondary: Color(red: 0.761, green: 0.533, blue: 0.565),
            warmAccent: Color(red: 0.761, green: 0.624, blue: 0.471),
            pageBgTop: adaptiveColor(light: (0.973, 0.953, 0.945), dark: (0.118, 0.098, 0.102)),
            pageBgBottom: adaptiveColor(light: (0.941, 0.894, 0.882), dark: (0.094, 0.078, 0.082)),
            cardBackground: adaptiveColor(light: (1.000, 0.988, 0.984), dark: (0.157, 0.133, 0.137)),
            cardBorder: adaptiveColor(light: (0.914, 0.855, 0.839), dark: (0.290, 0.220, 0.230))
        ),
        // 2. 焦糖燕麦拿铁：烘焙焦糖棕 × 鼠尾草绿
        DailyPalette(
            id: 1, emoji: "☕️", mascot: "🥐", sticker: "☕️🌿", name: "焦糖燕麦拿铁", subtitle: "Oat Latte · Daikanyama",
            primary: Color(red: 0.604, green: 0.420, blue: 0.275),
            secondary: Color(red: 0.722, green: 0.545, blue: 0.400),
            warmAccent: Color(red: 0.420, green: 0.541, blue: 0.463),
            pageBgTop: adaptiveColor(light: (0.969, 0.949, 0.918), dark: (0.118, 0.106, 0.094)),
            pageBgBottom: adaptiveColor(light: (0.925, 0.886, 0.827), dark: (0.094, 0.082, 0.071)),
            cardBackground: adaptiveColor(light: (1.000, 0.992, 0.976), dark: (0.161, 0.145, 0.129)),
            cardBorder: adaptiveColor(light: (0.902, 0.851, 0.780), dark: (0.280, 0.235, 0.195))
        ),
        // 3. 宋瓷天青釉：雨过天青蓝 × 浅暖杏陶
        DailyPalette(
            id: 2, emoji: "🫖", mascot: "🦢", sticker: "🩵☁️", name: "宋瓷天青釉", subtitle: "Celadon Mist · Song",
            primary: Color(red: 0.306, green: 0.471, blue: 0.529),
            secondary: Color(red: 0.447, green: 0.600, blue: 0.655),
            warmAccent: Color(red: 0.741, green: 0.576, blue: 0.459),
            pageBgTop: adaptiveColor(light: (0.941, 0.957, 0.961), dark: (0.086, 0.106, 0.114)),
            pageBgBottom: adaptiveColor(light: (0.878, 0.918, 0.922), dark: (0.067, 0.086, 0.094)),
            cardBackground: adaptiveColor(light: (0.980, 0.988, 0.988), dark: (0.125, 0.149, 0.157)),
            cardBorder: adaptiveColor(light: (0.827, 0.878, 0.886), dark: (0.200, 0.255, 0.270))
        ),
        // 4. 京都苔藓茶：宇治沉静茶绿 × 暖胡桃木
        DailyPalette(
            id: 3, emoji: "🍵", mascot: "🎋", sticker: "🍃🪵", name: "京都苔藓茶", subtitle: "Kyoto Matcha · Arashiyama",
            primary: Color(red: 0.345, green: 0.471, blue: 0.357),
            secondary: Color(red: 0.478, green: 0.604, blue: 0.490),
            warmAccent: Color(red: 0.659, green: 0.518, blue: 0.357),
            pageBgTop: adaptiveColor(light: (0.953, 0.961, 0.937), dark: (0.090, 0.106, 0.094)),
            pageBgBottom: adaptiveColor(light: (0.894, 0.918, 0.878), dark: (0.071, 0.086, 0.075)),
            cardBackground: adaptiveColor(light: (0.988, 0.992, 0.984), dark: (0.129, 0.149, 0.133)),
            cardBorder: adaptiveColor(light: (0.847, 0.882, 0.827), dark: (0.215, 0.255, 0.220))
        ),
        // 5. 维也纳烟紫：高级鸢尾烟紫 × 裸粉香槟
        DailyPalette(
            id: 4, emoji: "🪻", mascot: "🌙", sticker: "💜✨", name: "维也纳烟紫", subtitle: "Smoky Iris · Vienna",
            primary: Color(red: 0.463, green: 0.384, blue: 0.557),
            secondary: Color(red: 0.592, green: 0.518, blue: 0.678),
            warmAccent: Color(red: 0.710, green: 0.525, blue: 0.545),
            pageBgTop: adaptiveColor(light: (0.957, 0.945, 0.969), dark: (0.106, 0.094, 0.118)),
            pageBgBottom: adaptiveColor(light: (0.910, 0.882, 0.937), dark: (0.082, 0.075, 0.098)),
            cardBackground: adaptiveColor(light: (0.992, 0.988, 1.000), dark: (0.145, 0.133, 0.161)),
            cardBorder: adaptiveColor(light: (0.875, 0.839, 0.910), dark: (0.250, 0.220, 0.285))
        ),
        // 6. 托斯卡纳暖陶：落日赤陶暖橘 × 橄榄灰绿
        DailyPalette(
            id: 5, emoji: "🏺", mascot: "🍊", sticker: "🧡🫒", name: "托斯卡纳暖陶", subtitle: "Terracotta Cream · Tuscany",
            primary: Color(red: 0.710, green: 0.416, blue: 0.298),
            secondary: Color(red: 0.800, green: 0.537, blue: 0.427),
            warmAccent: Color(red: 0.427, green: 0.502, blue: 0.420),
            pageBgTop: adaptiveColor(light: (0.973, 0.949, 0.925), dark: (0.122, 0.098, 0.090)),
            pageBgBottom: adaptiveColor(light: (0.937, 0.882, 0.839), dark: (0.098, 0.078, 0.071)),
            cardBackground: adaptiveColor(light: (1.000, 0.992, 0.980), dark: (0.165, 0.137, 0.125)),
            cardBorder: adaptiveColor(light: (0.910, 0.847, 0.800), dark: (0.295, 0.225, 0.195))
        ),
        // 7. 摩纳哥海盐（时尚拼色）：深海牛仔蓝 × 奶油黄油黄
        DailyPalette(
            id: 6, emoji: "⛵️", mascot: "🐚", sticker: "💙🧈", name: "摩纳哥海盐", subtitle: "Monaco Salt · Denim & Butter",
            primary: Color(red: 0.282, green: 0.424, blue: 0.569),
            secondary: Color(red: 0.431, green: 0.561, blue: 0.690),
            warmAccent: Color(red: 0.824, green: 0.678, blue: 0.369),
            pageBgTop: adaptiveColor(light: (0.941, 0.957, 0.976), dark: (0.086, 0.102, 0.122)),
            pageBgBottom: adaptiveColor(light: (0.957, 0.937, 0.878), dark: (0.094, 0.094, 0.082)),
            cardBackground: adaptiveColor(light: (0.992, 0.992, 0.984), dark: (0.129, 0.145, 0.165)),
            cardBorder: adaptiveColor(light: (0.835, 0.867, 0.902), dark: (0.215, 0.250, 0.295))
        ),
        // 8. 波尔多丝绒（法式复古拼色）：低饱和波尔多酒红 × 复古香槟金
        DailyPalette(
            id: 7, emoji: "🍷", mascot: "🎀", sticker: "🍒✨", name: "波尔多丝绒", subtitle: "Bordeaux Velvet · Vintage",
            primary: Color(red: 0.549, green: 0.263, blue: 0.314),
            secondary: Color(red: 0.675, green: 0.400, blue: 0.447),
            warmAccent: Color(red: 0.769, green: 0.651, blue: 0.463),
            pageBgTop: adaptiveColor(light: (0.980, 0.961, 0.953), dark: (0.122, 0.086, 0.094)),
            pageBgBottom: adaptiveColor(light: (0.941, 0.894, 0.886), dark: (0.094, 0.067, 0.075)),
            cardBackground: adaptiveColor(light: (1.000, 0.992, 0.988), dark: (0.165, 0.122, 0.129)),
            cardBorder: adaptiveColor(light: (0.898, 0.831, 0.824), dark: (0.310, 0.205, 0.220))
        ),
        // 9. 羊绒雾灰（高级清雅拼色）：丝绸羊绒银灰 × 柔雾香槟金
        DailyPalette(
            id: 8, emoji: "🥂", mascot: "🕊️", sticker: "🩶✨", name: "羊绒雾灰", subtitle: "Cashmere Mist · Champagne",
            primary: Color(red: 0.416, green: 0.427, blue: 0.455),
            secondary: Color(red: 0.569, green: 0.580, blue: 0.612),
            warmAccent: Color(red: 0.788, green: 0.663, blue: 0.545),
            pageBgTop: adaptiveColor(light: (0.961, 0.965, 0.973), dark: (0.094, 0.098, 0.106)),
            pageBgBottom: adaptiveColor(light: (0.910, 0.914, 0.929), dark: (0.071, 0.075, 0.086)),
            cardBackground: adaptiveColor(light: (0.992, 0.994, 0.998), dark: (0.137, 0.141, 0.153)),
            cardBorder: adaptiveColor(light: (0.851, 0.859, 0.882), dark: (0.240, 0.248, 0.270))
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
    /// 主题专属象牙白/宣纸感卡片底色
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
