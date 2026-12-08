import 'package:anti_procrastination/logic/streak_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Monday 7 Dec 2026, midday.
  final monday = DateTime(2026, 12, 7, 12, 0);
  int day(int offsetFromMonday) => epochDayOf(monday) + offsetFromMonday;

  group('current streak (FR11)', () {
    test('no activity means no streak', () {
      final info = computeStreaks({}, monday);
      expect(info.current, 0);
      expect(info.longest, 0);
      expect(info.activeToday, false);
    });

    test('today only is a 1-day streak', () {
      final info = computeStreaks({day(0)}, monday);
      expect(info.current, 1);
      expect(info.activeToday, true);
    });

    test('consecutive days up to today increment the streak', () {
      final info = computeStreaks({day(-2), day(-1), day(0)}, monday);
      expect(info.current, 3);
    });

    test('a streak not yet extended today is still alive', () {
      final info = computeStreaks({day(-3), day(-2), day(-1)}, monday);
      expect(info.current, 3);
      expect(info.activeToday, false);
    });
  });

  group('resetting (FR12)', () {
    test('missing a whole day resets the current streak', () {
      final info = computeStreaks({day(-5), day(-4), day(-3), day(-2)}, monday);
      expect(info.current, 0);
      expect(info.longest, 4);
    });

    test('a new run after a gap starts again at 1', () {
      final info = computeStreaks({day(-5), day(-4), day(0)}, monday);
      expect(info.current, 1);
      expect(info.longest, 2);
    });
  });

  test('works across a month and year boundary', () {
    final jan2 = DateTime(2027, 1, 2, 9);
    final days = {
      epochDayOf(DateTime(2026, 12, 30)),
      epochDayOf(DateTime(2026, 12, 31)),
      epochDayOf(DateTime(2027, 1, 1)),
      epochDayOf(jan2),
    };
    expect(computeStreaks(days, jan2).current, 4);
  });

  group('week view', () {
    test('marks Monday to Sunday', () {
      // Monday and Wednesday active, plus a day last week.
      final info = computeStreaks({day(-3), day(0), day(2)}, DateTime(2026, 12, 9));
      expect(info.week, [true, false, true, false, false, false, false]);
      expect(info.todayWeekIndex, 2);
    });

    test('Sunday is index 6', () {
      final sunday = DateTime(2026, 12, 13);
      expect(computeStreaks({}, sunday).todayWeekIndex, 6);
    });
  });

  test('totalActiveDays counts distinct days', () {
    expect(computeStreaks({day(-9), day(-1), day(0)}, monday).totalActiveDays, 3);
  });

  group('messages', () {
    test('encouraging, never warns about losing a streak', () {
      final alive = computeStreaks({day(-1)}, monday);
      expect(streakMessage(alive), contains('makes it 2'));
      expect(streakMessage(alive).toLowerCase(), isNot(contains('lose')));
      expect(streakMessage(alive).toLowerCase(), isNot(contains('lost')));
    });

    test('first-time user is invited to start', () {
      expect(streakMessage(StreakInfo.empty), contains('Start your streak'));
    });
  });
}
