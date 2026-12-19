import Foundation

/// A free-form daily note plus an optional one-to-five star rating.
///
/// The review deliberately stores the author's own words instead of three
/// fixed prompts. Rating is optional so a busy day can still keep a note, but
/// the UI always presents the stars first.
public struct DailyReview: Codable, Equatable, Sendable {
    public var date: LocalDate
    public var rating: Int?
    public var content: String
    public var done: String
    public var interrupted: String
    public var tomorrow: String
    public var updatedAt: Date

    public init(date: LocalDate,
                rating: Int? = nil,
                content: String = "",
                done: String = "",
                interrupted: String = "",
                tomorrow: String = "",
                updatedAt: Date) {
        self.date = date
        self.rating = ReviewRating.normalized(rating)
        self.content = content
        self.done = done
        self.interrupted = interrupted
        self.tomorrow = tomorrow
        self.updatedAt = updatedAt
    }

    public var isEmpty: Bool {
        rating == nil
            && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && done.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && interrupted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && tomorrow.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var ratingText: String {
        guard let rating else { return "未评分" }
        return "\(rating) / 5"
    }
}

/// Small, testable rules for the star control.
public enum ReviewRating {
    public static let range = 1...5

    public static func normalized(_ value: Int?) -> Int? {
        guard let value, range.contains(value) else { return nil }
        return value
    }

    /// Clicking the current star clears the score; another star replaces it.
    public static func toggled(current: Int?, selected: Int) -> Int? {
        guard range.contains(selected) else { return normalized(current) }
        return current == selected ? nil : selected
    }
}

/// Editable answers for the three daily-review questions. Kept separate from
/// the saved review so a draft can live per date until the user chooses to
/// save or discard it.
public struct ReviewDraft: Equatable, Sendable {
    public var done: String
    public var interrupted: String
    public var tomorrow: String

    public init(done: String = "", interrupted: String = "", tomorrow: String = "") {
        self.done = done
        self.interrupted = interrupted
        self.tomorrow = tomorrow
    }

    public var isEmpty: Bool {
        done.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && interrupted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && tomorrow.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func seed(from review: DailyReview?) -> ReviewDraft {
        guard let review else { return ReviewDraft() }
        let legacy = review.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasPrompts = !review.done.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !review.interrupted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !review.tomorrow.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !hasPrompts && !legacy.isEmpty {
            return ReviewDraft(done: legacy, interrupted: "", tomorrow: "")
        }
        return ReviewDraft(done: review.done, interrupted: review.interrupted, tomorrow: review.tomorrow)
    }
}
