import DayCore
import SwiftUI

struct TaskEditorSheet: View {
    @EnvironmentObject private var model: AppModel
    @State private var showNewCategory = false
    @State private var newCategoryName = ""
    @State private var repeatKind: RepeatKind = .none
    @State private var weeklyDays: Set<Int> = []
    @State private var hasEndDate = false
    @State private var endDate = LocalDate(validating: "2000-01-01")
    @State private var showingEndDateCalendar = false
    @State private var newSubtask = ""

    private enum RepeatKind: String, CaseIterable {
        case none = "不重复"
        case daily = "每天"
        case weekly = "每周"
    }

    private var draft: Binding<TaskDraft> { $model.editorDraft }
    private var endDateBinding: Binding<LocalDate> {
        Binding(get: { endDate }, set: { newValue in
            endDate = newValue
            syncRecurrence()
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.editorTaskID == nil ? "添加任务" : "编辑任务")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Button("取消") { model.showingTaskEditor = false }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            RowDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    titleField
                    whenSection
                    repeatSection
                    priorityAndCategory
                    subtaskSection
                    notesSection
                }
                .padding(22)
            }
            .scrollIndicators(.hidden)

            RowDivider()
            HStack {
                Spacer()
                Button("保存") { _ = model.saveTaskEditor() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(width: 540, height: 660)
        .onAppear(perform: loadDraft)
        .onChange(of: draft.wrappedValue.date) { _, newDate in
            if hasEndDate, endDate < newDate {
                endDate = newDate
                syncRecurrence()
            }
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("标题").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
            TextField("要做什么？", text: draft.title)
                .textFieldStyle(.plain)
                .font(.system(size: 18, weight: .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.subtle, lineWidth: 1))
                .onSubmit { _ = model.saveTaskEditor() }
        }
    }

    private var whenSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("时间").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 10) {
                DateStepper(date: draft.date.wrappedValue, calendar: model.calendar,
                            onPrevious: { draft.date.wrappedValue = draft.date.wrappedValue.adding(days: -1, calendar: model.calendar) },
                            onNext: { draft.date.wrappedValue = draft.date.wrappedValue.adding(days: 1, calendar: model.calendar) })
                    .frame(maxWidth: 210)
                Spacer()
                TimeField(minute: draft.startMinute) { value in
                    guard let value else { return }
                    draft.endMinute.wrappedValue = TaskTimeEditing.normalizedEnd(
                        after: value, currentEnd: draft.endMinute.wrappedValue)
                }
                Text("–").foregroundStyle(Theme.tertiaryText)
                TimeField(minute: draft.endMinute)
            }
            Text("时段可以留空，稍后再安排。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
    }

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("重复").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
            Picker("", selection: $repeatKind) {
                ForEach(RepeatKind.allCases, id: \.self) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: repeatKind) { _, _ in syncRecurrence() }

