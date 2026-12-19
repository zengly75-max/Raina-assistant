import SwiftUI
import UIKit

struct ScheduleListView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var selectedDayForDetail: Date?
    @State private var showAddSheet = false
    @State private var editingItem: ScheduleItem?

    private var timetableDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (-1..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        NavigationStack {
            TimetableGridView(
                days: timetableDays,
                schedulesProvider: { day in
                    coordinator.scheduleManager.schedules(on: day)
                },
                onSelectDay: { day in
                    selectedDayForDetail = day
                },
                onSelectItem: { item in
                    editingItem = item
                }
            )
            .navigationTitle("日程课程表")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedDayForDetail) { day in
                DailyScheduleDetailView(initialDate: day)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        CompletedHistoryView()
                    } label: {
                        Label("历史已完成", systemImage: "checkmark.seal")
                            .font(.subheadline)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                ScheduleEditorSheet(initialItem: ScheduleItem(title: "", startDate: Date())) { newItem in
                    Task {
                        await coordinator.processNewSchedules([newItem])
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                ScheduleEditorSheet(initialItem: item) { updated in
                    Task {
                        await coordinator.updateScheduleAndSync(updated)
                    }
                }
            }
        }
    }
}

/// 点击课程表顶部日期进入的「每日日程列表」详情页（支持查看、修改、左滑提前/推迟/删除及切换任意历史日期）
private struct DailyScheduleDetailView: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @State private var selectedDate: Date
    @State private var showAddSheet = false
    @State private var editingItem: ScheduleItem?

    init(initialDate: Date) {
        _selectedDate = State(initialValue: initialDate)
    }

    private var scrollableDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (-2..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 横向日期快捷切换 + 任意历史日期选择器
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(scrollableDays, id: \.self) { day in
                        let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                        let isToday = Calendar.current.isDateInToday(day)
                        Button {
                            selectedDate = day
                        } label: {
                            VStack(spacing: 3) {
                                Text(isToday ? "今天" : weekdayShort(day))
                                    .font(.caption2)
                                Text("\(Calendar.current.component(.day, from: day))")
                                    .font(.headline)
                            }
                            .frame(width: 48, height: 52)
                            .foregroundStyle(isSelected ? .white : .primary)
                            .background(isSelected ? RainaTheme.primary : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    DatePicker("", selection: $selectedDate, displayedComponents: .date)
                        .labelsHidden()
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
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
                                        if let updated = coordinator.scheduleManager.postponeSchedule(id: item.id, delaySeconds: 1800, newStartDate: nil) {
                                            await coordinator.updateScheduleAndSync(updated, showBriefToast: false, forceSyncAlarm: true)
                                            coordinator.showToast("⏰ 已将「\(updated.title)」推迟 30 分钟，并同步日历", durationSeconds: 5.0)
                                        }
                                    }
                                } label: {
                                    Label("延后30分", systemImage: "clock.arrow.circlepath")
                                }
                                .tint(RainaTheme.warmAccent)
                            }
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, 84)
            }
        }
        .navigationTitle("\(shortDate(selectedDate)) 每日日程")
        .navigationBarTitleDisplayMode(.inline)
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
                Task {
                    await coordinator.updateScheduleAndSync(updated)
                }
            }
        }
    }

    private func shortDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MM月dd日"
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
                    if let recText = item.recurrenceBadgeText {
                        Text(recText)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RainaTheme.primary.opacity(0.15), in: Capsule())
                    }
                    if item.delayCount > 0 {
                        Text("延迟\(item.delayCount)次")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                if item.isCompleted, let actualMins = item.actualDurationMinutes {
                    Text("✅ 实耗 \(actualMins) 分钟（计划 \(item.plannedDurationMinutes) 分钟）")
                        .font(.subheadline)
                        .foregroundStyle(RainaTheme.sageGreen)
                } else if item.kind == .instant {
                    Text("⚡ 提醒时间 \(formatTime(item.startDate))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if !item.isCompleted, let startedAt = item.actualStartTime {
                    if let over = item.overtimeMinutes() {
                        Text("⚠️ 进行中 · 已超时 \(over)m（\(formatTime(startedAt)) 开始）")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    } else {
                        Text("▶️ 进行中（\(formatTime(startedAt)) 开始）")
                            .font(.subheadline)
                            .foregroundStyle(RainaTheme.warmAccent)
                    }
                } else {
                    Text("\(formatTime(item.startDate)) - \(formatTime(item.endDate))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                let effectiveMode = item.reminderModeOverride ?? coordinator.store.settings.defaultReminderMode
                let effectiveLead = item.leadMinutesOverride ?? coordinator.store.settings.defaultLeadMinutes(for: item.startDate, category: item.category)
                Text("\(effectiveMode.displayName) · \(effectiveLead == 0 ? "准点提醒" : "提前 \(effectiveLead) 分钟")")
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
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var item: ScheduleItem
    @State private var durationText: String
    @State private var useCustomLead: Bool
    @State private var customLeadText: String
    @State private var editActualStart: Date
    @State private var editActualEnd: Date
    let onSave: (ScheduleItem) -> Void

    init(initialItem: ScheduleItem, onSave: @escaping (ScheduleItem) -> Void) {
        _item = State(initialValue: initialItem)
        let initDur = max(1, Int(initialItem.endDate.timeIntervalSince(initialItem.startDate) / 60))
        _durationText = State(initialValue: "\(initDur)")
        _useCustomLead = State(initialValue: initialItem.leadMinutesOverride != nil)
        _customLeadText = State(initialValue: "\(initialItem.leadMinutesOverride ?? 5)")
        _editActualStart = State(initialValue: initialItem.actualStartTime ?? initialItem.startDate)
        _editActualEnd = State(initialValue: initialItem.actualEndTime ?? initialItem.endDate)
        self.onSave = onSave
    }

    private var parsedDurationMinutes: Int {
        max(1, Int(durationText.trimmingCharacters(in: .whitespaces)) ?? max(1, Int(item.endDate.timeIntervalSince(item.startDate) / 60)))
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
                    .onChange(of: item.kind) { _, newKind in
                        if newKind == .instant {
                            item.endDate = item.startDate.addingTimeInterval(5 * 60)
                            durationText = "5"
                        } else {
                            let mins = max(5, Int(durationText.trimmingCharacters(in: .whitespaces)) ?? 30)
                            item.endDate = item.startDate.addingTimeInterval(TimeInterval(mins * 60))
                        }
                    }
                    Picker("日历分色分类", selection: $item.category) {
                        ForEach(ScheduleCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    DatePicker("开始时间", selection: $item.startDate)
                        .onChange(of: item.startDate) { _, newStart in
                            if item.kind == .timedTask {
                                item.endDate = newStart.addingTimeInterval(TimeInterval(parsedDurationMinutes * 60))
                            }
                        }
                    if item.kind == .timedTask {
                        HStack {
                            Text("计划时长（分钟）")
                            Spacer()
                            TextField("30", text: $durationText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: durationText) { _, newVal in
                                    if let mins = Int(newVal.trimmingCharacters(in: .whitespaces)), mins >= 1 {
                                        item.endDate = item.startDate.addingTimeInterval(TimeInterval(mins * 60))
                                    }
                                }
                        }
                        DatePicker("结束时间", selection: $item.endDate)
                            .onChange(of: item.endDate) { _, newEnd in
                                let mins = Int(newEnd.timeIntervalSince(item.startDate) / 60)
                                if mins >= 1 && "\(mins)" != durationText {
                                    durationText = "\(mins)"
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
                    Button {
                        item.reminderModeOverride = .alarmTimer
                        coordinator.reminderOrchestrator.triggerSystemAlarmShortcut(title: item.title.isEmpty ? "Raina提醒" : item.title, date: item.startDate)
                    } label: {
                        HStack {
                            Image(systemName: "alarm.fill")
                            Text("⏰ 一键写入 iPhone 原生系统闹钟")
                                .fontWeight(.semibold)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(RainaTheme.warmAccent)
                    }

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
                            TextField("5", text: $customLeadText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    Picker("提示音效（点选即试听）", selection: $item.soundOverride) {
                        Text("跟随全局默认").tag(SoundOption?.none)
                        ForEach(SoundOption.allCases) { sound in
                            Text(sound.displayName).tag(SoundOption?.some(sound))
                        }
                    }
                    .onChange(of: item.soundOverride) { _, newSound in
                        let effective = newSound ?? coordinator.store.settings.selectedSound
                        if effective == .muted {
                            SoundAndHapticManager.shared.triggerVibration(times: coordinator.store.settings.silentVibrationCount)
                        } else {
                            SoundAndHapticManager.shared.previewSound(effective)
                        }
                    }
                }

                // 仅已完成或待处理补录时显示实际耗时修正；进行中只提供误触复原，不修正耗时
                if item.isCompleted || item.isRolledOverPending {
                    Section("实际起始与完成时间（耗时修正）") {
                        Toggle("标记为已完成", isOn: $item.isCompleted)
                        DatePicker("实际开始时间", selection: $editActualStart, displayedComponents: [.date, .hourAndMinute])
                        DatePicker("实际完成时间", selection: $editActualEnd, displayedComponents: [.date, .hourAndMinute])
                        let realMins = max(1, Int(editActualEnd.timeIntervalSince(editActualStart) / 60))
                        Text("修正后实际耗时：\(realMins) 分钟")
                            .font(.caption)
                            .foregroundStyle(RainaTheme.sageGreen)

                        Button {
                            let dur = item.endDate.timeIntervalSince(item.startDate)
                            if let origStart = item.initialPlannedStartDate {
                                item.startDate = origStart
                                item.endDate = origStart.addingTimeInterval(dur)
                            }
                            item.actualStartTime = nil
                            item.actualEndTime = nil
                            item.isCompleted = false
                            item.isRolledOverPending = false
                            onSave(item)
                            coordinator.showToast("↩️ 已复原「\(item.title)」为未开始状态（恢复原计划时间）", durationSeconds: 5.0)
                            dismiss()
                        } label: {
                            Label("↩️ 误触复原：恢复为未开始（按原计划时间）", systemImage: "arrow.uturn.backward.circle.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(RainaTheme.primary)
                        }
                    }
                } else if item.actualStartTime != nil {
                    Section("进行中状态操作") {
                        Button {
                            let dur = item.endDate.timeIntervalSince(item.startDate)
                            if let origStart = item.initialPlannedStartDate {
                                item.startDate = origStart
                                item.endDate = origStart.addingTimeInterval(dur)
                            }
                            item.actualStartTime = nil
                            item.actualEndTime = nil
                            item.isCompleted = false
                            onSave(item)
                            coordinator.showToast("↩️ 已复原「\(item.title)」为未开始状态（恢复原计划时间）", durationSeconds: 5.0)
                            dismiss()
                        } label: {
                            Label("↩️ 误触复原：恢复为未开始（按原计划时间）", systemImage: "arrow.uturn.backward.circle.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(RainaTheme.primary)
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
                        if item.kind == .timedTask {
                            item.endDate = item.startDate.addingTimeInterval(TimeInterval(parsedDurationMinutes * 60))
                        } else {
                            item.endDate = item.startDate.addingTimeInterval(5 * 60)
                        }
                        if useCustomLead {
                            let leadVal = max(0, Int(customLeadText.trimmingCharacters(in: .whitespaces)) ?? 0)
                            item.leadMinutesOverride = leadVal
                        } else {
                            item.leadMinutesOverride = nil
                        }
                        if item.isCompleted || item.actualStartTime != nil || item.actualEndTime != nil || item.isRolledOverPending {
                            item.actualStartTime = editActualStart
                            item.actualEndTime = item.isCompleted ? max(editActualStart, editActualEnd) : nil
                            if item.isCompleted {
                                item.isRolledOverPending = false
                            }
                        }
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

/// 语音识别智能预填表单：支持单条/多条日程切换核对，可微调时间、时长、重复、闹钟、提前分钟与静音震动后再创建
struct VoiceScheduleConfirmSheet: View {
    @Environment(RainaAssistantCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    let originalText: String
    let defaultLeadMinutesProvider: (Date) -> Int
    let onConfirm: ([ScheduleItem]) -> Void

    @State private var items: [ScheduleItem]
    @State private var selectedIndex: Int = 0
    @State private var durationText: String = "30"
    @State private var useCustomLead: Bool = false
    @State private var customLeadText: String = "5"
    @State private var intervalDaysText: String = "2"
    @State private var syncToSystemAlarm: Bool = false

    init(
        draft: PendingVoiceScheduleDraft,
        defaultLeadMinutesProvider: @escaping (Date) -> Int,
        onConfirm: @escaping ([ScheduleItem]) -> Void
    ) {
        self.originalText = draft.originalText
        self.defaultLeadMinutesProvider = defaultLeadMinutesProvider
        self.onConfirm = onConfirm
        let initialItems = draft.items
        _items = State(initialValue: initialItems)
        if let first = initialItems.first {
            let dur = max(1, Int(first.endDate.timeIntervalSince(first.startDate) / 60))
            _durationText = State(initialValue: "\(dur)")
            _useCustomLead = State(initialValue: first.leadMinutesOverride != nil)
            _customLeadText = State(initialValue: "\(first.leadMinutesOverride ?? defaultLeadMinutesProvider(first.startDate))")
            _intervalDaysText = State(initialValue: "\(first.recurrenceIntervalDays ?? 2)")
        }
    }

    private func syncFieldsFromSelectedItem() {
        guard items.indices.contains(selectedIndex) else { return }
        let cur = items[selectedIndex]
        let dur = max(1, Int(cur.endDate.timeIntervalSince(cur.startDate) / 60))
        durationText = "\(dur)"
        useCustomLead = cur.leadMinutesOverride != nil
        customLeadText = "\(cur.leadMinutesOverride ?? defaultLeadMinutesProvider(cur.startDate))"
        intervalDaysText = "\(cur.recurrenceIntervalDays ?? 2)"
    }

    private func commitCurrentItemFields() {
        guard items.indices.contains(selectedIndex) else { return }
        if items[selectedIndex].title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items[selectedIndex].title = "待办日程"
        }
        if items[selectedIndex].kind == .timedTask {
            let mins = max(1, Int(durationText.trimmingCharacters(in: .whitespaces)) ?? items[selectedIndex].plannedDurationMinutes)
            items[selectedIndex].endDate = items[selectedIndex].startDate.addingTimeInterval(TimeInterval(mins * 60))
        } else {
            items[selectedIndex].endDate = items[selectedIndex].startDate.addingTimeInterval(5 * 60)
        }
        if useCustomLead {
            items[selectedIndex].leadMinutesOverride = max(0, Int(customLeadText.trimmingCharacters(in: .whitespaces)) ?? 0)
        } else {
            items[selectedIndex].leadMinutesOverride = nil
        }
        if items[selectedIndex].recurrence == .everyNDays {
            items[selectedIndex].recurrenceIntervalDays = max(2, Int(intervalDaysText.trimmingCharacters(in: .whitespaces)) ?? 2)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("🎙️ 语音原话")
                            .font(.caption.bold())
                            .foregroundStyle(RainaTheme.primary)
                        Text(originalText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                if items.count > 1 {
                    Section("共识别出 \(items.count) 条日程（点击切换核对）") {
                        Picker("选择日程", selection: $selectedIndex) {
                            ForEach(items.indices, id: \.self) { idx in
                                Text("第 \(idx + 1) 条：\(items[idx].title)").tag(idx)
                            }
                        }
                        .onChange(of: selectedIndex) { oldIdx, _ in
                            if items.indices.contains(oldIdx) {
                                // 切换前保存旧项字段
                                if items[oldIdx].kind == .timedTask,
                                   let mins = Int(durationText.trimmingCharacters(in: .whitespaces)), mins >= 1 {
                                    items[oldIdx].endDate = items[oldIdx].startDate.addingTimeInterval(TimeInterval(mins * 60))
                                }
                                items[oldIdx].leadMinutesOverride = useCustomLead ? max(0, Int(customLeadText.trimmingCharacters(in: .whitespaces)) ?? 0) : nil
                            }
                            syncFieldsFromSelectedItem()
                        }
                    }
                }

                if items.indices.contains(selectedIndex) {
                    let binding = $items[selectedIndex]

                    Section("基本信息（已自动识别填充，可随时微调）") {
                        TextField("日程标题", text: binding.title)
                        Picker("日程类型", selection: binding.kind) {
                            ForEach(ScheduleKind.allCases) { k in
                                Text(k.displayName).tag(k)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("日历分色分类", selection: binding.category) {
                            ForEach(ScheduleCategory.allCases) { cat in
                                Text(cat.displayName).tag(cat)
                            }
                        }

                        DatePicker("开始时间", selection: binding.startDate)
                            .onChange(of: items[selectedIndex].startDate) { _, newStart in
                                if items[selectedIndex].kind == .timedTask {
                                    let mins = max(1, Int(durationText.trimmingCharacters(in: .whitespaces)) ?? 30)
                                    items[selectedIndex].endDate = newStart.addingTimeInterval(TimeInterval(mins * 60))
                                }
                            }

                        if items[selectedIndex].kind == .timedTask {
                            HStack {
                                Text("计划时长（分钟）")
                                Spacer()
                                TextField("30", text: $durationText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 72)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: durationText) { _, newVal in
                                        if let mins = Int(newVal.trimmingCharacters(in: .whitespaces)), mins >= 1 {
                                            items[selectedIndex].endDate = items[selectedIndex].startDate.addingTimeInterval(TimeInterval(mins * 60))
                                        }
                                    }
                            }
                        }

                        Picker("是否重复", selection: binding.recurrence) {
                            ForEach(RecurrenceRule.allCases) { rule in
                                Text(rule.displayName).tag(rule)
                            }
                        }

                        if items[selectedIndex].recurrence == .everyNDays {
                            HStack {
                                Text("每隔几天重复")
                                Spacer()
                                TextField("2", text: $intervalDaysText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 64)
                                    .textFieldStyle(.roundedBorder)
                                Text("天")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Section("闹钟、震动与提前提醒") {
                        if items[selectedIndex].reminderModeOverride == .alarmTimer || items[selectedIndex].category == .priority {
                            Toggle("⏰ 创建后自动写入 iPhone 原生系统闹钟", isOn: $syncToSystemAlarm)
                                .tint(RainaTheme.warmAccent)
                                .font(.subheadline.weight(.semibold))
                        }

                        Picker("提醒方式 / 闹钟", selection: binding.reminderModeOverride) {
                            Text("跟随全局默认").tag(ReminderMode?.none)
                            ForEach(ReminderMode.allCases) { mode in
                                Text(mode.displayName).tag(ReminderMode?.some(mode))
                            }
                        }

                        Toggle("自定义提前提醒分钟", isOn: $useCustomLead)
                        if useCustomLead {
                            HStack {
                                Text("提前几分钟提醒（0=准点）")
                                Spacer()
                                TextField("5", text: $customLeadText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 72)
                                    .textFieldStyle(.roundedBorder)
                            }
                        } else {
                            let defLead = coordinator.store.settings.defaultLeadMinutes(
                                for: items[selectedIndex].startDate,
                                category: items[selectedIndex].category
                            )
                            Text(defLead == 0 ? "当前默认：0 分钟（准点开始提醒）" : "当前将按默认：提前 \(defLead) 分钟提醒")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Picker("声音 / 仅震动（点选即试听）", selection: binding.soundOverride) {
                            Text("跟随全局默认").tag(SoundOption?.none)
                            ForEach(SoundOption.allCases) { sound in
                                Text(sound.displayName).tag(SoundOption?.some(sound))
                            }
                        }
                        .onChange(of: items[selectedIndex].soundOverride) { _, newSound in
                            let effective = newSound ?? .defaultChime
                            if effective == .muted {
                                SoundAndHapticManager.shared.triggerVibration(times: 3)
                            } else {
                                SoundAndHapticManager.shared.previewSound(effective)
                            }
                        }
                    }

                    if items.count > 1 {
                        Section {
                            Button(role: .destructive) {
                                items.remove(at: selectedIndex)
                                selectedIndex = min(selectedIndex, max(0, items.count - 1))
                                syncFieldsFromSelectedItem()
                            } label: {
                                Text("🗑️ 删除当前这条草稿")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
            .navigationTitle("核对并创建日程")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认创建") {
                        commitCurrentItemFields()
                        let finalItems = items
                        let shouldLaunchSystemAlarm = syncToSystemAlarm
                        dismiss()
                        onConfirm(finalItems)
                        if shouldLaunchSystemAlarm,
                           let alarmItem = finalItems.first(where: { $0.reminderModeOverride == .alarmTimer || $0.category == .priority }) {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                coordinator.reminderOrchestrator.triggerSystemAlarmShortcut(
                                    title: alarmItem.title,
                                    date: alarmItem.startDate
                                )
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(items.isEmpty)
                }
            }
        }
    }
}

/// 课程表式多日时间轴网格（超窄左侧时间轴 + 宽阔日程视野；点击日期表头直接进当天列表，点击日程块直接编辑）
private struct TimetableGridView: View {
    let days: [Date]
    let schedulesProvider: (Date) -> [ScheduleItem]
    let onSelectDay: (Date) -> Void
    let onSelectItem: (ScheduleItem) -> Void

    private let startHour = 6
    private let endHour = 24
    private let hourHeight: CGFloat = 56
    private let dayColumnWidth: CGFloat = 120
    private let timeAxisWidth: CGFloat = 26

    private var totalGridHeight: CGFloat {
        CGFloat(endHour - startHour) * hourHeight
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            HStack(alignment: .top, spacing: 0) {
                // 左侧超窄时间轴（锁死 26pt <= 0.42cm，彻底修复之前 Color.clear 未限宽导致占半屏的 Bug）
                VStack(spacing: 0) {
                    Color.clear
                        .frame(width: timeAxisWidth, height: 46)
                    ForEach(startHour..<endHour, id: \.self) { hour in
                        Text("\(hour)点")
                            .font(.system(size: 8.5, weight: .medium, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(.secondary)
                            .frame(width: timeAxisWidth, height: hourHeight, alignment: .topTrailing)
                            .padding(.trailing, 2)
                    }
                }
                .frame(width: timeAxisWidth)

                // 右侧横向可滑动课程表列
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(spacing: 0) {
                        // 顶部日期抬头（点击任意日期直接进入当天列表修改每天日程）
                        HStack(spacing: 0) {
                            ForEach(days, id: \.self) { day in
                                let isToday = Calendar.current.isDateInToday(day)
                                Button {
                                    onSelectDay(day)
                                } label: {
                                    VStack(spacing: 2) {
                                        HStack(spacing: 2) {
                                            Text(dayHeaderLabel(day))
                                                .font(.caption2.weight(isToday ? .bold : .regular))
                                                .foregroundStyle(isToday ? RainaTheme.primary : .secondary)
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 8, weight: .semibold))
                                                .foregroundStyle(.tertiary)
                                        }
                                        Text(shortMD(day))
                                            .font(.subheadline.weight(isToday ? .bold : .medium))
                                            .foregroundStyle(isToday ? .white : .primary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2)
                                            .background(isToday ? RainaTheme.primary : Color.clear, in: Capsule())
                                    }
                                    .frame(width: dayColumnWidth, height: 46)
                                    .background(Color(.secondarySystemBackground).opacity(0.6))
                                    .overlay(
                                        Rectangle()
                                            .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // 多日网格主体
                        HStack(spacing: 0) {
                            ForEach(days, id: \.self) { day in
                                let dayItems = schedulesProvider(day)
                                ZStack(alignment: .topLeading) {
                                    // 小时横线背景
                                    VStack(spacing: 0) {
                                        ForEach(startHour..<endHour, id: \.self) { _ in
                                            Rectangle()
                                                .fill(Calendar.current.isDateInToday(day) ? RainaTheme.primary.opacity(0.03) : Color.clear)
                                                .frame(width: dayColumnWidth, height: hourHeight)
                                                .overlay(
                                                    VStack {
                                                        Divider().opacity(0.45)
                                                        Spacer()
                                                    }
                                                )
                                        }
                                    }

                                    // 当天当前时间指示红线
                                    if Calendar.current.isDateInToday(day) {
                                        let nowY = yPosition(for: Date())
                                        HStack(spacing: 0) {
                                            Circle()
                                                .fill(RainaTheme.warmAccent)
                                                .frame(width: 6, height: 6)
                                            Rectangle()
                                                .fill(RainaTheme.warmAccent)
                                                .frame(height: 1.5)
                                        }
                                        .frame(width: dayColumnWidth)
                                        .offset(y: nowY - 3)
                                    }

                                    // 渲染当天所有日程色块（支持显示进行中/超时/已完成，点击直接编辑）
                                    ForEach(dayItems) { item in
                                        let topY = yPosition(for: item.startDate)
                                        let blockHeight = max(38, CGFloat(item.plannedDurationMinutes) / 60.0 * hourHeight)
                                        let isInProgress = !item.isCompleted && item.actualStartTime != nil
                                        let overMins = item.overtimeMinutes()
                                        let color = isInProgress ? RainaTheme.warmAccent : categoryColor(item.category)

                                        Button {
                                            onSelectItem(item)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 3) {
                                                    if item.isCompleted {
                                                        Text("✅").font(.system(size: 10))
                                                    } else if isInProgress {
                                                        Text(overMins != nil ? "⚠️" : "▶️").font(.system(size: 10))
                                                    }
                                                    Text(item.title)
                                                        .font(.caption.weight(.semibold))
                                                        .lineLimit(blockHeight > 54 ? 2 : 1)
                                                        .strikethrough(item.isCompleted)
                                                }
                                                if isInProgress {
                                                    Text(overMins != nil ? "进行中·超时\(overMins!)m" : "进行中 · \(hmString(item.startDate))")
                                                        .font(.system(size: 10, weight: .semibold))
                                                        .foregroundStyle(overMins != nil ? .red : RainaTheme.warmAccent)
                                                } else {
                                                    Text("\(hmString(item.startDate))-\(hmString(item.endDate))")
                                                        .font(.system(size: 10))
                                                        .opacity(0.82)
                                                }
                                            }
                                            .foregroundStyle(color)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 4)
                                            .frame(width: dayColumnWidth - 8, height: blockHeight - 2, alignment: .topLeading)
                                            .background(color.opacity(item.isCompleted ? 0.08 : (isInProgress ? 0.22 : 0.16)), in: RoundedRectangle(cornerRadius: 8))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(isInProgress ? color.opacity(0.7) : Color.clear, lineWidth: 1.2)
                                            )
                                            .overlay(
                                                HStack {
                                                    RoundedRectangle(cornerRadius: 2)
                                                        .fill(color)
                                                        .frame(width: 3)
                                                    Spacer()
                                                }
                                                .padding(.vertical, 3)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .offset(x: 4, y: topY)
                                    }
                                }
                                .frame(width: dayColumnWidth, height: totalGridHeight)
                                .overlay(
                                    HStack {
                                        Spacer()
                                        Rectangle()
                                            .fill(Color.primary.opacity(0.06))
                                            .frame(width: 0.5)
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 96)
        }
    }

    private func yPosition(for date: Date) -> CGFloat {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minsFromStart = ((comps.hour ?? 9) - startHour) * 60 + (comps.minute ?? 0)
        let clamped = max(0, min((endHour - startHour) * 60 - 20, minsFromStart))
        return CGFloat(clamped) / 60.0 * hourHeight
    }

    private func categoryColor(_ category: ScheduleCategory) -> Color {
        let rgb = category.rgbTuple
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    private func dayHeaderLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInTomorrow(date) { return "明天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "E"
        return fmt.string(from: date)
    }

    private func shortMD(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MM/dd"
        return fmt.string(from: date)
    }

    private func hmString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}
