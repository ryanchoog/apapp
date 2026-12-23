/// Pure-Dart streak rules (FR11, FR12). No Flutter or database imports.
///
/// A "day" is a local calendar day, stored as a whole number of days since
/// 1970-01-01 so that adding 1 always means "the next day".
///
/// Whole days since 1970-01-01 for the local calendar date of [d].
int epochDayOf(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

class StreakInfo {
  const StreakInfo({
    required this.current,
    required this.longest,
    required this.totalActiveDays,
    required this.activeToday,
    required this.week,
    required this.todayWeekIndex,
  });

  /// Consecutive active days ending today, or ending yesterday if today has
  /// no activity yet (the streak is still alive until the day is over).
  final int current;
  final int longest;
  final int totalActiveDays;
  final bool activeToday;

  /// Monday to Sunday of the current week: true when that day was active.
  final List<bool> week;

  /// 0 = Monday ... 6 = Sunday.
  final int todayWeekIndex;

  static const empty = StreakInfo(
    current: 0,
    longest: 0,
    totalActiveDays: 0,
    activeToday: false,
    week: [false, false, false, false, false, false, false],
    todayWeekIndex: 0,
  );
}

StreakInfo computeStreaks(Set<int> days, DateTime now) {
  final today = epochDayOf(now);

  // Longest run of consecutive days.
  final sorted = days.toList()..sort();
  var longest = 0;
  var run = 0;
  int? previous;
  for (final d in sorted) {
    run = (previous != null && d == previous + 1) ? run + 1 : 1;
    if (run > longest) longest = run;
    previous = d;
  }

  // Current run: count back from today, or from yesterday if today is empty.
  final activeToday = days.contains(today);
  var cursor = activeToday ? today : today - 1;
  var current = 0;
  while (days.contains(cursor)) {
    current++;
    cursor--;
  }

  final todayIndex = now.weekday - 1; // DateTime.monday == 1
  final monday = today - todayIndex;

  return StreakInfo(
    current: current,
    longest: longest,
    totalActiveDays: days.length,
    activeToday: activeToday,
    week: [for (var i = 0; i < 7; i++) days.contains(monday + i)],
    todayWeekIndex: todayIndex,
  );
}

/// Encouraging text only: no warnings about losing the streak, in line with
/// the proposal's ethics section (no loss aversion or fake urgency).
String streakMessage(StreakInfo info) {
  if (info.current == 0) {
    return info.totalActiveDays == 0
        ? 'Start your streak today: begin a focus session or tick off one step.'
        : 'A fresh start is waiting. One small step today begins a new streak.';
  }
  if (info.activeToday) {
    return info.current == 1
        ? 'Nice start! You showed up today.'
        : 'You showed up today. ${info.current} days in a row!';
  }
  return 'You are on a ${info.current}-day streak. '
      'One small step today makes it ${info.current + 1}.';
}
