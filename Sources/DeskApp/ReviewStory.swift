import DayCore
import Foundation

public struct ReviewStory: Equatable {
    public let line: String
    public let detail: String

    public init(line: String, detail: String) {
        self.line = line
        self.detail = detail
    }
}

public enum ReviewStoryBuilder {
    public static func story(day: ReviewDay?, review: DailyReview?, selected: ReviewMetric?,
                             isToday: Bool) -> ReviewStory {
        guard let day else {
            return ReviewStory(line: "还没有这一天的记录。", detail: "今天的花笺等你来写。")
        }
        let values = day.values
        let note = savedAnswers(review)
        let focus = day.focusEntries.sorted {
            ($0.startMinute, $0.id) < ($1.startMinute, $1.id)
        }
        let completedTasks = day.taskMarkers.filter(\.isCompleted)

        if selected == nil, let note {
            let index = note[2].isEmpty ? (note[0].isEmpty ? 1 : 0) : 2
            let labels = ["今天做成的事", "留意到的事", "留给明天的自己"]
            let excerpt = collapsed(note[index])
            let short = excerpt.count > 27 ? String(excerpt.prefix(26)) + "…" : excerpt
            return ReviewStory(line: labels[index], detail: "「\(short)」")
        }

        if let selected {
            guard let value = values[selected.rawValue] else {
                return ReviewStory(line: "\(selected.title)暂无记录",
                                   detail: "留白的花瓣，只代表这一项还没有记录。")
            }
            if selected == .focus, isToday,
               let pair = repeatedFocusPair(focus) {
                return ReviewStory(line: "隔了 \(pair.gap) 分钟，你又回来了。",
                                   detail: "回到\(focusedTopic(pair.second.title))，又专注了 \(pair.second.minutes) 分钟。")
            }
            return metricStory(day: day, metric: selected, value: value, focus: focus,
                               completedTasks: completedTasks)
        }

        if focus.contains(where: { $0.title.contains("定积分") }) && !completedTasks.isEmpty,
           let pair = repeatedFocusPair(focus) {
            let total = pair.first.minutes + pair.second.minutes
            return ReviewStory(line: "那道题，后来你做完了。",
                               detail: "\(focusedTopic(pair.second.title)) · 两次专注，共 \(total) 分钟")
        }
        if focus.count == 1, let first = focus.first,
           let reading = readingTitle(first.title), !completedTasks.isEmpty {
            return ReviewStory(line: "你给阅读留了 \(first.minutes) 分钟。",
                               detail: "这一天，翻开了\(reading)。")
        }
        if !day.hasAnyRecord {
            return ReviewStory(line: "留白的日子也值得记下。",
                               detail: "这天暂无记录，想写的话，一句就好。")
        }
        let choice = values[ReviewMetric.focus.rawValue] != nil ? ReviewMetric.focus
            : (values[ReviewMetric.tasks.rawValue] != nil ? .tasks
               : ReviewMetric.allCases.first { values[$0.rawValue] != nil } ?? .focus)
        return metricStory(day: day, metric: choice, value: values[choice.rawValue] ?? 0,
                           focus: focus, completedTasks: completedTasks)
    }

    private static func metricStory(day: ReviewDay, metric: ReviewMetric, value: Int,
                                    focus: [ReviewFocusEntry],
                                    completedTasks: [ReviewTaskMarker]) -> ReviewStory {
        switch metric {
        case .tasks:
            if value == 0 {
                return ReviewStory(line: "今天还没有完成任务。", detail: "待办还在，慢慢来。")
            }
            let first = completedTasks.first?.title ?? ""
            return ReviewStory(line: "做完了 \(value) 件事。",
                               detail: first.isEmpty ? "一件一件，都是今天的脚印。" : "其中一件是「\(first)」。")
        case .focus:
            guard let first = focus.first else {
                return ReviewStory(line: "还没有专注记录。", detail: "留给下一段安静的时间。")
            }
            let total = max(value, focus.reduce(0) { $0 + $1.minutes })
            let minutes = minutesText(total)
            return ReviewStory(line: "为自己留了 \(minutes)。",
                               detail: "\(focus.count) 段专注，从「\(first.title)」开始。")
        case .training:
            let names = day.trainingEntries.map(\.exerciseName).filter { !$0.isEmpty }
            return ReviewStory(line: "\(value) 组训练，一组一组做完了。",
                               detail: names.isEmpty ? "身体记得今天的用力。" : names.joined(separator: "、") + "。")
        case .meals:
            let first = day.mealEntries.first
            let food = first?.detailText ?? ""
            let type = first?.mealType.text ?? "这一餐"
            return ReviewStory(line: "记下了 \(value) 餐的味道。",
                               detail: food.isEmpty ? "认真吃过，就是照顾自己。" : "\(type)是\(food)。")
        case .water:
            let first = day.waterEntries.first
            let time = first?.timeMinute.map(clockText) ?? "--:--"
            return ReviewStory(line: "一杯一杯，喝了 \(numberText(value)) mL。",
                               detail: "从 \(time) 开始，记下 \(day.waterEntries.count) 次喝水。")
        case .game:
            let budget: String
            if let budgetMinutes = day.gameBudgetMinutes {
                budget = "\(budgetMinutes)"
            } else {
                budget = "未设置"
            }
            return ReviewStory(line: "也给喜欢的游戏留了时间。",
                               detail: "玩了 \(minutesText(value))，当天预算 \(budget) 分钟。")
        }
    }

