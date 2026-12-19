import DayCore
import SwiftUI

struct FocusOverlay: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let timer = model.activeTimer {
            ZStack {
                LinearGradient(colors: [Theme.focusTop, Theme.focusBottom],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                if timer.phase == .confirming {
                    TimerConfirmationView(timer: timer)
                } else {
                    RunningFocusView(timer: timer)
                }
            }
            .transition(.opacity)
            .overlay(alignment: .bottom) {
                if let reminder = model.focusReminder {
                    Text(reminder)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Theme.card.opacity(0.96), in: Capsule())
                        .overlay(Capsule().stroke(Theme.accent.opacity(0.28), lineWidth: 1))
                        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
                        .padding(.bottom, 48)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: model.focusReminder)
        }
    }
}

private struct RunningFocusView: View {
    @EnvironmentObject private var model: AppModel
    let timer: ActiveTimer

    private var displaySeconds: Int {
        let elapsed = timer.elapsedSeconds(at: model.now)
        if timer.mode == .stopwatch { return elapsed }
        return max(0, (timer.plannedSeconds ?? 0) - elapsed)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(timer.kind == .entertainment ? "娱乐计时" : "专注")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.accent.opacity(0.1), in: Capsule())
                HStack {
                    Button {
                        model.collapseFocusForMemo()
                    } label: {
                        Label("收起记事", systemImage: "square.and.pencil")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        model.minimizeFocus()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.tertiaryText)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("收起")
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)

            Spacer()

            VStack(spacing: 18) {
                Text(timer.taskTitle)
                    .font(.system(size: 26, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                Text(DurationText.clock(displaySeconds))
                    .font(.system(size: 84, weight: .light).monospacedDigit())
                    .tracking(-1.5)
                    .foregroundStyle(timer.phase == .paused ? Theme.secondaryText : Theme.accent)
                    .contentTransition(.numericText())

                Text(statusText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Theme.inputBackground, in: Capsule())

                if timer.phase == .paused {
                    Text("本次累计暂停 \(DurationText.clock(timer.totalPausedSeconds(at: model.now)))")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Theme.tertiaryText)
                        .contentTransition(.numericText())
                }

                if model.timerNeedsReview {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.orange)
                        Text("上次专注似乎被中断，已暂停计时。确认后继续。")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.orange.opacity(0.1), in: Capsule())
                }

                HStack(spacing: 14) {
                    Button {
                        model.pauseTimer()
                        model.acknowledgeTimerReview()
                    } label: {
                        Label(timer.phase == .paused ? "继续" : "暂停",
                              systemImage: timer.phase == .paused ? "play.fill" : "pause.fill")
                            .frame(minWidth: 84)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        model.requestStopTimer()
                    } label: {
                        Text("结束")
                            .frame(minWidth: 68)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 520)

            Spacer()
                .frame(minHeight: 28)
        }
    }

    private var statusText: String {
        if timer.phase == .paused { return "已暂停 · 暂停时间不计入专注" }
        switch timer.mode {
        case .stopwatch: return "正计时"
        case .countdown: return "倒计时 · 到点会自动停下"
        case .pomodoro: return "番茄专注"
        }
    }
}

private struct TimerConfirmationView: View {
    @EnvironmentObject private var model: AppModel
    let timer: ActiveTimer

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 18) {
                Text("这次专注")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(timer.taskTitle)
                    .font(.system(size: 24, weight: .semibold))
                    .multilineTextAlignment(.center)
                Text(DurationText.chinese(timer.elapsedSeconds(at: model.now)))
                    .font(.system(size: 46, weight: .light).monospacedDigit())
                Text("确认期间不计入专注时间")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)

                VStack(spacing: 9) {
                    Button {
                        model.saveTimer(completeTask: false)
                    } label: {
                        Text("保存，稍后继续").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    if timer.taskID != nil, timer.kind == .focus {
                        Button {
                            model.saveTimer(completeTask: true)
                        } label: {
                            Text("保存并完成任务").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }

                    Button {
                        model.returnToTimer()
                    } label: {
                        Text("返回计时").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                .frame(maxWidth: 340)
            }
            .padding(34)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(0.08), radius: 24, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.subtle, lineWidth: 1)
            )
            .frame(maxWidth: 520)
            Spacer()
        }
    }
}
