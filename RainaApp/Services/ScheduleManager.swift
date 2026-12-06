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

    /// 按关键词查找最匹配的未完成日程
    public func findSchedule(matching keyword: String) -> ScheduleItem? {
        let clean = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            // 若无关键词，返回最近即将到来的未完成日程
            return store.schedules.first { !$0.isCompleted && $0.endDate >= Date() }
        }
        return store.schedules.first { item in
            item.title.localizedCaseInsensitiveContains(clean) || item.notes.localizedCaseInsensitiveContains(clean)
        }
    }

    /// 推迟指定日程
    public func postponeSchedule(id: UUID, delaySeconds: TimeInterval?, newStartDate: Date?) -> ScheduleItem? {
        guard let index = store.schedules.firstIndex(where: { $0.id == id }) else { return nil }
        var item = store.schedules[index]
        let duration = item.endDate.timeIntervalSince(item.startDate)
        if let newStartDate {
            item.startDate = newStartDate
            item.endDate = newStartDate.addingTimeInterval(duration)
        } else if let delaySeconds {
            item.startDate = item.startDate.addingTimeInterval(delaySeconds)
            item.endDate = item.endDate.addingTimeInterval(delaySeconds)
        } else {
            item.startDate = item.startDate.addingTimeInterval(1800)
            item.endDate = item.endDate.addingTimeInterval(1800)
        }
        item.updatedAt = Date()
        store.schedules[index] = item
        store.schedules.sort { $0.startDate < $1.startDate }
        store.saveSchedules()
        return item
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
