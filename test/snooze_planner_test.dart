import 'package:anti_procrastination/logic/snooze_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 7, 12);
  DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 7, h, m);

  SnoozePlan plan({
    bool exists = true,
    bool completed = false,
    DateTime? deadline,
    DateTime? target,
    int previous = 0,
    int balance = 10,
    int hours = 1,
    bool noDeadline = false,
    bool noTarget = false,
    SnoozeConfig config = defaultSnoozeConfig,
  }) =>
      planSnooze(
        taskExists: exists,
        isCompleted: completed,
        officialDeadline: noDeadline ? null : (deadline ?? at(20)),
        personalTarget: noTarget ? null : (target ?? at(14)),
        previousSnoozes: previous,
        balance: balance,
        extensionHours: hours,
        now: now,
        config: config,
      );

  group('snoozeCost', () {
    test('first snooze costs 1 token per hour', () {
      expect([1, 2, 3].map((h) => snoozeCost(previousSnoozes: 0, extensionHours: h)),
          [1, 2, 3]);
    });
    test('second snooze costs double, third and later triple (capped)', () {
      expect([1, 2, 3].map((h) => snoozeCost(previousSnoozes: 1, extensionHours: h)),
          [2, 4, 6]);
      for (final prev in [2, 3, 4, 10]) {
        expect([1, 2, 3].map((h) => snoozeCost(previousSnoozes: prev, extensionHours: h)),
            [3, 6, 9],
            reason: 'previous = $prev');
      }
    });
    test('multiplier cap is configurable', () {
      const cfg = SnoozeConfig(maxCostMultiplier: 2);
      expect(snoozeCost(previousSnoozes: 5, extensionHours: 3, config: cfg), 6);
    });
    test('invalid input costs nothing', () {
      expect(snoozeCost(previousSnoozes: 0, extensionHours: 0), 0);
      expect(snoozeCost(previousSnoozes: -1, extensionHours: 1), 0);
    });
  });

  group('planSnooze', () {
    test('first 1 h snooze moves the target and keeps the deadline', () {
      final p = plan();
      expect(p.allowed, isTrue);
      expect(p.cost, 1);
      expect(p.oldTarget, at(14));
      expect(p.newTarget, at(15));
      expect(p.officialDeadline, at(20));
      expect(p.buffer, const Duration(hours: 5));
      expect(p.isLowBuffer(), isFalse);
    });

    test('repeated snooze costs more', () {
      final p = plan(previous: 1, hours: 2);
      expect(p.cost, 4);
      expect(p.newTarget, at(16));
    });

    test('maximum multiplier applies from the third snooze', () {
      final p = plan(target: at(13), deadline: at(23), previous: 5, hours: 3, balance: 20);
      expect(p.cost, 9);
      expect(p.newTarget, at(16));
    });

    test('a target that already passed is extended from now', () {
      final p = plan(target: at(10));
      expect(p.newTarget, at(13));
    });

    test('new target equal to the official deadline is allowed', () {
      final p = plan(deadline: at(17), hours: 3);
      expect(p.allowed, isTrue);
      expect(p.newTarget, at(17));
      expect(p.buffer, Duration.zero);
      expect(p.isLowBuffer(), isTrue);
    });

    test('one minute past the official deadline is blocked', () {
      final p = plan(deadline: at(16, 59), hours: 3);
      expect(p.block, SnoozeBlock.exceedsOfficialDeadline);
      expect(p.allowed, isFalse);
    });

    test('insufficient tokens', () {
      final p = plan(previous: 1, hours: 2, balance: 2);
      expect(p.cost, 4);
      expect(p.block, SnoozeBlock.insufficientTokens);
    });

    test('exact balance is enough', () {
      expect(plan(previous: 1, hours: 2, balance: 4).allowed, isTrue);
    });

    test('exceeding the deadline is reported before missing tokens', () {
      final p = plan(deadline: at(15), hours: 3, balance: 0);
      expect(p.block, SnoozeBlock.exceedsOfficialDeadline);
    });

    test('completed, unavailable, no deadline, no target', () {
      expect(plan(completed: true).block, SnoozeBlock.taskCompleted);
      expect(plan(exists: false).block, SnoozeBlock.taskUnavailable);
      expect(plan(noDeadline: true).block, SnoozeBlock.noOfficialDeadline);
      expect(plan(noTarget: true).block, SnoozeBlock.noPersonalTarget);
    });

    test('invalid durations', () {
      for (final h in [0, -1, 4, 24]) {
        expect(plan(hours: h).block, SnoozeBlock.invalidDuration, reason: '$h');
      }
    });

    test('low buffer warning below 2 h, none at exactly 2 h', () {
      expect(plan(deadline: at(16, 30)).isLowBuffer(), isTrue);
      expect(plan(deadline: at(17)).isLowBuffer(), isFalse);
    });

    test('every block has a message', () {
      for (final b in SnoozeBlock.values) {
        expect(describeSnoozeBlock(b), isNotEmpty);
      }
    });
  });

  group('checkManualTarget', () {
    test('allowed before or on the deadline, and when clearing', () {
      expect(
          checkManualTarget(
              taskExists: true, isCompleted: false, officialDeadline: at(20), newTarget: at(20)),
          isNull);
      expect(
          checkManualTarget(
              taskExists: true, isCompleted: false, officialDeadline: null, newTarget: null),
          isNull);
    });
    test('blocked cases', () {
      expect(
          checkManualTarget(
              taskExists: true, isCompleted: false, officialDeadline: at(20), newTarget: at(21)),
          TargetBlock.afterDeadline);
      expect(
          checkManualTarget(
              taskExists: true, isCompleted: false, officialDeadline: null, newTarget: at(13)),
          TargetBlock.noOfficialDeadline);
      expect(
          checkManualTarget(
              taskExists: true, isCompleted: true, officialDeadline: at(20), newTarget: at(13)),
          TargetBlock.taskCompleted);
      expect(
          checkManualTarget(
              taskExists: false, isCompleted: false, officialDeadline: at(20), newTarget: at(13)),
          TargetBlock.taskUnavailable);
    });
  });

  test('formatBuffer', () {
    expect(formatBuffer(Duration.zero), '0 min');
    expect(formatBuffer(const Duration(minutes: -5)), '0 min');
    expect(formatBuffer(const Duration(minutes: 45)), '45 min');
    expect(formatBuffer(const Duration(hours: 2)), '2 h');
    expect(formatBuffer(const Duration(minutes: 150)), '2 h 30 min');
  });
}
