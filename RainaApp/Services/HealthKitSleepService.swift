import Foundation
import HealthKit

/// 苹果健康睡眠数据读取服务（需求4：纯本地读取与留存，绝不上传云端）
public final class HealthKitSleepService {
    private let healthStore = HKHealthStore()

    public init() {}

    public var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    public func requestAuthorization() async -> Bool {
        guard isHealthDataAvailable,
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return false
        }
        do {
            try await healthStore.requestAuthorization(toShare: [], read: [sleepType])
            return true
        } catch {
            return false
        }
    }

    /// 拉取最近 N 天的本地睡眠记录并按起床日聚合
    public func fetchRecentSleepSummaries(days: Int = 7) async -> [SleepSummary] {
        guard isHealthDataAvailable,
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return []
        }

        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: endDate) ?? endDate
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        let samples: [HKCategorySample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, results, _ in
                continuation.resume(returning: (results as? [HKCategorySample]) ?? [])
            }
            healthStore.execute(query)
        }

        return aggregateSamplesByWakeDay(samples)
    }

    /// 将 Apple Health 睡眠阶段样本按起床当天聚合
    public func aggregateSamplesByWakeDay(_ samples: [HKCategorySample], calendar: Calendar = .current) -> [SleepSummary] {
        var grouped: [Date: [HKCategorySample]] = [:]

        for sample in samples {
            // 如果入睡在晚上 20:00 之后，归属到次日清晨的睡眠报告
            let hour = calendar.component(.hour, from: sample.startDate)
            let anchorDate: Date
            if hour >= 18 {
                anchorDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: sample.startDate)) ?? sample.startDate
            } else {
                anchorDate = calendar.startOfDay(for: sample.startDate)
            }
            grouped[anchorDate, default: []].append(sample)
        }

        var summaries: [SleepSummary] = []
        for (day, daySamples) in grouped {
            var bedTime: Date?
            var wakeTime: Date?
            var deepMins = 0
            var lightMins = 0
            var remMins = 0
            var awakeMins = 0

            for s in daySamples {
                let mins = Int(s.endDate.timeIntervalSince(s.startDate) / 60)
                guard mins > 0 else { continue }

                if let value = HKCategoryValueSleepAnalysis(rawValue: s.value) {
                    switch value {
                    case .asleepDeep:
                        deepMins += mins
                    case .asleepCore, .asleepUnspecified:
                        lightMins += mins
                    case .asleepREM:
                        remMins += mins
                    case .awake:
                        awakeMins += mins
                    case .inBed:
                        break
                    @unknown default:
                        lightMins += mins
                    }

                    if value != .awake {
                        bedTime = bedTime.map { min($0, s.startDate) } ?? s.startDate
                        wakeTime = wakeTime.map { max($0, s.endDate) } ?? s.endDate
                    }
                }
            }

            if deepMins + lightMins + remMins > 0 {
                summaries.append(
                    SleepSummary(
                        date: day,
                        bedTime: bedTime,
                        wakeTime: wakeTime,
                        deepSleepMinutes: deepMins,
                        lightSleepMinutes: lightMins,
                        remSleepMinutes: remMins,
                        awakeMinutes: awakeMins
                    )
                )
            }
        }

        return summaries.sorted { $0.date > $1.date }
    }

    /// 判断是否处于起床后 30 分钟内（需求5）
    public static func isWithinWakeupAskWindow(sleepSummary: SleepSummary?, now: Date = Date()) -> Bool {
        guard let wake = sleepSummary?.wakeTime else { return false }
        let elapsed = now.timeIntervalSince(wake)
        return elapsed >= 0 && elapsed <= 30 * 60
    }
}
