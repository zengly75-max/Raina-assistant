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
                    Task {
                        await coordinator.updateScheduleAndSync(updated)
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
                            await coordinator.updateScheduleAndSync(updated, showBriefToast: false)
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
                            await coordinator.updateScheduleAndSync(updated, showBriefToast: false)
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
    @State private var durationText: String
    @State private var useCustomLead: Bool
    @State private var customLeadText: String
    let onSave: (ScheduleItem) -> Void

    init(initialItem: ScheduleItem, onSave: @escaping (ScheduleItem) -> Void) {
        _item = State(initialValue: initialItem)
        let initDur = max(1, Int(initialItem.endDate.timeIntervalSince(initialItem.startDate) / 60))
        _durationText = State(initialValue: "\(initDur)")
        _useCustomLead = State(initialValue: initialItem.leadMinutesOverride != nil)
        _customLeadText = State(initialValue: "\(initialItem.leadMinutesOverride ?? 5)")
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
                        if item.kind == .timedTask {
                            item.endDate = item.startDate.addingTimeInterval(TimeInterval(parsedDurationMinutes * 60))
                        }
                        if useCustomLead {
                            let leadVal = max(0, Int(customLeadText.trimmingCharacters(in: .whitespaces)) ?? 0)
                            item.leadMinutesOverride = leadVal
                        } else {
                            item.leadMinutesOverride = nil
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
                            let defLead = defaultLeadMinutesProvider(items[selectedIndex].startDate)
                            Text("当前将按全局默认：提前 \(defLead) 分钟提醒")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Picker("声音 / 仅震动", selection: binding.soundOverride) {
                            Text("跟随全局默认").tag(SoundOption?.none)
                            ForEach(SoundOption.allCases) { sound in
                                Text(sound.displayName).tag(SoundOption?.some(sound))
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
                        dismiss()
                        onConfirm(finalItems)
                    }
                    .fontWeight(.semibold)
                    .disabled(items.isEmpty)
                }
            }
        }
    }
}
