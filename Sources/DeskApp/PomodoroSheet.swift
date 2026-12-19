import DayCore
import SwiftUI

/// Focus entry with two deliberate choices: a pomodoro with a preset or a
/// custom length, or an open-ended stopwatch. Both can be tied to a task.
struct PomodoroSheet: View {
    private enum EntryMode: String, CaseIterable, Identifiable {
        case pomodoro
        case stopwatch

        var id: String { rawValue }
        var title: String { self == .pomodoro ? "番茄钟" : "正向计时" }
    }

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTaskID: String?
    @State private var minutes: Int = 25
    @State private var mode: EntryMode = .pomodoro

    private var taskChoices: [TaskItem] {
        model.todayTasks.filter { !$0.isCompleted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.title)
                        .font(.system(size: 22, weight: .bold))
                    Text(mode == .pomodoro
                         ? "专注 \(minutes) 分钟 · 到点提醒，结束后休息 5 分钟"
                         : "从 0 开始，不限时长 · 结束时再保存本次专注")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
            }

            Picker("计时方式", selection: $mode) {
                ForEach(EntryMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(spacing: 4) {
                Text(mode == .pomodoro ? String(format: "%02d:00", minutes) : "00:00")
                    .font(.system(size: 64, weight: .light).monospacedDigit())
                    .foregroundStyle(Theme.accent)
                Text(mode == .pomodoro ? "一个番茄" : "正向计时")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

            if mode == .pomodoro {
                durationPicker
            }

            taskPicker

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle())
                Button {
                    let task = selectedTask
                    dismiss()
                    switch mode {
                    case .pomodoro:
                        model.startPomodoro(task: task, minutes: minutes)
                    case .stopwatch:
                        model.startStopwatch(task: task)
                    }
                } label: {
                    Label(mode == .pomodoro ? "开始番茄钟" : "开始正向计时",
                          systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear { minutes = model.preferences.pomodoroMinutes }
    }

    private var durationPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("时长")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
                ForEach([15, 25, 45], id: \.self) { preset in
                    Button("\(preset) 分钟") { minutes = preset }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(minutes == preset ? Theme.accent : Theme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(minutes == preset ? Theme.accent.opacity(0.12) : Theme.inputBackground)
                        )
                }
            }
            Stepper(value: $minutes, in: 1...180) {
                HStack(spacing: 5) {
                    Text("自定义")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                    Text("\(minutes) 分钟")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    if ![15, 25, 45].contains(minutes) {
                        Text("· 自定义时长")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }

    private var taskPicker: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("关联任务")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.tertiaryText)
            Menu {
                Button("不关联任务") { selectedTaskID = nil }
                ForEach(taskChoices) { task in
                    Button(task.title) { selectedTaskID = task.id }
                }
            } label: {
                HStack {
                    Text(selectedTask?.title ?? "不关联任务")
                        .font(.system(size: 13))
                        .foregroundStyle(selectedTask == nil ? Theme.secondaryText : .primary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.subtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var selectedTask: TaskItem? {
        guard let selectedTaskID else { return nil }
        return taskChoices.first { $0.id == selectedTaskID }
    }
}
