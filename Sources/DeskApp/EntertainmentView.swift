import DayCore
import SwiftUI

struct EntertainmentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.windowWidth) private var windowWidth
    @State private var showingNarrowRail = false
    @State private var showingBudget = false
    @State private var showingAdd = false
    @State private var showingHistory = false
    @State private var editingEntry: EntertainmentManualEntry?
    @State private var pendingDelete: EntertainmentManualEntry?
    @State private var history: [EntertainmentManualEntry] = []

    private var clock: EntertainmentClock {
        model.entertainmentClock(at: model.now)
    }

    /// Below the handoff's standard window the budget rail folds away so the
    /// hourglass keeps its central stage. The header keeps a reopen button.
    private var autoHidesRail: Bool {
        windowWidth < 1000
    }

    private var entertainmentTimer: ActiveTimer? {
        guard let timer = model.activeTimer, timer.kind == .entertainment,
              model.entertainmentDate == model.today else { return nil }
        return timer
    }

    var body: some View {
        HStack(spacing: 0) {
            centerColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !model.entertainmentZenMode && !autoHidesRail {
                Rectangle().fill(Theme.subtle).frame(width: 1)
                rightRail
                    .frame(width: 282)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(Theme.railBackground)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Theme.background)
        .sheet(isPresented: $showingBudget) {
            EntertainmentBudgetSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $showingAdd) {
            EntertainmentManualEditor(date: model.entertainmentDate)
                .environmentObject(model)
        }
        .sheet(item: $editingEntry) { entry in
            EntertainmentManualEditor(date: entry.date, entry: entry)
                .environmentObject(model)
        }
        .sheet(isPresented: $showingHistory) {
            EntertainmentHistorySheet(entries: history)
        }
        .sheet(isPresented: $showingNarrowRail) {
            ZStack(alignment: .topTrailing) {
                rightRail
                Button {
                    showingNarrowRail = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.background.opacity(0.85)))
                }
                .buttonStyle(.plain)
                .padding(10)
            }
            .frame(width: 330, height: 580, alignment: .top)
            .background(Theme.railBackground)
        }
        .confirmationDialog("删除这条补记？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { entry in
            Button("删除", role: .destructive) {
                model.deleteEntertainmentManual(entry)
                pendingDelete = nil
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: { entry in
            Text("\(entry.minutes) 分钟的补记将从今天移除。")
        }
        .onExitCommand {
            if model.entertainmentZenMode { model.entertainmentZenMode = false }
        }
    }

    // MARK: - Center

    private var centerColumn: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 36)
                    .padding(.top, 26)

                VStack(spacing: 0) {
                    FlowHourglass(reading: flowReading,
                                  visible: scenePhase == .active,
                                  configureBudget: { showingBudget = true })
                        .frame(maxWidth: 610)
                        .frame(height: 410)
                        .padding(.top, 8)

                    HStack(spacing: 5) {
                        Text(flowReading.detailLabel)
                            .foregroundStyle(Theme.inkMuted)
                        Text(flowReading.detailText)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .font(.system(size: 12))
                    .padding(.top, -2)

                    if let notice = model.entertainmentBudgetNotice {
                        Text(notice)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.overInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Theme.overInk.opacity(0.08), in: Capsule())
                            .padding(.top, 8)
                            .transition(.opacity)
                    }

                    controls
                        .padding(.top, 16)

                    if model.entertainmentDate != model.today {
                        Text("历史日期可以补记；计时只能从今天开始。")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.tertiaryText)
                            .padding(.top, 9)
                    } else if entertainmentTimer == nil,
                              model.entertainmentDay.budgetMinutes == nil {
                        Text("未设置预算也能开始，会按正计时记录。")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.tertiaryText)
                            .padding(.top, 9)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
        }
        .scrollIndicators(.hidden)
        .background(
            LinearGradient(colors: [Theme.background, Theme.heroTop.opacity(0.18), Theme.background],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("游戏娱乐")
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.5)
                HStack(spacing: 7) {
                    Text(model.calendar.headerTitle(for: model.entertainmentDate))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryText)
                    Circle()
                        .fill(statusColor)
                        .frame(width: 5, height: 5)
                    Text(clock.statusText)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            Spacer()
            if autoHidesRail && !model.entertainmentZenMode {
                Button {
                    showingNarrowRail = true
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("显示预算与记录")
            }
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    model.entertainmentZenMode.toggle()
                }
            } label: {
                Image(systemName: model.entertainmentZenMode
                      ? "arrow.down.right.and.arrow.up.left"
                      : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.entertainmentZenMode ? "退出简洁模式（Esc）" : "隐藏两侧栏目")
        }
    }

    private var flowReading: FlowHourglassReading {
        let timer = entertainmentTimer
        let phase: FlowHourglassReading.Phase
        if model.showEntertainmentEndConfirm {
            phase = .confirming
        } else if let timer {
            switch timer.phase {
            case .running: phase = .running
            case .paused: phase = .paused
            case .confirming: phase = .confirming
            }
        } else {
            phase = .idle
        }
        return FlowHourglassReading(
            budgetSeconds: clock.budgetSeconds,
            usedTodaySeconds: clock.usedSeconds,
            sessionSeconds: timer?.elapsedSeconds(at: model.now) ?? 0,
            phase: phase
        )
    }

    private var statusColor: Color {
        guard let timer = entertainmentTimer else { return Theme.tertiaryText }
        return timer.phase == .running ? Theme.entertainmentBlue : Theme.tertiaryText
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 13) {
            if let timer = entertainmentTimer {
                Button {
                    model.pauseTimer()
                } label: {
                    Label(timer.phase == .paused ? "继续" : "暂停",
                          systemImage: timer.phase == .paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 130, height: 45)
                }
                .buttonStyle(EntertainmentPrimaryButtonStyle())

                Button {
                    model.requestEndEntertainment()
                } label: {
                    Label("结束", systemImage: "stop.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 110, height: 45)
                }
                .buttonStyle(EntertainmentSecondaryButtonStyle())
            } else {
                Button {
                    model.startEntertainmentTimer()
                } label: {
                    Label("开始计时", systemImage: "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 130, height: 45)
                }
                .buttonStyle(EntertainmentPrimaryButtonStyle())
                .disabled(model.entertainmentDate != model.today)

                Button {
                    showingAdd = true
                } label: {
                    Label("补记", systemImage: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 110, height: 45)
                }
                .buttonStyle(EntertainmentSecondaryButtonStyle())
            }
        }
    }

    // MARK: - Right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("时间预算")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button {
                    showingBudget = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("编辑时间预算")
            }
            .padding(.bottom, 10)

            budgetLine("工作日", value: model.entertainmentBudgets.weekdayMinutes)
            budgetLine("休息日", value: model.entertainmentBudgets.weekendMinutes)

            divider

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("到时提醒").font(.system(size: 13, weight: .medium))
                    Text("只提醒，不会关闭游戏").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.preferences.entertainmentReminderEnabled },
                    set: { model.setEntertainmentReminder(enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Color(hex: "#34C759"))
                .controlSize(.small)
            }
            .padding(.vertical, 2)

            divider

            HStack {
                Text("今日记录").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button {
                    showingAdd = true
                } label: {
                    Label("补记", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.entertainmentBlue)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 5)

            records
                .frame(maxWidth: .infinity, minHeight: 300, alignment: .top)

            HStack(alignment: .firstTextBaseline) {
                Text("今日已用")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                Text(clock.usedText)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
            }

            if model.entertainmentDay.budgetMinutes != nil {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.inputBackground)
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.entertainmentBlue.opacity(0.82),
                                                          Theme.sandTop],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, proxy.size.width * clock.progressFraction))
                    }
                }
                .frame(height: 6)
                .padding(.top, 7)
            }

            HStack(alignment: .firstTextBaseline) {
                Button {
                    history = model.entertainmentHistory()
                    showingHistory = true
                } label: {
                    HStack(spacing: 3) {
                        Text("查看历史")
                        Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.entertainmentBlue)
                }
                .buttonStyle(.plain)
                Spacer()
                Text(clock.progressText)
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(clock.isOver ? Theme.overInk : Theme.tertiaryText)
            }
            .padding(.top, 9)
        }
        .padding(.horizontal, 18)
        .padding(.top, 28)
        .padding(.bottom, 24)
        .background(Theme.railBackground)
    }

    private var divider: some View {
        Rectangle().fill(Theme.subtle).frame(height: 1).padding(.vertical, 17)
    }

    private func budgetLine(_ title: String, value: Int?) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Text(value.map { "\($0) 分钟" } ?? "未设置")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(value == nil ? Theme.tertiaryText : Theme.secondaryText)
        }
        .frame(height: 29)
    }

    @ViewBuilder
    private var records: some View {
        if entertainmentTimer == nil && model.entertainmentSessions.isEmpty && model.manualEntertainment.isEmpty {
            Text(model.entertainmentDate == model.today ? "今天还没有记录" : "这一天还没有记录")
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiaryText)
                .padding(.top, 7)
        } else {
            VStack(spacing: 0) {
                if let timer = entertainmentTimer {
                    HStack(spacing: 7) {
                        Image(systemName: timer.phase == .running ? "waveform" : "pause.fill")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.entertainmentBlue)
                            .frame(width: 14)
                        Text(timer.phase == .running ? "进行中" : "已暂停")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.entertainmentBlue)
                        Spacer()
                        Text(EntertainmentClock.clockText(timer.elapsedSeconds(at: model.now)))
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    }
                    .padding(.vertical, 9)
                    RowDivider()
                }

                ForEach(model.entertainmentSessions) { session in
                    HStack(spacing: 7) {
                        Image(systemName: "clock")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.tertiaryText)
                            .frame(width: 14)
                        Text(sessionRange(session))
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                        Spacer()
                        Text(EntertainmentClock.clockText(session.seconds(on: model.entertainmentDate)))
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                    }
                    .padding(.vertical, 8)
                    RowDivider()
                }

                ForEach(model.manualEntertainment) { entry in
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.orange)
                            .frame(width: 14)
                        Button {
                            editingEntry = entry
                        } label: {
                            HStack(spacing: 6) {
                                Text(entry.note.isEmpty ? "补记" : entry.note)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Text(EntertainmentClock.clockText(entry.minutes * 60))
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                        Button {
                            pendingDelete = entry
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 7)
                    RowDivider()
                }
            }
        }
    }

    private func sessionRange(_ session: FocusSession) -> String {
        let cal = model.calendar.calendar
        func text(_ date: Date) -> String {
            let c = cal.dateComponents([.hour, .minute], from: date)
            return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
        return "\(text(session.startedAt)) – \(text(session.endedAt))"
    }
}

