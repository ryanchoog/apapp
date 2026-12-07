/// Reminder lead times offered in the UI. null = no reminder, 0 = at deadline.
const List<int?> reminderOptions = [null, 0, 15, 60, 1440];

/// "Due in 2 hours" / "Overdue by 3 days".
String relativeDue(DateTime due, {DateTime? now}) {
  final diff = due.difference(now ?? DateTime.now());
  final abs = diff.abs();

  final String span;
  if (abs.inDays >= 1) {
    span = '${abs.inDays} day${abs.inDays == 1 ? '' : 's'}';
  } else if (abs.inHours >= 1) {
    span = '${abs.inHours} hour${abs.inHours == 1 ? '' : 's'}';
  } else {
    final m = abs.inMinutes < 1 ? 1 : abs.inMinutes;
    span = '$m min';
  }
  return diff.isNegative ? 'Overdue by $span' : 'Due in $span';
}

String reminderLeadText(int minutes) {
  if (minutes == 60) return '1 hour';
  if (minutes == 1440) return '1 day';
  return '$minutes minutes';
}

String reminderLabel(int? minutes) {
  if (minutes == null) return 'No reminder';
  if (minutes == 0) return 'At deadline';
  return '${reminderLeadText(minutes)} before';
}
