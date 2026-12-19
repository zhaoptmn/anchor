import DayCore
import SwiftUI

struct ReviewView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.windowWidth) private var windowWidth

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                DailyReviewEditor()
                SavedReviewsList(onSelect: { date in
                    model.setReviewDate(date)
                    model.setReviewPeriod(.day)
                })
            }
            .frame(maxWidth: DataPageMetrics.maximumContentWidth, alignment: .leading)
            .padding(.horizontal, DataPageMetrics.horizontalPadding(for: windowWidth))
            .padding(.top, 30)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            model.setReviewPeriod(.day)
            model.loadReview()
            model.loadSavedReviews()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("每日复盘")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.5)
                Spacer()
                DateStepper(date: model.reviewDate, calendar: model.calendar,
                            today: model.today,
                            onPrevious: { shift(-1) },
                            onNext: { shift(1) },
                            onToday: { model.openDailyReview(date: model.today) })
            }
        }
    }

    private func shift(_ delta: Int) {
        model.setReviewDate(model.reviewDate.adding(days: delta, calendar: model.calendar))
        model.setReviewPeriod(.day)
    }
}
