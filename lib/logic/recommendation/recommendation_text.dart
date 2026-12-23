import 'recommendation_engine.dart';

/// Wording for the reasons. Kept apart from the scoring so the formulas never
/// contain UI text.
String reasonText(Reason reason) {
  switch (reason.kind) {
    case ReasonKind.overdue:
      return 'Already past its deadline';
    case ReasonKind.dueWithin6Hours:
      return 'Due within 6 hours';
    case ReasonKind.dueWithin24Hours:
      return 'Due within a day';
    case ReasonKind.dueWithin3Days:
      return 'Due within 3 days';
    case ReasonKind.shortStep:
      return 'Short step (about ${reason.value} min), easy to start';
    case ReasonKind.tightTime:
      return 'Not much time left for the work that remains';
    case ReasonKind.notStarted:
      final days = reason.value ?? 0;
      return days >= 1
          ? 'Not started yet, waiting ${days == 1 ? '1 day' : '$days days'}'
          : 'Not started yet';
    case ReasonKind.bestMatch:
      return 'Best overall match right now';
  }
}

/// "About 10 min" or "Time not estimated".
String effortText(int? minutes) {
  if (minutes == null || minutes <= 0) return 'Time not estimated';
  if (minutes < 60) return 'About $minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? 'About $h h' : 'About $h h $m min';
}
