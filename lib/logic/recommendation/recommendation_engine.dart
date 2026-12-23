import 'dart:math' as math;

import 'recommendation_config.dart';

/// One thing the student could start: a step, or a task that has no steps.
/// This is a plain data object so the engine never depends on the database or
/// the UI.
class Candidate {
  const Candidate({
    required this.taskId,
    this.subtaskId,
    required this.title,
    required this.taskTitle,
    this.dueAt,
    this.estimatedMinutes,
    this.remainingMinutes,
    this.progress = 0,
    this.createdAt,
    this.startedAt,
  });

  final int taskId;

  /// Null when the candidate is a whole task without steps.
  final int? subtaskId;
  final String title;
  final String taskTitle;

  /// The task's official deadline.
  final DateTime? dueAt;

  /// This action's own estimate in minutes (null = unknown).
  final int? estimatedMinutes;

  /// Estimated minutes still to do in the whole task (null = unknown).
  final int? remainingMinutes;

  /// Share of the task's steps already done, 0 to 1.
  final double progress;

  /// Null when unknown.
  final DateTime? createdAt;

  /// When work on the task began. Null = not started.
  final DateTime? startedAt;

  bool get isSubtask => subtaskId != null;
}

/// The four factors, each 0 to 100.
class FactorScores {
  const FactorScores({
    required this.urgency,
    required this.risk,
    required this.ease,
    required this.age,
  });

  final double urgency;
  final double risk;
  final double ease;
  final double age;
}

enum ReasonKind {
  overdue,
  dueWithin6Hours,
  dueWithin24Hours,
  dueWithin3Days,
  shortStep,
  tightTime,
  notStarted,
  bestMatch,
}

/// A reason in structured form. The wording lives in recommendation_text.dart.
class Reason {
  const Reason(this.kind, [this.value]);

  final ReasonKind kind;

  /// Minutes for [ReasonKind.shortStep], whole days for [ReasonKind.notStarted].
  final int? value;
}

class Recommendation {
  const Recommendation({
    required this.candidate,
    required this.mode,
    required this.score,
    required this.factors,
    required this.reasons,
  });

  final Candidate candidate;
  final RecommendationMode mode;

  /// 0 to 100.
  final double score;
  final FactorScores factors;
  final List<Reason> reasons;

  int get taskId => candidate.taskId;
  int? get subtaskId => candidate.subtaskId;
}

// ---- Factor formulas (all pure functions of their inputs) ----

/// Deadline urgency. Overdue means strictly before [now].
double urgencyScore(DateTime? due, DateTime now) {
  if (due == null) return urgencyNoDeadline;
  if (due.isBefore(now)) return urgencyOverdue;
  final left = due.difference(now);
  for (final band in urgencyBands) {
    if (left <= band.within) return band.score;
  }
  return urgencyLater;
}

/// Ease of starting: short actions score high. Unknown or invalid durations
/// get a neutral score.
double easeScore(int? minutes) {
  if (minutes == null || minutes <= 0) return easeUnknown;
  for (final band in easeBands) {
    if (minutes <= band.upToMinutes) return band.score;
  }
  return easeLong;
}

/// Age of an unstarted task: min(hoursSinceCreation / 72 * 100, 100).
/// Zero once the task has been started; [ageFallback] when the creation time
/// is unknown.
double ageScore(DateTime? createdAt, DateTime? startedAt, DateTime now) {
  if (startedAt != null) return 0;
  if (createdAt == null) return ageFallback;
  final hours = math.max(now.difference(createdAt).inMicroseconds / 3.6e9, 0.0);
  return math.min(hours / ageCapHours * 100, 100);
}

/// Heuristic completion risk, a bounded 0 to 100 estimate of how tight the
/// remaining work is against the time left. NOT a validated prediction.
///
///   no deadline  -> riskNoDeadline
///   overdue      -> 100
///   otherwise    -> min(remaining / (timeLeft * workableShare), 1) * 100
///                   * (1 - progressRelief * progress)
double riskScore({
  required DateTime? due,
  required DateTime now,
  required int? remainingMinutes,
  required double progress,
}) {
  if (due == null) return riskNoDeadline;
  if (due.isBefore(now)) return 100;
  final remaining = (remainingMinutes != null && remainingMinutes > 0)
      ? remainingMinutes
      : defaultTaskMinutes;
  final usable = due.difference(now).inMicroseconds / 6e7 * workableShare;
  if (usable <= 0) return 100;
  final base = math.min(remaining / usable, 1.0) * 100;
  return base * (1 - progressRelief * progress.clamp(0.0, 1.0));
}

FactorScores computeFactors(Candidate c, DateTime now) => FactorScores(
      urgency: urgencyScore(c.dueAt, now),
      risk: riskScore(
        due: c.dueAt,
        now: now,
        remainingMinutes: c.remainingMinutes,
        progress: c.progress,
      ),
      ease: easeScore(c.estimatedMinutes),
      age: ageScore(c.createdAt, c.startedAt, now),
    );

double combine(FactorScores f, FactorWeights w) =>
    w.urgency * f.urgency + w.risk * f.risk + w.ease * f.ease + w.age * f.age;