private struct EntertainmentPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.entertainmentBlue.opacity(configuration.isPressed ? 0.82 : 1))
            )
    }
}

private struct EntertainmentSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.ink)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.inputBackground.opacity(configuration.isPressed ? 0.7 : 1))
            )
    }
}

struct EntertainmentEndDialog: View {
    @EnvironmentObject private var model: AppModel

    private var seconds: Int {
        model.activeTimer?.elapsedSeconds(at: model.now) ?? 0
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.16)
                .ignoresSafeArea()
                .onTapGesture {}
            VStack(alignment: .leading, spacing: 15) {
                Text("结束本次计时？")
                    .font(.system(size: 19, weight: .semibold))
                Text("本次已玩 \(spokenDuration)，结束后计入今日记录。")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)

                HStack(spacing: 10) {
                    Spacer()
                    Button {
                        model.cancelEndEntertainment()
                    } label: {
                        Text("取消").frame(width: 74, height: 34)
                    }
                    .buttonStyle(EntertainmentSecondaryButtonStyle())
                    Button {
                        model.confirmEndEntertainment()
                    } label: {
                        Text("结束并记录").frame(width: 104, height: 34)
                    }
                    .buttonStyle(EntertainmentPrimaryButtonStyle())
                }
            }
            .padding(24)
            .frame(width: 470)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(0.12), radius: 28, y: 9)
            )
        }
        .onExitCommand { model.cancelEndEntertainment() }
    }

    private var spokenDuration: String {
        let minutes = seconds / 60
        let rest = seconds % 60
        return "\(minutes) 分 \(rest) 秒"
    }
}

