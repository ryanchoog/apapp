// Database tests (Iteration 5). They use sqflite_common_ffi with in-memory
// databases, so they need the native sqlite3 library on the machine running
// `flutter test` (normally present on Windows/macOS/Linux dev machines).
import 'dart:io';

import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/models/subtask.dart';
import 'package:anti_procrastination/data/models/task_category.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/data/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Set<String>> _columns(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA table_info($table)');
  return rows.map((r) => r['name'] as String).toSet();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('fresh install creates the latest schema', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: configureDatabase,
        onCreate: (db, v) => createSchema(db),
      ),
    );
    expect(databaseVersion, 8);
    expect(await _columns(db, 'tasks'),
        containsAll(['description', 'category', 'difficulty', 'due_at', 'target_at',
          'first_started_at', 'start_source']));
    expect(await _columns(db, 'subtasks'), contains('estimated_minutes'));
    expect(
        await _columns(db, 'pomodoro_sessions'),
        containsAll(['subtask_id', 'started_at', 'planned_seconds',
          'actual_seconds', 'status', 'session_key']));
    expect(await _columns(db, 'active_timer'),
        containsAll(['session_id', 'phase', 'ends_at', 'paused_remaining_ms']));
    await db.close();
  });

  test('upgrade from version 4 keeps data, tokens and adds defaults', () async {
    final dir = Directory.systemTemp.createTempSync('apa_migration_');
    final path = '${dir.path}/v4.db';
    try {
      // A minimal version 4 database: only the tables the v5 step touches.
      final old = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, v) async {
            await db.execute('''CREATE TABLE tasks (
              id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
              created_at INTEGER NOT NULL, completed_at INTEGER,
              due_at INTEGER, reminder_minutes INTEGER)''');
            await db.execute('''CREATE TABLE subtasks (
              id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER NOT NULL,
              title TEXT NOT NULL, is_done INTEGER NOT NULL DEFAULT 0,
              position INTEGER NOT NULL DEFAULT 0)''');
            await db.execute('''CREATE TABLE pomodoro_sessions (
              id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER,
              completed_at INTEGER NOT NULL, duration_minutes INTEGER NOT NULL)''');
            await db.insert('pomodoro_sessions', {
              'task_id': 1,
              'completed_at': DateTime(2026, 1, 5).millisecondsSinceEpoch,
              'duration_minutes': 25,
            });
            await db.execute('''CREATE TABLE app_state (
              key TEXT PRIMARY KEY, int_value INTEGER NOT NULL)''');
            await db.insert('app_state', {'key': 'snooze_tokens', 'int_value': 7});
            await db.insert('tasks', {
              'title': 'Old task',
              'due_at': DateTime(2026, 2, 1).millisecondsSinceEpoch,
              'created_at': DateTime(2026).millisecondsSinceEpoch,
            });
            await db.insert('subtasks', {'task_id': 1, 'title': 'Old step'});
          },
        ),
      );
      expect(await _columns(old, 'tasks'), isNot(contains('category')));
      await old.close();

      // Reopen at the current version so the real onUpgrade runs.
      final db = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: databaseVersion,
          onUpgrade: migrateSchema,
        ),
      );
      final row = (await db.query('tasks')).single;
      expect(row['title'], 'Old task');
      expect(row['category'], 'general');
      expect(row['description'], isNull);
      expect(row['difficulty'], isNull);
      final step = (await db.query('subtasks')).single;
      expect(step['title'], 'Old step');
      expect(step['estimated_minutes'], isNull);

      // Iteration 9: official deadline kept, no target, balance preserved.
      expect(row['target_at'], isNull);
      expect(row['due_at'], DateTime(2026, 2, 1).millisecondsSinceEpoch);
      final tokens = await db.query('app_state', where: "key = 'snooze_tokens'");
      expect(tokens.single['int_value'], 7);
      final ledger = await db.query('token_transactions');
      expect(ledger.single['reason'], 'migration_adjustment');
      expect(ledger.single['delta'], 7);
      expect(ledger.single['balance_after'], 7);

      // Iteration 10: old sessions kept and treated as completed.
      final session = (await db.query('pomodoro_sessions')).single;
      expect(session['duration_minutes'], 25);
      expect(session['status'], 'completed');
      expect(session['actual_seconds'], isNull);
      expect(await db.query('active_timer'), isEmpty);

      // Iteration 7: existing tasks are "not started" as far as we know.
      expect(row['first_started_at'], isNull);
      expect(row['start_source'], isNull);
      await db.close();
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  group('createTaskWithSubtasks', () {
    late DatabaseHelper helper;
    late TaskRepository repo;

    setUp(() {
      helper = DatabaseHelper.withOpener(() => databaseFactory.openDatabase(
            inMemoryDatabasePath,
            options: OpenDatabaseOptions(
              version: databaseVersion,
              onConfigure: configureDatabase,
              onCreate: (db, v) => createSchema(db),
            ),
          ));
      repo = TaskRepository(helper);
    });

    tearDown(() async => helper.close());

    test('saves task, metadata and ordered subtasks together', () async {
      final id = await repo.createTaskWithSubtasks(
        title: 'Essay',
        description: '  notes  ',
        category: TaskCategory.essay,
        difficulty: Difficulty.hard,
        subtasks: const [
          NewSubtask(title: 'A', estimatedMinutes: 5),
          NewSubtask(title: 'B', estimatedMinutes: 30),
        ],
      );
      final db = await helper.database;
      final task = (await db.query('tasks', where: 'id = ?', whereArgs: [id])).single;
      expect(task['category'], 'essay');
      expect(task['difficulty'], 'hard');
      expect(task['description'], 'notes');
      final subs = await db.query('subtasks',
          where: 'task_id = ?', whereArgs: [id], orderBy: 'position');
      expect(subs.map((s) => s['title']), ['A', 'B']);
      expect(subs.map((s) => s['estimated_minutes']), [5, 30]);
    });

    test('a failing subtask insert rolls the whole task back', () async {
      final db = await helper.database;
      await db.execute('''
        CREATE TRIGGER fail_subtask BEFORE INSERT ON subtasks
        WHEN NEW.title = 'BOOM'
        BEGIN SELECT RAISE(ABORT, 'forced failure'); END;
      ''');
      await expectLater(
        repo.createTaskWithSubtasks(
          title: 'Should not persist',
          category: TaskCategory.general,
          subtasks: const [
            NewSubtask(title: 'ok', estimatedMinutes: 5),
            NewSubtask(title: 'BOOM', estimatedMinutes: 5),
          ],
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(await db.query('tasks'), isEmpty);
      expect(await db.query('subtasks'), isEmpty);
    });
  });
}
