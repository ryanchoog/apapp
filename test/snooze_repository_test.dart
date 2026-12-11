// Database tests for Iteration 9. Need the native sqlite3 library, like
// migration_test.dart.
import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/reward_repository.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/data/task_repository.dart';
import 'package:anti_procrastination/data/token_ledger.dart';
import 'package:anti_procrastination/logic/snooze_planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final now = DateTime(2026, 12, 7, 12);
  DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 7, h, m);

  late DatabaseHelper helper;
  late RewardRepository repo;
  late Database db;

  setUp(() async {
    helper = DatabaseHelper.withOpener(() => databaseFactory.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: databaseVersion,
            onConfigure: configureDatabase,
            onCreate: (db, v) => createSchema(db),
          ),
        ));
    repo = RewardRepository(helper);
    db = await helper.database;
  });

  tearDown(() async => helper.close());

  Future<int> addTask({
    DateTime? due,
    DateTime? target,
    bool completed = false,
  }) =>
      db.insert('tasks', {
        'title': 'Task',
        'created_at': at(8).millisecondsSinceEpoch,
        'due_at': (due ?? at(20)).millisecondsSinceEpoch,
        'target_at': (target ?? at(14)).millisecondsSinceEpoch,
        'completed_at': completed ? at(9).millisecondsSinceEpoch : null,
      });

  Future<void> giveTokens(int n) =>
      adjustTokens(db, delta: n, reason: 'focus_session', at: now);

  Future<Map<String, Object?>> taskRow(int id) async =>
      (await db.query('tasks', where: 'id = ?', whereArgs: [id])).single;

  Future<int> ledgerSum() async =>
      (await db.rawQuery('SELECT COALESCE(SUM(delta),0) AS s FROM token_transactions'))
          .first['s'] as int;

  Future<SnoozeResult> snooze(int taskId, int hours, String request) =>
      repo.applyRewardSnooze(
        taskId: taskId,
        extensionHours: hours,
        requestId: request,
        now: now,
      );

  group('reward snooze', () {
    test('success spends tokens, moves only the target and writes history', () async {
      final id = await addTask();
      await giveTokens(5);

      final r = await snooze(id, 2, 'r1');

      expect(r.status, SnoozeStatus.success);
      expect(r.plan!.cost, 2);
      final row = await taskRow(id);
      expect(row['target_at'], at(16).millisecondsSinceEpoch);
      expect(row['due_at'], at(20).millisecondsSinceEpoch, reason: 'official deadline untouched');
      expect(await repo.getTokens(), 3);

      final history = await repo.targetHistory(id);
      expect(history, hasLength(1));
      expect(history.single['kind'], 'reward_snooze');
      expect(history.single['old_target_at'], at(14).millisecondsSinceEpoch);
      expect(history.single['new_target_at'], at(16).millisecondsSinceEpoch);
      expect(history.single['token_cost'], 2);
      expect(history.single['extension_hours'], 2);
      expect(history.single['task_id'], id);
      expect(history.single['created_at'], now.millisecondsSinceEpoch);

      final tx = (await repo.tokenTransactions()).first;
      expect(tx['delta'], -2);
      expect(tx['reason'], 'snooze');
      expect(tx['balance_after'], 3);
      expect(await ledgerSum(), 3, reason: 'history adds up to the balance');
    });

    test('repeated snoozes cost more', () async {
      final id = await addTask(due: at(23), target: at(13));
      await giveTokens(20);
      await snooze(id, 1, 'a'); // 1 token, target 14
      await snooze(id, 1, 'b'); // 2 tokens, target 15
      await snooze(id, 1, 'c'); // 3 tokens, target 16
      final fourth = await snooze(id, 1, 'd'); // still 3 tokens
      expect(fourth.plan!.cost, 3);
      expect(await repo.getTokens(), 20 - 1 - 2 - 3 - 3);
      expect(await repo.previousSnoozeCount(id), 4);
    });

    test('a database failure rolls everything back', () async {
      final id = await addTask();
      await giveTokens(5);
      await db.execute('''
        CREATE TRIGGER fail_history BEFORE INSERT ON target_history
        BEGIN SELECT RAISE(ABORT, 'forced failure'); END;
      ''');

      await expectLater(snooze(id, 1, 'r1'), throwsA(isA<DatabaseException>()));

      expect(await repo.getTokens(), 5);
      expect((await taskRow(id))['target_at'], at(14).millisecondsSinceEpoch);
      expect(await repo.targetHistory(id), isEmpty);
      expect(await db.query('token_transactions', where: "reason = 'snooze'"), isEmpty);
    });

    test('the same request id never spends twice', () async {
      final id = await addTask();
      await giveTokens(5);
      final first = await snooze(id, 1, 'same');
      final second = await snooze(id, 1, 'same');
      expect(first.status, SnoozeStatus.success);
      expect(second.status, SnoozeStatus.duplicate);
      expect(await repo.getTokens(), 4);
      expect(await repo.targetHistory(id), hasLength(1));
    });

    test('blocked requests change nothing', () async {
      final id = await addTask();
      final done = await addTask(completed: true);
      await giveTokens(1);

      final cases = <(int, int, SnoozeBlock)>[
        (id, 2, SnoozeBlock.insufficientTokens), // costs 2, has 1
        (id, 4, SnoozeBlock.invalidDuration),
        (done, 1, SnoozeBlock.taskCompleted),
        (9999, 1, SnoozeBlock.taskUnavailable),
      ];
      for (final (taskId, hours, expected) in cases) {
        final r = await snooze(taskId, hours, 'req-$taskId-$hours');
        expect(r.status, SnoozeStatus.blocked);
        expect(r.plan!.block, expected);
      }
      expect(await repo.getTokens(), 1);
      expect(await db.query('target_history'), isEmpty);
    });

    test('official deadline boundary', () async {
      final ok = await addTask(due: at(17), target: at(14));
      final over = await addTask(due: at(16, 59), target: at(14));
      await giveTokens(10);
      expect((await snooze(ok, 3, 'ok')).status, SnoozeStatus.success);
      final r = await snooze(over, 3, 'over');
      expect(r.plan!.block, SnoozeBlock.exceedsOfficialDeadline);
      expect(await repo.getTokens(), 7);
    });
  });

  group('token balance', () {
    test('cannot become negative (code check)', () async {
      await giveTokens(1);
      await expectLater(
        adjustTokens(db, delta: -2, reason: 'snooze', at: now),
        throwsA(isA<StateError>()),
      );
      expect(await repo.getTokens(), 1);
    });

    test('cannot become negative (database rule)', () async {
      await expectLater(
        db.insert('app_state', {'key': tokensKey, 'int_value': -1},
            conflictAlgorithm: ConflictAlgorithm.replace),
        throwsA(isA<DatabaseException>()),
      );
      await giveTokens(2);
      await expectLater(
        db.update('app_state', {'int_value': -5}, where: 'key = ?', whereArgs: [tokensKey]),
        throwsA(isA<DatabaseException>()),
      );
      expect(await repo.getTokens(), 2);
    });

    test('focus session awards once per session id', () async {
      Future<bool> award() => repo.finalizeFocusSession(
            sessionId: 'abc',
            taskId: null,
            plannedSeconds: 1500,
            actualSeconds: 1500,
            completedAt: now,
          );
      expect(await award(), isTrue);
      expect(await award(), isFalse);
      expect(await repo.getTokens(), 1);
      expect(await db.query('pomodoro_sessions'), hasLength(1));
      expect(await ledgerSum(), 1);
    });
  });

  group('manual target (ordinary rescheduling)', () {
    test('is free, logged as manual and not counted as a snooze', () async {
      final id = await addTask();
      await giveTokens(3);
      final r = await repo.setManualTarget(taskId: id, newTarget: at(18), now: now);
      expect(r.ok, isTrue);
      expect((await taskRow(id))['target_at'], at(18).millisecondsSinceEpoch);
      expect(await repo.getTokens(), 3);
      final h = (await repo.targetHistory(id)).single;
      expect(h['kind'], 'manual_target');
      expect(h['token_cost'], 0);
      expect(h['old_target_at'], at(14).millisecondsSinceEpoch);
      expect(await repo.previousSnoozeCount(id), 0, reason: 'does not raise snooze cost');
    });

    test('cannot pass the official deadline; can be cleared', () async {
      final id = await addTask();
      final late = await repo.setManualTarget(taskId: id, newTarget: at(21), now: now);
      expect(late.block, TargetBlock.afterDeadline);
      final cleared = await repo.setManualTarget(taskId: id, newTarget: null, now: now);
      expect(cleared.ok, isTrue);
      expect((await taskRow(id))['target_at'], isNull);
    });

    test('completed tasks cannot be rescheduled', () async {
      final id = await addTask(completed: true);
      final r = await repo.setManualTarget(taskId: id, newTarget: at(15), now: now);
      expect(r.block, TargetBlock.taskCompleted);
    });
  });

  group('editing the official deadline', () {
    test('moves only the deadline and clamps a target that would pass it', () async {
      final id = await addTask(due: at(20), target: at(18));
      await TaskRepository(helper).setTaskDeadline(id, at(16), null);
      final row = await taskRow(id);
      expect(row['due_at'], at(16).millisecondsSinceEpoch);
      expect(row['target_at'], at(16).millisecondsSinceEpoch);
    });

    test('keeps an earlier target; clearing the deadline clears the target', () async {
      final id = await addTask(due: at(20), target: at(14));
      final tasks = TaskRepository(helper);
      await tasks.setTaskDeadline(id, at(22), 15);
      expect((await taskRow(id))['target_at'], at(14).millisecondsSinceEpoch);
      await tasks.setTaskDeadline(id, null, null);
      expect((await taskRow(id))['target_at'], isNull);
    });
  });
}