private struct EntertainmentBudgetSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var weekdayText = ""
    @State private var weekendText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("时间预算").font(.system(size: 18, weight: .semibold))
            Text("工作日与休息日分别设置。空值表示不设限，0 是有效预算。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
            budgetField("工作日", text: $weekdayText)
            budgetField("休息日", text: $weekendText)
            Text("预算用于显示剩余和沙量，不会在到点时停止计时。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiaryText)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.buttonStyle(SecondaryButtonStyle())
                Button("保存") {
                    model.saveBudgets(weekday: parse(weekdayText), weekend: parse(weekendText))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!valid(weekdayText) || !valid(weekendText))
            }
        }
        .padding(22)
        .frame(width: 360)
        .onAppear {
            weekdayText = model.entertainmentBudgets.weekdayMinutes.map(String.init) ?? ""
            weekendText = model.entertainmentBudgets.weekendMinutes.map(String.init) ?? ""
        }
    }

    private func budgetField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            TextField("未设置", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13).monospacedDigit())
                .frame(width: 80)
            Text("分钟").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
        }
    }

    private func parse(_ text: String) -> Int? {
        let value = text.trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : Int(value)
    }

    private func valid(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespaces)
        return value.isEmpty || (Int(value).map { $0 >= 0 } ?? false)
    }
}

