import AppKit
import DayCore
import SwiftUI

/// The flower letter. The paper is a native gradient and the flower is drawn
/// with Core Graphics by `ReviewFlowerRenderer`; no screenshot is embedded.
struct ReviewLetterCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: ReviewDay?
    let isToday: Bool
    @Binding var hoveredMetric: ReviewMetric?
    let compact: Bool
    @Binding var showEditor: Bool
    @Binding var showLegend: Bool

    @State private var bloomScale: CGFloat = 1
    @State private var bloomRotation: Double = 0
    @State private var sparkProgress: Double = 0
    @FocusState private var focusedField: AppModel.ReviewPromptField?

    private var flowerSize: CGFloat { compact ? 190 : 224 }
    private var headerLabel: String {
        if let hoveredMetric { return hoveredMetric.title }
        if isToday { return "今日花笺" }
        guard let day else { return "今日花笺" }
        return "\(day.date.chineseShort)的花笺"
    }
    private var story: ReviewStory {
        ReviewStoryBuilder.story(day: day, review: model.review, selected: hoveredMetric,
                                 isToday: isToday)
    }
    private var hasNote: Bool {
        guard let review = model.review else { return false }
        return !review.isEmpty
    }
    private var flowerOffset: Int {
        guard let day else { return 0 }
        return day.date.days(until: model.today, calendar: model.calendar)
    }

    var body: some View {
        ZStack(alignment: .top) {
            paper
            Group {
                if showEditor {
                    editor
                        .transition(flipTransition(insertion: true))
                } else {
                    front
                        .transition(flipTransition(insertion: false))
                }
            }
            if showLegend && !showEditor {
                legend
                    .padding(.horizontal, 14)
                    .padding(.top, 43)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 368)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(ReviewTheme.darkInnerLine, lineWidth: 1)
        }
        .animation(ReviewTheme.flip, value: showEditor)
        .animation(ReviewTheme.transition, value: showLegend)
        .onChange(of: showEditor) { _, editing in
            if editing && !reduceMotion {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    focusedField = .done
                }
            } else if !editing {
                focusedField = nil
            }
        }
        .onChange(of: model.reviewDate) { _, _ in
            sparkProgress = 0
            bloomScale = 1
            bloomRotation = 0
        }
        .onExitCommand {
            if showEditor {
                model.stashReviewDraft()
                withAnimation(ReviewTheme.flip) { showEditor = false }
            } else if showLegend {
                withAnimation(ReviewTheme.transition) { showLegend = false }
            }
        }
    }

    private func draftBinding(_ field: AppModel.ReviewPromptField) -> Binding<String> {
        Binding(get: {
            switch field {
            case .done: return model.reviewDraft.done
            case .interrupted: return model.reviewDraft.interrupted
            case .tomorrow: return model.reviewDraft.tomorrow
            }
        }, set: { newValue in
            model.setReviewDraftField(field, value: newValue)
        })
    }

    /// TextEditor is backed by an NSTextView. Do not commit while a Chinese
    /// input method still has uncommitted marked text.
    private var isComposingText: Bool {
        (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() ?? false
    }

    // MARK: Paper and content

    private var paper: some View {
        ZStack {
            LinearGradient(
                colors: [ReviewTheme.d("#eef6ff", "#202735"),
                         ReviewTheme.d("#f4f1ff", "#282539"),
                         ReviewTheme.d("#fff7f3", "#302831")],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [ReviewTheme.d("#dfeeff", "#202e4a"), ReviewTheme.d("#dfeeff00", "#202e4a00")],
                center: UnitPoint(x: 0.13, y: 0.22), startRadius: 0, endRadius: 300
            )
            RadialGradient(
                colors: [ReviewTheme.d("#ffedf0", "#3f2837"), ReviewTheme.d("#ffedf000", "#3f283700")],
                center: UnitPoint(x: 0.96, y: 0.64), startRadius: 0, endRadius: 290
            )
            RadialGradient(
                colors: [ReviewTheme.d("#fdf6e8", "#322d2b"), ReviewTheme.d("#fdf6e800", "#322d2b00")],
                center: UnitPoint(x: 0.25, y: 0.96), startRadius: 0, endRadius: 230
            )
        }
    }

    private var front: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ReviewTheme.lilac)
                Text(headerLabel)
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(0.25)
                    .foregroundStyle(ReviewTheme.d("#3b526d", "#e1eaff"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                Button {
                    withAnimation(ReviewTheme.transition) { showLegend.toggle() }
                } label: {
                    Image(systemName: showLegend ? "xmark.circle" : "info.circle")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(ReviewTheme.mid)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(showLegend ? "关闭图例" : "花瓣图例")
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .frame(height: 42)

            Spacer(minLength: 0)
            ZStack {
                ReviewFlowerWithHits(
                    values: day?.values ?? [],
                    dateOffset: flowerOffset,
                    selectedPetal: hoveredMetric?.rawValue ?? -1,
                    hasNote: hasNote,
                    size: flowerSize,
                    hoveredMetric: $hoveredMetric,
                    onTap: { metric in
                        model.openReviewDetail(.metric(metric))
                    }
                )
                .scaleEffect(bloomScale)
                .rotationEffect(.degrees(bloomRotation))
                ReviewSparkles(progress: sparkProgress)
                    .frame(width: flowerSize, height: flowerSize)
            }
            .frame(width: flowerSize, height: flowerSize)
            .id(day?.date)
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
            .animation(ReviewTheme.day, value: day?.date)
            Spacer(minLength: 0)

            VStack(spacing: 5) {
                Text(story.line)
                    .font(.system(size: compact ? 17 : 19, weight: .semibold))
                    .tracking(-0.35)
                    .foregroundStyle(ReviewTheme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                Text(story.detail)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(ReviewTheme.mid)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 76)
            .padding(.horizontal, 18)
            .padding(.bottom, compact ? 14 : 20)
        }
    }

    // MARK: Editor

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "pencil.line")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ReviewTheme.lilac)
                Text("每日复盘")
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(0.25)
                    .foregroundStyle(ReviewTheme.d("#3b526d", "#e1eaff"))
                Spacer()
                Text("\(model.reviewDate.chineseShort) · 选填")
                    .font(.system(size: 12))
                    .foregroundStyle(ReviewTheme.mid)
            }
            .padding(.bottom, 2)

            promptField(title: "今天完成了什么？", placeholder: "哪怕只是一件小事",
                        value: draftBinding(.done), field: .done)
            promptField(title: "什么打断了计划？", placeholder: "可以留空",
                        value: draftBinding(.interrupted), field: .interrupted)
            promptField(title: "明天最重要的一件事？", placeholder: "可写下一步，也可以留空",
                        value: draftBinding(.tomorrow), field: .tomorrow)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Button("清空") {
                    model.clearReviewDraft()
                    focusedField = .done
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ReviewTheme.mid)
                .padding(.horizontal, 6)
                .frame(height: 28)
                .help("清空当前草稿，保存后才会删除这天的复盘")

                Spacer(minLength: 0)

                Button("取消") {
                    model.cancelReviewDraft()
                    showEditor = false
                }
                .buttonStyle(ReviewPillButtonStyle(kind: .secondary, height: 29))
                Button("保存复盘") {
                    guard !isComposingText else { return }
                    if model.saveReviewDraft() {
                        showEditor = false
                        if !reduceMotion {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                                playBloom()
                            }
                        }
                    }
                }
                .buttonStyle(ReviewPillButtonStyle(kind: .primary, height: 29))
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 17)
        .padding(.bottom, 16)
    }

    private func promptField(title: String, placeholder: String,
                             value: Binding<String>,
                             field: AppModel.ReviewPromptField) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ReviewTheme.ink)
            ZStack(alignment: .topLeading) {
                TextEditor(text: value)
                    .font(.system(size: 13))
                    .foregroundStyle(ReviewTheme.ink)
                    .scrollContentBackground(.hidden)
                    .focused($focusedField, equals: field)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                    .frame(height: 58)
                    .background(ReviewTheme.paper, in: RoundedRectangle(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(ReviewTheme.separator, lineWidth: 1)
                    }
                if value.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 13))
                        .foregroundStyle(ReviewTheme.faint)
                        .padding(.top, 8)
                        .padding(.leading, 8)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    // MARK: Legend

    private var legend: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("一片花瓣，一类记录")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ReviewTheme.ink)
            Text("花瓣和对应的记录图标同色。点花瓣看明细，留白表示当天没有这类记录。")
                .font(.system(size: 13))
                .foregroundStyle(ReviewTheme.mid)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3),
                      alignment: .leading, spacing: 1) {
                ForEach(ReviewMetric.allCases) { metric in
                    Button {
                        model.openReviewDetail(.metric(metric))
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(metric.inkColor).frame(width: 8, height: 8)
                            Text(metric.shortTitle)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(ReviewTheme.ink)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 27)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(ReviewTheme.paper, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(ReviewTheme.line, lineWidth: 1)
        }
        .frame(maxWidth: 300, alignment: .leading)
        .shadow(color: ReviewTheme.legendShadow, radius: 14, y: 6)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: Animation helpers

    private func flipTransition(insertion: Bool) -> AnyTransition {
        let active = CardFlipModifier(angle: insertion ? 80 : -80, scale: 0.95, opacity: 0)
        let identity = CardFlipModifier(angle: 0, scale: 1, opacity: 1)
        return insertion
            ? .asymmetric(insertion: .modifier(active: active, identity: identity),
                          removal: .modifier(active: CardFlipModifier(angle: -80, scale: 0.95, opacity: 0),
                                             identity: identity))
            : .asymmetric(insertion: .modifier(active: CardFlipModifier(angle: 80, scale: 0.95, opacity: 0),
                                               identity: identity),
                          removal: .modifier(active: identity, identity: identity))
    }

    private func playBloom() {
        bloomScale = 0.86
        bloomRotation = -8
        withAnimation(.easeOut(duration: 0.26)) {
            bloomScale = 1.03
            bloomRotation = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.easeInOut(duration: 0.37)) {
                bloomScale = 1
                bloomRotation = 0
            }
        }
        sparkProgress = 0
        withAnimation(ReviewTheme.sparks) { sparkProgress = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            sparkProgress = 0
        }
    }
}

