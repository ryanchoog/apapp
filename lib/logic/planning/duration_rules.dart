/// Shortest and longest estimate accepted for one step.
const int minStepMinutes = 1;
const int maxStepMinutes = 480;

/// Parses a duration typed by the user. Returns null unless [raw] is a whole
/// number of minutes between [min] and [max].
int? parseMinutes(
  String raw, {
  int min = minStepMinutes,
  int max = maxStepMinutes,
}) {
  final text = raw.trim();
  if (!RegExp(r'^\d{1,4}$').hasMatch(text)) return null;
  final value = int.parse(text);
  if (value < min || value > max) return null;
  return value;
}

/// "45 min", "2 h", "2 h 35 min". Zero or negative shows "0 min".
String formatMinutes(int minutes) {
  if (minutes <= 0) return '0 min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest min';
  if (rest == 0) return '$hours h';
  return '$hours h $rest min';
}

int sumMinutes(Iterable<int> values) =>
    values.fold<int>(0, (total, value) => total + value);