private struct EntertainmentManualEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var date: LocalDate
    @State private var minutes: String
    @State private var note: String
    private let entry: EntertainmentManualEntry?

    init(date: LocalDate, entry: EntertainmentManualEntry? = nil) {
        _date = State(initialValue: date)
        _minutes = State(initialValue: entry.map { String($0.minutes) } ?? "")
        _note = State(initialValue: entry?.note ?? "")
        self.entry = entry
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(entry == nil ? "补记娱乐时间" : "修改补记")
                .font(.system(size: 18, weight: .semibold))
            if entry == nil {
                DateStepper(date: date, calendar: model.calendar, today: model.today,
                            onPrevious: { date = date.adding(days: -1, calendar: model.calendar) },
                            onNext: { date = date.adding(days: 1, calendar: model.calendar) },
                            onToday: { date = model.today })
            } else {
                Text(date.chineseFull).font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
            }
            HStack(spacing: 9) {
                TextField("分钟", text: $minutes)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13).monospacedDigit())
                    .frame(width: 84)
                Text("分钟").font(.system(size: 11)).foregroundStyle(Theme.secondaryText)
            }
            TextField("做了什么（可选）", text: $note)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.buttonStyle(SecondaryButtonStyle())
                Button("保存") {
                    guard let value = Int(minutes), value > 0 else { return }
                    if let entry {
                        model.updateEntertainmentManual(entry, minutes: value, note: note)
                    } else {
                        model.addEntertainmentManual(on: date, minutes: value, note: note)
                    }
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled((Int(minutes) ?? 0) <= 0)
            }
        }
        .padding(22)
        .frame(width: 370)
    }
}

private struct EntertainmentHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    let entries: [EntertainmentManualEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("娱乐补记历史").font(.system(size: 18, weight: .semibold))
                Spacer()
                Button("关闭") { dismiss() }.buttonStyle(.plain)
                    .font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
            }
            if entries.isEmpty {
                Text("最近两周还没有补记。")
                    .font(.system(size: 12)).foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(entries) { entry in
                            HStack(spacing: 10) {
                                Text(entry.date.chineseShort)
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(width: 80, alignment: .leading)
                                Text(DurationText.minutes(entry.minutes))
                                    .font(.system(size: 12).monospacedDigit())
                                if !entry.note.isEmpty {
                                    Text(entry.note).font(.system(size: 12))
                                        .foregroundStyle(Theme.secondaryText)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 9)
                            RowDivider()
                        }
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 430, height: 480)
    }
}
