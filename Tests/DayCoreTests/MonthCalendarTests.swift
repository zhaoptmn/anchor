import Foundation
import Testing
@testable import DayCore

@Suite("月历网格")
struct MonthCalendarTests {
    let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai")!)

    @Test("2026年12月1日是周二，网格位置正确且共 42 格")
    func decemberGrid() {
        let date = LocalDate(validating: "2026-12-14")
        let grid = MonthCalendar(containing: date, calendar: calendar)
        #expect(grid.monthStart == LocalDate(validating: "2026-12-01"))
        #expect(grid.days.count == 42)
        #expect(grid.days[0] == nil)
        #expect(grid.days[1] == LocalDate(validating: "2026-12-01"))
        #expect(grid.days[31] == LocalDate(validating: "2026-12-31"))
        #expect(grid.days[32] == nil)
        #expect(grid.weeks.count == 6)
        #expect(grid.weeks.allSatisfy { $0.count == 7 })
        #expect(grid.monthStart.weekdayIndex(calendar: calendar) == 1)
    }

    @Test("闰年二月与跨年导航")
    func leapAndNavigation() {
        let leap = MonthCalendar(containing: LocalDate(validating: "2028-02-10"), calendar: calendar)
        #expect(leap.days.compactMap { $0 }.count == 29)
        #expect(leap.days[1] == LocalDate(validating: "2028-02-01"))

        let december = MonthCalendar(containing: LocalDate(validating: "2026-12-14"), calendar: calendar)
        let january = MonthCalendar(containing: december.monthStart(offset: 1, calendar: calendar),
                                    calendar: calendar)
        #expect(january.monthStart == LocalDate(validating: "2027-01-01"))
        #expect(january.monthTitle == "2027年1月")
        #expect(january.days.compactMap { $0 }.count == 31)
    }
}

@Suite("日历数据标记")
struct CalendarMarksTests {
    @Test("健身完成优先于计划，已移除不标记")
    func workoutMarks() {
        let day = LocalDate(validating: "2026-12-14")
        let now = Date(timeIntervalSince1970: 100)
        let planned = WorkoutPlan(name: "上肢", date: day, status: .planned,
                                  createdAt: now, updatedAt: now)
        let complete = WorkoutPlan(name: "下肢", date: day, status: .completed,
                                   createdAt: now, updatedAt: now)
        let cancelled = WorkoutPlan(name: "跑步", date: day.adding(days: 1, calendar: AppCalendar()),
                                    status: .cancelled, createdAt: now, updatedAt: now)
        let marks = CalendarMarks.workouts([planned, complete, cancelled])
        #expect(marks[day] == CalendarMarkKind.done)
        #expect(marks.keys.count == 1)
    }

    @Test("饮食计划、实际记录和饮水分别标记")
    func dietMarks() {
        let day = LocalDate(validating: "2026-12-14")
        let planned = MealEntry(date: day, mealType: .breakfast, kind: .planned, food: "鸡蛋",
                                createdAt: Date(timeIntervalSince1970: 1),
                                updatedAt: Date(timeIntervalSince1970: 1))
        let actual = MealEntry(date: day, mealType: .lunch, kind: .actual, food: "米饭",
                               createdAt: Date(timeIntervalSince1970: 2),
                               updatedAt: Date(timeIntervalSince1970: 2))
        let waterDay = day.adding(days: 1, calendar: AppCalendar())
        let water = WaterEntry(date: waterDay, ml: 250, createdAt: Date(timeIntervalSince1970: 3))
        let marks = CalendarMarks.diet(meals: [planned, actual], water: [water])
        #expect(marks[day] == CalendarMarkKind.done)
        #expect(marks[waterDay] == CalendarMarkKind.done)
    }
}
