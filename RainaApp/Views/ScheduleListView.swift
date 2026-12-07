import SwiftUI
import UIKit

struct ScheduleListView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var viewMode: Int = 0 // 0 = 近3天总览, 1 = 横向滑动按日查看
    @State private var selectedDate = Date()
    @State private var showAddSheet = false
    @State private var editingItem: ScheduleItem?

    private struct DayGroup: Identifiable {
        var id: Date { date }
        let label: String
        let date: Date
    }

    private var next3Days: [DayGroup] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let dayAfter = cal.date(byAdding: .day, value: 2, to: today) ?? today
        return [
            DayGroup(label: "今天 · \(shortDate(today))", date: today),
            DayGroup(label: "明天 · \(shortDate(tomorrow))", date: tomorrow),
            DayGroup(label: "后天 · \(shortDate(dayAfter))", date: dayAfter)
        ]
    }

    private var scrollable7Days: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("视图模式", selection: $viewMode) {
                    Text("近 3 天总览").tag(0)
                    Text("按日滑动").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                if viewMode == 0 {
                    List {
                        ForEach(next3Days) { dayGroup in
                            let dayItems = coordinator.scheduleManager.schedules(on: dayGroup.date)
                            Section(dayGroup.label) {
                                if dayItems.isEmpty {
                                    Text("暂无安排，轻松留白~")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(dayItems) { item in
                                        scheduleListRow(item)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .contentMargins(.bottom, 84)
                } else {
                    // 横向滑动 7 天胶囊日期条 + 日期选择器
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(scrollable7Days, id: \.self) { day in
                                let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                                Button {
                                    selectedDate = day
                                } label: {
                                    VStack(spacing: 3) {
                                        Text(weekdayShort(day))
                                            .font(.caption2)
                                        Text("\(Calendar.current.component(.day, from: day))")
                                            .font(.headline)
                                    }
                                    .frame(width: 48, height: 54)
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .background(isSelected ? RainaTheme.primary : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                                }
                            }
                            DatePicker("", selection: $selectedDate, displayedComponents: .date)
                                .labelsHidden()
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    }

                    let items = coordinator.scheduleManager.schedules(on: selectedDate)
                    if items.isEmpty {
                        ContentUnavailableView(
                            "当天暂无日程",
                            systemImage: "calendar.badge.plus",
                            description: Text("点右上角 + 或按住底部语音条说出日程。")
                        )
                    } else {
                        List {
                            ForEach(items) { item in
                                scheduleListRow(item)
                            }
                        }
                        .listStyle(.insetGrouped)
                        .contentMargins(.bottom, 84)
                    }
                }
            }
            .navigationTitle("日程管理")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                ScheduleEditorSheet(initialItem: ScheduleItem(title: "", startDate: selectedDate)) { newItem in
                    Task {
                        await coordinator.processNewSchedules([newItem])
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                ScheduleEditorSheet(initialItem: item) { updated in
                    coordinator.scheduleManager.updateSchedule(updated)
                    Task {
                        _ = await coordinator.reminderOrchestrator.scheduleReminder(for: updated, settings: coordinator.store.settings)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func scheduleListRow(_ item: ScheduleItem) -> some View {
        ScheduleRowView(item: item)
            .contentShape(Rectangle())
            .onTapGesture {
                editingItem = item
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    coordinator.reminderOrchestrator.cancelScheduleReminder(for: item)
                    coordinator.scheduleManager.deleteSchedule(id: item.id)
                } label: {
                    Label("删除", systemImage: "trash")
                }

                Button {
                    Task {
                        if let updated = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: -1800, newStartDate: nil) {
                            _ = await coordinator.reminderOrchestrator.scheduleReminder(for: updated, settings: coordinator.store.settings)
                            coordinator.showToast("⏪ 已将「\(updated.title)」提前 30 分钟，并同步日历", durationSeconds: 5.0)
                        }
                    }
                } label: {
                    Label("提前30分", systemImage: "backward.fill")
                }
                .tint(RainaTheme.primary)

                Button {
                    Task {
                        if let updated = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: 1800, newStartDate: nil) {
                            _ = await coordinator.reminderOrchestrator.scheduleReminder(for: updated, settings: coordinator.store.settings)
                            coordinator.showToast("⏰ 已将「\(updated.title)」推迟 30 分钟，并同步日历", durationSeconds: 5.0)
                        }
                    }
                } label: {
                    Label("推迟30分", systemImage: "clock.arrow.circlepath")
                }
                .tint(RainaTheme.warmAccent)
            }
    }

    private func shortDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MM/dd"
        return fmt.string(from: date)
    }

    private func weekdayShort(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "E"
        return fmt.string(from: date)
    }
}

private struct ScheduleRowView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    let item: ScheduleItem

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Task { await coordinator.toggleScheduleComplete(id: item.id) }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.title)
                        .font(.headline)
                        .strikethrough(item.isCompleted)
                    Text(item.kind == .instant ? "⚡" : "⏱️")
                        .font(.caption)
                    if item.recurrence != .none {
                        Text(item.recurrence.displayName)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.indigo.opacity(0.15), in: Capsule())
                    }
                }
                if let actualMins = item.actualDurationMinutes {
                    Text("实际耗时 \(actualMins) 分钟（计划 \(item.plannedDurationMinutes) 分钟）")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                } else {
                    Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                let effectiveMode = item.reminderModeOverride ?? coordinator.store.settings.defaultReminderMode
                let effectiveLead = item.leadMinutesOverride ?? coordinator.store.settings.defaultLeadMinutes(for: item.startDate)
                Text("\(effectiveMode.displayName) · 提前 \(effectiveLead) 分钟")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}

struct ScheduleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var item: ScheduleItem
    @State private var durationMinutes: Int
    @State private var useCustomLead: Bool
    @State private var customLeadMinutes: Int
    let onSave: (ScheduleItem) -> Void

    init(initialItem: ScheduleItem, onSave: @escaping (ScheduleItem) -> Void) {
        _item = State(initialValue: initialItem)
        let initDur = max(5, Int(initialItem.endDate.timeIntervalSince(initialItem.startDate) / 60))
        _durationMinutes = State(initialValue: initDur)
        _useCustomLead = State(initialValue: initialItem.leadMinutesOverride != nil)
        _customLeadMinutes = State(initialValue: initialItem.leadMinutesOverride ?? 15)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("日程标题", text: $item.title)
                    Picker("日程类型", selection: $item.kind) {
                        ForEach(ScheduleKind.allCases) { k in
                            Text(k.displayName).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    Picker("日历分色分类", selection: $item.category) {
                        ForEach(ScheduleCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    DatePicker("开始时间", selection: $item.startDate)
                        .onChange(of: item.startDate) { _, newStart in
                            if item.kind == .timedTask {
                                item.endDate = newStart.addingTimeInterval(TimeInterval(max(1, durationMinutes) * 60))
                            }
                        }
                    if item.kind == .timedTask {
                        HStack {
                            Text("计划时长（分钟）")
                            Spacer()
                            TextField("30", value: $durationMinutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: durationMinutes) { _, newMins in
                                    item.endDate = item.startDate.addingTimeInterval(TimeInterval(max(1, newMins) * 60))
                                }
                        }
                        DatePicker("结束时间", selection: $item.endDate)
                            .onChange(of: item.endDate) { _, newEnd in
                                let mins = Int(newEnd.timeIntervalSince(item.startDate) / 60)
                                if mins >= 1 && mins != durationMinutes {
                                    durationMinutes = mins
                                }
                            }
                    }
                    Picker("重复规则", selection: $item.recurrence) {
                        ForEach(RecurrenceRule.allCases) { rule in
                            Text(rule.displayName).tag(rule)
                        }
                    }
                }

                Section("单条提醒自定义（覆盖全局）") {
                    Picker("提醒方式", selection: $item.reminderModeOverride) {
                        Text("跟随全局默认").tag(ReminderMode?.none)
                        ForEach(ReminderMode.allCases) { mode in
                            Text(mode.displayName).tag(ReminderMode?.some(mode))
                        }
                    }

                    Toggle("自定义提前提醒时长", isOn: $useCustomLead)
                    if useCustomLead {
                        HStack {
                            Text("提前提醒（分钟）")
                            Spacer()
                            TextField("15", value: $customLeadMinutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    Picker("提示音效", selection: $item.soundOverride) {
                        Text("跟随全局默认").tag(SoundOption?.none)
                        ForEach(SoundOption.allCases) { sound in
                            Text(sound.displayName).tag(SoundOption?.some(sound))
                        }
                    }
                }

                Section("备注") {
                    TextField("可选备注", text: $item.notes, axis: .vertical)
                }
            }
            .navigationTitle(item.title.isEmpty ? "新建日程" : "编辑日程")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            item.title = "待办日程"
                        }
                        item.leadMinutesOverride = useCustomLead ? customLeadMinutes : nil
                        onSave(item)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
