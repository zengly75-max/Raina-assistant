import Foundation

/// 单项食物热量估算明细
public struct CalorieEstimateItem: Identifiable, Equatable {
    public let id = UUID()
    public let name: String
    public let detail: String
    public let calories: Int
}

/// 完整热量估算结果（含总热量与逐项明细）
public struct CalorieEstimateBreakdown: Equatable {
    public let totalCalories: Int
    public let items: [CalorieEstimateItem]
}

/// 离线饮食记录、精准热量估算与进食窗计算引擎（需求5）
public final class NutritionAndCalorieEngine {
    private let store: LocalDataStore
    private let calendar: Calendar

    /// 食物营养条目（参考《中国食物成分表》标准值）
    public struct FoodNutritionEntry {
        public let keyword: String
        /// 每 100g 或 100ml 热量（千卡）
        public let kcalPer100g: Double
        /// 常见“一份/一碗/一杯/一盘”的默认克重（g/ml）
        public let defaultServingGrams: Double
        /// 按“个/颗/片/根/块/串/只”计数时的单件热量（若为 nil，则按 defaultServingGrams 折算）
        public let kcalPerPiece: Double?
        /// 是否为饮品（用于无糖/半糖/加奶盖修饰词调节）
        public let isDrink: Bool

        public var defaultServingCalories: Int {
            Int((kcalPer100g * defaultServingGrams / 100.0).rounded())
        }
    }

