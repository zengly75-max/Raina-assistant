import Foundation

/// 日程管理与时间重叠冲突检测引擎（需求1）
public final class ScheduleManager {
    private let store: LocalDataStore
    private let calendar: Calendar

    public init(store: LocalDataStore, calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
    }

    // MARK: - 冲突检测

    /// 检测候选日程与现有未完成日程是否存在时间重叠
    public func detectConflicts(for candidate: ScheduleItem, excludingId: UUID? = nil) -> [ScheduleConflict] {
        var conflicts: [ScheduleConflict] = []

        for existing in store.schedules {
            if existing.id == candidate.id || existing.id == excludingId || existing.isCompleted {
                continue
            }
            // 计算交集区间
            let overlapStart = max(candidate.startDate, existing.startDate)
            let overlapEnd = min(candidate.endDate, existing.endDate)
            if overlapStart < overlapEnd {
                conflicts.append(
                    ScheduleConflict(
                        existingItem: existing,
                        overlapStart: overlapStart,
                        overlapEnd: overlapEnd
                    )
                )
            }
        }
        return conflicts.sorted { $0.existingItem.startDate < $1.existingItem.startDate }
    }

    /// 建议下一个无冲突的空闲开始时间（用于用户选择“自动调整”时）
    public func suggestNextAvailableStart(after desiredStart: Date, duration: TimeInterval) -> Date {
        var candidateStart = desiredStart
        let maxIterations = 48 // 最多向后顺延查找 48 次
        for _ in 0..<maxIterations {
            let probe = ScheduleItem(
                title: "probe",
                startDate: candidateStart,
                endDate: candidateStart.addingTimeInterval(duration)
            )
            let conflicts = detectConflicts(for: probe)
            if conflicts.isEmpty {
                return candidateStart
            }
            if let latestEnd = conflicts.map(\.existingItem.endDate).max() {
                candidateStart = latestEnd
            } else {
                candidateStart = candidateStart.addingTimeInterval(1800)
            }
        }
        return candidateStart
    }

    // MARK: - 增删改查

    public func addSchedule(_ item: ScheduleItem) {
        store.schedules.append(item)
        store.schedules.sort { $0.startDate < $1.startDate }
        store.saveSchedules()
    }

    public func updateSchedule(_ item: ScheduleItem) {
        guard let index = store.schedules.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        store.schedules[index] = updated
        store.schedules.sort { $0.startDate < $1.startDate }
        store.saveSchedules()
    }

    public func deleteSchedule(id: UUID) {
        store.schedules.removeAll { $0.id == id }
        store.saveSchedules()
    }

    public func toggleComplete(id: UUID) {
        guard let index = store.schedules.firstIndex(where: { $0.id == id }) else { return }
        store.schedules[index].isCompleted.toggle()
        store.schedules[index].updatedAt = Date()
        store.saveSchedules()
    }

    /// 按关键词或完整句子智能双向模糊查找最匹配的未完成日程
    public func findSchedule(matching keyword: String, fullText: String = "") -> ScheduleItem? {
        let active = store.schedules.filter { !$0.isCompleted }
        guard !active.isEmpty else { return nil }

        let pool = "\(keyword) \(fullText)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !pool.isEmpty {
            if let exact = active.first(where: { (!keyword.isEmpty && $0.title.localizedCaseInsensitiveContains(keyword)) || pool.localizedCaseInsensitiveContains($0.title) }) {
                return exact
            }
            // 二字及以上公共子串评分（如“外卖延迟了推迟10分钟”命中“拿外卖”）
            var bestItem: ScheduleItem?
            var bestScore = 0
            for item in active {
                let chars = Array(item.title.replacingOccurrences(of: " ", with: ""))
                var score = 0
                if chars.count >= 2 {
                    for len in stride(from: min(4, chars.count), through: 2, by: -1) {
                        for i in 0...(chars.count - len) {
                            let sub = String(chars[i..<(i + len)])
                            if pool.contains(sub) {
                                score = max(score, len)
                            }
                        }
                    }
                }
                if score > bestScore {
                    bestScore = score
                    bestItem = item
                }
            }
            if let bestItem, bestScore >= 2 {
                return bestItem
            }
        }

