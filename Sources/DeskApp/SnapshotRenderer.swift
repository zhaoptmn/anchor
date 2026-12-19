import DayCore
import AppKit
import SwiftUI

/// Renders the whole app into a PNG without relying on screen-recording
/// permission. Used by the packaging smoke check:
/// `LOCALDESK_SNAPSHOT=/tmp/shot.png dist/LocalDesk.app/Contents/MacOS/LocalDesk`.
public enum SnapshotRenderer {
    @MainActor
    public static func schedule(model: AppModel, path: String, size: NSSize = NSSize(width: 1180, height: 780)) {
        let environment = ProcessInfo.processInfo.environment
        let env = environment
        var renderSize = size
        if let rawSize = environment["LOCALDESK_SNAPSHOT_SIZE"] {
            let parts = rawSize.lowercased().split(separator: "x")
            if parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]) {
                renderSize = NSSize(width: w, height: h)
            }
        }
        if let raw = environment["LOCALDESK_SECTION"],
           let section = AppSection(rawValue: raw) {
            model.section = section
        }
        if let raw = environment["LOCALDESK_REVIEW_DATE"] {
            model.setReviewDate(LocalDate(validating: raw))
        }
        if let raw = environment["LOCALDESK_REVIEW_PERIOD"],
           let period = ReviewPeriod(rawValue: raw) {
            model.setReviewPeriod(period)
        }
        if let raw = environment["LOCALDESK_REVIEW_METRIC"],
           let metric = ReviewMetric.named(raw) {
            model.reviewMetric = metric
        }
        if let raw = environment["LOCALDESK_REVIEW_DETAIL"] {
            switch raw {
            case "all": model.openReviewDetail(.all)
            case "time": model.openReviewDetail(.time)
            default:
                if let metric = ReviewMetric.named(raw) { model.openReviewDetail(.metric(metric)) }
            }
        }
        if ProcessInfo.processInfo.environment["LOCALDESK_DATA_TAB"] == "preferences" {
            model.setDataTab(.preferences)
        }
        if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_ZEN"] == "1" {
            model.entertainmentZenMode = true
        }
        if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_TIMER"] == "entertainment" {
            model.setEntertainmentDate(model.today)
            model.startEntertainmentTimer()
        }
        if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_TIMER"] == "entertainment-paused" {
            model.setEntertainmentDate(model.today)
            model.startEntertainmentTimer()
            model.pauseTimer()
        }
        if let raw = env["LOCALDESK_DEMO_GAME_EXTRA"], let minutes = Int(raw), minutes > 0 {
            model.entertainmentQuickAdd(minutes)
        }
        if env["LOCALDESK_DEMO_BUDGET_NONE"] == "1" {
            model.saveBudgets(weekday: nil, weekend: nil)
        }
        if env["LOCALDESK_DEMO_BUDGET_ZERO"] == "1" {
            model.saveBudgets(weekday: 0, weekend: 0)
        }
        if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_END_CONFIRM"] == "1" {
            model.requestEndEntertainment()
        }
        if env["LOCALDESK_DEMO_BACKUP"] == "1" || env["LOCALDESK_DEMO_RESTORE"] == "1" {
            _ = try? model.store.createBackup(kind: .auto)
            model.loadBackups()
            model.toast = nil
        }
        if env["LOCALDESK_DEMO_TIMER"] == "focus" {
            let minutes = Int(env["LOCALDESK_DEMO_FOCUS_MINUTES"] ?? "") ?? 25
            model.startPomodoro(minutes: minutes)
            if let raw = env["LOCALDESK_DEMO_FOCUS_PAUSE"],
               let pauses = Int(raw), pauses > 0 {
                for index in 0..<pauses {
                    model.pauseTimer()
                    if index < pauses - 1 { model.resumeTimer() }
                }
                if let seconds = Int(env["LOCALDESK_DEMO_FOCUS_PAUSE_SECONDS"] ?? ""), seconds > 0 {
                    model.now = model.now.addingTimeInterval(TimeInterval(seconds))
                }
                #if DEBUG
                if pauses > 3 { model.replayFocusReminderForSnapshot() }
                #endif
            }
        }
        if env["LOCALDESK_DEMO_DIET_ENTRY"] == "1" {
            model.addMeal(mealType: .dinner, kind: .actual, food: "鸡胸肉",
                          timeMinute: nil, servings: 2)
        }

        let rootView: AnyView
        switch env["LOCALDESK_SNAPSHOT_VIEW"] {
        case "task-editor":
            prepareTaskEditorPreview(model)
            rootView = AnyView(TaskEditorPreview())
        case "quick-date-picker":
            rootView = AnyView(QuickDatePickerPreview(calendar: model.calendar, today: model.today))
        default:
            rootView = AnyView(RootView())
        }
        let hosting = NSHostingView(rootView: rootView.environmentObject(model))
        hosting.frame = NSRect(origin: .zero, size: renderSize)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: renderSize),
                              styleMask: [.titled, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentView = hosting
        if ProcessInfo.processInfo.environment["LOCALDESK_SNAPSHOT_DARK"] == "1" {
            window.appearance = NSAppearance(named: .darkAqua)
        }
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.makeKeyAndOrderFront(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            hosting.layoutSubtreeIfNeeded()
            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                FileHandle.standardError.write(Data("snapshot: cannot allocate bitmap\n".utf8))
                NSApp.terminate(nil)
                return
            }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: path))
                FileHandle.standardError.write(Data("snapshot written to \(path)\n".utf8))
            }
            NSApp.terminate(nil)
        }
    }
}

private extension SnapshotRenderer {
    @MainActor
    static func prepareTaskEditorPreview(_ model: AppModel) {
        let category = model.categories.first
            ?? model.addCategory(name: "学习", colorHex: "#5B8DEF")
        model.beginAddTask(on: model.today)
        model.editorDraft.title = "备考学习计划"
        model.editorDraft.startMinute = 9 * 60
        model.editorDraft.endMinute = 10 * 60
        model.editorDraft.categoryID = category?.id
        model.editorDraft.priority = .high
        model.editorDraft.subtaskTitles = ["回顾第一章", "完成练习 1–3"]
        model.editorDraft.recurrence = RecurrenceRule(
            frequency: .weekly,
            weekdays: [model.today.weekdayIndex(calendar: model.calendar)],
            startDate: model.today,
            endDate: model.today.adding(days: 45, calendar: model.calendar))
    }
}

private struct SnapshotBackdrop<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()
            content()
        }
    }
}

private struct TaskEditorPreview: View {
    var body: some View {
        SnapshotBackdrop {
            TaskEditorSheet()
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.subtle, lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 26, y: 12)
                .padding(28)
        }
    }
}

private struct QuickDatePickerPreview: View {
    @State private var selection: LocalDate
    let calendar: AppCalendar
    let today: LocalDate

    init(calendar: AppCalendar, today: LocalDate) {
        self.calendar = calendar
        self.today = today
        _selection = State(initialValue: today)
    }

    var body: some View {
        SnapshotBackdrop {
            QuickDatePicker(selection: $selection, calendar: calendar, today: today, minimumDate: today)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.subtle, lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
                .padding(26)
        }
    }
}