/// Up to [maxReasons] reasons, strongest weighted factor first. Falls back to
/// "best overall match" when no single factor stands out.
List<Reason> explain(Candidate c, FactorScores f, FactorWeights w, DateTime now) {
  final scored = <({double weight, Reason reason})>[];

  if (f.urgency >= reasonUrgencyMin) {
    final kind = f.urgency >= urgencyOverdue
        ? ReasonKind.overdue
        : f.urgency >= 95
            ? ReasonKind.dueWithin6Hours
            : ReasonKind.dueWithin24Hours;
    scored.add((weight: w.urgency * f.urgency, reason: Reason(kind)));
  } else if (f.urgency >= 65 && c.dueAt != null) {
    scored.add((
      weight: w.urgency * f.urgency,
      reason: const Reason(ReasonKind.dueWithin3Days),
    ));
  }
  if (f.ease >= reasonEaseMin && c.estimatedMinutes != null) {
    scored.add((
      weight: w.ease * f.ease,
      reason: Reason(ReasonKind.shortStep, c.estimatedMinutes),
    ));
  }
  if (f.risk >= reasonRiskMin) {
    scored.add((
      weight: w.risk * f.risk,
      reason: const Reason(ReasonKind.tightTime),
    ));
  }
  if (f.age >= reasonAgeMin && c.startedAt == null && c.createdAt != null) {
    final days = now.difference(c.createdAt!).inHours ~/ 24;
    scored.add((
      weight: w.age * f.age,
      reason: Reason(ReasonKind.notStarted, days),
    ));
  }

  if (scored.isEmpty) return const [Reason(ReasonKind.bestMatch)];
  scored.sort((a, b) => b.weight.compareTo(a.weight));
  return [for (final s in scored.take(maxReasons)) s.reason];
}

/// Offline, explainable, rule-based recommendation engine.
///
/// Complexity: scoring is O(n) for n candidates and ranking is O(n log n).
class RecommendationEngine {
  const RecommendationEngine();

  /// Every candidate scored and ordered best first. Ties are broken the same
  /// way every time: earlier deadline (none last), shorter estimate (unknown
  /// last), earlier creation (unknown last), then task id, then step id.
  List<Recommendation> rank(
    List<Candidate> candidates, {
    required RecommendationMode mode,
    required DateTime now,
  }) {
    final w = weightsFor(mode);
    final result = <Recommendation>[
      for (final c in candidates)
        () {
          final f = computeFactors(c, now);
          return Recommendation(
            candidate: c,
            mode: mode,
            score: combine(f, w),
            factors: f,
            reasons: explain(c, f, w, now),
          );
        }(),
    ];
    result.sort(compareRecommendations);
    return result;
  }

  /// The best candidate, or null when there is none.
  Recommendation? best(
    List<Candidate> candidates, {
    required RecommendationMode mode,
    required DateTime now,
  }) {
    final ranked = rank(candidates, mode: mode, now: now);
    return ranked.isEmpty ? null : ranked.first;
  }
}

int _dateNullsLast(DateTime? a, DateTime? b) {
  if (a != null && b != null) return a.compareTo(b);
  if (a != null) return -1;
  if (b != null) return 1;
  return 0;
}

int _intNullsLast(int? a, int? b) {
  if (a != null && b != null) return a.compareTo(b);
  if (a != null) return -1;
  if (b != null) return 1;
  return 0;
}

/// Orders recommendations best first with the documented tie-breaks.
int compareRecommendations(Recommendation a, Recommendation b) {
  // Scores are compared at 1e-9 so floating-point noise never decides a tie.
  final sa = (a.score * 1e9).round();
  final sb = (b.score * 1e9).round();
  if (sa != sb) return sb.compareTo(sa);
  final ca = a.candidate, cb = b.candidate;
  var r = _dateNullsLast(ca.dueAt, cb.dueAt);
  if (r != 0) return r;
  r = _intNullsLast(ca.estimatedMinutes, cb.estimatedMinutes);
  if (r != 0) return r;
  r = _dateNullsLast(ca.createdAt, cb.createdAt);
  if (r != 0) return r;
  r = ca.taskId.compareTo(cb.taskId);
  if (r != 0) return r;
  return (ca.subtaskId ?? -1).compareTo(cb.subtaskId ?? -1);
}

/// What the app did before this iteration: the nearest deadline first,
/// tasks without a deadline last (newest first among those). Used to compare
/// the engine against the old behaviour. Works on candidates by looking at
/// the deadline and creation time only.
List<Candidate> deadlineOnlyOrder(List<Candidate> candidates) {
  final list = [...candidates];
  list.sort((a, b) {
    final ad = a.dueAt, bd = b.dueAt;
    if (ad != null && bd != null) return ad.compareTo(bd);
    if (ad != null) return -1;
    if (bd != null) return 1;
    final ac = a.createdAt, bc = b.createdAt;
    if (ac != null && bc != null) return bc.compareTo(ac);
    return 0;
  });
  return list;
}

/// The most urgent candidate (by deadline), if it is urgent enough to
/// deserve a permanent reminder: overdue or due within a day.
Candidate? mostUrgentCandidate(List<Candidate> candidates, DateTime now) {
  final order = deadlineOnlyOrder(candidates);
  if (order.isEmpty) return null;
  final first = order.first;
  return urgencyScore(first.dueAt, now) >= urgentReminderMin ? first : null;
}
