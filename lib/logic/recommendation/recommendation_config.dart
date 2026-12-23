/// Every number the recommendation engine uses lives here, with a name, so
/// nothing is hidden inside the formulas. All values are documented in the
/// README and the report.
library;

enum RecommendationMode { priority, quickStart }

/// Weights of the four factors. They add up to 1, so a score stays 0 to 100.
class FactorWeights {
  const FactorWeights({
    required this.urgency,
    required this.risk,
    required this.ease,
    required this.age,
  });

  final double urgency;
  final double risk;
  final double ease;
  final double age;

  double get total => urgency + risk + ease + age;
}

/// Priority mode: what is due matters most.
const FactorWeights priorityWeights =
    FactorWeights(urgency: 0.40, risk: 0.30, ease: 0.15, age: 0.15);

/// Quick-start mode: a short, easy step matters most.
const FactorWeights quickStartWeights =
    FactorWeights(urgency: 0.20, risk: 0.15, ease: 0.50, age: 0.15);

FactorWeights weightsFor(RecommendationMode mode) =>
    mode == RecommendationMode.priority ? priorityWeights : quickStartWeights;

// ---- Deadline urgency (0 to 100) ----

const double urgencyOverdue = 100;
const double urgencyLater = 20;
const double urgencyNoDeadline = 10;

/// "Due within N hours" bands, checked in order.
const List<({Duration within, double score})> urgencyBands = [
  (within: Duration(hours: 6), score: 95.0),
  (within: Duration(hours: 24), score: 85.0),
  (within: Duration(days: 3), score: 65.0),
  (within: Duration(days: 7), score: 40.0),
];

// ---- Ease of initiation (0 to 100) ----

const double easeLong = 20;
const double easeUnknown = 50;

/// "Up to N minutes" bands, checked in order.
const List<({int upToMinutes, double score})> easeBands = [
  (upToMinutes: 5, score: 100.0),
  (upToMinutes: 15, score: 85.0),
  (upToMinutes: 25, score: 65.0),
  (upToMinutes: 45, score: 40.0),
];

// ---- Unstarted task age (0 to 100) ----

/// Age reaches 100 after this many hours without being started.
const double ageCapHours = 72;

/// Used when the creation time is unknown.
const double ageFallback = 50;

// ---- Completion risk heuristic (0 to 100) ----

/// Risk when there is no deadline to run out of.
const double riskNoDeadline = 10;

/// Minutes assumed for an unfinished step with no estimate.
const int unknownStepMinutes = 30;

/// Minutes assumed for a task that has no steps at all.
const int defaultTaskMinutes = 60;

/// Share of the time before a deadline that can realistically be used for
/// work (the rest is sleep, classes, meals). 0.25 is about 6 hours a day.
const double workableShare = 0.25;

/// How much finished progress lowers the risk (at most this fraction).
const double progressRelief = 0.25;

// ---- Reasons ----

/// A factor must reach this score to be mentioned as a reason.
const double reasonUrgencyMin = 85;
const double reasonEaseMin = 85;
const double reasonRiskMin = 60;
const double reasonAgeMin = 60;
const int maxReasons = 3;

/// "Most urgent" reminder line: shown when a task at least this urgent is not
/// the one being recommended.
const double urgentReminderMin = 85;
