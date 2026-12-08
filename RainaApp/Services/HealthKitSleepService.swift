import Foundation
import CoreMotion

/// 基于 iPhone 硬件静止传感器（CoreMotion）+ App 真实活跃时间裁剪的全离线夜间睡眠检测服务
/// 原理：无需充电、无需开启苹果睡眠模式；自动回查昨晚 21:00 ~ 次日 12:00 手机高置信度连续静止区间，
/// 并硬裁剪掉凌晨仍打开手机/使用 App 的活跃时刻，精准捕捉真正放下手机入睡与次日醒来的时间。
public final class HealthKitSleepService {
    private let activityManager = CMMotionActivityManager()
    private let queryQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.raina.motion.sleep"
        q.maxConcurrentOperationCount = 1
        return q
    }()

    private static let activeTimestampsKey = "raina_user_active_timestamps"

    public init() {}

    /// 记录用户使用手机/App 的真实活跃时刻（用于排除凌晨还在玩手机的时段）
    public static func recordUserActiveTimestamp(_ date: Date = Date()) {
        var list = (UserDefaults.standard.array(forKey: activeTimestampsKey) as? [Double]) ?? []
        let ts = date.timeIntervalSince1970
        // 同一分钟内不重复追加
        if let last = list.last, abs(ts - last) < 45 { return }
        list.append(ts)
        // 仅保留最近 7 天记录
        let cutoff = date.addingTimeInterval(-7 * 86400).timeIntervalSince1970
        list = list.filter { $0 >= cutoff }
        UserDefaults.standard.set(list, forKey: activeTimestampsKey)
    }

    private static func loadActiveTimestamps(from start: Date, to end: Date) -> [Date] {
        let list = (UserDefaults.standard.array(forKey: activeTimestampsKey) as? [Double]) ?? []
        let s = start.timeIntervalSince1970
        let e = end.timeIntervalSince1970
        return list.filter { $0 >= s && $0 <= e }.map { Date(timeIntervalSince1970: $0) }.sorted()
    }

    /// 硬件运动协处理器是否可用
    public var isHealthDataAvailable: Bool {
        CMMotionActivityManager.isActivityAvailable()
    }

    /// 触发系统“运动与健身”权限请求
    public func requestAuthorization() async -> Bool {
        guard isHealthDataAvailable else { return false }
        let now = Date()
        let oneMinuteAgo = now.addingTimeInterval(-60)
        return await withCheckedContinuation { continuation in
            activityManager.queryActivityStarting(from: oneMinuteAgo, to: now, to: queryQueue) { _, error in
                continuation.resume(returning: error == nil)
            }
        }
    }

    /// 回查最近 N 天每晚（21:00 ~ 次日 12:00）的手机最长连续静止区间，自动推算真实睡眠时长
    public func fetchRecentSleepSummaries(days: Int = 7) async -> [SleepSummary] {
        guard isHealthDataAvailable else { return [] }
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)

        var results: [SleepSummary] = []
        for offset in 0..<days {
            guard let wakeDay = cal.date(byAdding: .day, value: -offset, to: todayStart),
                  let prevDay = cal.date(byAdding: .day, value: -1, to: wakeDay),
                  let windowStart = cal.date(bySettingHour: 21, minute: 0, second: 0, of: prevDay),
                  let rawWindowEnd = cal.date(bySettingHour: 12, minute: 0, second: 0, of: wakeDay) else {
                continue
            }
            let windowEnd = min(now, rawWindowEnd)
            guard windowEnd.timeIntervalSince(windowStart) >= 3600 else { continue }

            let activities = await queryActivities(from: windowStart, to: windowEnd)
            let activeTimes = Self.loadActiveTimestamps(from: windowStart, to: windowEnd)
            if let summary = inferSleepFromStationaryActivities(
                activities,
                activeTimestamps: activeTimes,
                wakeDay: wakeDay,
                windowStart: windowStart,
                windowEnd: windowEnd
            ) {
                results.append(summary)
            }
        }
        return results.sorted { $0.date > $1.date }
    }

    private func queryActivities(from start: Date, to end: Date) async -> [CMMotionActivity] {
        await withCheckedContinuation { continuation in
            activityManager.queryActivityStarting(from: start, to: end, to: queryQueue) { activities, _ in
                continuation.resume(returning: activities ?? [])
            }
        }
    }

    /// 从活动记录中提取高置信度连续静止区间，并用真实活跃时刻硬切开（杜绝把凌晨刷手机混入睡眠）
    private func inferSleepFromStationaryActivities(
        _ activities: [CMMotionActivity],
        activeTimestamps: [Date],
        wakeDay: Date,
        windowStart: Date,
        windowEnd: Date
    ) -> SleepSummary? {
        guard !activities.isEmpty else { return nil }
        let sorted = activities.sorted { $0.startDate < $1.startDate }

        // 1. 仅提取高/中置信度的纯静止片段（排除低置信度晃动和躺着拿手机）
        var stationaryIntervals: [(start: Date, end: Date)] = []
        for i in 0..<sorted.count {
            let act = sorted[i]
            let isStill = act.stationary
                && !act.walking && !act.running && !act.automotive && !act.cycling
                && act.confidence != .low
            guard isStill else { continue }
            let segStart = max(windowStart, act.startDate)
            let segEnd = (i + 1 < sorted.count) ? min(windowEnd, sorted[i + 1].startDate) : windowEnd
            if segEnd > segStart {
                stationaryIntervals.append((segStart, segEnd))
            }
        }
        guard !stationaryIntervals.isEmpty else { return nil }

        // 2. 收紧合并间隔为 <= 90 秒（半夜拿起手机看超过 1.5 分钟即切开，不再误合并！）
        var merged: [(start: Date, end: Date)] = []
        for seg in stationaryIntervals {
            if let last = merged.last, seg.start.timeIntervalSince(last.end) <= 90 {
                merged[merged.count - 1].end = max(last.end, seg.end)
            } else {
                merged.append(seg)
            }
        }

        // 3. 用用户真实打开 App 的活跃时刻硬裁剪静止段（例如 03:39 还在用手机，03:39 之前绝不算入睡）
        var clipped: [(start: Date, end: Date)] = []
        for seg in merged {
            var currentStart = seg.start
            for actTime in activeTimestamps {
                if actTime > currentStart && actTime < seg.end {
                    if actTime.timeIntervalSince(currentStart) >= 60 {
                        clipped.append((currentStart, actTime))
                    }
                    // 活跃后留 2 分钟缓冲作为真正放下手机起点
                    currentStart = min(seg.end, actTime.addingTimeInterval(120))
                }
            }
            if seg.end > currentStart {
                clipped.append((currentStart, seg.end))
            }
        }

        // 4. 选取最长的连续静止区间，且至少 >= 2 小时才判定为有效夜间睡眠
        guard let longest = clipped.max(by: { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }) else {
            return nil
        }
        let totalMins = Int(longest.end.timeIntervalSince(longest.start) / 60)
        guard totalMins >= 120 else { return nil }

        let deepMins = Int(Double(totalMins) * 0.22)
        let remMins = Int(Double(totalMins) * 0.22)
        let lightMins = max(1, totalMins - deepMins - remMins)

        return SleepSummary(
            date: wakeDay,
            bedTime: longest.start,
            wakeTime: longest.end,
            deepSleepMinutes: deepMins,
            lightSleepMinutes: lightMins,
            remSleepMinutes: remMins,
            awakeMinutes: 0
        )
    }
}