            if repeatKind == .weekly {
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in
                        Button(model.calendar.weekdayShortNames[index]) {
                            if weeklyDays.contains(index) { weeklyDays.remove(index) } else { weeklyDays.insert(index) }
                            syncRecurrence()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: weeklyDays.contains(index) ? .semibold : .regular))
                        .foregroundStyle(weeklyDays.contains(index) ? .white : Theme.secondaryText)
                        .frame(width: 32, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(weeklyDays.contains(index) ? Theme.accent : Theme.inputBackground)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.subtle, lineWidth: 1))
                    }
                }
            }

            if repeatKind != .none {
                HStack(spacing: 8) {
                    Toggle("结束日期", isOn: $hasEndDate)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12))
                    if hasEndDate {
                        DateStepper(date: endDate, calendar: model.calendar,
                                    onPrevious: {
                                        let previous = endDate.adding(days: -1, calendar: model.calendar)
                                        if previous >= draft.wrappedValue.date { endDate = previous }
                                        syncRecurrence()
                                    },
                                    onNext: { endDate = endDate.adding(days: 1, calendar: model.calendar); syncRecurrence() },
                                    onCenterTap: { showingEndDateCalendar = true },
                                    showsYear: true)
                            .frame(width: 226)
                            .popover(isPresented: $showingEndDateCalendar, arrowEdge: .bottom) {
                                QuickDatePicker(selection: endDateBinding,
                                                calendar: model.calendar,
                                                today: model.today,
                                                minimumDate: draft.wrappedValue.date)
                            }
                    }
                }
                .onChange(of: hasEndDate) { _, isOn in
                    if isOn, endDate < draft.wrappedValue.date {
                        endDate = draft.wrappedValue.date
                    }
                    syncRecurrence()
                }
            }

            if model.editorTaskID != nil, model.editorDraft.recurrence != nil {
                Picker("修改范围", selection: $model.editorScope) {
                    Text("仅这一次").tag(RecurrenceEditScope.onlyThis)
                    Text("这次及以后").tag(RecurrenceEditScope.thisAndFollowing)
                }
                .pickerStyle(.radioGroup)
                .font(.system(size: 12))
            }
        }
    }

    private var priorityAndCategory: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("优先级与分类").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 10) {
                Picker("优先级", selection: draft.priority) {
                    ForEach(Priority.allCases, id: \.self) { priority in
                        Text(priority.text).tag(priority)
                    }
                }
                .labelsHidden()
                .frame(width: 130)
                Picker("分类", selection: draft.categoryID) {
                    Text("无分类").tag(String?.none)
                    ForEach(model.categories) { category in
                        Text(category.name).tag(Optional(category.id))
                    }
                }
                .labelsHidden()
                .frame(width: 180)
                if let categoryID = draft.wrappedValue.categoryID,
                   let category = model.categories.first(where: { $0.id == categoryID }) {
                    Button {
                        model.deleteCategory(id: categoryID)
                        draft.wrappedValue.categoryID = nil
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
                    .help("删除分类「\(category.name)」")
                }
                Button {
                    showNewCategory.toggle()
                } label: {
                    Label("新建分类", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
            if showNewCategory {
                HStack(spacing: 7) {
                    TextField("分类名称，例如 学习", text: $newCategoryName)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                        .onSubmit(addCategoryInline)
                    Button("添加", action: addCategoryInline)
                        .buttonStyle(PrimaryButtonStyle())
                }
            } else if model.categories.isEmpty {
                Text("还没有分类，点“新建分类”创建一个。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private func addCategoryInline() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let existing = model.categories.first(where: { $0.name == trimmed }) {
            draft.wrappedValue.categoryID = existing.id
        } else if let created = model.addCategory(name: trimmed, colorHex: "#5B8DEF") {
            draft.wrappedValue.categoryID = created.id
        }
        newCategoryName = ""
        showNewCategory = false
    }

    private var subtaskSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("子任务").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
                Spacer()
                Text("\(model.editorDraft.subtaskTitles.count) 项")
                    .font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
            }
            VStack(spacing: 0) {
                ForEach(Array(model.editorDraft.subtaskTitles.enumerated()), id: \.offset) { index, _ in
                    HStack(spacing: 8) {
                        Image(systemName: "circle").font(.system(size: 12)).foregroundStyle(Theme.tertiaryText)
                        TextField("子任务", text: Binding(
                            get: {
                                model.editorDraft.subtaskTitles.indices.contains(index)
                                    ? model.editorDraft.subtaskTitles[index] : ""
                            },
                            set: { newValue in
                                guard model.editorDraft.subtaskTitles.indices.contains(index) else { return }
                                model.editorDraft.subtaskTitles[index] = newValue
                            }))
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                        Spacer()
                        Button {
                            model.editorDraft.removeSubtask(at: index)
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 6)
                    RowDivider()
                }
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    TextField("添加子任务", text: $newSubtask)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .onSubmit(commitSubtask)
                    Button("添加", action: commitSubtask)
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("备注").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondaryText)
            PlainTextEditor(text: draft.notes, placeholder: "补充一点细节（可选）",
                            minHeight: 56, maxHeight: 100,
                            isFocused: .constant(false))
                .padding(6)
                .frame(height: 66)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.subtle, lineWidth: 1))
        }
    }

    private func commitSubtask() {
        let trimmed = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.editorDraft.appendSubtask(trimmed)
        newSubtask = ""
    }

    private func loadDraft() {
        let rule = model.editorDraft.recurrence
        if let rule {
            repeatKind = rule.frequency == .daily ? .daily : .weekly
            weeklyDays = rule.weekdays
            hasEndDate = rule.endDate != nil
            if let end = rule.endDate { endDate = end }
        } else {
            repeatKind = .none
            weeklyDays = [model.editorDraft.date.weekdayIndex(calendar: model.calendar)]
            endDate = model.editorDraft.date
        }
    }

    private func syncRecurrence() {
        switch repeatKind {
        case .none:
            model.editorDraft.recurrence = nil
        case .daily:
            model.editorDraft.recurrence = RecurrenceRule(
                frequency: .daily, weekdays: [],
                startDate: model.editorDraft.date,
                endDate: hasEndDate ? endDate : nil)
        case .weekly:
            let days = weeklyDays.isEmpty
                ? [model.editorDraft.date.weekdayIndex(calendar: model.calendar)]
                : weeklyDays
            model.editorDraft.recurrence = RecurrenceRule(
                frequency: .weekly, weekdays: days,
                startDate: model.editorDraft.date,
                endDate: hasEndDate ? endDate : nil)
        }
    }
}
