import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Owns the single SQLite connection and the schema (Data Access Layer).
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'anti_procrastination.db';
  static const _dbVersion = 4;

  // Cache the *future*, so two callers that ask at the same moment
  // (e.g. tasks and tokens loading at startup) share one open call.
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tasks (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        title        TEXT    NOT NULL,
        created_at   INTEGER NOT NULL,
        completed_at INTEGER,
        due_at       INTEGER,
        reminder_minutes INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE subtasks (
        id        INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id   INTEGER NOT NULL,
        title     TEXT    NOT NULL,
        is_done   INTEGER NOT NULL DEFAULT 0,
        position  INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_subtasks_task ON subtasks (task_id)');
    await _createRewardTables(db);
    await _createActivityTable(db);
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

  /// Migrations keep existing user data when the schema changes.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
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
  }
}
