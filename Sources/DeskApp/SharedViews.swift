import AppKit
import DayCore
import SwiftUI

/// A small NSTextView wrapper whose Return key can be intercepted safely.
/// While a Chinese input method is composing, Return commits the candidate and
/// must never submit the surrounding form.
struct PlainTextEditor: View {
    @Binding var text: String
    var placeholder: String = ""
    var minHeight: CGFloat = 72
    var maxHeight: CGFloat = 160
    var fontSize: CGFloat = 13
    var onSubmit: (() -> Void)?
    @Binding var isFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            PlainTextEditorRepresentable(text: $text,
                                         minHeight: minHeight,
                                         maxHeight: maxHeight,
                                         fontSize: fontSize,
                                         onSubmit: onSubmit,
                                         isFocused: $isFocused)
            if text.isEmpty && !placeholder.isEmpty {
                Text(placeholder)
                    .font(.system(size: fontSize))
                    .foregroundStyle(Color(nsColor: .placeholderTextColor))
                    .padding(.leading, 5)
                    .padding(.top, 3)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct PlainTextEditorRepresentable: NSViewRepresentable {
    @Binding var text: String
    var minHeight: CGFloat = 72
    var maxHeight: CGFloat = 160
    var fontSize: CGFloat = 13
    var onSubmit: (() -> Void)?
    @Binding var isFocused: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        guard let textView = scroll.documentView as? NSTextView else { return scroll }
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.font = .systemFont(ofSize: fontSize)
        textView.textContainerInset = NSSize(width: 2, height: 6)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.textContainer?.widthTracksTextView = true
        textView.string = text
        context.coordinator.textView = textView
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? NSTextView else { return }
        context.coordinator.parent = self
        if textView.string != text, !textView.hasMarkedText() {
            textView.string = text
        }
        let focusRequested = isFocused && !context.coordinator.lastFocusRequest
        context.coordinator.lastFocusRequest = isFocused
        if focusRequested, textView.window?.firstResponder !== textView {
            DispatchQueue.main.async {
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainTextEditorRepresentable
        weak var textView: NSTextView?
        var lastFocusRequest = false
        init(_ parent: PlainTextEditorRepresentable) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            parent.text = textView.string
            if !textView.hasMarkedText() {
                adjustHeight()
            }
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.isFocused = true
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
            if textView.hasMarkedText() { return false }
            if let event = NSApp.currentEvent, event.modifierFlags.contains(.shift) {
                textView.insertNewline(nil)
                return true
            }
            parent.onSubmit?()
            return true
        }

        private func adjustHeight() {
            guard let textView, let layout = textView.layoutManager, let container = textView.textContainer else { return }
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container).height + textView.textContainerInset.height * 2
            let target = min(parent.maxHeight, max(parent.minHeight, used))
            if abs(textView.frame.height - target) > 1 {
                textView.frame.size.height = target
            }
        }
    }
}

struct TaskRow: View {
    let task: TaskItem
    let calendar: AppCalendar
    var selected = false
    var showDate = false
    var onToggle: () -> Void
    var onSelect: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(task.isCompleted ? Theme.accent : Color(nsColor: .tertiaryLabelColor))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(.system(size: 14, weight: .regular))
                        .strikethrough(task.isCompleted, color: Theme.secondaryText)
                        .foregroundStyle(task.isCompleted ? Theme.secondaryText : .primary)
                        .lineLimit(1)
                    if task.isRecurring {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    if task.priority == .high {
                        Circle().fill(Theme.red).frame(width: 5, height: 5)
                    }
                }
                if !task.subtasks.isEmpty {
                    Text("子任务 \(task.completedSubtasks)/\(task.subtasks.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            Spacer()
            if showDate, task.date != .today(clock: SystemClock(), calendar: calendar) {
                Text(task.date.chineseShort)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            if let time = calendar.timeText(minute: task.startMinute) {
                Text(time)
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(task.isCompleted ? Theme.tertiaryText : Theme.secondaryText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.1) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture { onSelect?() }
    }
}

struct DisclosureHeader: View {
    let title: String
    let count: Int
    @Binding var expanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) { expanded.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text("\(count)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
            }
            .foregroundStyle(Theme.secondaryText)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.green)
            Text(message)
                .font(.system(size: 13, weight: .medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(Theme.subtle, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.subtle)
            .frame(height: 1)
    }
}

struct MonthCalendarView: View {
    let monthAnchor: LocalDate
    let selected: LocalDate
    let today: LocalDate
    let calendar: AppCalendar
    let marks: [LocalDate: CalendarMarkKind]
    let onSelect: (LocalDate) -> Void
    let onMonth: (Int) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var grid: MonthCalendar {
        MonthCalendar(containing: monthAnchor, calendar: calendar)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Button { onMonth(-1) } label: { Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
                Text(grid.monthTitle)
                    .font(.system(size: 14, weight: .semibold))
                Button { onMonth(1) } label: { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Theme.accent).frame(width: 5, height: 5)
                    Text("有安排")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                    Circle().fill(Theme.green).frame(width: 5, height: 5)
                        .padding(.leading, 5)
                    Text("已完成")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(calendar.weekdayShortNames.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.secondaryText.opacity(0.75))
                        .frame(maxWidth: .infinity)
                }
                ForEach(0..<42, id: \.self) { index in
                    if let date = grid.days[index] {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 30)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.subtle, lineWidth: 1))
    }

    private func dayCell(_ date: LocalDate) -> some View {
        let isSelected = date == selected
        let isToday = date == today
        let mark = marks[date] ?? .none
        return Button {
            onSelect(date)
        } label: {
            ZStack {
                if isSelected {
                    Circle().fill(Theme.accent)
                } else if isToday {
                    Circle().stroke(Theme.accent.opacity(0.55), lineWidth: 1)
                }
                VStack(spacing: 2) {
                    Text("\(date.day)")
                        .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                    Circle()
                        .fill(markColor(mark, selected: isSelected))
                        .frame(width: 5, height: 5)
                        .opacity(mark == .none ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(date.chineseFull)
    }

    private func markColor(_ mark: CalendarMarkKind, selected: Bool) -> Color {
        if selected { return Color.white.opacity(0.9) }
        switch mark {
        case .done: return Theme.green
        case .planned: return Theme.accent
        case .none: return .clear
        }
    }
}
