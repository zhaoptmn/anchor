import DayCore
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    HeroCard()
                    todayPlan
                    history
                }
                .padding(.horizontal, 40)
                .padding(.top, 30)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)

            Rectangle().fill(Theme.subtle).frame(width: 1)

            rightRail
        }
        .onAppear { model.loadSavedReviews() }
        .sheet(isPresented: $model.showingTaskEditor) {
            TaskEditorSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showingPomodoro) {
            PomodoroSheet()
                .environmentObject(model)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("今天")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.5)
            Spacer()
            Text(model.calendar.headerTitle(for: model.today))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            Button {
                model.showingPomodoro = true
            } label: {
                Label("番茄钟", systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(SecondaryButtonStyle())
            .help("开始番茄钟")
            Button {
                model.beginAddTask(on: model.today)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("添加任务")
        }
    }

    private var todayPlan: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("今日计划")
                    .font(.system(size: 21, weight: .semibold))
                Spacer()
                Button("查看全部") { model.section = .today }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }

            let active = model.todayTasks.filter { !$0.isCompleted }
            VStack(spacing: 0) {
                ForEach(active) { task in
                    TaskRow(task: task, calendar: model.calendar, showDate: false,
                            onToggle: { model.toggleTask(task) },
                            onSelect: { model.openTask(task) })
                    RowDivider()
                }
                Button {
                    model.beginAddTask(on: model.today)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .medium))
                        Text("添加任务")
                            .font(.system(size: 13))
                        Spacer()
                    }
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.subtle, lineWidth: 1))

            if active.isEmpty, !model.todayTasks.isEmpty {
                Text("今天的任务都完成了。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.leading, 2)
            }
        }
    }

    @ViewBuilder
    private var history: some View {
        let completed = model.todayTasks.filter(\.isCompleted)
        if !completed.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                DisclosureHeader(title: "已完成", count: completed.count,
                                 expanded: $model.showCompleted)
                if model.showCompleted {
                    ForEach(completed) { task in
                        TaskRow(task: task, calendar: model.calendar,
                                onToggle: { model.toggleTask(task) },
                                onSelect: { model.openTask(task) })
                    }
                }
            }
        }
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                memoPanel
                lifeSummary
            }
            .padding(.horizontal, 26)
            .padding(.top, 32)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .frame(width: 300)
        .background(Theme.railBackground)
    }

    private var memoPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("快速备忘")
                .font(.system(size: 17, weight: .semibold))

            PlainTextEditor(text: $model.focusMemoDraft,
                            placeholder: "先记下来… 回车保存",
                            minHeight: 64, maxHeight: 120,
                            onSubmit: { submitMemo() },
                            isFocused: $model.focusMemoFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(height: 76)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.inputBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(model.focusMemoFocused ? Theme.accent.opacity(0.45) : Theme.subtle, lineWidth: 1)
                )

            if model.memos.isEmpty {
                Text("还没有备忘，随手记一句。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                VStack(spacing: 0) {
                    ForEach(model.memos.prefix(4)) { memo in
                        memoRow(memo)
                        if memo.id != model.memos.prefix(4).last?.id {
                            RowDivider()
                        }
                    }
                }
            }
        }
    }

    private func memoRow(_ memo: Memo) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                if memo.convertedTaskID != nil {
                    model.openTaskForMemo(memo)
                }
            } label: {
                Text(memo.body)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                if memo.convertedTaskID == nil {
                    Button("转为任务") { model.convertMemo(memo) }
                } else {
                    Button("打开任务") { model.openTaskForMemo(memo) }
                }
                Divider()
                Button("删除备忘", role: .destructive) { model.deleteMemo(memo) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(width: 22, height: 18)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.vertical, 9)
    }

    private var lifeSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("生活摘要")
                .font(.system(size: 17, weight: .semibold))

            summaryRow(icon: "dumbbell.fill", tint: Theme.green, title: "健身",
                       detail: workoutDetail) {
                model.goToDate(model.today, section: .workout)
            }
            RowDivider()
            summaryRow(icon: "fork.knife", tint: Theme.orange, title: "饮食",
                       detail: dietDetail) {
                model.goToDate(model.today, section: .diet)
            }
            RowDivider()
            summaryRow(icon: "gamecontroller.fill", tint: Theme.blue, title: "娱乐",
                       detail: entertainmentDetail) {
                model.goToDate(model.today, section: .entertainment)
            }
            RowDivider()
            summaryRow(icon: "text.book.closed.fill", tint: Theme.purple,
                       title: "复盘", detail: model.homeReviewDetail) {
                model.openDailyReview(date: model.today)
            }
        }
    }

    private var workoutDetail: String {
        guard let brief = model.todayWorkoutBrief else { return "今天没有训练安排" }
        let time = model.calendar.timeText(minute: brief.startMinute).map { "\($0) " } ?? ""
        return time + brief.statusText
    }

    private var dietDetail: String {
        guard let summary = model.daySummary else { return "暂无饮食记录" }
        var parts: [String] = []
        if !summary.actualMealTypes.isEmpty {
            parts.append("已记" + summary.actualMealTypes.map(\.text).joined(separator: "、"))
        } else {
            parts.append("暂无饮食记录")
        }
        if let water = summary.waterML {
            parts.append("饮水 \(water) mL")
        }
        return parts.joined(separator: " · ")
    }

    private var entertainmentDetail: String {
        guard let day = model.todayEntertainmentDay else { return "暂无记录" }
        switch day.state {
        case .unset:
            return "今天的额度还未设置"
        case .remaining(let remaining):
            return "剩余 \(DurationText.minutes(remaining))"
        case .exactlyUsedUp:
            return "今天的额度已用完"
        case .over(let over):
            return "已超出 \(DurationText.minutes(over))"
        }
    }

    private func summaryRow(icon: String, tint: Color, title: String,
                            detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(tint)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func submitMemo() {
        if model.saveMemo(model.focusMemoDraft) {
            model.focusMemoDraft = ""
            model.focusMemoFocused = true
        }
    }
}

