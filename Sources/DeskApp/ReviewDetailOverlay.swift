import DayCore
import SwiftUI

/// A single-dimmed modal layer used by “全部明细”, a metric detail and
/// “时间明细”. All rows are generated from the live ReviewDay model.
struct ReviewDetailOverlay: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            ReviewTheme.darkOverlay
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { model.closeReviewDetail() }

            card
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .center)),
                    removal: .opacity
                ))
        }
        .onExitCommand { model.closeReviewDetail() }
        .animation(ReviewTheme.transition, value: model.reviewDetailTarget)
    }

    private var target: ReviewDetailTarget { model.reviewDetailTarget ?? .all }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            switch target {
            case .all:
                allList
            case .metric(let metric):
                metricDetail(metric)
            case .time:
                timeDetail
            }
        }
        .padding(.horizontal, 23)
        .padding(.top, 20)
        .padding(.bottom, 20)
        .frame(width: 418)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(ReviewTheme.paper)
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(ReviewTheme.line.opacity(0.6), lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 28, y: 14)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(titleText)
                .font(.system(size: 19, weight: .semibold))
                .tracking(-0.2)
                .foregroundStyle(ReviewTheme.ink)
                .lineLimit(1)
            Spacer()
            Button {
                model.closeReviewDetail()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ReviewTheme.mid)
                    .frame(width: 29, height: 29)
                    .background(ReviewTheme.glass, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("关闭")
            .accessibilityLabel("关闭明细")
        }
        .padding(.bottom, 16)
    }

    private var titleText: String {
        let date = "\(model.reviewDate.month)月\(model.reviewDate.day)日"
        switch target {
        case .all: return "\(date) · 记录明细"
        case .metric(let metric): return "\(date) · \(metric.title)"
        case .time: return "\(date) · 时间明细"
        }
    }

    // MARK: All

    private var allList: some View {
        let day = model.reviewDay
        return VStack(spacing: 0) {
                ForEach(Array(ReviewMetric.allCases.enumerated()), id: \.element) { index, metric in
                    if index > 0 {
                        Rectangle().fill(ReviewTheme.rule).frame(height: 1)
                    }
                    Button {
                        model.openReviewDetail(.metric(metric))
                    } label: {
                        HStack(spacing: 10) {
                            ReviewMetricChip(metric: metric, active: true)
                            Text(metric.title)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(ReviewTheme.ink)
                            Spacer()
                            Text(ReviewFormat.rowValue(day?.value(for: metric), metric: metric))
                                .font(.system(size: 14, weight: day?.value(for: metric) == nil ? .regular : .medium))
                                .monospacedDigit()
                                .foregroundStyle(day?.value(for: metric) == nil ? ReviewTheme.faint : ReviewTheme.ink)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(ReviewTheme.faint.opacity(0.65))
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("查看\(metric.title)明细")
                }
        }
    }

    // MARK: Metric detail

    private func metricDetail(_ metric: ReviewMetric) -> some View {
        let day = model.reviewDay
        let rows = detailRows(metric: metric, day: day)
        return VStack(alignment: .leading, spacing: 0) {
            summaryStrip(metric: metric, day: day)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    if rows.isEmpty {
                        emptyRow(metric)
                    } else {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 {
                                Rectangle().fill(ReviewTheme.rule).frame(height: 1)
                            }
                            ReviewDetailRow(row: row)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: rows.isEmpty ? 160 : min(CGFloat(rows.count) * 54, 286))

            if metric == .focus || metric == .game {
                HStack(spacing: 8) {
                    Spacer()
                    Button("查看时间明细") { model.openReviewDetail(.time) }
                        .buttonStyle(ReviewPillButtonStyle(kind: .secondary))
                    Button("查看全部记录") { model.openReviewDetail(.all) }
                        .buttonStyle(ReviewPillButtonStyle(kind: .secondary))
                }
                .padding(.top, 12)
            } else {
                HStack {
                    Spacer()
                    Button("查看全部记录") { model.openReviewDetail(.all) }
                        .buttonStyle(ReviewPillButtonStyle(kind: .secondary))
                }
                .padding(.top, 12)
            }
        }
    }

    private func summaryStrip(metric: ReviewMetric, day: ReviewDay?) -> some View {
        let stats = summaryText(metric: metric, day: day)
        return HStack(spacing: 10) {
            ReviewMetricChip(metric: metric, active: true)
            Text(stats.left)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ReviewTheme.ink)
            Spacer()
            Text(stats.right)
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(ReviewTheme.ink)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(metric.inkColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func summaryText(metric: ReviewMetric, day: ReviewDay?) -> (left: String, right: String) {
        let value = day?.value(for: metric)
        let right = ReviewFormat.rowValue(value, metric: metric)
        let left: String
        switch metric {
        case .tasks:
            let completed = day?.taskMarkers.filter(\.isCompleted).count ?? 0
            left = "\(day?.taskMarkers.count ?? 0) 项任务，完成 \(completed) 项"
        case .focus:
            left = "\(day?.focusEntries.count ?? 0) 段专注"
        case .training:
            left = "\(day?.trainingEntries.count ?? 0) 个动作"
        case .meals:
            left = "\(day?.mealEntries.count ?? 0) 餐"
        case .water:
            left = "\(day?.waterEntries.count ?? 0) 次饮水"
        case .game:
            left = "\(day?.entertainmentEntries.count ?? 0) 段时间"
        }
        return (left, right)
    }

    private func emptyRow(_ metric: ReviewMetric) -> some View {
        VStack(spacing: 8) {
            Image(systemName: metric.symbolName)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(metric.inkColor.opacity(0.55))
            Text("暂无记录")
                .font(.system(size: 13))
                .foregroundStyle(ReviewTheme.faint)
            Text("这一项还没有可以展开的明细。")
                .font(.system(size: 11.5))
                .foregroundStyle(ReviewTheme.faint.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 160)
    }

    private func detailRows(metric: ReviewMetric, day: ReviewDay?) -> [ReviewDetailItem] {
        guard let day else { return [] }
        var result: [ReviewDetailItem] = []
        switch metric {
        case .tasks:
            for marker in day.taskMarkers {
                result.append(ReviewDetailItem(metric: metric, title: marker.title,
                                               subtitle: marker.isCompleted ? "已完成" : "待办",
                                               value: "", time: nil))
            }
        case .focus:
            for entry in day.focusEntries.sorted(by: { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }) {
                result.append(ReviewDetailItem(metric: .focus, title: entry.title,
                                               subtitle: entry.isLive ? "进行中" : "\(ReviewFormat.clockText(entry.startMinute)) – \(ReviewFormat.clockText(entry.endMinute))",
                                               value: "\(entry.minutes) 分钟", time: entry.startMinute))
            }
        case .training:
            for entry in day.trainingEntries {
                result.append(ReviewDetailItem(metric: .training, title: entry.exerciseName,
                                               subtitle: entry.detailText,
                                               value: "\(entry.doneSets) 组", time: nil))
            }
        case .meals:
            for entry in day.mealEntries {
                let sub = entry.timeMinute.map { "\(entry.mealType.text) · \(ReviewFormat.clockText($0))" } ?? entry.mealType.text
                result.append(ReviewDetailItem(metric: .meals, title: entry.foods.isEmpty ? "未填写食物" : entry.detailText,
                                               subtitle: sub, value: "1 餐", time: entry.timeMinute))
            }
        case .water:
            for entry in day.waterEntries {
                result.append(ReviewDetailItem(metric: .water, title: "饮水",
                                               subtitle: entry.timeMinute.map { ReviewFormat.clockText($0) } ?? "未记录时间",
                                               value: "\(ReviewFormat.number(entry.ml)) mL", time: entry.timeMinute))
            }
        case .game:
            for entry in day.entertainmentEntries {
                let sub: String
                if let start = entry.startMinute, let end = entry.endMinute {
                    sub = entry.isLive ? "进行中 · 从 \(ReviewFormat.clockText(start)) 开始"
                        : "\(ReviewFormat.clockText(start)) – \(ReviewFormat.clockText(end))"
                } else {
                    sub = "补记 · 未记录开始时刻"
                }
                result.append(ReviewDetailItem(metric: .game, title: entry.label, subtitle: sub,
                                               value: "\(entry.minutes) 分钟", time: entry.startMinute))
            }
        }
        return result
    }

    // MARK: Time detail

    private var timeDetail: some View {
        let day = model.reviewDay
        let focus = (day?.focusEntries ?? []).map { entry in
            ReviewDetailItem(metric: .focus, title: entry.title,
                             subtitle: "\(ReviewFormat.clockText(entry.startMinute)) – \(ReviewFormat.clockText(entry.endMinute))",
                             value: "\(entry.minutes) 分钟", time: entry.startMinute)
        }
        let game = (day?.entertainmentEntries ?? []).compactMap { entry -> ReviewDetailItem? in
            guard let start = entry.startMinute, let end = entry.endMinute else { return nil }
            return ReviewDetailItem(metric: .game, title: entry.label,
                                    subtitle: "\(ReviewFormat.clockText(start)) – \(ReviewFormat.clockText(end))",
                                    value: "\(entry.minutes) 分钟", time: start)
        }
        let items = (focus + game).sorted { ($0.time ?? 0, $0.title) < ($1.time ?? 0, $1.title) }
        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    if items.isEmpty {
                        emptyRow(.focus)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            if index > 0 {
                                Rectangle().fill(ReviewTheme.rule).frame(height: 1)
                            }
                            ReviewDetailRow(row: item)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: items.isEmpty ? 160 : min(CGFloat(items.count) * 54, 310))

            Text("只显示实际计时的片段，空白时段没有计时记录。")
                .font(.system(size: 11.5))
                .foregroundStyle(ReviewTheme.faint)
                .padding(.top, 14)
        }
    }
}

private struct ReviewDetailItem {
    let metric: ReviewMetric
    let title: String
    let subtitle: String
    let value: String
    let time: Int?
}

private struct ReviewDetailRow: View {
    let row: ReviewDetailItem

    var body: some View {
        HStack(spacing: 10) {
            ReviewMetricChip(metric: row.metric, active: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ReviewTheme.ink)
                    .lineLimit(2)
                Text(row.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(ReviewTheme.faint)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if !row.value.isEmpty {
                Text(row.value)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(ReviewTheme.ink)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 7)
        .frame(minHeight: 54)
    }
}

struct ReviewMetricChip: View {
    let metric: ReviewMetric
    let active: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(metric.inkColor.opacity(active ? 0.12 : 0.10))
            Image(systemName: metric.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(metric.inkColor.opacity(active ? 1 : 0.85))
        }
        .frame(width: 29, height: 29)
    }
}
