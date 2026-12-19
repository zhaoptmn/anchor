import DayCore
import Foundation

public struct ExportResult: Equatable, Sendable {
    public let directory: URL
    public let files: [URL]
    public let rowCount: Int

    public var summaryText: String {
        "已导出 \(files.count) 个文件，共 \(rowCount) 行记录"
    }
}

/// Writes one UTF-8 CSV per module. A BOM is included so spreadsheet apps on
/// macOS and Windows detect Chinese text correctly.
public enum CSVWriter {
    public static func text(headers: [String], rows: [[String]]) -> String {
        var lines = [headers.map(escape).joined(separator: ",")]
        lines.append(contentsOf: rows.map { $0.map(escape).joined(separator: ",") })
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    public static func escape(_ value: String) -> String {
        if value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    @discardableResult
    public static func write(headers: [String], rows: [[String]], to url: URL) throws -> Int {
        let content = text(headers: headers, rows: rows)
        do {
            try content.data(using: .utf8)?.write(to: url, options: .atomic)
        } catch {
            throw StoreError.ioFailed("无法写入 \(url.lastPathComponent)：\(error.localizedDescription)")
        }
        return rows.count
    }
}

extension LocalStore {
    /// Exports every module into `directory`, creating it if needed.
    @discardableResult
    public func exportCSV(to directory: URL, now: Date? = nil) throws -> ExportResult {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw StoreError.ioFailed("无法创建导出目录：\(error.localizedDescription)")
        }
        let tasks = try allTasks()
        let categoryNames = Dictionary(uniqueKeysWithValues: try categories().map { ($0.id, $0.name) })
        let sessions = try allSessions()
        let workouts = try allWorkoutPlans()
        let weights = try bodyWeights(from: LocalDate(validating: "1900-01-01"),
                                      to: LocalDate(validating: "2999-12-31"))
        let meals = try allMeals()
        let water = try allWaterEntries()
        let entertainment = try allEntertainmentManualEntries()
        let reviews = try allReviews()
        var files: [URL] = []
        var rows = 0

        let taskURL = directory.appendingPathComponent("任务.csv")
        rows += try CSVWriter.write(headers: ["日期", "标题", "开始", "结束", "分类", "优先级", "状态", "完成时间", "重复", "备注", "子任务"],
                                    rows: tasks.sorted { ($0.date, $0.startMinute ?? 9999) < ($1.date, $1.startMinute ?? 9999) }.map { task in
            [task.date.isoString, task.title, minuteText(task.startMinute), minuteText(task.endMinute),
             task.categoryID.flatMap { categoryNames[$0] } ?? "",
             task.priority.text,
             task.isCompleted ? "已完成" : "未完成",
             task.completedAt.map { DateText.fullStamp($0, calendar: calendar) } ?? "",
             task.seriesID == nil ? "不重复" : "重复",
             task.notes,
             task.subtasks.map { ($0.isDone ? "✓" : "○") + $0.title }.joined(separator: "；")]
        }, to: taskURL)
        files.append(taskURL)

        let focusURL = directory.appendingPathComponent("专注记录.csv")
        var focusRows: [[String]] = []
        for session in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            for segment in session.segments {
                focusRows.append([segment.localDate.isoString,
                                  session.taskTitle.isEmpty ? "未关联任务" : session.taskTitle,
                                  DateText.time(segment.start, calendar: calendar),
                                  DateText.time(segment.end, calendar: calendar),
                                  "\(segment.seconds / 60)",
                                  session.kind == .focus ? "专注" : "娱乐"])
            }
        }
        rows += try CSVWriter.write(headers: ["日期", "任务", "开始", "结束", "分钟", "类型"],
                                    rows: focusRows, to: focusURL)
        files.append(focusURL)

        let workoutURL = directory.appendingPathComponent("健身训练.csv")
        var workoutRows: [[String]] = []
        for plan in workouts.sorted(by: { $0.date < $1.date }) {
            if plan.exercises.isEmpty {
                workoutRows.append([plan.date.isoString, plan.name, plan.status.text, "", "", "", "", "", ""])
            }
            for exercise in plan.exercises {
                for (index, set) in exercise.sets.enumerated() {
                    workoutRows.append([plan.date.isoString, plan.name, plan.status.text,
                                        exercise.name, "\(index + 1)",
                                        set.weightKg.map { String(format: "%.1f", $0) } ?? "",
                                        "\(set.reps)", set.isDone ? "是" : "否",
                                        plan.startMinute.flatMap { start in
                                            plan.endMinute.map { "\(minuteText(start))–\(minuteText($0))" }
                                        } ?? ""])
                }
            }
        }
        rows += try CSVWriter.write(headers: ["日期", "训练", "状态", "动作", "组", "重量kg", "次数", "完成", "时间"],
                                    rows: workoutRows, to: workoutURL)
        files.append(workoutURL)

        let weightURL = directory.appendingPathComponent("体重.csv")
        rows += try CSVWriter.write(headers: ["日期", "体重kg"],
                                    rows: weights.sorted { $0.date < $1.date }.map {
            [$0.date.isoString, String(format: "%.1f", $0.kg)]
        }, to: weightURL)
        files.append(weightURL)

        let mealURL = directory.appendingPathComponent("饮食记录.csv")
        rows += try CSVWriter.write(headers: ["日期", "餐次", "类型", "食物", "份数", "时间"],
                                    rows: meals.sorted { ($0.date, $0.timeMinute ?? 9999) < ($1.date, $1.timeMinute ?? 9999) }.map {
            [$0.date.isoString, $0.mealType.text, $0.kind == .planned ? "计划" : "实际",
             $0.food, "\($0.servings)", minuteText($0.timeMinute)]
        }, to: mealURL)
        files.append(mealURL)

        let waterURL = directory.appendingPathComponent("饮水记录.csv")
        rows += try CSVWriter.write(headers: ["日期", "毫升", "时间"],
                                    rows: water.sorted { ($0.date, $0.timeMinute ?? 9999) < ($1.date, $1.timeMinute ?? 9999) }.map {
            [$0.date.isoString, "\($0.ml)", minuteText($0.timeMinute)]
        }, to: waterURL)
        files.append(waterURL)

        let entertainmentURL = directory.appendingPathComponent("娱乐记录.csv")
        rows += try CSVWriter.write(headers: ["日期", "分钟", "说明"],
                                    rows: entertainment.sorted { $0.date < $1.date }.map {
            [$0.date.isoString, "\($0.minutes)", $0.note]
        }, to: entertainmentURL)
        files.append(entertainmentURL)

        let reviewURL = directory.appendingPathComponent("每日复盘.csv")
        rows += try CSVWriter.write(headers: ["日期", "评分", "复盘内容"],
                                    rows: reviews.sorted { $0.date < $1.date }.map {
            [$0.date.isoString, $0.rating.map(String.init) ?? "", $0.content]
        }, to: reviewURL)
        files.append(reviewURL)

        return ExportResult(directory: directory, files: files, rowCount: rows)
    }

    public func allReviews() throws -> [DailyReview] {
        try requireDatabase().query("SELECT * FROM reviews ORDER BY date").map { row in
            DailyReview(date: LocalDate.parse(row.string("date") ?? "") ?? LocalDate(validating: "2000-01-01"),
                        rating: row.int("rating"),
                        content: row.string("content") ?? "",
                        updatedAt: date(fromStamp: row.string("updated_at")) ?? now)
        }
    }

    private func minuteText(_ minute: Int?) -> String {
        guard let minute else { return "" }
        return String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
