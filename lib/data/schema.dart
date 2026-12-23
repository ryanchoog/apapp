import 'package:sqflite/sqflite.dart';

/// Current schema version. Bump it and add a step to [migrateSchema] together.
///
/// History: 1 tasks/subtasks, 2 deadlines + reminders, 3 pomodoro sessions +
/// token balance, 4 activity days (streaks), 5 task category, description,
/// difficulty and subtask duration estimates, 6 personal target, snooze
/// history and token transaction history, 7 persistent Pomodoro timer state
/// and richer focus-session records, 8 task initiation tracking.
const int databaseVersion = 8;

Future<void> configureDatabase(Database db) =>
    db.execute('PRAGMA foreign_keys = ON');

/// Creates a brand-new database at the latest version.
Future<void> createSchema(Database db) async {
  await db.execute('''
    CREATE TABLE tasks (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      title            TEXT    NOT NULL,
      created_at       INTEGER NOT NULL,
      completed_at     INTEGER,
      due_at           INTEGER,
      reminder_minutes INTEGER,
      description      TEXT,
      category         TEXT    NOT NULL DEFAULT 'general',
      difficulty       TEXT,
      target_at        INTEGER,
      first_started_at INTEGER,
      start_source     TEXT
    )
  ''');
  await db.execute('''
    CREATE TABLE subtasks (
      id                INTEGER PRIMARY KEY AUTOINCREMENT,
      task_id           INTEGER NOT NULL,
      title             TEXT    NOT NULL,
      is_done           INTEGER NOT NULL DEFAULT 0,
      position          INTEGER NOT NULL DEFAULT 0,
      estimated_minutes INTEGER,
      FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE
    )
  ''');
  await db.execute('CREATE INDEX idx_subtasks_task ON subtasks (task_id)');
  await _createRewardTables(db);
  await _createActivityTable(db);
  await _createSnoozeTables(db);
  await _upgradePomodoroTables(db);
}

/// Upgrades an existing database without deleting any data. sqflite runs this
/// inside one transaction, so a failure leaves the old database untouched.
Future<void> migrateSchema(Database db, int oldVersion, int newVersion) async {
  if (oldVersion < 2) {
    await db.execute('ALTER TABLE tasks ADD COLUMN due_at INTEGER');
    await db.execute('ALTER TABLE tasks ADD COLUMN reminder_minutes INTEGER');
  }
  if (oldVersion < 3) {
    await _createRewardTables(db);
  }
  if (oldVersion < 4) {
    await _createActivityTable(db);
  }
  if (oldVersion < 5) {
    // Existing tasks become "general" tasks with no description or
    // difficulty, and existing subtasks have an unknown (NULL) duration.
    await db.execute('ALTER TABLE tasks ADD COLUMN description TEXT');
    await db.execute(
        "ALTER TABLE tasks ADD COLUMN category TEXT NOT NULL DEFAULT 'general'");
    await db.execute('ALTER TABLE tasks ADD COLUMN difficulty TEXT');
    await db.execute('ALTER TABLE subtasks ADD COLUMN estimated_minutes INTEGER');
  }
  if (oldVersion < 6) {
    // The existing due_at column is now the OFFICIAL deadline. The personal
    // target starts empty (NULL = "same as the official deadline").
    await db.execute('ALTER TABLE tasks ADD COLUMN target_at INTEGER');
    await _createSnoozeTables(db);
    // Keep the existing token balance: record it as one opening entry so the
    // transaction history always adds up to the balance.
    await db.execute('''
      INSERT INTO token_transactions
        (delta, reason, balance_after, created_at)
      SELECT int_value, 'migration_adjustment', int_value,
             CAST(strftime('%s','now') AS INTEGER) * 1000
      FROM app_state WHERE key = 'snooze_tokens' AND int_value > 0
    ''');
  }
  if (oldVersion < 7) {
    // Existing sessions keep status 'completed'; their new columns are NULL.
    await _upgradePomodoroTables(db);
  }
  if (oldVersion < 8) {
    // When the student first started working on a task, and how. Existing
    // tasks stay NULL: the real start time is unknown and is not invented.
    await db.execute('ALTER TABLE tasks ADD COLUMN first_started_at INTEGER');
    await db.execute('ALTER TABLE tasks ADD COLUMN start_source TEXT');
  }
}