// MARK: - Flower with hit areas

struct ReviewFlowerWithHits: View {
    let values: [Int?]
    let dateOffset: Int
    let selectedPetal: Int
    let hasNote: Bool
    let size: CGFloat
    @Binding var hoveredMetric: ReviewMetric?
    let onTap: (ReviewMetric) -> Void

    var body: some View {
        ZStack {
            ReviewFlower(values: values, dateOffset: dateOffset, selectedPetal: selectedPetal,
                         hasNote: hasNote, mini: false, pixels: 710)
                .frame(width: size, height: size)
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let diameter = ReviewFlowerHitGeometry.diameter(side: side)
                ZStack {
                    ForEach(ReviewMetric.allCases) { metric in
                        let offset = ReviewFlowerHitGeometry.offset(for: metric, side: side)
                        // Offset keeps each hit target at its natural diameter.
                        // `.position` made every child fill the ZStack, so the
                        // last petal (game) silently covered the other five.
                        Button {
                            onTap(metric)
                        } label: {
                            Color.clear
                                .frame(width: diameter, height: diameter)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .offset(x: offset.width, y: offset.height)
                        .onHover { inside in
                            if inside {
                                hoveredMetric = metric
                            } else if hoveredMetric == metric {
                                hoveredMetric = nil
                            }
                        }
                        .accessibilityLabel("\(metric.title)花瓣")
                        .help(hoverHelp(metric))
                    }
                }
                // Offset children keep their own diameter; pin the stack to the
                // full flower so those offsets are measured from the flower center.
                .frame(width: side, height: side)
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .onHover { inside in
            if !inside && hoveredMetric != nil {
                hoveredMetric = nil
            }
        }
    }

    private func hoverHelp(_ metric: ReviewMetric) -> String {
        let value = metric.rawValue < values.count ? values[metric.rawValue] : nil
        if let value {
            return "\(metric.title)：\(ReviewFormat.rowValue(value, metric: metric))"
        }
        return "\(metric.title)：暂无记录"
    }
}

// MARK: - Sparkles

struct ReviewSparkles: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<6, id: \.self) { index in
                    let angle = Double(index) * 60 * .pi / 180 + 0.35
                    let distance = side * (0.38 + Double(index % 3) * 0.035) * progress
                    FourPointStar()
                        .fill(Color.white.opacity(progress > 0 ? 0.9 : 0))
                        .frame(width: index % 2 == 0 ? 11 : 7, height: index % 2 == 0 ? 11 : 7)
                        .scaleEffect(0.3 + 0.7 * progress)
                        .position(x: side / 2 + cos(angle) * distance,
                                  y: side / 2 + sin(angle) * distance)
                        .opacity(progress > 0 ? max(0, 1 - progress * 0.82) : 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct FourPointStar: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [
            (0.50, 0.00), (0.61, 0.37), (1.00, 0.50), (0.62, 0.60),
            (0.50, 1.00), (0.38, 0.62), (0.00, 0.50), (0.38, 0.38)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let value = CGPoint(x: rect.minX + point.0 * rect.width,
                                y: rect.minY + point.1 * rect.height)
            if index == 0 { path.move(to: value) } else { path.addLine(to: value) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Shared styles

struct CardFlipModifier: ViewModifier {
    let angle: Double
    let scale: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            .scaleEffect(scale)
            .opacity(opacity)
    }
}

enum ReviewPillKind {
    case primary
    case secondary
}

struct ReviewPillButtonStyle: ButtonStyle {
    let kind: ReviewPillKind
    var height: CGFloat = 30

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(kind == .primary ? Color.white : ReviewTheme.ink)
            .padding(.horizontal, 13)
            .frame(height: height)
            .background {
                if kind == .primary {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ReviewTheme.cta)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(ReviewTheme.paper)
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(ReviewTheme.line, lineWidth: 1)
                        }
                }
            }
            .opacity(configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension ReviewTheme {
    static let darkInnerLine = d("#b4cae52b", "#e4efff12")
}
