/// How much extra time one snooze token buys (FR6): the base rate. A first
/// snooze costs 1 token per hour; later snoozes cost more (see snooze_planner).
const int snoozeMinutesPerToken = 60;

/// "1 hour", "3 hours", or minutes if the rate is not a whole hour.
String describeExtension(int tokens) {
  final minutes = snoozeMinutesPerToken * tokens;
  if (minutes % 60 == 0) {
    final h = minutes ~/ 60;
    return '$h hour${h == 1 ? '' : 's'}';
  }
  return '$minutes minutes';
}

/// mm:ss for a countdown. Rounds up, so it shows 0:00 only when time is up.
String formatClock(Duration d) {
  final total = (d.inMilliseconds / 1000).ceil();
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
