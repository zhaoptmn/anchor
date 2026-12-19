import DayCore
import Foundation

extension LocalStore {
    // MARK: - Meals

    public func meals(on date: LocalDate, kind: MealKind? = nil) throws -> [MealEntry] {
        var entries = try makeMeals(whereSQL: "date = ?", params: [date.isoString])
        if let kind { entries = entries.filter { $0.kind == kind } }
        return entries
    }

    public func meals(from start: LocalDate, to end: LocalDate, kind: MealKind? = nil) throws -> [MealEntry] {
        var entries = try makeMeals(whereSQL: "date >= ? AND date <= ?",
                                    params: [start.isoString, end.isoString])
        if let kind { entries = entries.filter { $0.kind == kind } }
        return entries
    }

    public func allMeals() throws -> [MealEntry] {
        try makeMeals(whereSQL: "1 = 1", params: [])
    }

    private func makeMeals(whereSQL: String, params: [Any?]) throws -> [MealEntry] {
        try requireDatabase().query(
            "SELECT * FROM meals WHERE \(whereSQL) ORDER BY date, meal_type, time_minute, created_at",
            params).map { row in
            guard let id = row.string("id"),
                  let date = localDate(from: row.string("date")),
                  let type = MealType(rawValue: row.string("meal_type") ?? ""),
                  let kind = MealKind(rawValue: row.string("kind") ?? ""),
                  let food = row.string("food") else {
                throw StoreError.unavailable("饮食记录损坏")
            }
            let createdAt = self.date(fromStamp: row.string("created_at")) ?? now
            return MealEntry(id: id, date: date, mealType: type, kind: kind, food: food,
                             timeMinute: row.int("time_minute"),
                             servings: row.int("servings") ?? 1, createdAt: createdAt,
                             updatedAt: self.date(fromStamp: row.string("updated_at")) ?? createdAt)
        }
    }

