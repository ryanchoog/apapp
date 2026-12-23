// Initiation tracking (Iteration 7). Needs the native sqlite3 library, like
// the other database tests.
import 'package:anti_procrastination/data/activity_repository.dart';
import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/reward_repository.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/data/task_repository.dart';
import 'package:anti_procrastination/logic/reward_store.dart';
import 'package:anti_procrastination/logic/streak_store.dart';
import 'package:anti_procrastination/logic/task_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late DatabaseHelper helper;
  late Database db;
  late TaskRepository repo;
  late TaskProvider provider;

  setUp(() async {
    helper = DatabaseHelper.withOpener(() => databaseFactory.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: databaseVersion,
            onConfigure: configureDatabase,
            onCreate: (db, v) => createSchema(db),
          ),
        ));
    db = await helper.database;
    repo = TaskRepository(helper);
    provider = TaskProvider(
      repo,
      RewardStore(RewardRepository(helper)),
      StreakStore(ActivityRepository(helper)),
      FakeNotifications(),
    );
  });

  tearDown(() async {
    provider.dispose();
    await helper.close();
  });

  Future<int> addTask() => db.insert('tasks', {
        'title': 'Essay',
        'created_at': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      });

  Future<Map<String, Object?>> row(int id) async =>
      (await db.query('tasks', where: 'id = ?', whereArgs: [id])).single;

  test('new tasks have not been started', () async {
    final id = await addTask();
    expect((await row(id))['first_started_at'], isNull);
    expect((await row(id))['start_source'], isNull);
  });

  test('only the first start is recorded', () async {
    final id = await addTask();
    final first = DateTime(2026, 12, 7, 9);
    expect(await repo.markTaskStarted(id, 'focus', first), isTrue);
    expect(await repo.markTaskStarted(id, 'start_working', DateTime(2026, 12, 8)), isFalse);
    final r = await row(id);
    expect(r['first_started_at'], first.millisecondsSinceEpoch);
    expect(r['start_source'], 'focus');
  });

  test('the provider records a start and exposes it on the task', () async {
    final id = await addTask();
    await provider.load();
    expect(provider.taskById(id)!.startedAt, isNull);
    await provider.markStarted(id, 'start_working');
    final task = provider.taskById(id)!;
    expect(task.startedAt, isNotNull);
    expect(task.startSource, 'start_working');
  });

  test('ticking off a step counts as starting the task', () async {
    final id = await addTask();
    final step = await db.insert('subtasks', {'task_id': id, 'title': 'Outline'});
    await db.insert('subtasks', {'task_id': id, 'title': 'Draft'});
    await provider.load();
    await provider.setSubtaskDone(id, step, true);
    final r = await row(id);
    expect(r['first_started_at'], isNotNull);
    expect(r['start_source'], 'subtask');
  });

  test('unticking a step does not count as starting', () async {
    final id = await addTask();
    final step = await db.insert('subtasks', {'task_id': id, 'title': 'Outline'});
    await provider.load();
    await provider.setSubtaskDone(id, step, false);
    expect((await row(id))['first_started_at'], isNull);
  });

  test('marking a missing task is harmless', () async {
    expect(await repo.markTaskStarted(9999, 'focus', DateTime.now()), isFalse);
  });
}
