import SwiftUI

/// Raina 16 套高级奶油卡通手账皮肤（淡彩渐变底色 + 萌宠贴纸 + 低饱和温柔不刺眼的高级按键色）
/// 默认按天自动轮换 16 天不重复，支持首页/设置页随时手动切换
public enum RainaTheme {
    public struct DailyPalette: Identifiable, Equatable {
        public let id: Int
        public let emoji: String
        public let mascot: String
        public let sticker: String
        public let name: String
        /// 高级柔和主按键色（低饱和耐看不刺眼）
        public let primary: Color
        /// 辅助渐变色
        public let secondary: Color
        /// 温柔点缀色
        public let warmAccent: Color
        /// 页面淡彩手账顶部/底部渐变底色
        public let pageBgTop: Color
        public let pageBgBottom: Color
    }

    /// 16 套奶油莫兰迪卡通手账皮肤（高级不刺眼）
    public static let allPalettes: [DailyPalette] = [
        DailyPalette(id: 0,  emoji: "🍓", mascot: "🧸", sticker: "🍓✨", name: "草莓奶油熊",
                     primary: Color(red: 0.78, green: 0.49, blue: 0.56), secondary: Color(red: 0.85, green: 0.62, blue: 0.68), warmAccent: Color(red: 0.80, green: 0.56, blue: 0.48),
                     pageBgTop: Color(red: 0.99, green: 0.96, blue: 0.97), pageBgBottom: Color(red: 0.98, green: 0.93, blue: 0.95)),
        DailyPalette(id: 1,  emoji: "🍋", mascot: "🐶", sticker: "🍋🌼", name: "柠檬小狗日记",
                     primary: Color(red: 0.76, green: 0.61, blue: 0.33), secondary: Color(red: 0.83, green: 0.71, blue: 0.46), warmAccent: Color(red: 0.46, green: 0.66, blue: 0.54),
                     pageBgTop: Color(red: 0.99, green: 0.98, blue: 0.94), pageBgBottom: Color(red: 0.98, green: 0.96, blue: 0.89)),
        DailyPalette(id: 2,  emoji: "☁️", mascot: "🐱", sticker: "☁️⭐", name: "蓝莓云朵猫",
                     primary: Color(red: 0.42, green: 0.58, blue: 0.73), secondary: Color(red: 0.55, green: 0.69, blue: 0.82), warmAccent: Color(red: 0.76, green: 0.58, blue: 0.52),
                     pageBgTop: Color(red: 0.95, green: 0.98, blue: 1.00), pageBgBottom: Color(red: 0.92, green: 0.96, blue: 0.99)),
        DailyPalette(id: 3,  emoji: "🍑", mascot: "🐰", sticker: "🍑🌸", name: "蜜桃兔兔手账",
                     primary: Color(red: 0.81, green: 0.53, blue: 0.46), secondary: Color(red: 0.87, green: 0.65, blue: 0.58), warmAccent: Color(red: 0.62, green: 0.54, blue: 0.66),
                     pageBgTop: Color(red: 0.99, green: 0.96, blue: 0.95), pageBgBottom: Color(red: 0.98, green: 0.93, blue: 0.90)),
        DailyPalette(id: 4,  emoji: "🍵", mascot: "🐸", sticker: "🍀🍮", name: "抹茶布丁蛙",
                     primary: Color(red: 0.44, green: 0.62, blue: 0.50), secondary: Color(red: 0.56, green: 0.71, blue: 0.60), warmAccent: Color(red: 0.78, green: 0.62, blue: 0.41),
                     pageBgTop: Color(red: 0.95, green: 0.98, blue: 0.95), pageBgBottom: Color(red: 0.91, green: 0.96, blue: 0.92)),
        DailyPalette(id: 5,  emoji: "🍇", mascot: "🐑", sticker: "🍇💜", name: "葡萄奶昔羊",
                     primary: Color(red: 0.56, green: 0.49, blue: 0.70), secondary: Color(red: 0.67, green: 0.61, blue: 0.79), warmAccent: Color(red: 0.79, green: 0.57, blue: 0.58),
                     pageBgTop: Color(red: 0.97, green: 0.96, blue: 0.99), pageBgBottom: Color(red: 0.94, green: 0.92, blue: 0.98)),
        DailyPalette(id: 6,  emoji: "🍊", mascot: "🦊", sticker: "🍊🫧", name: "橘子汽水狐",
                     primary: Color(red: 0.80, green: 0.54, blue: 0.37), secondary: Color(red: 0.87, green: 0.66, blue: 0.51), warmAccent: Color(red: 0.45, green: 0.59, blue: 0.60),
                     pageBgTop: Color(red: 0.99, green: 0.97, blue: 0.94), pageBgBottom: Color(red: 0.98, green: 0.94, blue: 0.89)),
        DailyPalette(id: 7,  emoji: "🍒", mascot: "🐼", sticker: "🍒🎀", name: "樱桃小熊猫",
                     primary: Color(red: 0.75, green: 0.42, blue: 0.48), secondary: Color(red: 0.83, green: 0.55, blue: 0.60), warmAccent: Color(red: 0.50, green: 0.55, blue: 0.60),
                     pageBgTop: Color(red: 0.99, green: 0.95, blue: 0.96), pageBgBottom: Color(red: 0.97, green: 0.92, blue: 0.93)),
        DailyPalette(id: 8,  emoji: "🌊", mascot: "🐳", sticker: "🫧🐚", name: "薄荷苏打鲸",
                     primary: Color(red: 0.34, green: 0.61, blue: 0.61), secondary: Color(red: 0.48, green: 0.71, blue: 0.71), warmAccent: Color(red: 0.78, green: 0.59, blue: 0.50),
                     pageBgTop: Color(red: 0.94, green: 0.99, blue: 0.98), pageBgBottom: Color(red: 0.90, green: 0.97, blue: 0.96)),
        DailyPalette(id: 9,  emoji: "🍯", mascot: "🐻", sticker: "🍯🍞", name: "蜂蜜吐司熊",
                     primary: Color(red: 0.70, green: 0.54, blue: 0.38), secondary: Color(red: 0.79, green: 0.65, blue: 0.50), warmAccent: Color(red: 0.51, green: 0.58, blue: 0.52),
                     pageBgTop: Color(red: 0.99, green: 0.97, blue: 0.94), pageBgBottom: Color(red: 0.97, green: 0.94, blue: 0.89)),
        DailyPalette(id: 10, emoji: "🌸", mascot: "🐈", sticker: "🌸🍡", name: "樱花糯米团",
                     primary: Color(red: 0.76, green: 0.52, blue: 0.62), secondary: Color(red: 0.84, green: 0.65, blue: 0.73), warmAccent: Color(red: 0.52, green: 0.62, blue: 0.56),
                     pageBgTop: Color(red: 0.99, green: 0.96, blue: 0.98), pageBgBottom: Color(red: 0.98, green: 0.93, blue: 0.96)),
        DailyPalette(id: 11, emoji: "✨", mascot: "🦌", sticker: "🌙⭐", name: "星空梦境鹿",
                     primary: Color(red: 0.44, green: 0.50, blue: 0.71), secondary: Color(red: 0.56, green: 0.61, blue: 0.79), warmAccent: Color(red: 0.80, green: 0.65, blue: 0.40),
                     pageBgTop: Color(red: 0.95, green: 0.96, blue: 0.99), pageBgBottom: Color(red: 0.92, green: 0.93, blue: 0.98)),
        DailyPalette(id: 12, emoji: "🥑", mascot: "🦖", sticker: "🥑🌿", name: "牛油果恐龙",
                     primary: Color(red: 0.49, green: 0.63, blue: 0.42), secondary: Color(red: 0.61, green: 0.73, blue: 0.54), warmAccent: Color(red: 0.78, green: 0.60, blue: 0.44),
                     pageBgTop: Color(red: 0.96, green: 0.98, blue: 0.94), pageBgBottom: Color(red: 0.93, green: 0.96, blue: 0.89)),
        DailyPalette(id: 13, emoji: "🍮", mascot: "🐕", sticker: "🍮🐾", name: "焦糖布丁狗",
                     primary: Color(red: 0.74, green: 0.56, blue: 0.36), secondary: Color(red: 0.82, green: 0.67, blue: 0.49), warmAccent: Color(red: 0.58, green: 0.44, blue: 0.35),
                     pageBgTop: Color(red: 0.99, green: 0.97, blue: 0.93), pageBgBottom: Color(red: 0.97, green: 0.94, blue: 0.88)),
        DailyPalette(id: 14, emoji: "🍧", mascot: "🐧", sticker: "🍧❄️", name: "海盐冰淇淋",
                     primary: Color(red: 0.39, green: 0.59, blue: 0.72), secondary: Color(red: 0.52, green: 0.70, blue: 0.81), warmAccent: Color(red: 0.79, green: 0.54, blue: 0.60),
                     pageBgTop: Color(red: 0.95, green: 0.98, blue: 1.00), pageBgBottom: Color(red: 0.91, green: 0.96, blue: 0.99)),
        DailyPalette(id: 15, emoji: "🎀", mascot: "🦄", sticker: "🦄🌈", name: "棉花糖独角兽",
                     primary: Color(red: 0.66, green: 0.50, blue: 0.72), secondary: Color(red: 0.79, green: 0.58, blue: 0.72), warmAccent: Color(red: 0.49, green: 0.62, blue: 0.73),
                     pageBgTop: Color(red: 0.98, green: 0.96, blue: 0.99), pageBgBottom: Color(red: 0.96, green: 0.92, blue: 0.98))
    ]

    private static let manualIndexKey = "raina_manual_theme_index"

    /// 手动指定的皮肤索引（nil 表示按天自动 16 天轮换）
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

    /// 自动轮换索引（基于年度第几天，16 天内绝不重复）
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
    /// 低饱和鼠尾草绿（完成/健康状态）
    public static let sageGreen = Color(red: 0.420, green: 0.580, blue: 0.478)
    /// 柔和暖沙色底纹
    public static let sand = Color(red: 0.722, green: 0.624, blue: 0.510)
    /// 柔和卡片背景
    public static let softCard = Color(.secondarySystemBackground)
    /// 主按钮低饱和柔和渐变
    public static var primaryGradient: LinearGradient {
        LinearGradient(
            colors: [primary, secondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    /// 页面淡彩卡通手账渐变底色
    public static var pageBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [todayPalette.pageBgTop, todayPalette.pageBgBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
