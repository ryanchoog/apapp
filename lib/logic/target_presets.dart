/// Ready-made choices for the personal target, so the student does not have
/// to work out a time. Pure Dart: the current time and the official deadline
/// are passed in.
library;

enum TargetPresetKind { inOneDay, inThreeDays, inSevenDays }

class TargetPreset {
  const TargetPreset(this.kind, this.time);

  final TargetPresetKind kind;
  final DateTime time;
}

/// How far ahead each preset is, in days.
const Map<TargetPresetKind, int> presetDays = {
  TargetPresetKind.inOneDay: 1,
  TargetPresetKind.inThreeDays: 3,
  TargetPresetKind.inSevenDays: 7,
};

DateTime _floorToMinute(DateTime t) =>
    DateTime(t.year, t.month, t.day, t.hour, t.minute);

/// The presets that make sense right now, earliest first: the same time of
/// day, 1, 3 and 7 days from [now].
///
/// A preset is offered only if it is not later than the official [deadline]
/// (a target on the deadline itself is allowed), so a deadline that is closer
/// than a day away offers none. The student can still pick their own time.
List<TargetPreset> targetPresets({
  required DateTime now,
  required DateTime deadline,
}) {
  final result = <TargetPreset>[];
  presetDays.forEach((kind, days) {
    final time = _floorToMinute(now.add(Duration(days: days)));
    if (time.isAfter(now) && !time.isAfter(deadline)) {
      result.add(TargetPreset(kind, time));
    }
  });
  return result;
}

String presetLabel(TargetPresetKind kind) {
  switch (kind) {
    case TargetPresetKind.inOneDay:
      return 'In 1 day';
    case TargetPresetKind.inThreeDays:
      return 'In 3 days';
    case TargetPresetKind.inSevenDays:
      return 'In 7 days';
  }
}
