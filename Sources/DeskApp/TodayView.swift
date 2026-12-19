import DayCore
import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 36)
                    .padding(.top, 30)
                    .padding(.bottom, 14)
                scrollBody
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let task = selectedTask {
                Rectangle().fill(Theme.subtle).frame(width: 1)
                TaskDetailPanel(taskID: task.id)
                    .frame(width: 312)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $model.showingTaskEditor) {
            TaskEditorSheet().environmentObject(model)
        }
    }

    private var selectedTask: TaskItem? {
        guard let id = model.selectedTaskID else { return nil }
        return model.task(id: id)
    }

    private var header: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center) {
                Text("今日计划")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.5)
                Spacer()
                SegmentedControl(options: [(AppModel.PlanMode.list, "清单"),
                                           (AppModel.PlanMode.timeline, "时间轴")],
                                 selection: Binding(get: { model.planMode },
                                                    set: { model.setPlanMode($0) }))
                    .frame(width: 148)
            }
            HStack(spacing: 6) {
                Button { model.setPlanDate(model.planDate.adding(days: -1, calendar: model.calendar)) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.secondaryText)

                Text(model.calendar.headerTitle(for: model.planDate))
                    .font(.system(size: 14, weight: .medium))
                    .frame(minWidth: 160)
                    .contentShape(Rectangle())
                    .onTapGesture { model.setPlanDate(model.today) }

                Button { model.setPlanDate(model.planDate.adding(days: 1, calendar: model.calendar)) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.secondaryText)

                Spacer()
                if model.planDate != model.today {
                    Button("回到今天") { model.setPlanDate(model.today) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                Button { model.beginAddTask(on: model.planDate) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var scrollBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if model.planDate == model.today {
                    overdueBanner
                }
                if model.planMode == .list {
                    listBody
                } else {
                    TimelineBody(tasks: model.planTasks)
                }
                if model.planTasks.isEmpty {
                    EmptyState(symbol: "calendar",
                               title: "这一天还没有安排",
                               message: "留白也很好，或者添加一件想做的事。")
                        .padding(.top, 20)
                }
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var overdueBanner: some View {
        let overdue = model.incompleteBeforeToday()
        if !overdue.isEmpty {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("还有 \(overdue.count) 件昨天以前的事没完成")
                        .font(.system(size: 12, weight: .semibold))
                    Text(overdue.prefix(2).map(\.title).joined(separator: "、")
                         + (overdue.count > 2 ? " 等" : ""))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button("查看") { model.setPlanDate(overdue[0].date) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.orange.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.orange.opacity(0.2), lineWidth: 1))
        }
    }

    private var listBody: some View {
        let active = model.planTasks.filter { !$0.isCompleted }
        let scheduled = active.filter(\.hasTime)
        let unscheduled = active.filter { !$0.hasTime }
        let completed = model.planTasks.filter(\.isCompleted)

        return VStack(alignment: .leading, spacing: 20) {
            if !scheduled.isEmpty {
                section(title: "已安排", tasks: scheduled)
            }
            if !unscheduled.isEmpty {
                section(title: "未排时间", tasks: unscheduled)
            }
            if scheduled.isEmpty && unscheduled.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("已安排").font(.system(size: 16, weight: .semibold))
                    Button {
                        model.beginAddTask(on: model.planDate)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "plus").font(.system(size: 12))
                            Text("添加第一件事").font(.system(size: 13))
                        }
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !completed.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    DisclosureHeader(title: "已完成", count: completed.count, expanded: $model.showCompleted)
                    if model.showCompleted {
                        ForEach(completed) { task in taskRow(task) }
                    }
                }
            }
        }
    }

    private func section(title: String, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("\(tasks.count) 项").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
            }
            VStack(spacing: 0) {
                ForEach(tasks) { task in
                    taskRow(task)
                    if task.id != tasks.last?.id { RowDivider() }
                }
            }
        }
    }

    private func taskRow(_ task: TaskItem) -> some View {
        VStack(spacing: 0) {
            TaskRow(task: task, calendar: model.calendar,
                    selected: model.selectedTaskID == task.id,
                    showDate: task.date != model.planDate,
                    onToggle: { model.toggleTask(task) },
                    onSelect: { withAnimation(.easeInOut(duration: 0.15)) { model.selectedTaskID = task.id } })
            .onLongPressGesture(minimumDuration: 0.45) {
                withAnimation(.easeInOut(duration: 0.15)) { model.toggleReordering(task.id) }
            }
            if model.reorderingTaskID == task.id {
                HStack(spacing: 8) {
                    Text("同优先级内调整顺序")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                    Spacer()
                    Button { model.moveTask(task.id, up: true) } label: {
                        Image(systemName: "arrow.up")
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canMoveTask(task.id, up: true))
                    .help("上移")
                    Button { model.moveTask(task.id, up: false) } label: {
                        Image(systemName: "arrow.down")
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canMoveTask(task.id, up: false))
                    .help("下移")
                    Button("完成") { model.reorderingTaskID = nil }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.inputBackground))
                .padding(.bottom, 4)
            }
        }
    }
}

private struct TimelineBody: View {
    @EnvironmentObject private var model: AppModel
    let tasks: [TaskItem]