        // 未指定具体日程时，返回距离当前最近的一条未完成日程
        let now = Date()
        return active.min { abs($0.startDate.timeIntervalSince(now)) < abs($1.startDate.timeIntervalSince(now)) }
    }

    /// 推迟/提前指定日程（向后延迟时自动累计 delayCount 并保留初次计划时间）
    public func postponeSchedule(id: UUID, delaySeconds: TimeInterval?, newStartDate: Date?) -> ScheduleItem? {
        guard let index = store.schedules.firstIndex(where: { $0.id == id }) else { return nil }
        var item = store.schedules[index]
        let oldStart = item.startDate
        let duration = item.endDate.timeIntervalSince(item.startDate)
        if let newStartDate {
            item.startDate = newStartDate
            item.endDate = newStartDate.addingTimeInterval(duration)
        } else if let delaySeconds {
            // 逾期未开始的任务向后延迟时，以“当前时刻”为基准顺延（而非以已过去的原计划时间相加）
            let baseStart = (delaySeconds > 0 && item.startDate < Date()) ? Date() : item.startDate
            item.startDate = baseStart.addingTimeInterval(delaySeconds)
            item.endDate = item.startDate.addingTimeInterval(duration)
        } else {
            let baseStart = max(item.startDate, Date())
            item.startDate = baseStart.addingTimeInterval(1800)
            item.endDate = item.startDate.addingTimeInterval(duration)
        }
        if item.startDate > oldStart {
            if item.initialPlannedStartDate == nil {
                item.initialPlannedStartDate = oldStart
            }
            item.delayCount += 1
        }
        item.isRolledOverPending = false
        item.updatedAt = Date()
        store.schedules[index] = item
        store.schedules.sort { $0.startDate < $1.startDate }
        store.saveSchedules()
        return item
    }

    /// 读取同类历史已完成任务的平均用时（分钟），用于后续同类新任务的默认建议时长
    public func averageDurationMinutes(forTitle title: String) -> Int? {
        let cleanTarget = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanTarget.count >= 2 else { return nil }
        let completedTimed = store.schedules.filter { item in
            guard item.isCompleted && item.kind == .timedTask else { return false }
            let t = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return t == cleanTarget || t.contains(cleanTarget) || cleanTarget.contains(t)
        }
        let durations = completedTimed.compactMap { $0.actualDurationMinutes ?? $0.plannedDurationMinutes }.filter { $0 >= 1 }
        guard !durations.isEmpty else { return nil }
        let avg = Double(durations.reduce(0, +)) / Double(durations.count)
        return max(1, Int(avg.rounded()))
    }

    /// 每天 0 点后：将昨日及之前逾期未完成（未开始或未结束）的单次日程自动平移到今日 00:00 并标记为待处理
    @discardableResult
    public func rolloverOverduePastSchedulesToTodayMidnight(referenceDate: Date = Date()) -> Int {
        let todayStart = calendar.startOfDay(for: referenceDate)
        var movedCount = 0
        for idx in store.schedules.indices {
            let item = store.schedules[idx]
            guard !item.isCompleted,
                  item.recurrence == .none,
                  item.startDate < todayStart else {
                continue
            }
            let dur = max(300, item.endDate.timeIntervalSince(item.startDate))
            if store.schedules[idx].initialPlannedStartDate == nil {
                store.schedules[idx].initialPlannedStartDate = item.startDate
            }
            store.schedules[idx].startDate = todayStart
            store.schedules[idx].endDate = todayStart.addingTimeInterval(dur)
            store.schedules[idx].isRolledOverPending = true
            store.schedules[idx].updatedAt = referenceDate
            movedCount += 1
        }
        if movedCount > 0 {
            store.schedules.sort { $0.startDate < $1.startDate }
            store.saveSchedules()
        }
        return movedCount
    }

    /// 查询某一天的日程（自动展开重复日程）
    public func schedules(on day: Date) -> [ScheduleItem] {
        let dayStart = calendar.startOfDay(for: day)
        return store.schedules.filter { item in
            if calendar.isDate(item.startDate, inSameDayAs: dayStart) {
                return true
            }
            guard item.startDate < dayStart else { return false }
            switch item.recurrence {
            case .none:
                return false
            case .daily:
                return true
            case .everyNDays:
                let interval = max(2, item.recurrenceIntervalDays ?? 2)
                let startDay = calendar.startOfDay(for: item.startDate)
                let diffDays = calendar.dateComponents([.day], from: startDay, to: dayStart).day ?? 0
                return diffDays >= 0 && diffDays % interval == 0
            case .weekdays:
                let wd = calendar.component(.weekday, from: dayStart)
                return wd >= 2 && wd <= 6
            case .weekends:
                let wd = calendar.component(.weekday, from: dayStart)
                return wd == 1 || wd == 7
            case .weekly:
                return calendar.component(.weekday, from: item.startDate) == calendar.component(.weekday, from: dayStart)
            case .monthly:
                return calendar.component(.day, from: item.startDate) == calendar.component(.day, from: dayStart)
            }
        }.sorted { lhs, rhs in
            let lComps = calendar.dateComponents([.hour, .minute], from: lhs.startDate)
            let rComps = calendar.dateComponents([.hour, .minute], from: rhs.startDate)
            let lMins = (lComps.hour ?? 0) * 60 + (lComps.minute ?? 0)
            let rMins = (rComps.hour ?? 0) * 60 + (rComps.minute ?? 0)
            return lMins < rMins
        }
    }
}
