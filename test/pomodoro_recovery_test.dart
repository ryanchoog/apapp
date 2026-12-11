// Pure engine tests for Iteration 10: persistence snapshots and recovery.
import 'package:anti_procrastination/logic/pomodoro_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 7, 9, 0);
  DateTime at(int minutes, [int seconds = 0]) =>
      t0.add(Duration(minutes: minutes, seconds: seconds));

  PomodoroEngine started({String id = 'S1', int? taskId, int? subtaskId}) =>
      PomodoroEngine()
        ..startFocus(t0, taskId: taskId, subtaskId: subtaskId, sessionId: id);

  PomodoroEngine restored(PomodoroSnapshot s, DateTime now,
      [List<PomodoroEvent>? sink]) {
    final e = PomodoroEngine();
    final r = e.restore(s, now);
    expect(r.status, RestoreStatus.restored);
    sink?.addAll(r.events);
    return e;
  }

  group('snapshot', () {
    test('idle has nothing to save', () {
      expect(PomodoroEngine().snapshot(t0), isNull);
    });

    test('running focus', () {
      final e = started(taskId: 3, subtaskId: 8);
      final s = e.snapshot(at(10))!;
      expect(s.sessionId, 'S1');
      expect(s.phase, PomodoroPhase.focus);
      expect(s.isPaused, isFalse);
      expect(s.endsAt, at(25));
      expect(s.pausedRemaining, isNull);
      expect(s.cycles, 0);
      expect(s.taskId, 3);
      expect(s.subtaskId, 8);
      expect(s.rewardAwarded, isFalse);
      expect(s.accumulatedFocus, const Duration(minutes: 10));
      expect(s.startedAt, t0);
    });

    test('paused time is excluded from accumulated focus', () {
      final e = started();
      e.pause(at(10));
      final s = e.snapshot(at(40))!;
      expect(s.isPaused, isTrue);
      expect(s.endsAt, isNull);
      expect(s.pausedRemaining, const Duration(minutes: 15));
      expect(s.accumulatedFocus, const Duration(minutes: 10));
      e.resume(at(40));
      expect(e.endsAt, at(55), reason: 'new end timestamp after resume');
      expect(e.focusElapsed(at(45)), const Duration(minutes: 15));
    });

    test('a break after a rewarded focus session', () {
      final e = started();
      e.tick(at(25));
      final s = e.snapshot(at(26))!;
      expect(s.phase, PomodoroPhase.shortBreak);
      expect(s.rewardAwarded, isTrue);
      expect(s.cycles, 1);
    });
  });

  group('restore', () {
    test('running timer continues with the right remaining time', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      final e = restored(s, at(12), events);
      expect(events, isEmpty);
      expect(e.isRunning, isTrue);
      expect(e.remaining(at(12)), const Duration(minutes: 13));
      expect(e.sessionId, 'S1');
    });

    test('a paused timer stays paused however long the app was closed', () {
      final src = started()..pause(at(10));
      final events = <PomodoroEvent>[];
      final e = restored(src.snapshot(at(10))!, at(600), events);
      expect(events, isEmpty);
      expect(e.isPaused, isTrue);
      expect(e.remaining(at(600)), const Duration(minutes: 15));
      e.resume(at(600));
      expect(e.endsAt, at(615));
    });

    test('reopened shortly after the end: one reward, break continues', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      final e = restored(s, at(27), events);
      expect(events.map((x) => x.kind), [PomodoroEventKind.focusCompleted]);
      expect(events.single.sessionId, 'S1');
      expect(events.single.at, at(25));
      expect(events.single.actualSeconds, 1500);
      expect(e.phase, PomodoroPhase.shortBreak);
      expect(e.remaining(at(27)), const Duration(minutes: 3));
      expect(e.completedInSet, 1);
    });

    test('focus and break both over: reward once, then idle', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      final e = restored(s, at(40), events);
      expect(events.map((x) => x.kind),
          [PomodoroEventKind.focusCompleted, PomodoroEventKind.breakCompleted]);
      expect(e.phase, PomodoroPhase.idle);
    });

    test('grace boundary: exactly 30 minutes late still counts', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      restored(s, at(55), events);
      expect(events.first.kind, PomodoroEventKind.focusCompleted);
    });

    test('one second past the grace period expires without reward', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      final e = restored(s, at(55, 1), events);
      expect(events.map((x) => x.kind), [PomodoroEventKind.focusExpired]);
      expect(e.phase, PomodoroPhase.idle);
      expect(e.completedInSet, 0, reason: 'an expired session is not a cycle');
    });

    test('days later: never more than one event, never a second reward', () {
      final s = started().snapshot(at(5))!;
      final events = <PomodoroEvent>[];
      restored(s, t0.add(const Duration(days: 3)), events);
      expect(events, hasLength(1));
      expect(events.single.kind, PomodoroEventKind.focusExpired);
    });

    test('an elapsed break goes back to idle without events that reward', () {
      final e0 = started()..tick(at(25));
      final s = e0.snapshot(at(26))!;
      final events = <PomodoroEvent>[];
      final e = restored(s, at(120), events);
      expect(events.map((x) => x.kind), [PomodoroEventKind.breakCompleted]);
      expect(e.phase, PomodoroPhase.idle);
      expect(e.completedInSet, 1, reason: 'the finished session still counts');
    });

    test('cycle counter and long break survive a restore', () {
      final e0 = PomodoroEngine();
      for (var i = 0; i < 3; i++) {
        final start = at(60 * i);
        e0.startFocus(start, sessionId: 'S$i');
        e0.tick(start.add(const Duration(minutes: 25)));
        e0.tick(start.add(const Duration(minutes: 30)));
      }
      final fourthStart = at(200);
      e0.startFocus(fourthStart, sessionId: 'S3');
      final s = e0.snapshot(fourthStart)!;
      expect(s.cycles, 3);
      final events = <PomodoroEvent>[];
      final e = restored(s, fourthStart.add(const Duration(minutes: 26)), events);
      expect(events.single.kind, PomodoroEventKind.focusCompleted);
      expect(e.phase, PomodoroPhase.longBreak);
      expect(e.remaining(fourthStart.add(const Duration(minutes: 26))),
          const Duration(minutes: 14));
      expect(e.completedInSet, 4);
    });

    test('short break lengths', () {
      final e = started()..tick(at(25));
      expect(e.phase, PomodoroPhase.shortBreak);
      expect(e.remaining(at(25)), const Duration(minutes: 5));
    });
  });

  group('clock changes', () {
    test('clock set back: the wait is capped to one phase length', () {
      final s = started().snapshot(at(10))!; // saved at 09:10, ends 09:25
      final now = t0.subtract(const Duration(days: 1));
      final e = PomodoroEngine();
      final r = e.restore(s, now);
      expect(r.status, RestoreStatus.restored);
      expect(r.clockAdjusted, isTrue);
      expect(e.remaining(now), const Duration(minutes: 25));
    });

    test('a tiny clock difference is not treated as a change', () {
      final s = started().snapshot(at(10))!;
      final e = PomodoroEngine();
      final r = e.restore(s, at(10).subtract(const Duration(seconds: 30)));
      expect(r.clockAdjusted, isFalse);
    });
  });

  group('invalid saved state is rejected', () {
    PomodoroSnapshot snap({
      String id = 'S1',
      PomodoroPhase phase = PomodoroPhase.focus,
      bool paused = false,
      DateTime? endsAt,
      Duration? remaining,
      int cycles = 0,
      bool rewarded = false,
    }) =>
        PomodoroSnapshot(
          sessionId: id,
          phase: phase,
          isPaused: paused,
          endsAt: endsAt,
          pausedRemaining: remaining,
          cycles: cycles,
          rewardAwarded: rewarded,
          accumulatedFocus: Duration.zero,
          savedAt: t0,
        );

    final cases = <String, PomodoroSnapshot>{
      'idle phase': snap(phase: PomodoroPhase.idle, endsAt: at(5)),
      'empty session id': snap(id: '', endsAt: at(5)),
      'negative cycles': snap(cycles: -1, endsAt: at(5)),
      'cycles too high': snap(cycles: 4, endsAt: at(5)),
      'focus already rewarded': snap(endsAt: at(5), rewarded: true),
      'break not rewarded': snap(phase: PomodoroPhase.shortBreak, endsAt: at(5)),
      'paused without remaining': snap(paused: true),
      'paused remaining too long':
          snap(paused: true, remaining: const Duration(hours: 2)),
      'paused negative': snap(paused: true, remaining: const Duration(minutes: -1)),
      'running without end': snap(),
    };
    cases.forEach((name, s) {
      test(name, () {
        final e = PomodoroEngine();
        final r = e.restore(s, at(1));
        expect(r.status, RestoreStatus.invalid);
        expect(r.events, isEmpty);
        expect(e.isActive, isFalse);
      });
    });
  });

  group('cancelling', () {
    test('reports only the focus time that really happened', () {
      final e = started()..pause(at(10));
      final ev = e.cancelFocus(at(50))!;
      expect(ev.kind, PomodoroEventKind.focusCancelled);
      expect(ev.actualSeconds, 600);
      expect(ev.sessionId, 'S1');
      expect(e.isActive, isFalse);
      expect(e.completedInSet, 0);
    });

    test('does nothing during a break', () {
      final e = started()..tick(at(25));
      expect(e.cancelFocus(at(26)), isNull);
      expect(e.phase, PomodoroPhase.shortBreak);
    });
  });
}