    private let startHour = 6
    private let endHour = 24
    private let hourHeight: CGFloat = 54

    private var scheduled: [TaskItem] {
        tasks.filter { !$0.isCompleted && $0.startMinute != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            let unscheduled = tasks.filter { !$0.isCompleted && !$0.hasTime }
            if !unscheduled.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                    Text("未排时间 \(unscheduled.count) 项")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.inputBackground))
            }

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(startHour..<endHour, id: \.self) { hour in
                        HStack(alignment: .top, spacing: 10) {
                            Text(String(format: "%02d:00", hour))
                                .font(.system(size: 10, weight: .medium).monospacedDigit())
                                .foregroundStyle(Theme.tertiaryText)
                                .frame(width: 42, alignment: .trailing)
                                .offset(y: -5)
                            Rectangle().fill(Theme.subtle).frame(height: 1)
                        }
                        .frame(height: hourHeight, alignment: .top)
                    }
                }
                ForEach(scheduled) { task in
                    block(task)
                        .padding(.leading, 58)
                        .padding(.trailing, 10)
                        .offset(y: offset(for: task))
                }
            }
            .frame(height: CGFloat(endHour - startHour) * hourHeight, alignment: .top)
        }
    }

    private func offset(for task: TaskItem) -> CGFloat {
        guard let start = task.startMinute else { return 0 }
        return CGFloat(max(0, start - startHour * 60)) / 60 * hourHeight + 2
    }

    private func height(for task: TaskItem) -> CGFloat {
        guard let start = task.startMinute, let end = task.endMinute, end > start else { return 44 }
        return max(30, CGFloat(end - start) / 60 * hourHeight - 4)
    }

    private func block(_ task: TaskItem) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { model.selectedTaskID = task.id }
        } label: {
            HStack(spacing: 8) {
                Rectangle()
                    .fill(model.selectedTaskID == task.id ? Theme.accent : Theme.purple)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    if let range = model.calendar.timeRangeText(start: task.startMinute, end: task.endMinute) {
                        Text(range)
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height(for: task), alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill((model.selectedTaskID == task.id ? Theme.accent : Theme.purple).opacity(0.1))
            )
        }
        .buttonStyle(.plain)
    }
}

struct TaskDetailPanel: View {
    @EnvironmentObject private var model: AppModel
    let taskID: String
    @State private var confirmDelete = false

    private var task: TaskItem? { model.task(id: taskID) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("任务详情").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button { model.selectedTaskID = nil } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 14)

            if let task {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(task.title)
                            .font(.system(size: 20, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                        if !task.notes.isEmpty {
                            Text(task.notes)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        VStack(spacing: 0) {
                            detailRow("日期", model.calendar.headerTitle(for: task.date))
                            RowDivider()
                            detailRow("时间", model.calendar.timeRangeText(start: task.startMinute, end: task.endMinute) ?? "未排时间")
                            RowDivider()
                            detailRow("重复", model.recurrenceText(for: task) ?? "不重复")
                            RowDivider()
                            detailRow("优先级", task.priority.text)
                        }
                        if !task.subtasks.isEmpty {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("子任务").font(.system(size: 14, weight: .semibold))
                                ForEach(task.subtasks.sorted { $0.sortOrder < $1.sortOrder }) { subtask in
                                    Button {
                                        model.setSubtaskDone(subtask, done: !subtask.isDone)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: subtask.isDone ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 14))
                                                .foregroundStyle(subtask.isDone ? Theme.accent : Theme.tertiaryText)
                                            Text(subtask.title)
                                                .font(.system(size: 13))
                                                .foregroundStyle(subtask.isDone ? Theme.secondaryText : .primary)
                                                .strikethrough(subtask.isDone)
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if task.movedFromDate != nil {
                            Label("从 \(task.movedFromDate!.chineseShort) 移到今天", systemImage: "arrow.right")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.orange)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            if !task.isCompleted {
                                FocusMenuButton(task: task)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Button(task.isCompleted ? "恢复为未完成" : "标记完成") {
                                model.setTaskDone(task, done: !task.isCompleted)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            HStack(spacing: 8) {
                                Button("编辑") { model.beginEditTask(task) }
                                    .buttonStyle(SecondaryButtonStyle())
                                if task.date != model.today, !task.isCompleted {
                                    Button("移到今天") { model.moveToToday(task) }
                                        .buttonStyle(SecondaryButtonStyle())
                                }
                                Spacer()
                                Button("删除") { confirmDelete = true }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.red)
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            } else {
                Spacer()
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.railBackground)
        .confirmationDialog("删除这个任务？", isPresented: $confirmDelete) {
            if let task {
                if task.isRecurring {
                    Button("仅删除这一次", role: .destructive) { model.deleteTask(task, scope: .onlyThis) }
                    Button("删除这次及以后", role: .destructive) { model.deleteTask(task, scope: .thisAndFollowing) }
                } else {
                    Button("删除任务", role: .destructive) { model.deleteTask(task, scope: .onlyThis) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("计时与历史记录会保留。")
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .medium))
            Spacer()
        }
        .padding(.vertical, 9)
    }
}