/// Iteration 10: extra focus-session details and the single saved timer.
///
/// pomodoro_sessions keeps its old columns. New ones: subtask_id, started_at,
/// planned_seconds, actual_seconds, status ('completed' for old and new
/// finished sessions, 'cancelled', 'expired') and session_key (unique, so a
/// session can only be recorded once).
Future<void> _upgradePomodoroTables(Database db) async {
  await db.execute('ALTER TABLE pomodoro_sessions ADD COLUMN subtask_id INTEGER');
  await db.execute('ALTER TABLE pomodoro_sessions ADD COLUMN started_at INTEGER');
  await db.execute('ALTER TABLE pomodoro_sessions ADD COLUMN planned_seconds INTEGER');
  await db.execute('ALTER TABLE pomodoro_sessions ADD COLUMN actual_seconds INTEGER');
  await db.execute(
      "ALTER TABLE pomodoro_sessions ADD COLUMN status TEXT NOT NULL DEFAULT 'completed'");
  await db.execute('ALTER TABLE pomodoro_sessions ADD COLUMN session_key TEXT');
  await db.execute(
      'CREATE UNIQUE INDEX idx_pomodoro_session_key ON pomodoro_sessions (session_key)');
  // At most one row (id = 1): the timer that is running or paused right now.
  await db.execute('''
    CREATE TABLE active_timer (
      id                  INTEGER PRIMARY KEY CHECK (id = 1),
      session_id          TEXT    NOT NULL,
      phase               TEXT    NOT NULL,
      is_paused           INTEGER NOT NULL,
      ends_at             INTEGER,
      paused_remaining_ms INTEGER,
      cycles              INTEGER NOT NULL,
      task_id             INTEGER,
      subtask_id          INTEGER,
      reward_awarded      INTEGER NOT NULL DEFAULT 0,
      accumulated_focus_ms INTEGER NOT NULL DEFAULT 0,
      started_at          INTEGER,
      saved_at            INTEGER NOT NULL
    )
  ''');
}

/// Iteration 9: snooze history, token transactions and the rule that the
/// token balance can never be negative.
Future<void> _createSnoozeTables(Database db) async {
  // One row per change to a personal target. kind is 'reward_snooze' (paid
  // with tokens) or 'manual_target' (free). old/new_target_at are NULL when
  // there was no target before / the target was cleared.
  await db.execute('''
    CREATE TABLE target_history (
      id              INTEGER PRIMARY KEY AUTOINCREMENT,
      task_id         INTEGER NOT NULL,
      kind            TEXT    NOT NULL,
      old_target_at   INTEGER,
      new_target_at   INTEGER,
      extension_hours INTEGER,
      token_cost      INTEGER NOT NULL DEFAULT 0,
      request_id      TEXT UNIQUE,
      created_at      INTEGER NOT NULL,
      FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE
    )
  ''');
  await db.execute(
      'CREATE INDEX idx_target_history_task ON target_history (task_id)');
  // Every change to the balance. delta is positive for earned tokens and
  // negative for spent ones. request_id makes a repeated award/spend a no-op.
  await db.execute('''
    CREATE TABLE token_transactions (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      delta         INTEGER NOT NULL,
      reason        TEXT    NOT NULL,
      task_id       INTEGER,
      balance_after INTEGER NOT NULL,
      request_id    TEXT UNIQUE,
      created_at    INTEGER NOT NULL
    )
  ''');
  for (final op in ['INSERT', 'UPDATE']) {
    await db.execute('''
      CREATE TRIGGER tokens_never_negative_${op.toLowerCase()}
      BEFORE $op ON app_state
      WHEN NEW.key = 'snooze_tokens' AND NEW.int_value < 0
      BEGIN
        SELECT RAISE(ABORT, 'token balance cannot be negative');
      END
    ''');
  }
}

/// Iteration 4: one row per calendar day the user was active (streaks).
Future<void> _createActivityTable(Database db) async {
  await db.execute('''
    CREATE TABLE activity_days (
      day      INTEGER PRIMARY KEY,
      first_at INTEGER NOT NULL
    )
  ''');
}

/// Iteration 3: Pomodoro history and the snooze-token balance.
Future<void> _createRewardTables(Database db) async {
  await db.execute('''
    CREATE TABLE pomodoro_sessions (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      task_id          INTEGER,
      completed_at     INTEGER NOT NULL,
      duration_minutes INTEGER NOT NULL,
      FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE SET NULL
    )
  ''');
  // Small key/value table for counters (snooze tokens now, streaks later).
  await db.execute('''
    CREATE TABLE app_state (
      key       TEXT PRIMARY KEY,
      int_value INTEGER NOT NULL
    )
  ''');
}
