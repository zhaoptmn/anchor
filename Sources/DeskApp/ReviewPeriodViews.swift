import DayCore
import SwiftUI

// MARK: - Week grid

struct ReviewWeekGrid: View {
    let days: [ReviewDay]
    let today: LocalDate
    let calendar: AppCalendar
    @Binding var metric: ReviewMetric
    let compact: Bool
    let hasNote: (ReviewDay) -> Bool
    let onOpen: (LocalDate) -> Void

    private var ordered: [ReviewDay] { days.sorted { $0.date < $1.date } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("每日\(metric.title)")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundStyle(ReviewTheme.ink)
                Spacer()
                Text("每格 \(metric.weekCellUnit)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(ReviewTheme.faint)
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 4)

            VStack(spacing: 2) {
                ForEach(ordered, id: \.date) { day in
                    ReviewWeekRow(day: day, today: today, calendar: calendar,
                                  metric: metric, compact: compact,
                                  hasNote: hasNote(day)) {
                        onOpen(day.date)
                    }
                }
            }
        }
    }
}

private struct ReviewWeekRow: View {
    let day: ReviewDay
    let today: LocalDate
    let calendar: AppCalendar
    let metric: ReviewMetric
    let compact: Bool
    let hasNote: Bool
    let onOpen: () -> Void
    @State private var hovered = false

    private var isFuture: Bool { day.date > today }
    private var value: Int? { day.value(for: metric) }
    private var hasAny: Bool { day.hasAnyRecord }
    private var dateOffset: Int { day.date.days(until: today, calendar: calendar) }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                Group {
                    if hasAny && !isFuture {
                        ReviewFlower(values: day.values, dateOffset: dateOffset,
                                     selectedPetal: -1, hasNote: hasNote,
                                     mini: true, pixels: 112)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: compact ? 34 : 38, height: compact ? 34 : 38)

                Text("周\(ReviewFormat.weekday(day.date, calendar: calendar)) \(day.date.day)日")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(ReviewTheme.ink)
                    .monospacedDigit()
                    .frame(width: compact ? 80 : 86, alignment: .leading)

                if let value, !isFuture {
                    ReviewWeekMeter(value: value, metric: metric)
                        .frame(maxWidth: .infinity)
                } else {
                    Spacer(minLength: 4)
                }

                Text(rowValue)
                    .font(.system(size: 12, weight: value == nil ? .regular : .medium))
                    .foregroundStyle(value == nil ? ReviewTheme.faint : ReviewTheme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(width: compact ? 76 : 84, alignment: .trailing)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ReviewTheme.faint.opacity(0.6))
                    .frame(width: 10)
            }
            .padding(.horizontal, 7)
            .frame(height: compact ? 43 : 45)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovered ? metric.inkColor.opacity(0.06) : Color.clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .onHover { hovered = $0 && !isFuture }
        .help(isFuture ? "未来日期还不能回顾" : "查看 \(ReviewMonthDay(day.date))")
    }

    private var rowValue: String {
        if isFuture { return "—" }
        guard let value else { return "暂无记录" }
        return ReviewFormat.weekValue(value, metric: metric)
    }
}

private struct ReviewWeekMeter: View {
    let value: Int
    let metric: ReviewMetric

    var body: some View {
        let per = max(1, metric.weekCellMinutes)
        let filled = max(0, Int(ceil(Double(max(0, value)) / Double(per))))
        let cap = max(metric.minimumCells, filled)
        GeometryReader { geo in
            let gap: CGFloat = 4
            let width = max(2, (geo.size.width - gap * CGFloat(cap - 1)) / CGFloat(cap))
            HStack(spacing: gap) {
                ForEach(0..<cap, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(index < filled ? metric.inkColor.opacity(index == filled - 1 ? 0.84 : 0.7)
                                             : ReviewTheme.track)
                        .frame(width: width, height: 12)
                }
            }
        }
        .frame(height: 12)
    }
}

private func ReviewMonthDay(_ date: LocalDate) -> String {
    "\(date.month)月\(date.day)日"
}

// MARK: - Month grid

struct ReviewMonthGrid: View {
    let days: [ReviewDay]
    let anchor: LocalDate
    let today: LocalDate
    let calendar: AppCalendar
    @Binding var metric: ReviewMetric
    let compact: Bool
    let stacked: Bool
    let hasNote: (ReviewDay) -> Bool
    let onOpen: (LocalDate) -> Void

    private var values: [LocalDate: ReviewDay] {
        Dictionary(uniqueKeysWithValues: days.map { ($0.date, $0) })
    }