    /// 本地内置 160+ 种中国常见食物精准热量库（依据《中国食物成分表》）
    public static let foodDatabase: [FoodNutritionEntry] = [
        // 零卡/极低卡饮品
        FoodNutritionEntry(keyword: "无糖可乐", kcalPer100g: 0, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "零度可乐", kcalPer100g: 0, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "无糖雪碧", kcalPer100g: 0, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "无糖茶", kcalPer100g: 0, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "东方树叶", kcalPer100g: 0, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "气泡水", kcalPer100g: 0, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "苏打水", kcalPer100g: 0, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "白开水", kcalPer100g: 0, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "矿泉水", kcalPer100g: 0, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "乌龙茶", kcalPer100g: 0, defaultServingGrams: 400, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "绿茶", kcalPer100g: 0, defaultServingGrams: 400, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "红茶", kcalPer100g: 0, defaultServingGrams: 400, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "冰美式", kcalPer100g: 4, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "美式咖啡", kcalPer100g: 4, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "美式", kcalPer100g: 4, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "黑咖啡", kcalPer100g: 3, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: true),

        // 咖啡、奶茶、饮品
        FoodNutritionEntry(keyword: "生椰拿铁", kcalPer100g: 62, defaultServingGrams: 380, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "燕麦拿铁", kcalPer100g: 45, defaultServingGrams: 380, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "拿铁", kcalPer100g: 48, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "卡布奇诺", kcalPer100g: 45, defaultServingGrams: 320, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "摩卡", kcalPer100g: 78, defaultServingGrams: 360, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "珍珠奶茶", kcalPer100g: 85, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "波霸奶茶", kcalPer100g: 85, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "芝士奶盖", kcalPer100g: 95, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "霸王茶姬", kcalPer100g: 42, defaultServingGrams: 480, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "轻乳茶", kcalPer100g: 40, defaultServingGrams: 480, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "奶茶", kcalPer100g: 72, defaultServingGrams: 480, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "柠檬茶", kcalPer100g: 36, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "果茶", kcalPer100g: 44, defaultServingGrams: 500, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "可乐", kcalPer100g: 43, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "雪碧", kcalPer100g: 42, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "橙汁", kcalPer100g: 45, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "椰子水", kcalPer100g: 20, defaultServingGrams: 330, kcalPerPiece: nil, isDrink: true),

        // 蛋奶豆浆
        FoodNutritionEntry(keyword: "水煮蛋", kcalPer100g: 144, defaultServingGrams: 52, kcalPerPiece: 75, isDrink: false),
        FoodNutritionEntry(keyword: "煮鸡蛋", kcalPer100g: 144, defaultServingGrams: 52, kcalPerPiece: 75, isDrink: false),
        FoodNutritionEntry(keyword: "茶叶蛋", kcalPer100g: 148, defaultServingGrams: 52, kcalPerPiece: 77, isDrink: false),
        FoodNutritionEntry(keyword: "荷包蛋", kcalPer100g: 196, defaultServingGrams: 60, kcalPerPiece: 118, isDrink: false),
        FoodNutritionEntry(keyword: "煎蛋", kcalPer100g: 196, defaultServingGrams: 60, kcalPerPiece: 118, isDrink: false),
        FoodNutritionEntry(keyword: "鸡蛋羹", kcalPer100g: 68, defaultServingGrams: 180, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "蒸蛋", kcalPer100g: 68, defaultServingGrams: 180, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "蛋白", kcalPer100g: 52, defaultServingGrams: 35, kcalPerPiece: 18, isDrink: false),
        FoodNutritionEntry(keyword: "鸡蛋", kcalPer100g: 144, defaultServingGrams: 52, kcalPerPiece: 75, isDrink: false),
        FoodNutritionEntry(keyword: "无糖豆浆", kcalPer100g: 21.67, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "豆浆", kcalPer100g: 36, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "脱脂牛奶", kcalPer100g: 35, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "低脂牛奶", kcalPer100g: 46, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "纯牛奶", kcalPer100g: 62, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "牛奶", kcalPer100g: 62, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "无糖酸奶", kcalPer100g: 62, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "希腊酸奶", kcalPer100g: 95, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "酸奶", kcalPer100g: 85, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "豆腐脑", kcalPer100g: 28, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "豆花", kcalPer100g: 35, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),

        // 早餐、面点与主食
        FoodNutritionEntry(keyword: "燕麦片", kcalPer100g: 376, defaultServingGrams: 40, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "燕麦粥", kcalPer100g: 68, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "燕麦", kcalPer100g: 376, defaultServingGrams: 40, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "麦片", kcalPer100g: 380, defaultServingGrams: 40, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "全麦面包", kcalPer100g: 246, defaultServingGrams: 45, kcalPerPiece: 110, isDrink: false),
        FoodNutritionEntry(keyword: "全麦吐司", kcalPer100g: 246, defaultServingGrams: 45, kcalPerPiece: 110, isDrink: false),
        FoodNutritionEntry(keyword: "吐司", kcalPer100g: 270, defaultServingGrams: 42, kcalPerPiece: 113, isDrink: false),
        FoodNutritionEntry(keyword: "贝果", kcalPer100g: 265, defaultServingGrams: 95, kcalPerPiece: 252, isDrink: false),
        FoodNutritionEntry(keyword: "可颂", kcalPer100g: 406, defaultServingGrams: 65, kcalPerPiece: 264, isDrink: false),
        FoodNutritionEntry(keyword: "牛角包", kcalPer100g: 406, defaultServingGrams: 65, kcalPerPiece: 264, isDrink: false),
        FoodNutritionEntry(keyword: "欧包", kcalPer100g: 255, defaultServingGrams: 100, kcalPerPiece: 255, isDrink: false),
        FoodNutritionEntry(keyword: "面包", kcalPer100g: 295, defaultServingGrams: 70, kcalPerPiece: 206, isDrink: false),
        FoodNutritionEntry(keyword: "肉包", kcalPer100g: 235, defaultServingGrams: 80, kcalPerPiece: 188, isDrink: false),
        FoodNutritionEntry(keyword: "菜包", kcalPer100g: 185, defaultServingGrams: 80, kcalPerPiece: 148, isDrink: false),
        FoodNutritionEntry(keyword: "豆沙包", kcalPer100g: 245, defaultServingGrams: 75, kcalPerPiece: 184, isDrink: false),
        FoodNutritionEntry(keyword: "小笼包", kcalPer100g: 225, defaultServingGrams: 200, kcalPerPiece: 56, isDrink: false),
        FoodNutritionEntry(keyword: "生煎包", kcalPer100g: 265, defaultServingGrams: 200, kcalPerPiece: 80, isDrink: false),
        FoodNutritionEntry(keyword: "生煎", kcalPer100g: 265, defaultServingGrams: 200, kcalPerPiece: 80, isDrink: false),
        FoodNutritionEntry(keyword: "烧麦", kcalPer100g: 235, defaultServingGrams: 160, kcalPerPiece: 70, isDrink: false),
        FoodNutritionEntry(keyword: "包子", kcalPer100g: 220, defaultServingGrams: 80, kcalPerPiece: 176, isDrink: false),
        FoodNutritionEntry(keyword: "馒头", kcalPer100g: 223, defaultServingGrams: 90, kcalPerPiece: 200, isDrink: false),
        FoodNutritionEntry(keyword: "花卷", kcalPer100g: 230, defaultServingGrams: 85, kcalPerPiece: 195, isDrink: false),
        FoodNutritionEntry(keyword: "油条", kcalPer100g: 388, defaultServingGrams: 65, kcalPerPiece: 252, isDrink: false),
        FoodNutritionEntry(keyword: "煎饼果子", kcalPer100g: 235, defaultServingGrams: 220, kcalPerPiece: 517, isDrink: false),
        FoodNutritionEntry(keyword: "手抓饼", kcalPer100g: 315, defaultServingGrams: 130, kcalPerPiece: 410, isDrink: false),
        FoodNutritionEntry(keyword: "鸡蛋灌饼", kcalPer100g: 255, defaultServingGrams: 160, kcalPerPiece: 408, isDrink: false),
        FoodNutritionEntry(keyword: "葱油饼", kcalPer100g: 310, defaultServingGrams: 100, kcalPerPiece: 310, isDrink: false),
        FoodNutritionEntry(keyword: "肉夹馍", kcalPer100g: 265, defaultServingGrams: 170, kcalPerPiece: 450, isDrink: false),
        FoodNutritionEntry(keyword: "肠粉", kcalPer100g: 115, defaultServingGrams: 260, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "锅贴", kcalPer100g: 245, defaultServingGrams: 200, kcalPerPiece: 62, isDrink: false),
        FoodNutritionEntry(keyword: "水饺", kcalPer100g: 198, defaultServingGrams: 220, kcalPerPiece: 45, isDrink: false),
        FoodNutritionEntry(keyword: "饺子", kcalPer100g: 198, defaultServingGrams: 220, kcalPerPiece: 45, isDrink: false),
        FoodNutritionEntry(keyword: "馄饨", kcalPer100g: 145, defaultServingGrams: 250, kcalPerPiece: 32, isDrink: false),
        FoodNutritionEntry(keyword: "云吞", kcalPer100g: 145, defaultServingGrams: 250, kcalPerPiece: 32, isDrink: false),
        FoodNutritionEntry(keyword: "汤圆", kcalPer100g: 310, defaultServingGrams: 140, kcalPerPiece: 65, isDrink: false),
        FoodNutritionEntry(keyword: "粽子", kcalPer100g: 215, defaultServingGrams: 150, kcalPerPiece: 320, isDrink: false),
        FoodNutritionEntry(keyword: "杂粮饭", kcalPer100g: 114, defaultServingGrams: 160, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "糙米饭", kcalPer100g: 111, defaultServingGrams: 160, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "蛋炒饭", kcalPer100g: 175, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "炒饭", kcalPer100g: 180, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "盖浇饭", kcalPer100g: 155, defaultServingGrams: 400, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "米饭", kcalPer100g: 116, defaultServingGrams: 180, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "小米粥", kcalPer100g: 46, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "皮蛋瘦肉粥", kcalPer100g: 56, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "八宝粥", kcalPer100g: 85, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "白粥", kcalPer100g: 46, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "粥", kcalPer100g: 50, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "牛肉面", kcalPer100g: 120, defaultServingGrams: 450, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "热干面", kcalPer100g: 195, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "炸酱面", kcalPer100g: 165, defaultServingGrams: 320, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "拌面", kcalPer100g: 170, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "炒面", kcalPer100g: 185, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "意大利面", kcalPer100g: 155, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "意面", kcalPer100g: 155, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "方便面", kcalPer100g: 445, defaultServingGrams: 105, kcalPerPiece: 468, isDrink: false),
        FoodNutritionEntry(keyword: "泡面", kcalPer100g: 445, defaultServingGrams: 105, kcalPerPiece: 468, isDrink: false),
        FoodNutritionEntry(keyword: "面条", kcalPer100g: 110, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "螺蛳粉", kcalPer100g: 145, defaultServingGrams: 420, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "酸辣粉", kcalPer100g: 135, defaultServingGrams: 360, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "米线", kcalPer100g: 115, defaultServingGrams: 380, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "米粉", kcalPer100g: 118, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "河粉", kcalPer100g: 125, defaultServingGrams: 320, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "凉皮", kcalPer100g: 125, defaultServingGrams: 320, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "红薯", kcalPer100g: 86, defaultServingGrams: 180, kcalPerPiece: 155, isDrink: false),
        FoodNutritionEntry(keyword: "烤红薯", kcalPer100g: 102, defaultServingGrams: 200, kcalPerPiece: 204, isDrink: false),
        FoodNutritionEntry(keyword: "紫薯", kcalPer100g: 82, defaultServingGrams: 160, kcalPerPiece: 131, isDrink: false),
        FoodNutritionEntry(keyword: "玉米", kcalPer100g: 112, defaultServingGrams: 160, kcalPerPiece: 179, isDrink: false),
        FoodNutritionEntry(keyword: "山药", kcalPer100g: 57, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "土豆", kcalPer100g: 81, defaultServingGrams: 150, kcalPerPiece: 120, isDrink: false),
        FoodNutritionEntry(keyword: "南瓜", kcalPer100g: 23, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "三明治", kcalPer100g: 235, defaultServingGrams: 140, kcalPerPiece: 329, isDrink: false),
        FoodNutritionEntry(keyword: "鸡肉卷", kcalPer100g: 215, defaultServingGrams: 190, kcalPerPiece: 408, isDrink: false),
        FoodNutritionEntry(keyword: "饭团", kcalPer100g: 175, defaultServingGrams: 130, kcalPerPiece: 228, isDrink: false),
        FoodNutritionEntry(keyword: "寿司", kcalPer100g: 150, defaultServingGrams: 200, kcalPerPiece: 45, isDrink: false),
        FoodNutritionEntry(keyword: "汉堡", kcalPer100g: 255, defaultServingGrams: 200, kcalPerPiece: 510, isDrink: false),
        FoodNutritionEntry(keyword: "披萨", kcalPer100g: 266, defaultServingGrams: 180, kcalPerPiece: 220, isDrink: false),

        // 肉蛋海鲜与快餐
        FoodNutritionEntry(keyword: "鸡胸肉", kcalPer100g: 133, defaultServingGrams: 120, kcalPerPiece: 160, isDrink: false),
        FoodNutritionEntry(keyword: "卤牛肉", kcalPer100g: 178, defaultServingGrams: 100, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "酱牛肉", kcalPer100g: 178, defaultServingGrams: 100, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "肥牛", kcalPer100g: 255, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "牛排", kcalPer100g: 195, defaultServingGrams: 180, kcalPerPiece: 350, isDrink: false),
        FoodNutritionEntry(keyword: "牛肉", kcalPer100g: 155, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "红烧肉", kcalPer100g: 390, defaultServingGrams: 120, kcalPerPiece: 95, isDrink: false),
        FoodNutritionEntry(keyword: "五花肉", kcalPer100g: 395, defaultServingGrams: 100, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "瘦肉", kcalPer100g: 143, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "猪排", kcalPer100g: 260, defaultServingGrams: 140, kcalPerPiece: 364, isDrink: false),
        FoodNutritionEntry(keyword: "排骨", kcalPer100g: 264, defaultServingGrams: 120, kcalPerPiece: 75, isDrink: false),
        FoodNutritionEntry(keyword: "羊肉", kcalPer100g: 203, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "炸鸡腿", kcalPer100g: 270, defaultServingGrams: 130, kcalPerPiece: 350, isDrink: false),
        FoodNutritionEntry(keyword: "烤鸡腿", kcalPer100g: 195, defaultServingGrams: 130, kcalPerPiece: 254, isDrink: false),
        FoodNutritionEntry(keyword: "鸡腿", kcalPer100g: 185, defaultServingGrams: 130, kcalPerPiece: 240, isDrink: false),
        FoodNutritionEntry(keyword: "鸡翅", kcalPer100g: 225, defaultServingGrams: 90, kcalPerPiece: 105, isDrink: false),
        FoodNutritionEntry(keyword: "炸鸡", kcalPer100g: 280, defaultServingGrams: 160, kcalPerPiece: 130, isDrink: false),
        FoodNutritionEntry(keyword: "鸭腿", kcalPer100g: 220, defaultServingGrams: 140, kcalPerPiece: 308, isDrink: false),
        FoodNutritionEntry(keyword: "烤鸭", kcalPer100g: 337, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "三文鱼", kcalPer100g: 180, defaultServingGrams: 120, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "鳕鱼", kcalPer100g: 88, defaultServingGrams: 140, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "酸菜鱼", kcalPer100g: 135, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "水煮鱼", kcalPer100g: 165, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "烤鱼", kcalPer100g: 160, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "鱼", kcalPer100g: 120, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "虾仁", kcalPer100g: 85, defaultServingGrams: 100, kcalPerPiece: 15, isDrink: false),
        FoodNutritionEntry(keyword: "基围虾", kcalPer100g: 93, defaultServingGrams: 120, kcalPerPiece: 18, isDrink: false),
        FoodNutritionEntry(keyword: "小龙虾", kcalPer100g: 115, defaultServingGrams: 200, kcalPerPiece: 25, isDrink: false),
        FoodNutritionEntry(keyword: "虾", kcalPer100g: 93, defaultServingGrams: 120, kcalPerPiece: 18, isDrink: false),
        FoodNutritionEntry(keyword: "培根", kcalPer100g: 410, defaultServingGrams: 40, kcalPerPiece: 82, isDrink: false),
        FoodNutritionEntry(keyword: "火腿肠", kcalPer100g: 212, defaultServingGrams: 50, kcalPerPiece: 106, isDrink: false),
        FoodNutritionEntry(keyword: "烤肠", kcalPer100g: 295, defaultServingGrams: 60, kcalPerPiece: 177, isDrink: false),
        FoodNutritionEntry(keyword: "午餐肉", kcalPer100g: 230, defaultServingGrams: 70, kcalPerPiece: 65, isDrink: false),
        FoodNutritionEntry(keyword: "羊肉串", kcalPer100g: 240, defaultServingGrams: 120, kcalPerPiece: 65, isDrink: false),
        FoodNutritionEntry(keyword: "烧烤", kcalPer100g: 220, defaultServingGrams: 250, kcalPerPiece: 65, isDrink: false),

        // 家常菜、外卖、轻食与蔬菜
        FoodNutritionEntry(keyword: "轻食沙拉", kcalPer100g: 115, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "鸡胸肉沙拉", kcalPer100g: 110, defaultServingGrams: 300, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "沙拉", kcalPer100g: 110, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "减脂餐", kcalPer100g: 115, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "麻辣烫", kcalPer100g: 105, defaultServingGrams: 480, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "麻辣香锅", kcalPer100g: 185, defaultServingGrams: 350, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "火锅", kcalPer100g: 165, defaultServingGrams: 450, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "烤肉", kcalPer100g: 235, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "黄焖鸡", kcalPer100g: 150, defaultServingGrams: 320, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "番茄炒蛋", kcalPer100g: 105, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "西红柿炒蛋", kcalPer100g: 105, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "宫保鸡丁", kcalPer100g: 175, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "青椒肉丝", kcalPer100g: 155, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "鱼香肉丝", kcalPer100g: 185, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "麻婆豆腐", kcalPer100g: 135, defaultServingGrams: 220, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "地三鲜", kcalPer100g: 190, defaultServingGrams: 200, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "土豆丝", kcalPer100g: 115, defaultServingGrams: 180, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "西兰花", kcalPer100g: 36, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "黄瓜", kcalPer100g: 16, defaultServingGrams: 150, kcalPerPiece: 24, isDrink: false),
        FoodNutritionEntry(keyword: "小番茄", kcalPer100g: 25, defaultServingGrams: 120, kcalPerPiece: 5, isDrink: false),
        FoodNutritionEntry(keyword: "圣女果", kcalPer100g: 25, defaultServingGrams: 120, kcalPerPiece: 5, isDrink: false),
        FoodNutritionEntry(keyword: "西红柿", kcalPer100g: 19, defaultServingGrams: 150, kcalPerPiece: 28, isDrink: false),
        FoodNutritionEntry(keyword: "番茄", kcalPer100g: 19, defaultServingGrams: 150, kcalPerPiece: 28, isDrink: false),
        FoodNutritionEntry(keyword: "生菜", kcalPer100g: 16, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "青菜", kcalPer100g: 42, defaultServingGrams: 160, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "炒青菜", kcalPer100g: 55, defaultServingGrams: 160, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "蔬菜", kcalPer100g: 40, defaultServingGrams: 160, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "豆腐", kcalPer100g: 84, defaultServingGrams: 150, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "紫菜蛋花汤", kcalPer100g: 26, defaultServingGrams: 250, kcalPerPiece: nil, isDrink: true),
        FoodNutritionEntry(keyword: "排骨汤", kcalPer100g: 65, defaultServingGrams: 280, kcalPerPiece: nil, isDrink: true),

        // 水果
        FoodNutritionEntry(keyword: "苹果", kcalPer100g: 53, defaultServingGrams: 180, kcalPerPiece: 95, isDrink: false),
        FoodNutritionEntry(keyword: "香蕉", kcalPer100g: 93, defaultServingGrams: 110, kcalPerPiece: 102, isDrink: false),
        FoodNutritionEntry(keyword: "橘子", kcalPer100g: 44, defaultServingGrams: 100, kcalPerPiece: 44, isDrink: false),
        FoodNutritionEntry(keyword: "橙子", kcalPer100g: 48, defaultServingGrams: 160, kcalPerPiece: 77, isDrink: false),
        FoodNutritionEntry(keyword: "蓝莓", kcalPer100g: 57, defaultServingGrams: 100, kcalPerPiece: 2, isDrink: false),
        FoodNutritionEntry(keyword: "草莓", kcalPer100g: 32, defaultServingGrams: 150, kcalPerPiece: 6, isDrink: false),
        FoodNutritionEntry(keyword: "车厘子", kcalPer100g: 63, defaultServingGrams: 120, kcalPerPiece: 7, isDrink: false),
        FoodNutritionEntry(keyword: "樱桃", kcalPer100g: 63, defaultServingGrams: 120, kcalPerPiece: 7, isDrink: false),
        FoodNutritionEntry(keyword: "葡萄", kcalPer100g: 45, defaultServingGrams: 150, kcalPerPiece: 5, isDrink: false),
        FoodNutritionEntry(keyword: "西瓜", kcalPer100g: 31, defaultServingGrams: 250, kcalPerPiece: 78, isDrink: false),
        FoodNutritionEntry(keyword: "桃子", kcalPer100g: 42, defaultServingGrams: 180, kcalPerPiece: 76, isDrink: false),
        FoodNutritionEntry(keyword: "梨", kcalPer100g: 51, defaultServingGrams: 200, kcalPerPiece: 102, isDrink: false),
        FoodNutritionEntry(keyword: "芒果", kcalPer100g: 35, defaultServingGrams: 200, kcalPerPiece: 70, isDrink: false),
        FoodNutritionEntry(keyword: "猕猴桃", kcalPer100g: 61, defaultServingGrams: 90, kcalPerPiece: 55, isDrink: false),
        FoodNutritionEntry(keyword: "火龙果", kcalPer100g: 55, defaultServingGrams: 220, kcalPerPiece: 121, isDrink: false),
        FoodNutritionEntry(keyword: "柚子", kcalPer100g: 42, defaultServingGrams: 200, kcalPerPiece: 35, isDrink: false),
        FoodNutritionEntry(keyword: "牛油果", kcalPer100g: 160, defaultServingGrams: 130, kcalPerPiece: 208, isDrink: false),
        FoodNutritionEntry(keyword: "榴莲", kcalPer100g: 150, defaultServingGrams: 150, kcalPerPiece: 180, isDrink: false),

        // 零食与甜品
        FoodNutritionEntry(keyword: "薯条", kcalPer100g: 312, defaultServingGrams: 110, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "薯片", kcalPer100g: 540, defaultServingGrams: 45, kcalPerPiece: nil, isDrink: false),
        FoodNutritionEntry(keyword: "每日坚果", kcalPer100g: 520, defaultServingGrams: 25, kcalPerPiece: 130, isDrink: false),
        FoodNutritionEntry(keyword: "坚果", kcalPer100g: 580, defaultServingGrams: 25, kcalPerPiece: 15, isDrink: false),
        FoodNutritionEntry(keyword: "黑巧克力", kcalPer100g: 545, defaultServingGrams: 20, kcalPerPiece: 55, isDrink: false),
        FoodNutritionEntry(keyword: "巧克力", kcalPer100g: 550, defaultServingGrams: 25, kcalPerPiece: 60, isDrink: false),
        FoodNutritionEntry(keyword: "冰淇淋", kcalPer100g: 205, defaultServingGrams: 90, kcalPerPiece: 185, isDrink: false),
        FoodNutritionEntry(keyword: "雪糕", kcalPer100g: 195, defaultServingGrams: 75, kcalPerPiece: 146, isDrink: false),
        FoodNutritionEntry(keyword: "蛋挞", kcalPer100g: 315, defaultServingGrams: 60, kcalPerPiece: 189, isDrink: false),
        FoodNutritionEntry(keyword: "蛋糕", kcalPer100g: 345, defaultServingGrams: 95, kcalPerPiece: 328, isDrink: false),
        FoodNutritionEntry(keyword: "饼干", kcalPer100g: 460, defaultServingGrams: 35, kcalPerPiece: 42, isDrink: false),
        FoodNutritionEntry(keyword: "辣条", kcalPer100g: 410, defaultServingGrams: 50, kcalPerPiece: nil, isDrink: false)
    ]

