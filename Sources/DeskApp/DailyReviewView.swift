import DayCore
import SwiftUI

/// A calm, free-form daily page. Stars come first, then the writing area, so
/// the day can be rated before the user starts putting it into words.
struct DailyReviewEditor: View {
    @EnvironmentObject private var model: AppModel
    @State private var rating: Int?
    @State private var content = ""
    @State private var editorFocused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(model.reviewDate.chineseFull)
                .font(.system(size: 13, weight: .semibold))

            ratingSection
            writingSection

            HStack(spacing: 12) {
                Button("清空") {
                    rating = nil
                    content = ""
                    model.saveReview(rating: nil, content: "")
                }
                .buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("保存复盘") {
                    model.saveReview(rating: rating, content: content)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.subtle, lineWidth: 1))
        .onAppear { sync() }
        .onChange(of: model.reviewDate) { _, _ in sync() }
        .onChange(of: model.review) { _, _ in sync() }
    }

    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("今天过得怎么样？")
                .font(.system(size: 13, weight: .medium))
            HStack(spacing: 16) {
                StarRatingView(rating: rating) { selected in
                    rating = ReviewRating.toggled(current: rating, selected: selected)
                }
                Text(rating.map { "\($0) / 5" } ?? "未评分")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(rating == nil ? Theme.tertiaryText : Theme.accent)
                    .contentTransition(.numericText())
                    .frame(minWidth: 54, alignment: .leading)
                Spacer()
                if rating != nil {
                    Text(ratingHint)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
    }

    private var writingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("写点什么")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Text("\(content.count) 字")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(Theme.tertiaryText)
            }
            PlainTextEditor(text: $content,
                            placeholder: "回看今天，给明天留一个锚点",
                            minHeight: 220, maxHeight: 420,
                            fontSize: 13,
                            isFocused: $editorFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: 250, maxHeight: 440)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.subtle, lineWidth: 1))
        }
    }

    private var ratingHint: String {
        switch rating ?? 0 {
        case 1: return "辛苦了，先照顾好自己"
        case 2: return "有点难，明天轻一点"
        case 3: return "平稳的一天"
        case 4: return "不错，记住这个感觉"
        default: return "很好的一天"
        }
    }

    private func sync() {
        rating = model.review?.rating
        content = model.review?.content ?? ""
    }
}

/// Douban-style stars: the filled prefix shows the current score, and the
/// number on the right is always the source of truth.
struct StarRatingView: View {
    let rating: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ReviewRating.range, id: \.self) { star in
                Button {
                    onSelect(star)
                } label: {
                    Image(systemName: star <= (rating ?? 0) ? "star.fill" : "star")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(star <= (rating ?? 0) ? Theme.star : Theme.tertiaryText.opacity(0.55))
                        .frame(width: 28, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(star) 星")
                .accessibilityLabel("\(star) 星")
            }
        }
    }
}

/// Saved reviews are shown both here and in 数据回顾. Clicking always opens
/// the standalone review page; this view never embeds a second editor.
struct SavedReviewsList: View {
    @EnvironmentObject private var model: AppModel
    var showsOpenAction = false
    var onSelect: ((LocalDate) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("已保存的复盘").font(.system(size: 17, weight: .semibold))
                Spacer()
                if showsOpenAction {
                    Button("去每日复盘") { model.openDailyReview(date: model.today) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                Text("\(model.savedReviews.count) 天")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.bottom, 8)

            if model.savedReviews.isEmpty {
                Text("还没有保存过复盘。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(model.savedReviews.prefix(30)), id: \.date) { item in
                    Button {
                        if let onSelect {
                            onSelect(item.date)
                        } else {
                            model.openDailyReview(date: item.date)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Text(item.date.chineseShort)
                                .font(.system(size: 11, weight: .medium))
                                .frame(width: 78, alignment: .leading)
                            VStack(alignment: .leading, spacing: 3) {
                                if let rating = item.rating {
                                    HStack(spacing: 2) {
                                        ForEach(1...rating, id: \.self) { _ in
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 8))
                                                .foregroundStyle(Theme.star)
                                        }
                                    }
                                }
                                Text(item.content.isEmpty ? "只打了分" : item.content)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    RowDivider()
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.subtle, lineWidth: 1))
        .onAppear { model.loadSavedReviews() }
    }
}
