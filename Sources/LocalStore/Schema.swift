import Foundation

public enum StoreError: Error, Equatable, LocalizedError {
    case unavailable(String)
    case writeFailed(String)
    case notFound(String)
    case validation(String)
    case backupFailed(String)
    case invalidBackup(String)
    case restoreFailed(String)
    case pendingTimer
    case alreadyRestored
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable(let message): return "本地数据暂时不可用：\(message)"
        case .writeFailed(let message): return "保存失败：\(message)"
        case .notFound(let what): return "找不到\(what)"
        case .validation(let message): return message
        case .backupFailed(let message): return "备份失败：\(message)"
        case .invalidBackup(let message): return "无法恢复：\(message)"
        case .restoreFailed(let message): return "恢复失败：\(message)"
        case .pendingTimer: return "还有未处理的计时，请先保存或放弃本次计时"
        case .alreadyRestored: return "这份备份已经恢复过，当前数据没有变化"
        case .ioFailed(let message): return "文件操作失败：\(message)"
        }
    }
}

/// Test-only fault injection. Every switch is off in production.
public final class FaultInjector {
    public var failNextWrite = false
    public var failBackup = false
    public var failRestoreAfterReplacing = false
    public var failRestoreValidation = false
    public var failAutoBackup = false

    public init() {}
}

public enum Schema {
    public static let currentVersion = 5

    public static let requiredTables: Set<String> = [
        "meta", "tasks", "subtasks", "categories", "series", "series_subtasks",
        "series_exceptions", "memos", "focus_sessions", "active_timer",
        "workout_plans", "workout_exercises", "workout_sets",
        "workout_templates", "template_exercises", "template_sets",
        "body_weights", "meals", "water_entries", "common_foods",
        "entertainment_budgets", "entertainment_manual", "reviews",
        "preferences", "backup_runs"
    ]

    public static let sql = """
    CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL UNIQUE,
        color_hex TEXT NOT NULL DEFAULT '#2F7BF5',
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS series (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        category_id TEXT REFERENCES categories(id) ON DELETE SET NULL,
        priority INTEGER NOT NULL DEFAULT 0,
        start_minute INTEGER,
        end_minute INTEGER,
        frequency TEXT NOT NULL,
        weekdays TEXT NOT NULL DEFAULT '',
        start_date TEXT NOT NULL,
        end_date TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS series_subtasks (
        id TEXT PRIMARY KEY,
        series_id TEXT NOT NULL REFERENCES series(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS series_exceptions (
        series_id TEXT NOT NULL REFERENCES series(id) ON DELETE CASCADE,
        occurrence_date TEXT NOT NULL,
        kind TEXT NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY (series_id, occurrence_date)
    );

    CREATE TABLE IF NOT EXISTS tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        start_minute INTEGER,
        end_minute INTEGER,
        category_id TEXT REFERENCES categories(id) ON DELETE SET NULL,
        priority INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        completed_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        series_id TEXT REFERENCES series(id) ON DELETE SET NULL,
        occurrence_date TEXT,
        workout_plan_id TEXT,
        memo_id TEXT,
        deferred_at TEXT,
        moved_from_date TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_tasks_date ON tasks(date);
    CREATE INDEX IF NOT EXISTS idx_tasks_series ON tasks(series_id, occurrence_date);
    CREATE INDEX IF NOT EXISTS idx_tasks_completed ON tasks(completed_at);

    CREATE TABLE IF NOT EXISTS subtasks (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        is_done INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS idx_subtasks_task ON subtasks(task_id);

    CREATE TABLE IF NOT EXISTS memos (
        id TEXT PRIMARY KEY,
        body TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        converted_task_id TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_memos_created ON memos(created_at);

    CREATE TABLE IF NOT EXISTS focus_sessions (
        id TEXT PRIMARY KEY,
        task_id TEXT,
        task_title TEXT NOT NULL,
        kind TEXT NOT NULL,
        mode TEXT NOT NULL,
        planned_seconds INTEGER,
        started_at TEXT NOT NULL,
        ended_at TEXT NOT NULL,
        segments_json TEXT NOT NULL,
        next_step TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_sessions_started ON focus_sessions(started_at);

    CREATE TABLE IF NOT EXISTS active_timer (
        singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS workout_plans (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        date TEXT NOT NULL,
        start_minute INTEGER,
        end_minute INTEGER,
        task_id TEXT,
        template_id TEXT,
        status TEXT NOT NULL DEFAULT 'planned',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_plans_date ON workout_plans(date);

    CREATE TABLE IF NOT EXISTS workout_exercises (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL REFERENCES workout_plans(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS workout_sets (
        id TEXT PRIMARY KEY,
        exercise_id TEXT NOT NULL REFERENCES workout_exercises(id) ON DELETE CASCADE,
        weight_kg REAL,
        reps INTEGER,
        is_done INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS workout_templates (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS template_exercises (
        id TEXT PRIMARY KEY,
        template_id TEXT NOT NULL REFERENCES workout_templates(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS template_sets (
        id TEXT PRIMARY KEY,
        exercise_id TEXT NOT NULL REFERENCES template_exercises(id) ON DELETE CASCADE,
        weight_kg REAL,
        reps INTEGER,
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS body_weights (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        kg REAL NOT NULL,
        created_at TEXT NOT NULL
    );
    CREATE UNIQUE INDEX IF NOT EXISTS idx_weights_date ON body_weights(date);

    CREATE TABLE IF NOT EXISTS meals (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        meal_type TEXT NOT NULL,
        kind TEXT NOT NULL,
        food TEXT NOT NULL,
        time_minute INTEGER,
        servings INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);

    CREATE TABLE IF NOT EXISTS water_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        time_minute INTEGER,
        ml INTEGER NOT NULL,
        created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_water_date ON water_entries(date);

    CREATE TABLE IF NOT EXISTS common_foods (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS entertainment_budgets (
        singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
        weekday_minutes INTEGER,
        weekend_minutes INTEGER
    );

    CREATE TABLE IF NOT EXISTS entertainment_manual (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        minutes INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ent_manual_date ON entertainment_manual(date);

    CREATE TABLE IF NOT EXISTS reviews (
        date TEXT PRIMARY KEY,
        rating INTEGER,
        content TEXT NOT NULL DEFAULT '',
        done TEXT NOT NULL DEFAULT '',
        interrupted TEXT NOT NULL DEFAULT '',
        tomorrow TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS backup_runs (
        day TEXT PRIMARY KEY,
        created_at TEXT NOT NULL,
        path TEXT NOT NULL
    );
    """
}