    private var cells: [LocalDate?] {
        let first = calendar.startOfMonth(containing: anchor)
        let dates = calendar.monthDates(containing: anchor)
        let leading = first.weekdayIndex(calendar: calendar)
        var result: [LocalDate?] = Array(repeating: nil, count: leading)
        result.append(contentsOf: dates.map(Optional.init))
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    private var rowCount: Int { max(1, cells.count / 7) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("每日\(metric.title) · \(metric.unit)")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundStyle(ReviewTheme.ink)
                Spacer()
                Text("点日期看当天")
                    .font(.system(size: 11.5))
                    .foregroundStyle(ReviewTheme.faint)
            }
            .padding(.horizontal, 7)

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(calendar.weekdayShortNames[index])
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(ReviewTheme.mid)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        let day = values[date]
                        ReviewMonthCell(date: date, day: day, today: today,
                                        calendar: calendar, metric: metric,
                                        compact: compact || stacked,
                                        hasNote: day.map(hasNote) ?? false) {
                            onOpen(date)
                        }
                    } else {
                        Color.clear.frame(height: compact || stacked ? 58 : 64)
                    }
                }
            }
        }
    }
}

private struct ReviewMonthCell: View {
    let date: LocalDate
    let day: ReviewDay?
    let today: LocalDate
    let calendar: AppCalendar
    let metric: ReviewMetric
    let compact: Bool
    let hasNote: Bool
    let onOpen: () -> Void
    @State private var hovered = false

    private var isFuture: Bool { date > today }
    private var isToday: Bool { date == today }
    private var value: Int? { day?.value(for: metric) }
    private var dateOffset: Int { date.days(until: today, calendar: calendar) }

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 1) {
                Text("\(date.day)")
                    .font(.system(size: 11, weight: isToday ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.white : (isFuture ? ReviewTheme.faint.opacity(0.55) : ReviewTheme.mid))
                    .frame(width: 21, height: 17)
                    .background {
                        if isToday {
                            Capsule().fill(ReviewTheme.op)
                        }
                    }

                if !isFuture {
                    Group {
                        if let day, day.hasAnyRecord {
                            ReviewFlower(values: day.values, dateOffset: dateOffset,
                                         selectedPetal: metric.rawValue, hasNote: hasNote,
                                         mini: true, pixels: 112)
                        } else {
                            ReviewFlower(values: [], dateOffset: dateOffset,
                                         selectedPetal: metric.rawValue, hasNote: false,
                                         mini: true, pixels: 112)
                        }
                    }
                    .frame(width: compact ? 25 : 29, height: compact ? 25 : 29)

                    Text(isFuture ? "" : ReviewFormat.monthValue(value, metric: metric))
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(value == nil ? ReviewTheme.faint : metric.deepColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(height: 13)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 58 : 64)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovered && !isFuture ? metric.inkColor.opacity(0.09)
                          : (isFuture ? Color.clear : ReviewTheme.soft))
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .onHover { hovered = $0 && !isFuture }
        .help(isFuture ? "未来日期还不能回顾" : (day?.value(for: metric).map { ReviewFormat.rowValue($0, metric: metric) } ?? "暂无记录"))
    }
}

// MARK: - Totals

struct ReviewTotalsView: View {
    let days: [ReviewDay]
    let today: LocalDate
    @Binding var metric: ReviewMetric
    let isWeek: Bool
    let title: String

    private var visibleDays: [ReviewDay] {
        days.filter { $0.date <= today }.sorted { $0.date < $1.date }
    }

