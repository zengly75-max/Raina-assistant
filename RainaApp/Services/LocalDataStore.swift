import Foundation
import Observation

/// 本地全离线持久化仓库（需求1、4、5、6、7：所有数据仅存于设备沙盒，绝不上传云端）
@Observable
public final class LocalDataStore {
    public var schedules: [ScheduleItem] = []
    public var sleepSummaries: [SleepSummary] = []
    public var mealRecords: [MealRecord] = []
    public var nutritionPlans: [DailyNutritionPlan] = []
    public var workOffRecords: [WorkOffRecord] = []
    public var settings: AppSettings = AppSettings()

    private let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL? = nil) {
        if let directory {
            self.baseDirectory = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("RainaLocalData", isDirectory: true)
        }

        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .iso8601

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601

        ensureDirectoryExists()
        loadAll()
    }

    // MARK: - Load & Save

    public func loadAll() {
        schedules = load(fileName: "schedules.json", defaultValue: [])
        sleepSummaries = load(fileName: "sleep_summaries.json", defaultValue: [])
        mealRecords = load(fileName: "meal_records.json", defaultValue: [])
        nutritionPlans = load(fileName: "nutrition_plans.json", defaultValue: [])
        workOffRecords = load(fileName: "work_off_records.json", defaultValue: [])
        settings = load(fileName: "settings.json", defaultValue: AppSettings())
    }

    public func saveSchedules() {
        save(schedules, fileName: "schedules.json")
    }

    public func saveSleepSummaries() {
        save(sleepSummaries, fileName: "sleep_summaries.json")
    }

    public func saveMealRecords() {
        save(mealRecords, fileName: "meal_records.json")
    }

    public func saveNutritionPlans() {
        save(nutritionPlans, fileName: "nutrition_plans.json")
    }

    public func saveWorkOffRecords() {
        save(workOffRecords, fileName: "work_off_records.json")
    }

    public func saveSettings() {
        save(settings, fileName: "settings.json")
    }

    /// 一键清空所有本地数据（隐私保护）
    public func wipeAllLocalData() {
        schedules = []
        sleepSummaries = []
        mealRecords = []
        nutritionPlans = []
        workOffRecords = []
        settings = AppSettings()
        saveSchedules()
        saveSleepSummaries()
        saveMealRecords()
        saveNutritionPlans()
        saveWorkOffRecords()
        saveSettings()
    }

    /// 导出本地 JSON 备份路径
    public func dataDirectoryPath() -> String {
        baseDirectory.path
    }

    // MARK: - Private File Helpers

    private func ensureDirectoryExists() {
        if !FileManager.default.fileExists(atPath: baseDirectory.path) {
            try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    private func load<T: Decodable>(fileName: String, defaultValue: T) -> T {
        let url = baseDirectory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else {
            return defaultValue
        }
        return (try? decoder.decode(T.self, from: data)) ?? defaultValue
    }

    private func save<T: Encodable>(_ value: T, fileName: String) {
        ensureDirectoryExists()
        let url = baseDirectory.appendingPathComponent(fileName)
        if let data = try? encoder.encode(value) {
            try? data.write(to: url, options: [.atomic, .completeFileProtection])
        }
    }
}
