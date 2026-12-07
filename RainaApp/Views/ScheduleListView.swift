import SwiftUI
import UIKit

struct ScheduleListView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var selectedDate = Date()
    @State private var showAddSheet = false
    @State private var editingItem: ScheduleItem?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DatePicker("选择日期", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .padding(.horizontal)
                    .padding(.vertical, 8)

                let items = coordinator.scheduleManager.schedules(on: selectedDate)
                if items.isEmpty {
                    ContentUnavailableView(
                        "当天暂无日程",
                        systemImage: "calendar.badge.plus",
                        description: Text("点击右上角 + 或使用右下角语音输入添加日程（支持长语音自动拆分）。")
                    )
                } else {
                    List {
                        ForEach(items) { item in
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
                                            _ = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: 1800, newStartDate: nil)
                                        }
                                    } label: {
                                        Label("推迟30分", systemImage: "clock.arrow.circlepath")
                                    }
                                    .tint(.orange)
                                }
                        }
                    }
                    .listStyle(.insetGrouped)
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
