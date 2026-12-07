import SwiftUI

/// Raina 每日一色知性莫兰迪主题色（周一至周日 7 套不重复低饱和配色，每天自动焕新）
public enum RainaTheme {
    public struct DailyPalette {
        public let name: String
        public let primary: Color
        public let secondary: Color
        public let warmAccent: Color
    }

    /// 按当天星期（1=周日 ... 7=周六）返回当日专属莫兰迪主题，7 天绝不重复
    public static var todayPalette: DailyPalette {
        let wd = Calendar.current.component(.weekday, from: Date())
        switch wd {
        case 2: // 周一 · 雾霾青灰
            return DailyPalette(
                name: "雾霾青灰",
                primary: Color(red: 0.365, green: 0.478, blue: 0.478),
                secondary: Color(red: 0.431, green: 0.498, blue: 0.569),
                warmAccent: Color(red: 0.776, green: 0.545, blue: 0.467)
            )
        case 3: // 周二 · 柔雾薰衣草
            return DailyPalette(
                name: "柔雾薰衣草",
                primary: Color(red: 0.498, green: 0.447, blue: 0.565),
                secondary: Color(red: 0.576, green: 0.525, blue: 0.627),
                warmAccent: Color(red: 0.788, green: 0.565, blue: 0.529)
            )
        case 4: // 周三 · 鼠尾草苔绿
            return DailyPalette(
                name: "鼠尾草苔绿",
                primary: Color(red: 0.388, green: 0.514, blue: 0.447),
                secondary: Color(red: 0.478, green: 0.569, blue: 0.510),
                warmAccent: Color(red: 0.761, green: 0.584, blue: 0.443)
            )
        case 5: // 周四 · 暖沙琥珀
            return DailyPalette(
                name: "暖沙琥珀",
                primary: Color(red: 0.635, green: 0.506, blue: 0.388),
                secondary: Color(red: 0.714, green: 0.596, blue: 0.478),
                warmAccent: Color(red: 0.510, green: 0.451, blue: 0.400)
            )
        case 6: // 周五 · 干枯玫瑰粉
            return DailyPalette(
                name: "干枯玫瑰粉",
                primary: Color(red: 0.678, green: 0.463, blue: 0.494),
                secondary: Color(red: 0.745, green: 0.553, blue: 0.573),
                warmAccent: Color(red: 0.529, green: 0.478, blue: 0.541)
            )
        case 7: // 周六 · 海盐雾蓝
            return DailyPalette(
                name: "海盐雾蓝",
                primary: Color(red: 0.376, green: 0.502, blue: 0.608),
                secondary: Color(red: 0.478, green: 0.576, blue: 0.659),
                warmAccent: Color(red: 0.796, green: 0.588, blue: 0.490)
            )
        default: // 周日 · 暖陶土茶棕
            return DailyPalette(
                name: "暖陶土茶棕",
                primary: Color(red: 0.686, green: 0.459, blue: 0.396),
                secondary: Color(red: 0.749, green: 0.545, blue: 0.478),
                warmAccent: Color(red: 0.420, green: 0.525, blue: 0.475)
            )
        }
    }

    public static var primary: Color { todayPalette.primary }
    public static var secondary: Color { todayPalette.secondary }
    public static var warmAccent: Color { todayPalette.warmAccent }
    /// 低饱和鼠尾草绿（完成/健康状态 #6B8E78）
    public static let sageGreen = Color(red: 0.420, green: 0.557, blue: 0.471)
    /// 柔和暖沙色底纹 (#B89F82)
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
}