    @discardableResult
    public func addMeal(date: LocalDate, mealType: MealType, kind: MealKind, food: String,
                        timeMinute: Int? = nil, servings: Int = 1, now: Date? = nil) throws -> MealEntry {
        let trimmed = food.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(DietValidationError.emptyFood.localizedDescription) }
        try validateMinute(timeMinute)
        try validateServings(servings)
        let timestamp = now ?? self.now
        let entry = MealEntry(date: date, mealType: mealType, kind: kind, food: trimmed,
                              timeMinute: timeMinute, servings: servings,
                              createdAt: timestamp, updatedAt: timestamp)
        try requireDatabase().run("""
        INSERT INTO meals (id, date, meal_type, kind, food, time_minute, servings, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [entry.id, date.isoString, mealType.rawValue, kind.rawValue, trimmed, timeMinute, servings,
              stamp(timestamp), stamp(timestamp)])
        markChanged()
        return entry
    }

    public func updateMeal(id: String, mealType: MealType, kind: MealKind, food: String,
                           timeMinute: Int?, servings: Int? = nil, date: LocalDate? = nil,
                           now: Date? = nil) throws {
        let trimmed = food.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.validation(DietValidationError.emptyFood.localizedDescription) }
        try validateMinute(timeMinute)
        if let servings { try validateServings(servings) }
        let timestamp = now ?? self.now
        if let date {
            try requireDatabase().run("""
            UPDATE meals SET date = ?, meal_type = ?, kind = ?, food = ?, time_minute = ?,
            servings = COALESCE(?, servings), updated_at = ?
            WHERE id = ?
            """, [date.isoString, mealType.rawValue, kind.rawValue, trimmed, timeMinute, servings,
                  stamp(timestamp), id])
        } else {
            try requireDatabase().run("""
            UPDATE meals SET meal_type = ?, kind = ?, food = ?, time_minute = ?,
            servings = COALESCE(?, servings), updated_at = ?
            WHERE id = ?
            """, [mealType.rawValue, kind.rawValue, trimmed, timeMinute, servings, stamp(timestamp), id])
        }
        markChanged()
    }

    public func deleteMeal(id: String) throws {
        try requireDatabase().run("DELETE FROM meals WHERE id = ?", [id])
        markChanged()
    }

    private func validateMinute(_ minute: Int?) throws {
        if let minute, minute < 0 || minute >= 24 * 60 {
            throw StoreError.validation("时间必须在 00:00 到 23:59 之间")
        }
    }

    private func validateServings(_ servings: Int) throws {
        guard (1...99).contains(servings) else {
            throw StoreError.validation(DietValidationError.invalidServings.localizedDescription)
        }
    }

    // MARK: - Reuse yesterday

    /// Dates before `date` that have at least one planned meal, newest first.
    public func plannedMealDates(before date: LocalDate, limit: Int = 90) throws -> [LocalDate] {
        try requireDatabase().query(
            "SELECT DISTINCT date FROM meals WHERE kind = 'planned' AND date < ? ORDER BY date DESC LIMIT ?",
            [date.isoString, limit]).compactMap { row in
                LocalDate(validating: row.string("date") ?? "")
            }
    }

    public func mealPreview(from source: LocalDate, kind: MealKind = .planned) throws -> [MealPreviewItem] {
        try meals(on: source, kind: kind).map {
            MealPreviewItem(mealType: $0.mealType, food: $0.food, servings: $0.servings,
                            sourceDate: source)
        }
    }

    /// Writes after the user confirms the preview. Existing entries are untouched and
    /// an identical (meal type + food) item already present is not duplicated.
    @discardableResult
    public func copyMeals(_ items: [MealPreviewItem], to date: LocalDate, kind: MealKind = .planned,
                          now: Date? = nil) throws -> [MealEntry] {
        var existing = try meals(on: date, kind: kind)
        var created: [MealEntry] = []
        for item in items {
            if existing.contains(where: { $0.mealType == item.mealType && $0.food == item.food }) {
                continue
            }
            let entry = try addMeal(date: date, mealType: item.mealType, kind: kind,
                                    food: item.food, servings: item.servings, now: now)
            existing.append(entry)
            created.append(entry)
        }
        return created
    }

    // MARK: - Water

    public func waterEntries(on date: LocalDate) throws -> [WaterEntry] {
        try requireDatabase().query(
            "SELECT * FROM water_entries WHERE date = ? ORDER BY time_minute, created_at, rowid",
            [date.isoString]).map { try makeWater($0) }
    }

    public func waterEntries(from start: LocalDate, to end: LocalDate) throws -> [WaterEntry] {
        try requireDatabase().query(
            "SELECT * FROM water_entries WHERE date >= ? AND date <= ? ORDER BY date, time_minute, rowid",
            [start.isoString, end.isoString]).map { try makeWater($0) }
    }

    public func allWaterEntries() throws -> [WaterEntry] {
        try requireDatabase().query("SELECT * FROM water_entries ORDER BY date, time_minute, rowid")
            .map { try makeWater($0) }
    }

    private func makeWater(_ row: SQLRow) throws -> WaterEntry {
        guard let id = row.string("id"), let date = localDate(from: row.string("date")),
              let ml = row.int("ml") else {
            throw StoreError.unavailable("饮水记录损坏")
        }
        return WaterEntry(id: id, date: date, timeMinute: row.int("time_minute"), ml: ml,
                          createdAt: self.date(fromStamp: row.string("created_at")) ?? now)
    }

    @discardableResult
    public func addWater(date: LocalDate, ml: Int, timeMinute: Int? = nil,
                         now: Date? = nil) throws -> WaterEntry {
        guard ml > 0 else { throw StoreError.validation(DietValidationError.invalidWaterAmount.localizedDescription) }
        try validateMinute(timeMinute)
        let entry = WaterEntry(date: date, timeMinute: timeMinute, ml: ml, createdAt: now ?? self.now)
        try requireDatabase().run(
            "INSERT INTO water_entries (id, date, time_minute, ml, created_at) VALUES (?, ?, ?, ?, ?)",
            [entry.id, date.isoString, timeMinute, ml, stamp(entry.createdAt)])
        markChanged()
        return entry
    }

    public func updateWater(id: String, ml: Int, timeMinute: Int?, date: LocalDate? = nil,
                            now: Date? = nil) throws {
        guard ml > 0 else { throw StoreError.validation(DietValidationError.invalidWaterAmount.localizedDescription) }
        try validateMinute(timeMinute)
        if let date {
            try requireDatabase().run("UPDATE water_entries SET date = ?, time_minute = ?, ml = ? WHERE id = ?",
                                      [date.isoString, timeMinute, ml, id])
        } else {
            try requireDatabase().run("UPDATE water_entries SET time_minute = ?, ml = ? WHERE id = ?",
                                      [timeMinute, ml, id])
        }
        markChanged()
    }

    public func deleteWater(id: String) throws {
        try requireDatabase().run("DELETE FROM water_entries WHERE id = ?", [id])
        markChanged()
    }

    public func totalWater(on date: LocalDate) throws -> Int? {
        let entries = try waterEntries(on: date)
        guard !entries.isEmpty else { return nil }
        return entries.reduce(0) { $0 + $1.ml }
    }

    public func totalWater(from start: LocalDate, to end: LocalDate) throws -> Int? {
        let entries = try waterEntries(from: start, to: end)
        guard !entries.isEmpty else { return nil }
        return entries.reduce(0) { $0 + $1.ml }
    }

    // MARK: - Common foods

    public func commonFoods() throws -> [CommonFood] {
        try requireDatabase().query("SELECT * FROM common_foods ORDER BY name").map { row in
            CommonFood(id: row.string("id") ?? UUID().uuidString,
                       name: row.string("name") ?? "",
                       createdAt: self.date(fromStamp: row.string("created_at")) ?? now)
        }
    }

    @discardableResult
    public func addCommonFood(name: String, now: Date? = nil) throws -> CommonFood {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.validation(DietValidationError.emptyCommonFood.localizedDescription)
        }
        if let existing = try commonFoods().first(where: { $0.name == trimmed }) {
            return existing
        }
        let food = CommonFood(name: trimmed, createdAt: now ?? self.now)
        try requireDatabase().run("INSERT INTO common_foods (id, name, created_at) VALUES (?, ?, ?)",
                                  [food.id, food.name, stamp(food.createdAt)])
        markChanged()
        return food
    }

    public func deleteCommonFood(id: String) throws {
        try requireDatabase().run("DELETE FROM common_foods WHERE id = ?", [id])
        markChanged()
    }
}