    private func total(_ metric: ReviewMetric) -> Int? {
        let values = visibleDays.compactMap { $0.value(for: metric) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundStyle(ReviewTheme.ink)
                Spacer()
                Text("选择指标")
                    .font(.system(size: 11.5))
                    .foregroundStyle(ReviewTheme.faint)
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 10)

            VStack(spacing: 1) {
                ForEach(ReviewMetric.allCases) { item in
                    let selected = metric == item
                    Button {
                        withAnimation(ReviewTheme.transition) { metric = item }
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? item.inkColor : item.inkColor.opacity(0.12))
                                Image(systemName: item.symbolName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(selected ? Color.white : item.inkColor)
                            }
                            .frame(width: 30, height: 30)
                            Text(item.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(ReviewTheme.ink)
                            Spacer(minLength: 4)
                            Text(ReviewFormat.summaryValue(total(item), metric: item))
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(ReviewTheme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 47)
                        .background {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? item.inkColor.opacity(0.09) : Color.clear)
                                .overlay {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(item.inkColor.opacity(0.35), lineWidth: 1)
                                    }
                                }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

// MARK: - Reward banner

struct ReviewRewardView: View {
    let days: [ReviewDay]
    let today: LocalDate
    let calendar: AppCalendar
    let metric: ReviewMetric
    let isWeek: Bool
    let hasNote: (ReviewDay) -> Bool
    let onOpen: (LocalDate) -> Void

    private struct Content {
        var title: String
        var detail: String
        var date: LocalDate?
        var day: ReviewDay?
        var hasRecord: Bool
    }

    private var content: Content { makeContent() }

    var body: some View {
        let item = content
        HStack(spacing: 16) {
            ReviewFlower(values: item.day?.values ?? [],
                         dateOffset: item.date.map { $0.days(until: today, calendar: calendar) } ?? 0,
                         selectedPetal: item.hasRecord ? metric.rawValue : -1,
                         hasNote: item.day.map(hasNote) ?? false,
                         mini: true, pixels: 190)
                .frame(width: 62, height: 62)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 16, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundStyle(ReviewTheme.ink)
                    .lineLimit(2)
                Text(item.detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(ReviewTheme.mid)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if let date = item.date {
                Button {
                    onOpen(date)
                } label: {
                    HStack(spacing: 4) {
                        Text("回看 \(date.month)月\(date.day)日")
                            .font(.system(size: 12.5, weight: .medium))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(ReviewTheme.cta)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("打开 \(ReviewMonthDay(date)) 的回顾")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [metric.inkColor.opacity(0.085),
                                               metric.inkColor.opacity(0.035)],
                                     startPoint: .leading, endPoint: .trailing))
        }
    }

    private func makeContent() -> Content {
        let visible = days.filter { $0.date <= today }.sorted { $0.date < $1.date }
        let withRecord = visible.filter { $0.value(for: metric) != nil }
        let periodWord = isWeek ? "这周" : "这个月"
        guard !withRecord.isEmpty, let total = sum(withRecord, metric) else {
            return Content(title: "这段时间，\(metric.shortTitle)还没有记录。",
                           detail: "可以选另一个项目，或点一个日期写下复盘。",
                           date: nil, day: nil, hasRecord: false)
        }
        let best = withRecord.max { lhs, rhs in
            let l = lhs.value(for: metric) ?? 0
            let r = rhs.value(for: metric) ?? 0
            if l == r { return lhs.date > rhs.date }
            return l < r
        } ?? withRecord[0]
        let bestValue = best.value(for: metric) ?? 0
        let bestDate = best.date.chineseShort
        let daysWithRecord = withRecord.count

        switch metric {
        case .tasks:
            let task = best.taskMarkers.first(where: \.isCompleted)?.title
            let detail: String
            if let task, !task.isEmpty {
                detail = "\(bestDate)完成的「\(task)」，也算在里面。"
            } else {
                detail = "完成一件，就是给这一天留下了一个印记。"
            }
            return Content(title: "一件一件，你完成了 \(total) 项任务。", detail: detail,
                           date: best.date, day: best, hasRecord: true)
        case .focus:
            let segments = withRecord.reduce(0) { $0 + $1.focusEntries.count }
            let first = best.focusEntries.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }.first
            let detail = "\(periodWord)有 \(daysWithRecord) 天留下了专注记录。\(bestDate)，从「\(first?.title ?? "第一段专注")」开始。"
            return Content(title: "\(segments) 段专注，合计 \(ReviewFormat.minutes(total))。",
                           detail: detail, date: best.date, day: best, hasRecord: true)
        case .training:
            let name = best.trainingEntries.first(where: { $0.doneSets > 0 && !$0.exerciseName.isEmpty })?.exerciseName
            let detail = name.map { "\(bestDate)的\($0)，是其中一部分。" }
                ?? "一组一组，身体都记得。"
            return Content(title: "\(periodWord)，你在 \(daysWithRecord) 天里完成了 \(total) 组训练。",
                           detail: detail, date: best.date, day: best, hasRecord: true)
        case .meals:
            let meal = best.mealEntries.first
            let type = meal?.mealType.text ?? "这一天"
            let food = meal?.detailText ?? ""
            let detail = food.isEmpty ? "\(bestDate)留下了 \(bestValue) 餐的记录。" : "\(bestDate)的\(type)是\(food)。"
            return Content(title: "\(total) 餐，留下了 \(daysWithRecord) 天的生活片段。",
                           detail: detail, date: best.date, day: best, hasRecord: true)
        case .water:
            let count = withRecord.reduce(0) { $0 + $1.waterEntries.count }
            let detail = "\(bestDate)记了 \(best.waterEntries.count) 次，共 \(ReviewFormat.number(bestValue)) mL。"
            return Content(title: "\(count) 次喝水，散落在 \(daysWithRecord) 天里。",
                           detail: detail, date: best.date, day: best, hasRecord: true)
        case .game:
            let detail = "\(bestDate)有一段 \(bestValue) 分钟的游戏时间。"
            return Content(title: "\(periodWord)，有 \(daysWithRecord) 天给游戏留了时间。",
                           detail: detail, date: best.date, day: best, hasRecord: true)
        }
    }

    private func sum(_ days: [ReviewDay], _ metric: ReviewMetric) -> Int? {
        let values = days.compactMap { $0.value(for: metric) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }
}
