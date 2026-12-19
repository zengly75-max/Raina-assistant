import SwiftUI

/// 过去已完成的历史事项查看页（支持按日期倒序分组、分类筛选、关键词搜索、点击修正耗时、左滑恢复或删除）
struct CompletedHistoryView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var searchText = ""
    @State private var selectedCategory: ScheduleCategory? = nil
    @State private var editingItem: ScheduleItem?

    private var completedItems: [ScheduleItem] {
        coordinator.store.schedules
            .filter { $0.isCompleted }
            .filter { item in
                if let cat = selectedCategory, item.category != cat {
                    return false
                }
                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !q.isEmpty {
                    let hitTitle = item.title.localizedCaseInsensitiveContains(q)
                    let hitNotes = item.notes.localizedCaseInsensitiveContains(q)
                    return hitTitle || hitNotes
                }
                return true
            }
            .sorted { completionReferenceDate(for: $0) > completionReferenceDate(for: $1) }
    }

    private var groupedByDay: [(day: Date, items: [ScheduleItem])] {
        let cal = Calendar.current
        let dict = Dictionary(grouping: completedItems) { item in
            cal.startOfDay(for: completionReferenceDate(for: item))
        }
        return dict.keys.sorted(by: >).map { day in
            (day: day, items: dict[day] ?? [])
        }
    }

    private var totalCompletedCount: Int {
        coordinator.store.schedules.filter { $0.isCompleted }.count
    }

    private var last7DaysCompletedCount: Int {
        let cal = Calendar.current
        guard let sevenDaysAgo = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: Date())) else {
            return 0
        }
        return coordinator.store.schedules.filter { item in
            item.isCompleted && completionReferenceDate(for: item) >= sevenDaysAgo
        }.count
    }

    private var totalFocusedMinutes: Int {
        coordinator.store.schedules
            .filter { $0.isCompleted && $0.kind == .timedTask }
            .reduce(0) { $0 + ($1.actualDurationMinutes ?? $1.plannedDurationMinutes) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部统计概览 + 分类筛选胶囊
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    summaryStatCard(title: "累计完成", value: "\(totalCompletedCount) 项", color: RainaTheme.sageGreen)
                    summaryStatCard(title: "近 7 天", value: "\(last7DaysCompletedCount) 项", color: RainaTheme.primary)
                    summaryStatCard(title: "总计专注", value: formatDurationSummary(totalFocusedMinutes), color: RainaTheme.warmAccent)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(title: "全部", color: RainaTheme.primary, isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(ScheduleCategory.allCases) { cat in
                            let rgb = cat.rgbTuple
                            let color = Color(red: rgb.r, green: rgb.g, blue: rgb.b)
                            categoryChip(title: cat.displayName, color: color, isSelected: selectedCategory == cat) {
                                selectedCategory = (selectedCategory == cat) ? nil : cat
                            }
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(RainaTheme.pageBackgroundGradient)

            if groupedByDay.isEmpty {
                ContentUnavailableView(
                    totalCompletedCount == 0 ? "还没有已完成事项" : "没有匹配的已完成事项",
                    systemImage: "checkmark.seal",
                    description: Text(totalCompletedCount == 0 ? "完成日程后会自动沉淀到这里，随时可回看你的每一步积累～" : "试试清空搜索关键词或切换其他分类吧。")
                )
            } else {
                List {
                    ForEach(groupedByDay, id: \.day) { group in
                        Section {
                            ForEach(group.items) { item in
                                CompletedHistoryRow(
                                    item: item,
                                    completionDate: completionReferenceDate(for: item)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    editingItem = item
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        coordinator.reminderOrchestrator.cancelScheduleReminder(for: item)
                                        coordinator.scheduleManager.deleteSchedule(id: item.id)
                                        coordinator.showToast("🗑️ 已删除历史事项「\(item.title)」", durationSeconds: 3.5)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }

                                    Button {
                                        Task {
                                            await coordinator.toggleScheduleComplete(id: item.id)
                                        }
                                    } label: {
                                        Label("恢复未完成", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(RainaTheme.warmAccent)
                                }
                            }
                        } header: {
                            HStack {
                                Text(daySectionHeader(group.day))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("完成 \(group.items.count) 项")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, 84)
            }
        }
        .navigationTitle("已完成历史事项")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "搜索已完成事项或备注")
        .sheet(item: $editingItem) { item in
            ScheduleEditorSheet(initialItem: item) { updated in
                Task {
                    await coordinator.updateScheduleAndSync(updated)
                }
            }
        }
    }

    private func summaryStatCard(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.bold())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func categoryChip(title: String, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? .white : color)
                .background(isSelected ? color : color.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func completionReferenceDate(for item: ScheduleItem) -> Date {
        item.actualEndTime ?? item.startDate
    }

    private func daySectionHeader(_ date: Date) -> String {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "yyyy年MM月dd日 E"
        let formatted = fmt.string(from: date)
        if cal.isDateInToday(date) {
            return "今天 · \(formatted)"
        } else if cal.isDateInYesterday(date) {
            return "昨天 · \(formatted)"
        }
        return formatted
    }

    private func formatDurationSummary(_ mins: Int) -> String {
        if mins < 60 {
            return "\(mins) 分钟"
        }
        let hours = Double(mins) / 60.0
        return String(format: "%.1f 小时", hours)
    }
}

private struct CompletedHistoryRow: View {
    let item: ScheduleItem
    let completionDate: Date

    var body: some View {
        let rgb = item.category.rgbTuple
        let catColor = Color(red: rgb.r, green: rgb.g, blue: rgb.b)

        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(RainaTheme.sageGreen)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(item.category.displayName)
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(catColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(catColor)
                    if item.delayCount > 0 {
                        Text("延迟\(item.delayCount)次")
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }

                if item.kind == .timedTask {
                    let actualMins = item.actualDurationMinutes ?? item.plannedDurationMinutes
                    let plannedMins = item.plannedDurationMinutes
                    let diff = actualMins - plannedMins
                    let diffStr = diff > 0 ? "（超时 \(diff)m）" : (diff < 0 ? "（提前 \(-diff)m）" : "（准时）")
                    Text("⏱️ 计划 \(formatTime(item.startDate))-\(formatTime(item.endDate)) · 实耗 \(actualMins)m\(diffStr)")
                        .font(.caption)
                        .foregroundStyle(diff > 0 ? RainaTheme.warmAccent : .secondary)
                } else {
                    Text("⚡ 瞬间提醒 · \(formatTime(completionDate)) 已完成")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.notes)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }
            Spacer()
        }
        .padding(.vertical, 3)
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}