    private static func savedAnswers(_ review: DailyReview?) -> [String]? {
        guard let review else { return nil }
        let answers = [review.done, review.interrupted, review.tomorrow]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if answers.contains(where: { !$0.isEmpty }) { return answers }
        let legacy = review.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !legacy.isEmpty { return [legacy, "", ""] }
        return nil
    }

    private static func repeatedFocusPair(_ entries: [ReviewFocusEntry])
        -> (first: ReviewFocusEntry, second: ReviewFocusEntry, gap: Int)? {
        let sorted = entries.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
        var best: (ReviewFocusEntry, ReviewFocusEntry, Int)?
        for i in 0..<sorted.count {
            for j in (i + 1)..<sorted.count {
                let a = sorted[i], b = sorted[j]
                guard a.title == b.title else { continue }
                let gap = b.startMinute - a.endMinute
                guard gap > 0 else { continue }
                let total = a.minutes + b.minutes
                if best == nil || total > (best!.0.minutes + best!.1.minutes) {
                    best = (a, b, gap)
                }
            }
        }
        return best
    }

    private static func focusedTopic(_ title: String) -> String {
        let parts = title.split(separator: "·").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count > 1 { return parts.last ?? title }
        return title
    }

    private static func readingTitle(_ title: String) -> String? {
        guard title.hasPrefix("阅读《"), title.hasSuffix("》") else { return nil }
        let inner = title.dropFirst("阅读".count)
        return String(inner)
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

public enum ReviewFormat {
    public static func rowValue(_ value: Int?, metric: ReviewMetric) -> String {
        guard let value else { return "暂无记录" }
        switch metric {
        case .tasks: return "\(value) 项"
        case .focus: return minutes(value)
        case .training: return "\(value) 组"
        case .meals: return "\(value) 餐"
        case .water: return "\(number(value)) mL"
        case .game: return "\(value) 分钟"
        }
    }

    public static func summaryValue(_ value: Int?, metric: ReviewMetric) -> String {
        guard let value else { return "暂无记录" }
        switch metric {
        case .focus, .game: return minutes(value)
        case .water: return "\(number(value)) mL"
        case .tasks: return "\(value) 项"
        case .training: return "\(value) 组"
        case .meals: return "\(value) 餐"
        }
    }

    public static func weekValue(_ value: Int?, metric: ReviewMetric) -> String {
        guard let value else { return "—" }
        switch metric {
        case .focus, .game: return minutesCompact(value)
        case .tasks: return "\(value) 项"
        case .training: return "\(value) 组"
        case .meals: return "\(value) 餐"
        case .water: return "\(number(value)) mL"
        }
    }

    public static func monthValue(_ value: Int?, metric: ReviewMetric) -> String {
        guard let value else { return "—" }
        if metric == .water { return number(value) }
        return "\(value)"
    }

    public static func minutes(_ value: Int) -> String {
        if value >= 60 {
            let hours = value / 60, mins = value % 60
            return mins == 0 ? "\(hours) 小时" : "\(hours) 小时 \(mins) 分"
        }
        return "\(value) 分钟"
    }

    public static func minutesCompact(_ value: Int) -> String {
        if value >= 60 {
            let hours = value / 60, mins = value % 60
            return mins == 0 ? "\(hours)小时" : "\(hours)小时\(mins)分"
        }
        return "\(value)分钟"
    }

    public static func number(_ value: Int) -> String {
        let digits = String(abs(value))
        var groups: [String] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
            groups.append(String(digits[start..<end]))
            end = start
        }
        let grouped = groups.reversed().joined(separator: ",")
        return value < 0 ? "-\(grouped)" : grouped
    }

    public static func clockText(_ minute: Int) -> String {
        let clamped = max(0, min(1440, minute))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    public static func durationClock(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let minutes = clamped / 60
        let secondsPart = clamped % 60
        return String(format: "%02d:%02d", minutes, secondsPart)
    }

    public static func weekday(_ date: LocalDate, calendar: AppCalendar) -> String {
        calendar.weekdayShortNames[date.weekdayIndex(calendar: calendar)]
    }
}

private extension ReviewStoryBuilder {
    static func minutesText(_ minutes: Int) -> String { ReviewFormat.minutes(minutes) }
    static func numberText(_ number: Int) -> String { ReviewFormat.number(number) }
    static func clockText(_ minute: Int) -> String { ReviewFormat.clockText(minute) }
}
