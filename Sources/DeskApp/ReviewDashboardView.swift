import DayCore
import SwiftUI

/// The “数据与设置 → 数据回顾” page from Anchor-Review-Handoff.
/// Every number is read from `AppModel`'s ReviewDay values, which in turn are
/// derived from the same local records the other modules use.
struct ReviewDashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.windowWidth) private var windowWidth
    @State private var hoveredMetric: ReviewMetric?
    @State private var showEditor = false
    @State private var showLegend = false

    var body: some View {
        GeometryReader { geo in
            let margin = DataPageMetrics.horizontalPadding(for: windowWidth)
            let available = max(0, geo.size.width - margin * 2)
            let contentWidth = DataPageMetrics.contentWidth(forAvailable: available)
            let compact = windowWidth < 800
            let stacked = windowWidth <= 625
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    toolbar(width: contentWidth, available: available)
                    if model.reviewPeriod == .day {
                        if model.reviewReturnPeriod != nil {
                            returnRow
                        }
                        dayBody(width: contentWidth, compact: compact, stacked: stacked)
                    } else {
                        periodBody(width: contentWidth, compact: compact, stacked: stacked)
                    }
                }
                .frame(width: contentWidth, alignment: .leading)
                .padding(.horizontal, margin)
                .padding(.top, 14)
                .padding(.bottom, 34)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            model.loadReview()
            let environment = ProcessInfo.processInfo.environment
            if let raw = environment["LOCALDESK_REVIEW_HOVER"],
               let metric = ReviewMetric.named(raw) {
                hoveredMetric = metric
            }
            if environment["LOCALDESK_REVIEW_EDITOR"] == "1" { showEditor = true }
            if environment["LOCALDESK_REVIEW_LEGEND"] == "1" { showLegend = true }
        }
        .onChange(of: model.reviewPeriod) { _, _ in
            hoveredMetric = nil
            showLegend = false
            showEditor = false
        }
        .onChange(of: model.reviewDate) { _, _ in
            hoveredMetric = nil
            showLegend = false
            showEditor = false
        }
        .onDisappear {
            model.stashReviewDraft()
        }
    }

    // MARK: Toolbar

    private func toolbar(width: CGFloat, available: CGFloat) -> some View {
        HStack(spacing: 10) {
            ReviewPeriodTabs(selection: model.reviewPeriod) { period in
                model.setReviewPeriod(period)
            }
            Spacer(minLength: 4)
            Button { model.shiftReview(by: -1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 24, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(ReviewTheme.mid)
            .help(previousHelp)

            Text(periodTitle)
                .font(.system(size: 14, weight: .semibold))
                .tracking(-0.1)
                .foregroundStyle(ReviewTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(minWidth: width < 660 ? 150 : 180)

            Button { model.shiftReview(by: 1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 24, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.reviewCanGoForward ? ReviewTheme.mid : ReviewTheme.faint.opacity(0.35))
            .disabled(!model.reviewCanGoForward)
            .help("下一段")

            Spacer(minLength: 4)

            if model.reviewPeriod == .day {
                if model.reviewDate != model.today {
                    Button("今天") { model.setReviewDate(model.today) }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ReviewTheme.cta)
                        .padding(.horizontal, 4)
                }
                writeButton
            } else if model.reviewPeriod == .week && !model.reviewWeekIsCurrent {
                Button("本周") { model.setReviewWeekToCurrent() }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ReviewTheme.cta)
                    .padding(.horizontal, 4)
            } else if model.reviewPeriod == .month && !model.reviewMonthIsCurrent {
                Button("本月") { model.setReviewDate(model.today) }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ReviewTheme.cta)
                    .padding(.horizontal, 4)
            }
        }
        .frame(width: width, alignment: .leading)
        .padding(.bottom, 14)
    }

    private var previousHelp: String {
        switch model.reviewPeriod {
        case .day: return "前一天"
        case .week: return "上一周"
        case .month: return "上个月"
        }
    }

    private var periodTitle: String {
        switch model.reviewPeriod {
        case .day:
            return "\(reviewMonthDayTitle(model.reviewDate)) \(model.calendar.weekdayName(model.reviewDate))"
        case .week:
            let start = model.reviewWeekStart
            let end = model.reviewWeekEnd
            let suffix: String
            if start == model.calendar.startOfWeek(containing: model.today) {
                suffix = " 本周"
            } else if start.adding(days: 7, calendar: model.calendar) == model.calendar.startOfWeek(containing: model.today) {
                suffix = " 上周"
            } else {
                suffix = ""
            }
            return "\(reviewRangeTitle(start, end))\(suffix)"
        case .month:
            return "\(model.reviewDate.year) 年 \(model.reviewDate.month) 月"
        }
    }

    private var writeButton: some View {
        Button {
            if showEditor {
                model.stashReviewDraft()
                withAnimation(ReviewTheme.flip) { showEditor = false }
            } else {
                showLegend = false
                withAnimation(ReviewTheme.flip) { showEditor = true }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showEditor ? "book.closed" : "square.and.pencil")
                    .font(.system(size: 12, weight: .medium))
                Text(writeTitle)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(ReviewTheme.cta)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(ReviewTheme.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(showEditor ? "暂存草稿并看花笺" : "写下今天的复盘")
    }

    private var writeTitle: String {
        if showEditor { return "看花笺" }
        if model.reviewDraftDirty && !model.reviewDraft.isEmpty { return "继续复盘" }
        if model.reviewHasSavedText { return "看复盘" }
        return "写复盘"
    }

    private var returnRow: some View {
        HStack {
            if let parent = model.reviewReturnPeriod {
                Button {
                    showEditor = false
                    model.returnFromReviewDay()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                        Text(parent == .week ? "返回周回顾" : "返回月回顾")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(ReviewTheme.cta)
                    .frame(height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.bottom, 6)
    }

    // MARK: Day

    private func dayBody(width: CGFloat, compact: Bool, stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if stacked {
                VStack(alignment: .leading, spacing: 16) {
                    letterCard(width: width, compact: true)
                    records
                }
            } else {
                HStack(alignment: .top, spacing: 22) {
                    records
                    letterCard(width: compact ? 267 : max(267, width * 0.42), compact: compact)
                }
            }
            timeline
                .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var records: some View {
        ReviewRecordsView(day: model.reviewDay, isToday: model.reviewDate == model.today,
                          hoveredMetric: $hoveredMetric)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func letterCard(width: CGFloat, compact: Bool) -> some View {
        Group {
            if let day = model.reviewDay {
                ReviewLetterCard(day: day, isToday: model.reviewDate == model.today,
                                 hoveredMetric: $hoveredMetric, compact: compact,
                                 showEditor: $showEditor, showLegend: $showLegend)
            } else {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(ReviewTheme.soft)
                    .frame(height: 368)
                    .overlay {
                        Text("这一天的记录还在整理")
                            .font(.system(size: 13))
                            .foregroundStyle(ReviewTheme.faint)
                    }
            }
        }
        .frame(width: width)
    }

    private var timeline: some View {
        ReviewTimelineView(day: model.reviewDay,
                           onOpenTimeDetail: { model.openReviewDetail(.time) },
                           onOpenMetric: { model.openReviewDetail(.metric($0)) })
    }

    // MARK: Week / month

    private func periodBody(width: CGFloat, compact: Bool, stacked: Bool) -> some View {
        let days = sortedDays
        let hasNote: (ReviewDay) -> Bool = { day in
            model.savedReviews.contains { $0.date == day.date && !$0.isEmpty }
        }
        return VStack(alignment: .leading, spacing: 16) {
            if stacked {
                VStack(alignment: .leading, spacing: 16) {
                    weekOrMonth(days: days, stacked: true, compact: true, hasNote: hasNote)
                    totals(days: days)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    weekOrMonth(days: days, stacked: false, compact: compact, hasNote: hasNote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle()
                        .fill(ReviewTheme.rule)
                        .frame(width: 1)
                        .padding(.horizontal, 20)
                    totals(days: days)
                        .frame(width: compact ? 210 : 238, alignment: .leading)
                }
            }
            reward(days: days, hasNote: hasNote)
        }
        .frame(width: width, alignment: .leading)
    }

    private var sortedDays: [ReviewDay] {
        model.reviewDays.sorted { $0.date < $1.date }
    }

    @ViewBuilder
    private func weekOrMonth(days: [ReviewDay], stacked: Bool, compact: Bool,
                             hasNote: @escaping (ReviewDay) -> Bool) -> some View {
        switch model.reviewPeriod {
        case .week:
            ReviewWeekGrid(days: days, today: model.today, calendar: model.calendar,
                           metric: $model.reviewMetric, compact: compact, hasNote: hasNote) { date in
                model.openReviewDay(date, parentPeriod: .week, parentAnchor: model.reviewDate)
            }
        case .month:
            ReviewMonthGrid(days: days, anchor: model.reviewDate, today: model.today,
                            calendar: model.calendar, metric: $model.reviewMetric,
                            compact: compact, stacked: stacked, hasNote: hasNote) { date in
                model.openReviewDay(date, parentPeriod: .month, parentAnchor: model.reviewDate)
            }
        case .day:
            EmptyView()
        }
    }

    private func totals(days: [ReviewDay]) -> some View {
        ReviewTotalsView(days: days, today: model.today, metric: $model.reviewMetric,
                         isWeek: model.reviewPeriod == .week,
                         title: totalsTitle)
    }

    private var totalsTitle: String {
        if model.reviewPeriod == .week {
            return model.reviewWeekIsCurrent ? "本周至今" : "全周合计"
        }
        return model.reviewMonthIsCurrent ? "本月至今" : "全月合计"
    }

    private func reward(days: [ReviewDay], hasNote: @escaping (ReviewDay) -> Bool) -> some View {
        ReviewRewardView(days: days, today: model.today, calendar: model.calendar,
                         metric: model.reviewMetric, isWeek: model.reviewPeriod == .week,
                         hasNote: hasNote) { date in
            model.openReviewDay(date, parentPeriod: model.reviewPeriod, parentAnchor: model.reviewDate)
        }
    }
}


private func reviewMonthDayTitle(_ date: LocalDate) -> String {
    "\(date.month) 月 \(date.day) 日"
}

private func reviewRangeTitle(_ start: LocalDate, _ end: LocalDate) -> String {
    if start.month == end.month, start.year == end.year {
        return "\(start.month) 月 \(start.day) 日 – \(end.day) 日"
    }
    return "\(start.month) 月 \(start.day) 日 – \(end.month) 月 \(end.day) 日"
}

// MARK: - Period tabs

private struct ReviewPeriodTabs: View {
    let selection: ReviewPeriod
    let onSelect: (ReviewPeriod) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ReviewPeriod.allCases) { period in
                Button {
                    withAnimation(ReviewTheme.transition) { onSelect(period) }
                } label: {
                    Text(period.title)
                        .font(.system(size: 13, weight: selection == period ? .semibold : .medium))
                        .foregroundStyle(selection == period ? ReviewTheme.ink : ReviewTheme.mid)
                        .frame(width: 43, height: 26)
                        .background {
                            if selection == period {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.14) : ReviewTheme.paper)
                                    .shadow(color: ReviewTheme.shadow, radius: 3, y: 1)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == period ? .isSelected : [])
            }
        }
        .padding(2)
        .background(ReviewTheme.glass, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Records

struct ReviewRecordsView: View {
    let day: ReviewDay?
    let isToday: Bool
    @Binding var hoveredMetric: ReviewMetric?
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(isToday ? "今日记录" : "当日记录")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(ReviewTheme.ink)
                Spacer()
                Button {
                    model.openReviewDetail(.all)
                } label: {
                    HStack(spacing: 4) {
                        Text("全部明细")
                            .font(.system(size: 12, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(ReviewTheme.cta)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
            }
            .padding(.leading, 7)
            .padding(.bottom, 5)

            VStack(spacing: 0) {
                ForEach(Array(ReviewMetric.allCases.enumerated()), id: \.element) { index, metric in
                    if index > 0 {
                        Rectangle()
                            .fill(ReviewTheme.rule)
                            .frame(height: 1)
                            .padding(.horizontal, 7)
                    }
                    ReviewMetricRow(day: day, metric: metric, isHovered: hoveredMetric == metric) {
                        model.openReviewDetail(.metric(metric))
                    }
                    .onHover { inside in
                        if inside {
                            hoveredMetric = metric
                        } else if hoveredMetric == metric {
                            hoveredMetric = nil
                        }
                    }
                }
            }
        }
    }
}

private struct ReviewMetricRow: View {
    let day: ReviewDay?
    let metric: ReviewMetric
    let isHovered: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var value: Int? { day?.value(for: metric) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                chip
                Text(metric.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(ReviewTheme.ink)
                    .lineLimit(1)
                if let value {
                    pictogram(value: value)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 4)
                }
                valueView
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ReviewTheme.faint.opacity(0.6))
                    .frame(width: 10)
            }
            .padding(.horizontal, 7)
            .frame(height: 55)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isHovered ? metric.inkColor.opacity(colorScheme == .dark ? 0.14 : 0.08) : Color.clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(metric.title)，\(ReviewFormat.rowValue(value, metric: metric))")
        .help(metric.contextText(for: day ?? emptyDay))
    }

    private var emptyDay: ReviewDay {
        ReviewDay(date: LocalDate(validating: "2000-01-01"), values: [])
    }

    private var chip: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(metric.inkColor.opacity(value == nil ? 0.08 : 0.12))
            Image(systemName: metric.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(metric.inkColor.opacity(value == nil ? 0.6 : 1))
        }
        .frame(width: 32, height: 32)
    }

    @ViewBuilder
    private func pictogram(value: Int) -> some View {
        switch metric {
        case .tasks:
            tasksDots
        case .focus:
            focusBars
        case .training:
            trainingBars
        case .meals:
            mealLabels
        case .water:
            waterDrops
        case .game:
            gameBar(value: value)
        }
    }

    private var tasksDots: some View {
        let markers = Array((day?.taskMarkers ?? []).prefix(8))
        return HStack(spacing: 4) {
            ForEach(markers) { marker in
                ZStack {
                    if marker.isCompleted {
                        Circle().fill(metric.inkColor)
                        Image(systemName: "checkmark")
                            .font(.system(size: 6.5, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle().stroke(metric.inkColor.opacity(0.45), lineWidth: 1.4)
                    }
                }
                .frame(width: 14, height: 14)
                .help(marker.isCompleted ? "\(marker.title) · 已完成" : "\(marker.title) · 待办")
            }
            if (day?.taskMarkers.count ?? 0) > 8 {
                Text("+\((day?.taskMarkers.count ?? 0) - 8)")
                    .font(.system(size: 10))
                    .foregroundStyle(ReviewTheme.mid)
            }
        }
    }

    private var focusBars: some View {
        let entries = Array((day?.focusEntries ?? []).prefix(8))
        return HStack(spacing: 4) {
            ForEach(entries) { entry in
                let length = CGFloat(max(1, min(50, entry.minutes)))
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(metric.inkColor.opacity(0.53 + 0.47 * min(1, length / 50)))
                    .frame(width: max(5, length * 0.57), height: 12)
                    .help("\(entry.title) · \(entry.minutes) 分钟")
            }
        }
    }

    private var trainingBars: some View {
        let entries = Array((day?.trainingEntries ?? []).filter { $0.doneSets > 0 }.prefix(6))
        return HStack(alignment: .center, spacing: 5) {
            ForEach(entries) { entry in
                HStack(spacing: 2) {
                    ForEach(0..<min(entry.doneSets, 12), id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(metric.inkColor)
                            .frame(width: 4, height: 14)
                    }
                }
                .help("\(entry.exerciseName) · 已做 \(entry.doneSets) 组")
            }
        }
    }

    private var mealLabels: some View {
        let entries = Array((day?.mealEntries ?? []).prefix(4))
        return HStack(spacing: 4) {
            ForEach(entries) { entry in
                Text(String(entry.mealType.text.prefix(1)))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(metric.deepColor)
                    .frame(width: 21, height: 21)
                    .background(metric.inkColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                    .help("\(entry.mealType.text)：\(entry.detailText)")
            }
        }
    }

    private var waterDrops: some View {
        let entries = Array((day?.waterEntries ?? []).prefix(8))
        return HStack(spacing: 3) {
            ForEach(entries) { entry in
                Image(systemName: "drop.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(metric.inkColor)
                    .frame(width: 13, height: 16)
                    .help("\(entry.ml) mL" + (entry.timeMinute.map { " · \(ReviewFormat.clockText($0))" } ?? ""))
            }
        }
    }

    private func gameBar(value: Int) -> some View {
        let budget = day?.gameBudgetMinutes
        let fraction: CGFloat
        if let budget {
            if budget <= 0 {
                fraction = value > 0 ? 1 : 0
            } else {
                fraction = min(1, CGFloat(value) / CGFloat(budget))
            }
        } else {
            fraction = 0
        }
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(ReviewTheme.track)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(metric.inkColor.opacity(0.72))
                .frame(width: 87 * fraction)
        }
        .frame(width: 87, height: 8)
        .help(budget == nil ? "当天未设置预算" : "当天预算 \(budget ?? 0) 分钟")
    }

    private var valueView: some View {
        Group {
            if let value {
                ReviewMeasureText(value: value, metric: metric)
            } else {
                Text("暂无记录")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(ReviewTheme.faint)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityHidden(true)
    }
}

/// Right-aligned figures with 20pt numerals and 12.5pt units.
struct ReviewMeasureText: View {
    let value: Int
    let metric: ReviewMetric
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            switch metric {
            case .tasks:
                number("\(value)"); unit("项")
            case .training:
                number("\(value)"); unit("组")
            case .meals:
                number("\(value)"); unit("餐")
            case .water:
                number(ReviewFormat.number(value)); unit("mL")
            case .game:
                number("\(value)"); unit("分钟")
            case .focus:
                if value >= 60 {
                    let hours = value / 60
                    let mins = value % 60
                    number("\(hours)"); unit("小时")
                    if mins > 0 { number("\(mins)"); unit("分") }
                } else {
                    number("\(value)"); unit("分钟")
                }
            }
        }
        .foregroundStyle(ReviewTheme.ink)
    }

    private func number(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 20, weight: .semibold))
            .monospacedDigit()
            .tracking(-0.3)
    }

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .regular))
            .foregroundStyle(ReviewTheme.mid)
    }
}

// MARK: - Timeline

struct ReviewTimelineView: View {
    let day: ReviewDay?
    let onOpenTimeDetail: () -> Void
    let onOpenMetric: (ReviewMetric) -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var events: [TimelineEvent] {
        guard let day else { return [] }
        var items: [TimelineEvent] = []
        for entry in day.focusEntries where entry.endMinute > 420 && entry.startMinute < 1320 {
            items.append(TimelineEvent(id: entry.id, metric: .focus, title: entry.title,
                                       startMinute: entry.startMinute, endMinute: entry.endMinute,
                                       minutes: entry.minutes, isLive: entry.isLive))
        }
        for entry in day.entertainmentEntries {
            guard let start = entry.startMinute, let end = entry.endMinute,
                  end > 420, start < 1320 else { continue }
            items.append(TimelineEvent(id: entry.id, metric: .game, title: entry.label,
                                       startMinute: start, endMinute: end,
                                       minutes: entry.minutes, isLive: entry.isLive))
        }
        return items.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
    }

    private var unplacedMinutes: Int {
        (day?.entertainmentEntries ?? [])
            .filter { $0.startMinute == nil }
            .reduce(0) { $0 + $1.minutes }
    }

    private var hasAnyTimelineItem: Bool {
        !events.isEmpty || unplacedMinutes > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(ReviewTheme.rule)
                .frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("一天的节奏")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(ReviewTheme.ink)
                HStack(spacing: 5) {
                    Circle().fill(ReviewMetric.focus.inkColor).frame(width: 6, height: 6)
                    Text("专注").font(.system(size: 11.5)).foregroundStyle(ReviewTheme.mid)
                }
                HStack(spacing: 5) {
                    Circle().fill(ReviewMetric.game.inkColor).frame(width: 6, height: 6)
                    Text("娱乐").font(.system(size: 11.5)).foregroundStyle(ReviewTheme.mid)
                }
                Spacer()
                Button(action: onOpenTimeDetail) {
                    HStack(spacing: 4) {
                        Text("时间明细")
                            .font(.system(size: 12, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(hasAnyTimelineItem ? ReviewTheme.cta : ReviewTheme.faint.opacity(0.4))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(events.isEmpty && unplacedMinutes == 0)
            }
            .padding(.horizontal, 7)

            if events.isEmpty && unplacedMinutes == 0 {
                Text("这天暂无计时记录")
                    .font(.system(size: 12.5))
                    .foregroundStyle(ReviewTheme.faint)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
            } else if events.isEmpty {
                Text("补记了 \(unplacedMinutes) 分钟，未记录开始时刻")
                    .font(.system(size: 12.5))
                    .foregroundStyle(ReviewTheme.faint)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
            } else {
                timeline
                if unplacedMinutes > 0 {
                    Text("另有补记 \(unplacedMinutes) 分钟，未记录开始时刻")
                        .font(.system(size: 11))
                        .foregroundStyle(ReviewTheme.faint)
                        .padding(.leading, 19)
                }
            }
        }
        .padding(.horizontal, 1)
    }

    private var timeline: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let inset: CGFloat = 12
                    let strip = CGRect(x: inset, y: 0, width: max(0, size.width - inset * 2), height: 39)
                    for j in 0...90 {
                        let x = strip.minX + strip.width * CGFloat(j) / 90
                        let height: CGFloat = j % 6 == 0 ? 23 : (j % 3 == 0 ? 17 : 13)
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 19.5 - height / 2))
                        path.addLine(to: CGPoint(x: x, y: 19.5 + height / 2))
                        let color = j % 3 == 0 ? ReviewTheme.separator : ReviewTheme.rule
                        context.stroke(path, with: .color(color),
                                       lineWidth: j % 6 == 0 ? 1.25 : 1)
                    }
                }
                .frame(height: 39)

                GeometryReader { geo in
                    let inset: CGFloat = 12
                    let width = max(0, geo.size.width - inset * 2)
                    ForEach(events) { event in
                        let start = CGFloat(max(420, event.startMinute) - 420)
                        let end = CGFloat(min(1320, max(event.startMinute, event.endMinute)) - 420)
                        let x = inset + width * start / 900 + width * (end - start) / 900 / 2
                        let w = max(5, width * (end - start) / 900)
                        TimelineSpan(event: event, width: w) {
                            onOpenMetric(event.metric)
                        }
                        .position(x: x, y: 19.5)
                    }
                }
            }
            .frame(height: 39)

            GeometryReader { geo in
                let inset: CGFloat = 12
                let width = max(0, geo.size.width - inset * 2)
                ForEach(0..<6, id: \.self) { j in
                    let minute = 420 + j * 180
                    let x = inset + width * CGFloat(j) / 5
                    Text(ReviewFormat.clockText(minute))
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(ReviewTheme.faint)
                        .monospacedDigit()
                        .position(x: x, y: 10)
                }
            }
            .frame(height: 20)
        }
        .padding(.horizontal, 1)
    }
}

private struct TimelineEvent: Identifiable {
    let id: String
    let metric: ReviewMetric
    let title: String
    let startMinute: Int
    let endMinute: Int
    let minutes: Int
    let isLive: Bool
}

private struct TimelineSpan: View {
    let event: TimelineEvent
    let width: CGFloat
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(colors: [event.metric.inkColor.opacity(0.68),
                                               event.metric.inkColor],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: hovered ? 35 : 29)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("\(event.title) · \(ReviewFormat.clockText(event.startMinute))–\(ReviewFormat.clockText(event.endMinute)) · \(event.minutes) 分钟")
    }
}