    /// 兼容旧接口的精简表
    public static var localFoodCalorieTable: [(keyword: String, calories: Int)] {
        foodDatabase.map { ($0.keyword, $0.defaultServingCalories) }
    }

    public init(store: LocalDataStore, calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
    }

    // MARK: - 离线食物热量精准估算

    /// 根据自然语言描述离线估算总热量（千卡）
    public func estimateCalories(for description: String) -> Int {
        estimateCaloriesDetailed(for: description).totalCalories
    }

    /// 带逐项计算明细的离线热量估算
    public func estimateCaloriesDetailed(for description: String) -> CalorieEstimateBreakdown {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CalorieEstimateBreakdown(totalCalories: 0, items: [])
        }

        // 1. 按自然停顿/连接词切分为独立子句，防止前一项的数量污染后一项
        let clauses = splitIntoFoodClauses(trimmed)
        let sortedDB = Self.foodDatabase.sorted { $0.keyword.count > $1.keyword.count }
        var items: [CalorieEstimateItem] = []

        for clause in clauses {
            let cleanClause = clause.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanClause.isEmpty else { continue }

            // 若子句里用户直接写了明确热量（如 “鸡肉卷 380大卡” / “220kcal”），直接采纳
            if let explicit = parseExplicitCalories(from: cleanClause) {
                let label = cleanClause.replacingOccurrences(of: #"\d+(?:\.\d+)?\s*(?:千卡|大卡|卡路里|kcal|cal)"#, with: "", options: [.regularExpression, .caseInsensitive])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                items.append(CalorieEstimateItem(
                    name: label.isEmpty ? "自定义餐食" : label,
                    detail: "按填写热量",
                    calories: explicit
                ))
                continue
            }