struct HeroCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let card = model.homeCard
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text(kicker(card))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .tracking(0.4)
                    if let detail = timeDetail(card) {
                        Text(detail)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.accent.opacity(0.8))
                    }
                }
                Text(title(card))
                    .font(.system(size: 25, weight: .bold))
                    .lineLimit(2)
                    .foregroundStyle(.primary)
                if !card.nextStep.isEmpty {
                    Text(card.nextStep)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                actionButton(card)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
            if let timer = model.activeTimer {
                VStack(alignment: .trailing, spacing: 6) {
                    Text(DurationText.clock(timer.elapsedSeconds(at: model.now)))
                        .font(.system(size: 30, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                    Text(timer.phase == .paused ? "已暂停" : "专注中")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Theme.heroTop, Theme.heroBottom],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.accent.opacity(0.12), lineWidth: 1)
        )
    }

    private func kicker(_ card: HomeCard) -> String {
        switch card.kind {
        case .activeTimer: return model.activeTimer?.phase == .paused ? "已暂停" : "正在专注"
        case .deferred: return "稍后继续"
        case .scheduled: return "接下来"
        case .unscheduledOnly: return "未排时间"
        case .noTasks: return "今天"
        case .allComplete: return "今天"
        }
    }

    private func title(_ card: HomeCard) -> String {
        switch card.kind {
        case .noTasks: return "添加今天的第一件事"
        case .allComplete: return "今日计划已完成"
        default: return card.task?.title ?? "今天"
        }
    }

    private func timeDetail(_ card: HomeCard) -> String? {
        if let task = card.task,
           let text = model.calendar.timeRangeText(start: task.startMinute, end: task.endMinute) {
            return text
        }
        if card.kind == .allComplete { return "留一点空白给自己" }
        return nil
    }

    @ViewBuilder
    private func actionButton(_ card: HomeCard) -> some View {
        if let timer = model.activeTimer {
            Button {
                model.reopenFocus()
            } label: {
                Label(timer.phase == .paused ? "回到专注" : "打开专注", systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(PrimaryButtonStyle())
        } else if card.kind == .noTasks {
            Button {
                model.beginAddTask(on: model.today)
            } label: {
                Label("添加任务", systemImage: "plus")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(PrimaryButtonStyle())
        } else if let task = card.task {
            FocusMenuButton(task: task,
                            title: card.kind == .deferred ? "继续专注" : "专注 \(model.preferences.defaultFocusMinutes) 分钟")
        }
    }
}

struct FocusMenuButton: View {
    @EnvironmentObject private var model: AppModel
    let task: TaskItem
    var title: String?

    private var preferredMode: FocusMode { model.preferences.lastFocusMode }

    private var label: String {
        if let title { return title }
        switch preferredMode {
        case .stopwatch: return "开始专注"
        case .countdown: return "专注 \(model.preferences.countdownMinutes) 分钟"
        case .pomodoro: return "番茄 \(model.preferences.pomodoroMinutes) 分钟"
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            Button {
                model.startFocus(task: task, mode: preferredMode)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 10))
                    Text(label).font(.system(size: 12, weight: .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("正计时") { model.startFocus(task: task, mode: .stopwatch) }
                Button("倒计时 \(model.preferences.countdownMinutes) 分钟") {
                    model.startFocus(task: task, mode: .countdown)
                }
                Button("番茄 \(model.preferences.pomodoroMinutes) 分钟") {
                    model.startFocus(task: task, mode: .pomodoro)
                }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .foregroundStyle(.white)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .background(Theme.accent, in: Capsule())
        .fixedSize()
    }
}
