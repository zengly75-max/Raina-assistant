import SwiftUI

/// Raina 高质感知性低饱和莫兰迪主题色（告别高饱和荧光紫）
public enum RainaTheme {
    /// 主知性雾霾青灰 (#5D7A7A)
    public static let primary = Color(red: 0.365, green: 0.478, blue: 0.478)
    /// 辅助柔雾灰蓝 (#6E7F91)
    public static let secondary = Color(red: 0.431, green: 0.498, blue: 0.569)
    /// 温柔暖陶土点缀 (#C68B77)
    public static let warmAccent = Color(red: 0.776, green: 0.545, blue: 0.467)
    /// 低饱和鼠尾草绿（完成/健康状态 #6B8E78）
    public static let sageGreen = Color(red: 0.420, green: 0.557, blue: 0.471)
    /// 柔和暖沙色底纹 (#B89F82)
    public static let sand = Color(red: 0.722, green: 0.624, blue: 0.510)
    /// 柔和卡片背景
    public static let softCard = Color(.secondarySystemBackground)
    /// 主按钮低饱和柔和渐变
    public static let primaryGradient = LinearGradient(
        colors: [primary, secondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