            var remaining = cleanClause
            var clauseMatched = false

            for entry in sortedDB {
                while let range = remaining.range(of: entry.keyword) {
                    clauseMatched = true
                    let prefixStart = remaining.index(range.lowerBound, offsetBy: -10, limitedBy: remaining.startIndex) ?? remaining.startIndex
                    let suffixEnd = remaining.index(range.upperBound, offsetBy: 8, limitedBy: remaining.endIndex) ?? remaining.endIndex
                    let prefix = String(remaining[prefixStart..<range.lowerBound])
                    let suffix = String(remaining[range.upperBound..<suffixEnd])

                    let (kcal, detail) = computeEntryCalories(
                        entry: entry,
                        prefix: prefix,
                        suffix: suffix,
                        fullClause: cleanClause
                    )
                    items.append(CalorieEstimateItem(name: entry.keyword, detail: detail, calories: kcal))
                    remaining.removeSubrange(range)
                }
            }

            // 未命中词典时，按轻重分类做合理兜底，避免一个橘子或一杯水被误估为 250 大卡
            if !clauseMatched {
                let fallback = fallbackCalories(for: cleanClause)
                if fallback.calories > 0 {
                    items.append(CalorieEstimateItem(name: cleanClause, detail: fallback.detail, calories: fallback.calories))
                }
            }
        }

        let total = items.reduce(0) { $0 + $1.calories }
        return CalorieEstimateBreakdown(totalCalories: total, items: items)
    }

    private func splitIntoFoodClauses(_ text: String) -> [String] {
        // 先替换常见连接词为统一分隔符
        var normalized = text
        let connectors = ["，", ",", "、", "。", "；", ";", "\n", "+", "＋", "以及", "还有", "外加", "加上", "配一杯", "配一碗", "配一个", "配", "和", "跟", "与", "加"]
        for sep in connectors {
            if sep.hasPrefix("配一") {
                let tail = String(sep.dropFirst(1))
                normalized = normalized.replacingOccurrences(of: sep, with: "|\(tail)")
            } else {
                normalized = normalized.replacingOccurrences(of: sep, with: "|")
            }
        }
        return normalized
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func parseExplicitCalories(from text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)\s*(?:千卡|大卡|卡路里|kcal|cal)"#, options: [.caseInsensitive]) else {
            return nil
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return nil }
        var sum = 0.0
        for m in matches {
            if let val = Double(ns.substring(with: m.range(at: 1))) {
                sum += val
            }
        }
        return sum > 0 ? Int(sum.rounded()) : nil
    }

    private func computeEntryCalories(
        entry: FoodNutritionEntry,
        prefix: String,
        suffix: String,
        fullClause: String
    ) -> (Int, String) {
        var baseCalories: Double
        var detail: String

        // 1. 优先识别精确重量/体积（前后都查，例如 “150g鸡胸肉” 或 “鸡胸肉150克” / “250ml牛奶” / “半斤虾” / “二两面”）
        if let grams = extractWeightInGrams(from: prefix) ?? extractWeightInGrams(from: suffix) {
            baseCalories = entry.kcalPer100g * grams / 100.0
            detail = "\(Int(grams.rounded()))\(entry.isDrink ? "ml" : "g")"
        }
        // 2. 识别明确个数/份数（例如 “2个水煮蛋” / “8个饺子” / “半碗米饭” / “一大杯拿铁”）
        else if let qty = extractCountAndUnit(from: prefix) ?? extractTrailingCountAndUnit(from: suffix) {
            if qty.isPieceUnit, let perPiece = entry.kcalPerPiece {
                baseCalories = perPiece * qty.count
            } else {
                baseCalories = Double(entry.defaultServingCalories) * qty.count
            }
            let countStr = qty.count.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(qty.count))" : String(format: "%.1f", qty.count)
            detail = "\(countStr)\(qty.unitLabel)"
        }
        // 3. 识别大小份/少许修饰词（例如 “小碗米饭” / “大杯奶茶” / “一点点”）
        else if let sizeMod = extractSizeModifier(from: prefix) {
            baseCalories = Double(entry.defaultServingCalories) * sizeMod.multiplier
            detail = sizeMod.label
        } else {
            baseCalories = Double(entry.defaultServingCalories)
            detail = "1份(约\(Int(entry.defaultServingGrams))\(entry.isDrink ? "ml" : "g"))"
        }

        // 4. 应用甜度与烹饪方式修正
        let modifier = applyCookingAndSugarModifier(
            baseCalories: baseCalories,
            entry: entry,
            clause: fullClause
        )
        let finalKcal = max(0, Int(modifier.calories.rounded()))
        let finalDetail = modifier.note.isEmpty ? detail : "\(detail)·\(modifier.note)"
        return (finalKcal, finalDetail)
    }

    private func extractWeightInGrams(from text: String) -> Double? {
        // 阿拉伯数字 + 克/g/毫升/ml/斤/两
        if let regex = try? NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)\s*(克|g|毫升|ml|斤|两)"#, options: [.caseInsensitive]) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            if let m = matches.last, let num = Double(ns.substring(with: m.range(at: 1))) {
                let unit = ns.substring(with: m.range(at: 2)).lowercased()
                switch unit {
                case "斤": return num * 500.0
                case "两": return num * 50.0
                default: return num
                }
            }
        }
        // 中文数字 + 斤/两（如 半斤、一斤、二两、三两）
        if let regex = try? NSRegularExpression(pattern: #"(半|一|二|两|三|四|五)\s*(斤|两)"#) {
            let ns = text as NSString
            if let m = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).last {
                let numWord = ns.substring(with: m.range(at: 1))
                let unit = ns.substring(with: m.range(at: 2))
                let num = chineseNumberValue(numWord) ?? 1.0
                return unit == "斤" ? num * 500.0 : num * 50.0
            }
        }
        return nil
    }

    private func extractCountAndUnit(from prefix: String) -> (count: Double, isPieceUnit: Bool, unitLabel: String)? {
        let pattern = #"(\d+(?:\.\d+)?|半|一|二|两|三|四|五|六|七|八|九|十|十几)\s*(大|小|中)?(个|颗|粒|片|根|块|串|只|条|枚|瓣|碗|杯|份|盘|盒|袋|包|瓶|听|罐|勺)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = prefix as NSString
        guard let m = regex.matches(in: prefix, range: NSRange(location: 0, length: ns.length)).last else { return nil }

        // 避免把前面的时间（如 “12点吃米饭”）误当成数量
        let tailRangeStart = m.range.location + m.range.length
        if tailRangeStart < ns.length {
            let after = ns.substring(from: tailRangeStart)
            if after.hasPrefix("点") || after.hasPrefix(":") || after.hasPrefix("：") || after.hasPrefix("分") || after.hasPrefix("月") || after.hasPrefix("日") || after.hasPrefix("号") {
                return nil
            }
        }

        let numToken = ns.substring(with: m.range(at: 1))
        guard let rawCount = Double(numToken) ?? chineseNumberValue(numToken), rawCount > 0 else { return nil }

        let sizeToken = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
        let unitToken = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : ""

        // 仅当有量词，或纯数字不超过 20 且紧邻食物名时才生效
        if unitToken.isEmpty && rawCount > 20 { return nil }

        var sizeFactor = 1.0
        if sizeToken == "小" || unitToken.hasPrefix("小") { sizeFactor = 0.72 }
        else if sizeToken == "大" || unitToken.hasPrefix("大") { sizeFactor = 1.32 }

        let isPiece = ["个", "颗", "粒", "片", "根", "块", "串", "只", "条", "枚", "瓣", "瓣儿"].contains(unitToken)
        let label = unitToken.isEmpty ? "份" : "\(sizeToken)\(unitToken)"
        return (rawCount * sizeFactor, isPiece, label)
    }

    private func extractTrailingCountAndUnit(from suffix: String) -> (count: Double, isPieceUnit: Bool, unitLabel: String)? {
        // 支持 “饺子8个”、“鸡蛋2个”、“米饭半碗” 这类后置数量
        let trimmed = suffix.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let pattern = #"^(\d+(?:\.\d+)?|半|一|二|两|三|四|五|六|七|八|九|十)\s*(个|颗|片|根|块|串|只|碗|杯|份|盘)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = trimmed as NSString
        guard let m = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let numToken = ns.substring(with: m.range(at: 1))
        let unitToken = ns.substring(with: m.range(at: 2))
        guard let count = Double(numToken) ?? chineseNumberValue(numToken), count > 0 else { return nil }
        let isPiece = ["个", "颗", "片", "根", "块", "串", "只"].contains(unitToken)
        return (count, isPiece, unitToken)
    }

    private func extractSizeModifier(from prefix: String) -> (multiplier: Double, label: String)? {
        if prefix.contains("一点点") || prefix.contains("少许") || prefix.contains("几口") { return (0.35, "少量") }
        if prefix.contains("半份") || prefix.contains("半碗") || prefix.contains("半杯") || prefix.contains("半个") { return (0.5, "半份") }
        if prefix.contains("小碗") || prefix.contains("小杯") || prefix.contains("小份") { return (0.72, "小份") }
        if prefix.contains("大碗") || prefix.contains("大杯") || prefix.contains("大份") { return (1.32, "大份") }
        return nil
    }

    private func applyCookingAndSugarModifier(
        baseCalories: Double,
        entry: FoodNutritionEntry,
        clause: String
    ) -> (calories: Double, note: String) {
        var result = baseCalories
        var notes: [String] = []

        if entry.isDrink {
            if (clause.contains("无糖") || clause.contains("0糖") || clause.contains("零糖") || clause.contains("零卡"))
                && !entry.keyword.contains("无糖") && !entry.keyword.contains("零度") {
                result *= (entry.keyword.contains("可乐") || entry.keyword.contains("雪碧")) ? 0.0 : 0.6
                notes.append("无糖")
            } else if clause.contains("微糖") || clause.contains("三分糖") || clause.contains("少糖") || clause.contains("半糖") {
                result *= 0.8
                notes.append("少糖")
            }
            if (clause.contains("珍珠") || clause.contains("波霸") || clause.contains("芋圆") || clause.contains("奶盖"))
                && !entry.keyword.contains("珍珠") && !entry.keyword.contains("波霸") && !entry.keyword.contains("奶盖") {
                result += 85
                notes.append("加料")
            }
        } else {
            if (clause.contains("油炸") || clause.contains("酥炸") || clause.contains("干煸")) && !entry.keyword.contains("炸") {
                result *= 1.32
                notes.append("油炸")
            } else if (clause.contains("清蒸") || clause.contains("水煮") || clause.contains("白灼") || clause.contains("少油"))
                && !entry.keyword.contains("水煮") {
                result *= 0.86
                notes.append("清淡")
            }
        }
        return (result, notes.joined(separator: "·"))
    }

    private func fallbackCalories(for clause: String) -> (calories: Int, detail: String) {
        if clause.contains("水") || clause.contains("茶") || clause.contains("咖啡") {
            return (15, "饮品估算")
        }
        if clause.contains("菜") || clause.contains("瓜") || clause.contains("菇") || clause.contains("笋") {
            return (65, "蔬菜估算")
        }
        if clause.contains("果") || clause.contains("莓") || clause.contains("瓜") {
            return (75, "水果估算")
        }
        if clause.contains("汤") {
            return (80, "汤品估算")
        }
        if clause.contains("肉") || clause.contains("鸡") || clause.contains("牛") || clause.contains("猪") || clause.contains("鱼") {
            return (210, "肉类估算")
        }
        if clause.contains("饭") || clause.contains("面") || clause.contains("粉") || clause.contains("饼") || clause.contains("餐") {
            return (320, "主食估算")
        }
        return (150, "常规估算")
    }

    private func chineseNumberValue(_ token: String) -> Double? {
        switch token {
        case "半": return 0.5
        case "一": return 1.0
        case "二", "两": return 2.0
        case "三": return 3.0
        case "四": return 4.0
        case "五": return 5.0
        case "六": return 6.0
        case "七": return 7.0
        case "八": return 8.0
        case "九": return 9.0
        case "十": return 10.0
        case "十几": return 12.0
        default: return nil
        }
    }

    // MARK: - 计划与进食窗

    public func todayPlan(for date: Date = Date()) -> DailyNutritionPlan {
        let day = calendar.startOfDay(for: date)
        if let existing = store.nutritionPlans.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
            return existing
        }
        return DailyNutritionPlan(date: day)
    }

    public func setPlannedFirstMeal(time: Date, note: String = "") {
        let day = calendar.startOfDay(for: time)
        var plan = todayPlan(for: day)
        plan.plannedFirstMealTime = time
        if !note.isEmpty { plan.plannedMealsNote = note }
        upsertPlan(plan)
    }

    /// 手动修改今日首餐/进食起点时间：同步覆盖实际与计划首餐时间，确保停止进食截止时间立即重算
    public func overrideFirstMealTime(_ time: Date, note: String = "") {
        let day = calendar.startOfDay(for: time)
        var plan = todayPlan(for: day)
        plan.plannedFirstMealTime = time
        plan.actualFirstMealTime = time
        if !note.isEmpty { plan.plannedMealsNote = note }
        upsertPlan(plan)
    }

    @discardableResult
    public func logMeal(mealType: MealType, foodDescription: String, timestamp: Date = Date(), manualCalories: Int? = nil) -> MealRecord {
        let kcal = manualCalories ?? estimateCalories(for: foodDescription)
        let record = MealRecord(
            mealType: mealType,
            foodDescription: foodDescription,
            estimatedCalories: max(0, kcal),
            timestamp: timestamp
        )
        store.mealRecords.append(record)
        store.mealRecords.sort { $0.timestamp > $1.timestamp }
        store.saveMealRecords()

        // 若当天尚无实际首餐时间，则以本次最早进食时间为准更新进食窗起点
        let day = calendar.startOfDay(for: timestamp)
        var plan = todayPlan(for: day)
        if let currentFirst = plan.actualFirstMealTime {
            if timestamp < currentFirst {
                plan.actualFirstMealTime = timestamp
                upsertPlan(plan)
            }
        } else {
            plan.actualFirstMealTime = timestamp
            upsertPlan(plan)
        }

        return record
    }

    /// 更新已有饮食记录（支持修正食物名称、餐次与热量）
    public func updateMeal(_ updated: MealRecord) {
        guard let idx = store.mealRecords.firstIndex(where: { $0.id == updated.id }) else { return }
        store.mealRecords[idx] = updated
        store.mealRecords.sort { $0.timestamp > $1.timestamp }
        store.saveMealRecords()
    }

    /// 删除指定饮食记录
    public func deleteMeal(id: UUID) {
        store.mealRecords.removeAll { $0.id == id }
        store.saveMealRecords()
    }

    private func upsertPlan(_ plan: DailyNutritionPlan) {
        if let idx = store.nutritionPlans.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: plan.date) }) {
            store.nutritionPlans[idx] = plan
        } else {
            store.nutritionPlans.append(plan)
        }
        store.saveNutritionPlans()
    }

    // MARK: - 热量与缺口统计（需求5）

    public func meals(on date: Date) -> [MealRecord] {
        store.mealRecords.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }
    }

    public func totalCalories(on date: Date) -> Int {
        meals(on: date).reduce(0) { $0 + $1.estimatedCalories }
    }

    /// 热量缺口 = 每日目标消耗 - 当日摄入（正数代表有热量缺口，负数代表超出）
    public func calorieDeficit(on date: Date) -> Int {
        store.settings.dailyCalorieExpenditureTarget - totalCalories(on: date)
    }

    /// 查询最近 7 天（含今天）的周总热量与日均热量
    public func weeklyStats(endingAt endDate: Date = Date()) -> WeeklyCalorieStats {
        let todayStart = calendar.startOfDay(for: endDate)
        var dailyTotals: [DailyCalorieEntry] = []
        var total = 0
        var recordedDays = 0

        for offset in (0..<7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            let dayMeals = meals(on: day)
            let dayTotal = dayMeals.reduce(0) { $0 + $1.estimatedCalories }
            dailyTotals.append(DailyCalorieEntry(date: day, calories: dayTotal))
            total += dayTotal
            if !dayMeals.isEmpty {
                recordedDays += 1
            }
        }

        let avg = recordedDays > 0 ? total / recordedDays : 0
        return WeeklyCalorieStats(
            totalCalories: total,
            averageDailyCalories: avg,
            recordedDaysCount: recordedDays,
            dailyTotals: dailyTotals
        )
    }
}
