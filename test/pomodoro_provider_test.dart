// Provider + database tests for Iteration 10 (persistent timer, recovery,
// exactly-once rewards, notifications). Use an injected clock and in-memory
// databases; "restarting the app" means building a new provider on the same
// database.


import 'package:anti_procrastination/data/activity_repository.dart';
import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/pomodoro_state_repository.dart';
import 'package:anti_procrastination/data/reward_repository.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/logic/pomodoro_engine.dart';
import 'package:anti_procrastination/logic/pomodoro_provider.dart';
import 'package:anti_procrastination/logic/reward_store.dart';
import 'package:anti_procrastination/logic/streak_calculator.dart' show epochDayOf;
import 'package:anti_procrastination/logic/streak_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final t0 = DateTime(2026, 12, 7, 9, 0);
  late DateTime now;
  late DatabaseHelper helper;
  late Database db;
  late FakeNotifications notes;
  late PomodoroStateRepository stateRepo;
  final providers = <PomodoroProvider>[];
  final startedTasks = <int>[];

  DateTime plus(int minutes, [int seconds = 0]) =>
      t0.add(Duration(minutes: minutes, seconds: seconds));

  /// A new provider on the same database = the app was restarted.
  PomodoroProvider makeProvider() {
    final p = PomodoroProvider(
      RewardStore(RewardRepository(helper)),
      StreakStore(ActivityRepository(helper)),
      notifications: notes,
      stateRepository: stateRepo,
      clock: () => now,
      autoTick: false,
      onTaskStarted: (id) async => startedTasks.add(id),
    );
    providers.add(p);
    return p;
  }

  setUp(() async {
    now = t0;
    startedTasks.clear();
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
    stateRepo = PomodoroStateRepository(helper);
  });

  tearDown(() async {
    for (final p in providers) {
      p.dispose();
    }
    providers.clear();
    await helper.close();
  });

  Future<int> tokens() => RewardRepository(helper).getTokens();
  /// Activity rows for the day the session finished (startFocus also records
  /// "today" with the real clock, which is a different day in these tests).
  Future<List<Map<String, Object?>>> sessionDay() => db.query('activity_days',
      where: 'day = ?', whereArgs: [epochDayOf(t0)]);
  Future<List<Map<String, Object?>>> sessions() =>
      db.query('pomodoro_sessions', orderBy: 'id');

  group('persistence and restart', () {
    test('a running focus session is restored with the right remaining time',
        () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(10);

      final p2 = makeProvider();
      await p2.init();
      expect(p2.isActive, isTrue);
      expect(p2.phase, PomodoroPhase.focus);
      expect(p2.isPaused, isFalse);
      expect(p2.remaining, const Duration(minutes: 15));
      expect(await tokens(), 0);
    });

    test('a session linked to a task marks that task as started', () async {
      final p = makeProvider();
      await p.startFocus();
      expect(startedTasks, isEmpty);
      await p.stopFocus();
      await p.startFocus(taskId: 7);
      expect(startedTasks, [7]);
    });

    test('a paused session is restored paused, with its remaining time', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(5);
      await p1.pause();
      now = plus(600);

      final p2 = makeProvider();
      await p2.init();
      expect(p2.isPaused, isTrue);
      expect(p2.remaining, const Duration(minutes: 20));
      expect(await tokens(), 0);

      await p2.resume();
      expect(p2.remaining, const Duration(minutes: 20));
    });

    test('task and subtask association is saved and restored', () async {
      final task = await db.insert('tasks', {
        'title': 'Essay',
        'created_at': t0.millisecondsSinceEpoch,
      });
      final step = await db.insert('subtasks', {'task_id': task, 'title': 'Outline'});
      final p1 = makeProvider();
      await p1.startFocus(taskId: task, subtaskId: step);

      final p2 = makeProvider();
      await p2.init();
      expect(p2.taskId, task);
      expect(p2.subtaskId, step);

      now = plus(26);
      await p2.tick();
      final row = (await sessions()).single;
      expect(row['task_id'], task);
      expect(row['subtask_id'], step);
    });

    test('the cycle counter survives a restart during a break', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(25);
      await p1.tick();
      expect(p1.completedInSet, 1);

      final p2 = makeProvider();
      await p2.init();
      expect(p2.phase, PomodoroPhase.shortBreak);
      expect(p2.completedInSet, 1);
    });

    test('state is cleared when the timer goes idle', () async {
      final p = makeProvider();
      await p.startFocus();
      expect(await stateRepo.load(), isNotNull);
      now = plus(25);
      await p.tick();
      now = plus(31);
      await p.tick();
      expect(p.isActive, isFalse);
      expect(await stateRepo.load(), isNull);
    });

    test('unreadable or invalid saved state is ignored and removed', () async {
      await db.insert('active_timer', {
        'id': 1,
        'session_id': 'X',
        'phase': 'bogus',
        'is_paused': 0,
        'ends_at': plus(5).millisecondsSinceEpoch,
        'cycles': 0,
        'reward_awarded': 0,
        'accumulated_focus_ms': 0,
        'saved_at': t0.millisecondsSinceEpoch,
      });
      var p = makeProvider();
      await p.init();
      expect(p.isActive, isFalse);
      expect(await db.query('active_timer'), isEmpty);

      await db.insert('active_timer', {
        'id': 1,
        'session_id': 'Y',
        'phase': 'focus',
        'is_paused': 1,
        'paused_remaining_ms': const Duration(hours: 99).inMilliseconds,
        'cycles': 0,
        'reward_awarded': 0,
        'accumulated_focus_ms': 0,
        'saved_at': t0.millisecondsSinceEpoch,
      });
      p = makeProvider();
      await p.init();
      expect(p.isActive, isFalse);
      expect(await db.query('active_timer'), isEmpty);
      expect(await tokens(), 0);
    });
  });

  group('reopening after the expected end', () {
    test('within the grace period: exactly one reward and a saved session',
        () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(27); // 2 minutes after the end

      final p2 = makeProvider();
      await p2.init();
      expect(await tokens(), 1);
      expect(p2.phase, PomodoroPhase.shortBreak);
      expect(p2.remaining, const Duration(minutes: 3));
      final row = (await sessions()).single;
      expect(row['status'], 'completed');
      expect(row['actual_seconds'], 1500);
      expect(await sessionDay(), hasLength(1));
    });

    test('a repeat callback or a second restart never rewards twice', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      final beforeReward = await stateRepo.load();
      now = plus(27);

      final p2 = makeProvider();
      await p2.init();
      expect(await tokens(), 1);

      // Crash window: the reward was saved but the timer state still says
      // "focus running" (the old snapshot comes back).
      await stateRepo.save(beforeReward!);
      final p3 = makeProvider();
      await p3.init();
      expect(await tokens(), 1);
      expect(await sessions(), hasLength(1));
      expect(await sessionDay(), hasLength(1));

      // Repeated resume callbacks.
      await p3.onAppResumed();
      await p3.onAppResumed();
      expect(await tokens(), 1);
    });

    test('coming back to the foreground rewards once', () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(26);
      await p.onAppResumed();
      await p.onAppResumed();
      expect(await tokens(), 1);
    });

    test('far too late: no reward, no focus time, recorded as expired', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(120);

      final p2 = makeProvider();
      final messages = <String>[];
      p2.messages.listen(messages.add);
      await p2.init();
      await Future<void>.delayed(Duration.zero);

      expect(await tokens(), 0);
      expect(p2.isActive, isFalse);
      final row = (await sessions()).single;
      expect(row['status'], 'expired');
      expect(row['actual_seconds'], 0);
      expect(await db.query('active_timer'), isEmpty);
      expect(messages.single, contains('not counted'));
    });

    test('days later is still at most one (expired) session', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = t0.add(const Duration(days: 4));
      final p2 = makeProvider();
      await p2.init();
      expect(await tokens(), 0);
      expect(await sessions(), hasLength(1));
    });

    test('the device clock set back is handled and reported', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = t0.subtract(const Duration(days: 1));

      final p2 = makeProvider();
      final messages = <String>[];
      p2.messages.listen(messages.add);
      await p2.init();
      await Future<void>.delayed(Duration.zero);
      expect(p2.isActive, isTrue);
      expect(p2.remaining, const Duration(minutes: 25));
      expect(messages.single, contains('clock changed'));
    });
  });

  group('cancelling', () {
    test('records the focus time that happened and awards nothing', () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(10);
      await p.stopFocus();
      expect(await tokens(), 0);
      expect(p.isActive, isFalse);
      final row = (await sessions()).single;
      expect(row['status'], 'cancelled');
      expect(row['actual_seconds'], 600);
      expect(p.completedInSet, 0);
    });

    test('paused time is not counted as focus time', () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(5);
      await p.pause();
      now = plus(105);
      await p.resume();
      now = plus(110);
      await p.stopFocus();
      expect((await sessions()).single['actual_seconds'], 600);
    });

    test('sessions under a minute are not recorded', () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(0, 30);
      await p.stopFocus();
      expect(await sessions(), isEmpty);
    });
  });

  group('ordinary countdown and breaks', () {
    test('completion by ticking: one token, then a short break, then idle',
        () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(24, 59);
      await p.tick();
      expect(await tokens(), 0);
      now = plus(25);
      await p.tick();
      await p.tick();
      expect(await tokens(), 1);
      expect(p.phase, PomodoroPhase.shortBreak);
      now = plus(30);
      await p.tick();
      expect(p.phase, PomodoroPhase.idle);
      expect(await tokens(), 1);
    });

    test('the fourth session is followed by a long break', () async {
      final p = makeProvider();
      var start = t0;
      for (var i = 0; i < 4; i++) {
        now = start;
        await p.startFocus();
        now = start.add(const Duration(minutes: 25));
        await p.tick();
        if (i < 3) {
          expect(p.phase, PomodoroPhase.shortBreak);
          now = start.add(const Duration(minutes: 30));
          await p.tick();
          start = start.add(const Duration(minutes: 40));
        }
      }
      expect(p.phase, PomodoroPhase.longBreak);
      expect(p.completedInSet, 4);
      expect(p.remaining, const Duration(minutes: 15));
      expect(await tokens(), 4);
    });
  });

  group('notifications', () {
    test('start schedules the end of focus and the end of the break', () async {
      final p = makeProvider();
      await p.startFocus();
      expect(notes.scheduled.map((s) => s.when), [plus(25), plus(30)]);
    });

    test('pause cancels, resume schedules from the new end', () async {
      final p = makeProvider();
      await p.startFocus();
      now = plus(10);
      notes.scheduled.clear();
      notes.cancelled.clear();
      await p.pause();
      expect(notes.cancelled, hasLength(2));
      expect(notes.scheduled, isEmpty);

      now = plus(40);
      await p.resume();
      expect(notes.scheduled.map((s) => s.when), [plus(55), plus(60)]);
    });

    test('stopping cancels both notifications', () async {
      final p = makeProvider();
      await p.startFocus();
      notes.scheduled.clear();
      notes.cancelled.clear();
      await p.stopFocus();
      expect(notes.cancelled, hasLength(2));
      expect(notes.scheduled, isEmpty);
    });

    test('recovery re-schedules for what is still pending', () async {
      final p1 = makeProvider();
      await p1.startFocus();
      now = plus(10);
      notes.scheduled.clear();
      final p2 = makeProvider();
      await p2.init();
      expect(notes.scheduled.map((s) => s.when), [plus(25), plus(30)]);
    });

    test('a denied permission is reported once and the timer still works',
        () async {
      notes.permissionGranted = false;
      final p = makeProvider();
      final messages = <String>[];
      p.messages.listen(messages.add);
      await p.startFocus();
      await Future<void>.delayed(Duration.zero);
      expect(messages.single, contains('Notifications are off'));
      expect(p.isActive, isTrue);

      await p.stopFocus();
      await p.startFocus();
      expect(notes.permissionRequests, 1);
    });

    test('a failed scheduling call does not break the timer', () async {
      notes.failScheduling = true;
      final p = makeProvider();
      await p.startFocus();
      expect(p.isActive, isTrue);
      now = plus(25);
      await p.tick();
      expect(await tokens(), 1);
    });
  });
}
