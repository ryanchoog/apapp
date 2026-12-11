/// Pure rules for the dynamic snooze (Iteration 9). No database, no Flutter.
///
/// cost = min(1 + previousSuccessfulSnoozes, maxCostMultiplier) * extensionHours
library;

/// Tunable constants. Change them here (or pass another config) without
/// touching the rules below.
class SnoozeConfig {
  const SnoozeConfig({
    this.extensionHoursOptions = const [1, 2, 3],
    this.maxCostMultiplier = 3,
    this.lowBufferWarning = const Duration(hours: 2),
  });

  /// Extensions the student can buy, in hours.
  final List<int> extensionHoursOptions;

  /// The cost multiplier stops growing at this value.
  final int maxCostMultiplier;

  /// Warn when less than this is left before the official deadline.
  final Duration lowBufferWarning;
}

const SnoozeConfig defaultSnoozeConfig = SnoozeConfig();

/// Token cost of one snooze. Returns 0 for an invalid input; callers must
/// validate the duration first (see [planSnooze]).
int snoozeCost({
  required int previousSnoozes,
  required int extensionHours,
  SnoozeConfig config = defaultSnoozeConfig,
}) {
  if (previousSnoozes < 0 || extensionHours < 1) return 0;
  final multiplier = previousSnoozes + 1 < config.maxCostMultiplier
      ? previousSnoozes + 1
      : config.maxCostMultiplier;
  return multiplier * extensionHours;
}

/// Why a snooze is not allowed.
enum SnoozeBlock {
  taskUnavailable,
  taskCompleted,
  noOfficialDeadline,
  noPersonalTarget,
  invalidDuration,
  exceedsOfficialDeadline,
  insufficientTokens,
}

/// Short, supportive text for the UI.
String describeSnoozeBlock(SnoozeBlock block) {
  switch (block) {
    case SnoozeBlock.taskUnavailable:
      return 'This task is no longer available.';
    case SnoozeBlock.taskCompleted:
      return 'This task is already done.';
    case SnoozeBlock.noOfficialDeadline:
      return 'Set an official deadline first.';
    case SnoozeBlock.noPersonalTarget:
      return 'Set a personal target first. Snoozing moves your target, '
          'not the official deadline.';
    case SnoozeBlock.invalidDuration:
      return 'That extension is not available.';
    case SnoozeBlock.exceedsOfficialDeadline:
      return 'This would go past the official deadline.';
    case SnoozeBlock.insufficientTokens:
      return 'Not enough tokens for this extension.';
  }
}

/// The outcome of checking one possible snooze.
class SnoozePlan {
  const SnoozePlan({
    required this.extensionHours,
    required this.cost,
    required this.previousSnoozes,
    required this.balance,
    this.block,
    this.oldTarget,
    this.newTarget,
    this.officialDeadline,
  });

  final int extensionHours;
  final int cost;
  final int previousSnoozes;
  final int balance;
  final SnoozeBlock? block;
  final DateTime? oldTarget;
  final DateTime? newTarget;
  final DateTime? officialDeadline;

  bool get allowed => block == null;

  /// Time left between the new target and the official deadline.
  Duration? get buffer => (newTarget != null && officialDeadline != null)
      ? officialDeadline!.difference(newTarget!)
      : null;

  bool isLowBuffer([SnoozeConfig config = defaultSnoozeConfig]) =>
      allowed && buffer != null && buffer! < config.lowBufferWarning;
}

/// Checks a snooze of [extensionHours]. Rules, in order:
///  1. the task must exist and not be completed;
///  2. it needs an official deadline and a personal target;
///  3. the duration must be one of the configured options;
///  4. new target = max(current target, now) + extension, and it may not be
///     later than the official deadline (equal is allowed);
///  5. the balance must cover the cost.
SnoozePlan planSnooze({
  required bool taskExists,
  required bool isCompleted,
  required DateTime? officialDeadline,
  required DateTime? personalTarget,
  required int previousSnoozes,
  required int balance,
  required int extensionHours,
  required DateTime now,
  SnoozeConfig config = defaultSnoozeConfig,
}) {
  SnoozePlan blocked(SnoozeBlock why, {int cost = 0, DateTime? newTarget}) =>
      SnoozePlan(
        extensionHours: extensionHours,
        cost: cost,
        previousSnoozes: previousSnoozes,
        balance: balance,
        block: why,
        oldTarget: personalTarget,
        newTarget: newTarget,
        officialDeadline: officialDeadline,
      );

  if (!taskExists) return blocked(SnoozeBlock.taskUnavailable);
  if (isCompleted) return blocked(SnoozeBlock.taskCompleted);
  if (officialDeadline == null) return blocked(SnoozeBlock.noOfficialDeadline);
  if (personalTarget == null) return blocked(SnoozeBlock.noPersonalTarget);
  if (!config.extensionHoursOptions.contains(extensionHours)) {
    return blocked(SnoozeBlock.invalidDuration);
  }

  final cost = snoozeCost(
    previousSnoozes: previousSnoozes,
    extensionHours: extensionHours,
    config: config,
  );
  // A target that has already passed is extended from now, not from the past.
  final base = personalTarget.isAfter(now) ? personalTarget : now;
  final newTarget = base.add(Duration(hours: extensionHours));

  if (newTarget.isAfter(officialDeadline)) {
    return blocked(SnoozeBlock.exceedsOfficialDeadline,
        cost: cost, newTarget: newTarget);
  }
  if (balance < cost) {
    return blocked(SnoozeBlock.insufficientTokens,
        cost: cost, newTarget: newTarget);
  }
  return SnoozePlan(
    extensionHours: extensionHours,
    cost: cost,
    previousSnoozes: previousSnoozes,
    balance: balance,
    oldTarget: personalTarget,
    newTarget: newTarget,
    officialDeadline: officialDeadline,
  );
}

/// Why a manual target change is not allowed (it costs no tokens).
enum TargetBlock { taskUnavailable, taskCompleted, noOfficialDeadline, afterDeadline }

/// Null when [newTarget] (or clearing it with null) is allowed.
TargetBlock? checkManualTarget({
  required bool taskExists,
  required bool isCompleted,
  required DateTime? officialDeadline,
  required DateTime? newTarget,
}) {
  if (!taskExists) return TargetBlock.taskUnavailable;
  if (isCompleted) return TargetBlock.taskCompleted;
  if (newTarget == null) return null; // clearing is always fine
  if (officialDeadline == null) return TargetBlock.noOfficialDeadline;
  if (newTarget.isAfter(officialDeadline)) return TargetBlock.afterDeadline;
  return null;
}

/// "1 h", "2 h 30 min", "45 min" for a buffer or extension. Negative is "0 min".
String formatBuffer(Duration d) {
  final minutes = d.inMinutes;
  if (minutes <= 0) return '0 min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}
