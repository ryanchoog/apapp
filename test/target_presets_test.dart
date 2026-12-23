import 'package:anti_procrastination/logic/target_presets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 7, 12, 0);

  List<TargetPresetKind> kinds(List<TargetPreset> list) =>
      [for (final p in list) p.kind];

  test('a deadline more than a week away offers 1, 3 and 7 days', () {
    final list = targetPresets(now: now, deadline: DateTime(2026, 12, 30));
    expect(kinds(list),
        [TargetPresetKind.inOneDay, TargetPresetKind.inThreeDays, TargetPresetKind.inSevenDays]);
    expect([for (final p in list) p.time],
        [DateTime(2026, 12, 8, 12), DateTime(2026, 12, 10, 12), DateTime(2026, 12, 14, 12)]);
  });

  test('options after the official deadline are not offered', () {
    expect(kinds(targetPresets(now: now, deadline: DateTime(2026, 12, 12))),
        [TargetPresetKind.inOneDay, TargetPresetKind.inThreeDays]);
    expect(kinds(targetPresets(now: now, deadline: DateTime(2026, 12, 9))),
        [TargetPresetKind.inOneDay]);
  });

  test('a target exactly on the deadline is allowed', () {
    final list = targetPresets(now: now, deadline: DateTime(2026, 12, 8, 12));
    expect(kinds(list), [TargetPresetKind.inOneDay]);
    final justShort = targetPresets(now: now, deadline: DateTime(2026, 12, 8, 11, 59));
    expect(justShort, isEmpty);
  });

  test('a deadline closer than a day offers nothing', () {
    expect(targetPresets(now: now, deadline: DateTime(2026, 12, 7, 20)), isEmpty);
    expect(targetPresets(now: now, deadline: now), isEmpty);
    expect(targetPresets(now: now, deadline: now.subtract(const Duration(hours: 1))),
        isEmpty);
  });

  test('times are the same time of day with the seconds dropped', () {
    final n = DateTime(2026, 12, 7, 23, 58, 41);
    final list = targetPresets(now: n, deadline: DateTime(2027, 2, 1));
    expect([for (final p in list) p.time],
        [DateTime(2026, 12, 8, 23, 58), DateTime(2026, 12, 10, 23, 58), DateTime(2026, 12, 14, 23, 58)]);
  });

  test('every preset is in the future, within the deadline and in order', () {
    final nows = [now, DateTime(2026, 12, 31, 7, 3, 12), DateTime(2026, 2, 27, 18)];
    final gaps = [
      const Duration(seconds: 30), const Duration(hours: 23, minutes: 59),
      const Duration(days: 1), const Duration(days: 2), const Duration(days: 3),
      const Duration(days: 6), const Duration(days: 7), const Duration(days: 40),
    ];
    for (final n in nows) {
      for (final g in gaps) {
        final deadline = n.add(g);
        DateTime? previous;
        for (final p in targetPresets(now: n, deadline: deadline)) {
          expect(p.time.isAfter(n), isTrue);
          expect(p.time.isAfter(deadline), isFalse);
          expect(p.time.second, 0);
          if (previous != null) expect(p.time.isAfter(previous), isTrue);
          previous = p.time;
        }
      }
    }
  });

  test('every preset has a label', () {
    expect([for (final k in TargetPresetKind.values) presetLabel(k)],
        ['In 1 day', 'In 3 days', 'In 7 days']);
  });
}
