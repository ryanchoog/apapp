// Provider-level tests for Iteration 9 using a fake notification service.
import 'package:anti_procrastination/data/activity_repository.dart';
import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/reward_repository.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/data/task_repository.dart';
import 'package:anti_procrastination/data/token_ledger.dart';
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
  late FakeNotifications notes;
  late RewardStore rewards;
  late TaskProvider provider;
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
    db = await helper.database;
    notes = FakeNotifications();
    rewards = RewardStore(RewardRepository(helper));
    provider = TaskProvider(
      TaskRepository(helper),
      rewards,
      StreakStore(ActivityRepository(helper)),
      notes,
    );
  });

  tearDown(() async {
    provider.dispose();
    await helper.close();
  });

  final base = DateTime.now();

  Future<int> addTask({int dueHours = 10, int targetHours = 2}) async {
    final id = await db.insert('tasks', {
      'title': 'Essay',
      'created_at': base.millisecondsSinceEpoch,
      'due_at': base.add(Duration(hours: dueHours)).millisecondsSinceEpoch,
      'reminder_minutes': 15,
      'target_at': base.add(Duration(hours: targetHours)).millisecondsSinceEpoch,
    });
    await provider.load();
    return id;
  }

  Future<void> giveTokens(int n) async {
    await adjustTokens(db, delta: n, reason: 'focus_session', at: base);
    await rewards.load();
  }

  test('a snooze reschedules only the target reminder', () async {
    final id = await addTask();
    await giveTokens(5);
    notes.scheduled.clear();
    notes.cancelled.clear();

    final out = await provider.rewardSnooze(
        taskId: id, extensionHours: 1, requestId: 'r1');

    expect(out.ok, isTrue);
    expect(out.reminderScheduled, isTrue);
    final targetId = TaskProvider.targetReminderId(id);
    expect(notes.scheduled.map((s) => s.id), [targetId]);
    expect(notes.cancelled, isNot(contains(id)), reason: 'official reminder intact');
    final task = provider.taskById(id)!;
    expect(notes.scheduled.single.when, task.targetAt);
    expect(task.dueAt!.difference(base).inHours, inInclusiveRange(9, 10),
        reason: 'official deadline unchanged');
    expect(rewards.tokens, 4);
  });

  test('a scheduling failure is reported and never charges twice', () async {
    final id = await addTask();
    await giveTokens(5);
    notes.failScheduling = true;

    final out = await provider.rewardSnooze(
        taskId: id, extensionHours: 1, requestId: 'r1');
    expect(out.ok, isTrue);
    expect(out.reminderScheduled, isFalse);
    expect(rewards.tokens, 4, reason: 'spent once');

    // The student taps again with the same confirmation.
    final again = await provider.rewardSnooze(
        taskId: id, extensionHours: 1, requestId: 'r1');
    expect(again.status, SnoozeOutcomeStatus.duplicate);
    expect(rewards.tokens, 4);
  });

  test('rapid double press spends once', () async {
    final id = await addTask();
    await giveTokens(5);
    final results = await Future.wait([
      provider.rewardSnooze(taskId: id, extensionHours: 1, requestId: 'r1'),
      provider.rewardSnooze(taskId: id, extensionHours: 1, requestId: 'r1'),
    ]);
    expect(results.where((r) => r.ok), hasLength(1));
    expect(results.where((r) => r.status == SnoozeOutcomeStatus.busy), hasLength(1));
    expect(rewards.tokens, 4);
    expect(await RewardRepository(helper).previousSnoozeCount(id), 1);
  });

  test('two different requests at once: only one is applied', () async {
    final id = await addTask();
    await giveTokens(9);
    final results = await Future.wait([
      provider.rewardSnooze(taskId: id, extensionHours: 1, requestId: 'a'),
      provider.rewardSnooze(taskId: id, extensionHours: 1, requestId: 'b'),
    ]);
    expect(results.where((r) => r.ok), hasLength(1));
    expect(rewards.tokens, 8);
  });

  test('insufficient tokens are blocked without changes', () async {
    final id = await addTask();
    final before = provider.taskById(id)!.targetAt;
    final out = await provider.rewardSnooze(
        taskId: id, extensionHours: 1, requestId: 'r1');
    expect(out.status, SnoozeOutcomeStatus.blocked);
    expect(rewards.tokens, 0);
    expect(provider.taskById(id)!.targetAt, before);
  });

  test('manual target change reschedules its reminder for free', () async {
    final id = await addTask();
    await giveTokens(2);
    notes.scheduled.clear();
    final newTarget = base.add(const Duration(hours: 5));
    final r = await provider.setPersonalTarget(id, newTarget);
    expect(r.ok, isTrue);
    expect(rewards.tokens, 2);
    expect(notes.scheduled.single.id, TaskProvider.targetReminderId(id));
  });

  test('completing or deleting a task cancels both reminders', () async {
    final id = await addTask();
    notes.cancelled.clear();
    await provider.setTaskCompleted(id, true);
    expect(notes.cancelled,
        containsAll([id, TaskProvider.targetReminderId(id)]));

    final other = await addTask();
    notes.cancelled.clear();
    await provider.deleteTask(other);
    expect(notes.cancelled,
        containsAll([other, TaskProvider.targetReminderId(other)]));
  });

  test('a snooze on a completed task is blocked', () async {
    final id = await addTask();
    await giveTokens(5);
    await provider.setTaskCompleted(id, true);
    final out = await provider.rewardSnooze(
        taskId: id, extensionHours: 1, requestId: 'r1');
    expect(out.status, SnoozeOutcomeStatus.blocked);
    expect(rewards.tokens, 5);
  });
}
