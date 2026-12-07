import SwiftUI

/// Raina 16 套知性莫兰迪主题皮肤（默认按天自动轮换 16 天不重复，也支持随时手动切换）
public enum RainaTheme {
    public struct DailyPalette: Identifiable, Equatable {
        public let id: Int
        public let name: String
        public let primary: Color
        public let secondary: Color
        public let warmAccent: Color
    }

    /// 16 套低饱和高质感莫兰迪配色方案
    public static let allPalettes: [DailyPalette] = [
        DailyPalette(id: 0,  name: "雾霾青灰",   primary: Color(red: 0.365, green: 0.478, blue: 0.478), secondary: Color(red: 0.431, green: 0.498, blue: 0.569), warmAccent: Color(red: 0.776, green: 0.545, blue: 0.467)),
        DailyPalette(id: 1,  name: "柔雾薰衣草", primary: Color(red: 0.498, green: 0.447, blue: 0.565), secondary: Color(red: 0.576, green: 0.525, blue: 0.627), warmAccent: Color(red: 0.788, green: 0.565, blue: 0.529)),
        DailyPalette(id: 2,  name: "鼠尾草苔绿", primary: Color(red: 0.388, green: 0.514, blue: 0.447), secondary: Color(red: 0.478, green: 0.569, blue: 0.510), warmAccent: Color(red: 0.761, green: 0.584, blue: 0.443)),
        DailyPalette(id: 3,  name: "暖沙琥珀",   primary: Color(red: 0.635, green: 0.506, blue: 0.388), secondary: Color(red: 0.714, green: 0.596, blue: 0.478), warmAccent: Color(red: 0.510, green: 0.451, blue: 0.400)),
        DailyPalette(id: 4,  name: "干枯玫瑰粉", primary: Color(red: 0.678, green: 0.463, blue: 0.494), secondary: Color(red: 0.745, green: 0.553, blue: 0.573), warmAccent: Color(red: 0.529, green: 0.478, blue: 0.541)),
        DailyPalette(id: 5,  name: "海盐雾蓝",   primary: Color(red: 0.376, green: 0.502, blue: 0.608), secondary: Color(red: 0.478, green: 0.576, blue: 0.659), warmAccent: Color(red: 0.796, green: 0.588, blue: 0.490)),
        DailyPalette(id: 6,  name: "暖陶土茶棕", primary: Color(red: 0.686, green: 0.459, blue: 0.396), secondary: Color(red: 0.749, green: 0.545, blue: 0.478), warmAccent: Color(red: 0.420, green: 0.525, blue: 0.475)),
        DailyPalette(id: 7,  name: "烟雨黛青",   primary: Color(red: 0.329, green: 0.424, blue: 0.486), secondary: Color(red: 0.435, green: 0.522, blue: 0.576), warmAccent: Color(red: 0.741, green: 0.573, blue: 0.475)),
        DailyPalette(id: 8,  name: "燕麦拿铁",   primary: Color(red: 0.588, green: 0.518, blue: 0.451), secondary: Color(red: 0.678, green: 0.616, blue: 0.553), warmAccent: Color(red: 0.467, green: 0.529, blue: 0.510)),
        DailyPalette(id: 9,  name: "灰调豆沙",   primary: Color(red: 0.620, green: 0.443, blue: 0.455), secondary: Color(red: 0.706, green: 0.549, blue: 0.557), warmAccent: Color(red: 0.494, green: 0.545, blue: 0.514)),
        DailyPalette(id: 10, name: "浅松针绿",   primary: Color(red: 0.341, green: 0.467, blue: 0.424), secondary: Color(red: 0.451, green: 0.561, blue: 0.518), warmAccent: Color(red: 0.753, green: 0.565, blue: 0.459)),
        DailyPalette(id: 11, name: "莫兰迪芋紫", primary: Color(red: 0.541, green: 0.455, blue: 0.529), secondary: Color(red: 0.635, green: 0.553, blue: 0.620), warmAccent: Color(red: 0.757, green: 0.600, blue: 0.514)),
        DailyPalette(id: 12, name: "冰川灰蓝",   primary: Color(red: 0.431, green: 0.529, blue: 0.584), secondary: Color(red: 0.537, green: 0.624, blue: 0.671), warmAccent: Color(red: 0.749, green: 0.561, blue: 0.518)),
        DailyPalette(id: 13, name: "焦糖肉桂",   primary: Color(red: 0.643, green: 0.451, blue: 0.369), secondary: Color(red: 0.729, green: 0.557, blue: 0.478), warmAccent: Color(red: 0.431, green: 0.510, blue: 0.525)),
        DailyPalette(id: 14, name: "青瓷玉灰",   primary: Color(red: 0.424, green: 0.549, blue: 0.533), secondary: Color(red: 0.529, green: 0.635, blue: 0.620), warmAccent: Color(red: 0.765, green: 0.569, blue: 0.494)),
        DailyPalette(id: 15, name: "暮色浆果",   primary: Color(red: 0.533, green: 0.396, blue: 0.463), secondary: Color(red: 0.631, green: 0.506, blue: 0.565), warmAccent: Color(red: 0.725, green: 0.588, blue: 0.486))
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
