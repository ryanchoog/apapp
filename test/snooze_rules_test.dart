import 'package:anti_procrastination/logic/snooze_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
