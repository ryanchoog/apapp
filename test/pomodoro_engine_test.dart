import 'package:anti_procrastination/logic/pomodoro_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 7, 9, 0);
  DateTime at(int minutes, [int seconds = 0]) =>
      t0.add(Duration(minutes: minutes, seconds: seconds));

  /// Starts a focus session and lets it (and nothing else) finish.
  List<PomodoroEvent> finishFocus(PomodoroEngine e, DateTime start) {
    e.startFocus(start);
    return e.tick(start.add(e.config.focus));
  }

  group('single cycle (FR7)', () {
    test('starts a 25-minute focus session', () {
      final e = PomodoroEngine()..startFocus(t0);
      expect(e.phase, PomodoroPhase.focus);
      expect(e.remaining(t0), const Duration(minutes: 25));
      expect(e.remaining(at(10)), const Duration(minutes: 15));
    });

    test('nothing happens before the end', () {
      final e = PomodoroEngine()..startFocus(t0);
      expect(e.tick(at(24, 59)), isEmpty);
      expect(e.phase, PomodoroPhase.focus);
    });

    test('focus ends with one event, then a 5-minute break', () {
      final e = PomodoroEngine()..startFocus(t0, taskId: 7);
      final events = e.tick(at(25));
      expect(events, hasLength(1));
      expect(events.first.kind, PomodoroEventKind.focusCompleted);
      expect(events.first.taskId, 7);
      expect(events.first.focusMinutes, 25);
      expect(e.phase, PomodoroPhase.shortBreak);
      expect(e.remaining(at(25)), const Duration(minutes: 5));
    });

    test('the break returns to idle', () {
      final e = PomodoroEngine()..startFocus(t0);
      e.tick(at(25));
      final events = e.tick(at(30));
      expect(events.single.kind, PomodoroEventKind.breakCompleted);
      expect(e.phase, PomodoroPhase.idle);
    });

    test('startFocus is ignored while a session is active', () {
      final e = PomodoroEngine()..startFocus(t0, taskId: 1);
      e.startFocus(at(5), taskId: 2);
      expect(e.taskId, 1);
      expect(e.remaining(at(5)), const Duration(minutes: 20));
    });
  });

  group('catching up after the app was in the background', () {
    test('break time counts from when focus really ended', () {
      final e = PomodoroEngine()..startFocus(t0);
      final events = e.tick(at(28)); // 3 minutes late
      expect(events, hasLength(1));
      expect(e.phase, PomodoroPhase.shortBreak);
      expect(e.remaining(at(28)), const Duration(minutes: 2));
    });

    test('focus and break both finished while away (within the grace period)', () {
      final e = PomodoroEngine()..startFocus(t0);
      final events = e.tick(at(40));
      expect(events.map((x) => x.kind), [
        PomodoroEventKind.focusCompleted,
        PomodoroEventKind.breakCompleted,
      ]);
      expect(events.first.at, at(25));
      expect(e.phase, PomodoroPhase.idle);
    });
  });

  group('long break after 4 cycles (FR8)', () {
    test('the 4th focus session is followed by a 15-minute break', () {
      final e = PomodoroEngine();
      var now = t0;
      for (var i = 1; i <= 3; i++) {
        finishFocus(e, now);
        expect(e.phase, PomodoroPhase.shortBreak, reason: 'cycle $i');
        now = now.add(const Duration(minutes: 30));
        e.tick(now); // short break ends
        expect(e.phase, PomodoroPhase.idle);
      }
      expect(e.completedInSet, 3);

      e.startFocus(now);
      expect(e.upcomingBreak, const Duration(minutes: 15));
      final fourthEnd = now.add(const Duration(minutes: 25));
      e.tick(fourthEnd);
      expect(e.phase, PomodoroPhase.longBreak);
      expect(e.remaining(fourthEnd), const Duration(minutes: 15));
      expect(e.completedInSet, 4);
    });

    test('the set restarts after the long break', () {
      final e = PomodoroEngine();
      var now = t0;
      for (var i = 1; i <= 4; i++) {
        e.startFocus(now);
        now = now.add(const Duration(minutes: 25));
        e.tick(now);
        now = now.add(Duration(minutes: i == 4 ? 15 : 5));
        e.tick(now);
      }
      expect(e.phase, PomodoroPhase.idle);
      expect(e.completedInSet, 0);

      e.startFocus(now);
      expect(e.upcomingBreak, const Duration(minutes: 5));
      e.tick(now.add(const Duration(minutes: 25)));
      expect(e.phase, PomodoroPhase.shortBreak);
    });
  });

  group('stopping and skipping', () {
    test('a stopped focus session earns nothing and is not counted', () {
      final e = PomodoroEngine();
      finishFocus(e, t0);
      e.skipBreak();
      e.startFocus(at(40));
      e.cancelFocus();
      expect(e.phase, PomodoroPhase.idle);
      expect(e.tick(at(200)), isEmpty);
      expect(e.completedInSet, 1);
    });

    test('skipBreak ends the break', () {
      final e = PomodoroEngine()..startFocus(t0);
      e.tick(at(25));
      e.skipBreak();
      expect(e.phase, PomodoroPhase.idle);
    });

    test('cancelFocus does nothing during a break', () {
      final e = PomodoroEngine()..startFocus(t0);
      e.tick(at(25));
      e.cancelFocus();
      expect(e.phase, PomodoroPhase.shortBreak);
    });
  });

  group('pause and resume', () {
    test('time does not run while paused', () {
      final e = PomodoroEngine()..startFocus(t0);
      e.pause(at(10));
      expect(e.isPaused, true);
      expect(e.remaining(at(10)), const Duration(minutes: 15));
      expect(e.tick(at(120)), isEmpty);
      expect(e.remaining(at(120)), const Duration(minutes: 15));
      expect(e.endsAt, isNull);
    });

    test('resume continues with the remaining time', () {
      final e = PomodoroEngine()..startFocus(t0);
      e.pause(at(10));
      e.resume(at(60));
      expect(e.endsAt, at(75));
      expect(e.tick(at(74)), isEmpty);
      expect(e.tick(at(75)).single.kind, PomodoroEventKind.focusCompleted);
    });
  });

  test('progress goes from 0 to 1', () {
    final e = PomodoroEngine()..startFocus(t0);
    expect(e.progress(t0), 0);
    expect(e.progress(at(5)), closeTo(0.2, 1e-9));
    expect(e.progress(at(25)), 1);
  });
}
