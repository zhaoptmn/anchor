import DayCore
import SwiftUI

/// Compact year/month/day picker used by the task editor's end-date field.
/// It reuses the app's Monday-first six-week grid but adds direct year and
/// month menus so a long-running task can be scheduled without stepping
/// through months one by one.
struct QuickDatePicker: View {
    @Binding var selection: LocalDate
    let calendar: AppCalendar
    let today: LocalDate
    var minimumDate: LocalDate? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var monthStart: LocalDate

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    private let years = Array(1900...2100)

    init(selection: Binding<LocalDate>, calendar: AppCalendar, today: LocalDate,
         minimumDate: LocalDate? = nil) {
        self._selection = selection
        self.calendar = calendar
        self.today = today
        self.minimumDate = minimumDate
        self._monthStart = State(initialValue: calendar.startOfMonth(containing: selection.wrappedValue))
    }

    private var grid: MonthCalendar {
        MonthCalendar(containing: monthStart, calendar: calendar)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                monthButton(-1)
                Menu {
                    ForEach(years, id: \.self) { year in
                        Button("\(year)年") { setYear(year) }
                    }
                } label: {
                    chip("\(monthStart.year)年")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Menu {
                    ForEach(1...12, id: \.self) { month in
                        Button("\(month)月") { setMonth(month) }
                    }
                } label: {
                    chip("\(monthStart.month)月")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                monthButton(1)
                Spacer(minLength: 2)
                Button("今天") { choose(today) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isDisabled(today) ? Theme.tertiaryText : Theme.accent)
                    .disabled(isDisabled(today))
                    .help(isDisabled(today) ? "不能早于开始日期" : "选择今天")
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
        .padding(12)
        .frame(width: 286)
        .background(Theme.card)
        .onChange(of: selection) { _, newValue in
            monthStart = calendar.startOfMonth(containing: newValue)
        }
    }

    private func chip(_ text: String) -> some View {
        HStack(spacing: 2) {
            Text(text)
                .font(.system(size: 12, weight: .medium))
            Image(systemName: "chevron.down")
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(.horizontal, 6)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.inputBackground))
    }

    private func monthButton(_ offset: Int) -> some View {
        Button {
            monthStart = calendar.startOfMonth(
                containing: monthStart.adding(months: offset, calendar: calendar))
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 20, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.secondaryText)
    }

    private func dayCell(_ date: LocalDate) -> some View {
        let disabled = isDisabled(date)
        let selected = date == selection
        let isToday = date == today
        return Button {
            choose(date)
        } label: {
            ZStack {
                if selected {
                    Circle().fill(Theme.accent)
                } else if isToday {
                    Circle().stroke(Theme.accent.opacity(0.55), lineWidth: 1)
                }
                Text("\(date.day)")
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(disabled
                                     ? Theme.tertiaryText.opacity(0.45)
                                     : (selected ? Color.white : Color.primary))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(disabled ? "不能早于开始日期" : date.chineseFull)
    }

    private func isDisabled(_ date: LocalDate) -> Bool {
        guard let minimumDate else { return false }
        return date < minimumDate
    }

    private func choose(_ date: LocalDate) {
        guard !isDisabled(date) else { return }
        selection = date
        dismiss()
    }

    private func setYear(_ year: Int) {
        if let date = LocalDate(year: year, month: monthStart.month, day: 1) {
            monthStart = date
        }
    }

    private func setMonth(_ month: Int) {
        if let date = LocalDate(year: monthStart.year, month: month, day: 1) {
            monthStart = date
        }
    }
}
