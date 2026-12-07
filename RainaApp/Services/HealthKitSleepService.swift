import Foundation
import CoreMotion

/// 基于 iPhone 硬件静止传感器（CoreMotion）的全离线夜间睡眠自动检测服务
/// 原理：无需充电、无需开启苹果睡眠模式，自动回查昨晚 21:00 ~ 次日 12:00 手机最长连续静止平放区间，
/// 精准捕捉真正放下手机入睡与次日第一次拿起手机醒来的时间。
public final class HealthKitSleepService {
    private let activityManager = CMMotionActivityManager()
    private let queryQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.raina.motion.sleep"
        q.maxConcurrentOperationCount = 1
        return q
    }()

    public init() {}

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
            if let summary = inferSleepFromStationaryActivities(
                activities,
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

    /// 从活动记录中提取最长连续静止区间（允许中途 <= 6 分钟的短暂看时间/翻身），作为真实睡眠时段
    private func inferSleepFromStationaryActivities(
        _ activities: [CMMotionActivity],
        wakeDay: Date,
        windowStart: Date,
        windowEnd: Date
    ) -> SleepSummary? {
        guard !activities.isEmpty else { return nil }
        let sorted = activities.sorted { $0.startDate < $1.startDate }

        // 1. 提取所有“手机静止平放”片段（stationary == true 且非行走/跑步/乘车）
        var stationaryIntervals: [(start: Date, end: Date)] = []
        for i in 0..<sorted.count {
            let act = sorted[i]
            let isStill = act.stationary && !act.walking && !act.running && !act.automotive && !act.cycling
            guard isStill else { continue }
            let segStart = max(windowStart, act.startDate)
            let segEnd = (i + 1 < sorted.count) ? min(windowEnd, sorted[i + 1].startDate) : windowEnd
            if segEnd > segStart {
                stationaryIntervals.append((segStart, segEnd))
            }
        }
        guard !stationaryIntervals.isEmpty else { return nil }

        // 2. 合并间隔 <= 6 分钟的静止片段（容忍半夜偶尔亮屏看一眼时间或翻身）
        var merged: [(start: Date, end: Date)] = []
        for seg in stationaryIntervals {
            if let last = merged.last, seg.start.timeIntervalSince(last.end) <= 360 {
                merged[merged.count - 1].end = max(last.end, seg.end)
            } else {
                merged.append(seg)
            }
        }

        // 3. 选取最长的连续静止区间，且至少 >= 2 小时才判定为有效夜间睡眠
        guard let longest = merged.max(by: { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }) else {
            return nil
        }
        let totalMins = Int(longest.end.timeIntervalSince(longest.start) / 60)
        guard totalMins >= 120 else { return nil }

        // 按成人常规睡眠结构估算阶段占比（深睡约 22%、浅睡约 56%、REM 约 22%）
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
