import 'package:anti_procrastination/logic/snooze_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 7, 12, 0);

  group('snoozedDeadline (FR6)', () {
    test('adds the time to a future deadline', () {
      final due = DateTime(2026, 12, 8, 9, 0);
      expect(
        snoozedDeadline(due, now, 2),
        due.add(Duration(minutes: snoozeMinutesPerToken * 2)),
      );
    });

    test('an overdue task is extended from now', () {
      final due = DateTime(2026, 12, 1, 9, 0);
      expect(
        snoozedDeadline(due, now, 1),
        now.add(const Duration(minutes: snoozeMinutesPerToken)),
      );
    });
  });

  group('describeExtension', () {
    test('uses singular and plural hours', () {
      expect(describeExtension(1), '1 hour');
      expect(describeExtension(3), '3 hours');
    });
  });

  group('formatClock', () {
    test('formats minutes and seconds', () {
      expect(formatClock(const Duration(minutes: 25)), '25:00');
      expect(formatClock(const Duration(minutes: 4, seconds: 5)), '4:05');
    });

    test('rounds partial seconds up', () {
      expect(formatClock(const Duration(milliseconds: 1500)), '0:02');
      expect(formatClock(Duration.zero), '0:00');
    });
  });
}
