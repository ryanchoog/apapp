import '../../data/models/task_category.dart';
import 'keyword_data.dart';

/// Lower-cases [input] and turns everything that is not a letter or digit into
/// a single space, so matching ignores case and punctuation.
/// "C++" and "C#" are kept recognisable as "cpp" and "csharp".
String normalizeText(String input) {
  var s = input.toLowerCase();
  s = s.replaceAllMapped(RegExp(r'\bc\+\+'), (_) => 'cpp');
  s = s.replaceAllMapped(RegExp(r'\bc#'), (_) => 'csharp');
  s = s.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ');
  return s.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// Tunable thresholds for [TaskClassifier].
class ClassifierConfig {
  const ClassifierConfig({
    this.titleMultiplier = 1.0,
    this.descriptionMultiplier = 0.75,
    this.minScore = 3.0,
    this.minMargin = 1.5,
  });

  /// A keyword found in the title counts this many times its weight.
  final double titleMultiplier;

  /// A keyword found only in the description counts less than one in the title.
  final double descriptionMultiplier;

  /// The best category needs at least this score to be suggested at all.
  final double minScore;

  /// The best category must beat the runner-up by at least this much,
  /// otherwise the result is "ambiguous".
  final double minMargin;
}

enum ClassificationStatus {
  /// Nothing to classify (title and description are blank).
  empty,

  /// Some or no keywords matched, but not enough evidence. Falls back to General.
  insufficient,

  /// Two or more categories scored too closely. Falls back to General.
  ambiguous,

  /// One category clearly won.
  suggested,
}

class CategoryScore {
  const CategoryScore(this.category, this.score, this.matched);

  final TaskCategory category;
  final double score;

  /// The keywords that produced the score (for explanations and debugging).
  final List<String> matched;
}

class ClassificationResult {
  const ClassificationResult({
    required this.status,
    required this.category,
    this.confidence = 0,
    this.ranked = const [],
    this.candidates = const [],
  });

  final ClassificationStatus status;

  /// The suggested category, or [TaskCategory.general] when there is no clear
  /// suggestion.
  final TaskCategory category;

  /// Share of the total score that belongs to the winner (0 to 1). Only set
  /// for a clear suggestion.
  final double confidence;

  /// Every category with a score above zero, best first.
  final List<CategoryScore> ranked;

  /// For an ambiguous result: the categories that were too close to call.
  final List<TaskCategory> candidates;

  bool get isSuggestion => status == ClassificationStatus.suggested;

  /// The category to use: the student's own choice wins over the suggestion.
  TaskCategory effective(TaskCategory? manualOverride) =>
      manualOverride ?? category;

  List<String> get matchedKeywords =>
      isSuggestion && ranked.isNotEmpty ? ranked.first.matched : const [];

  /// One short sentence for the UI. Empty when there is nothing to say.
  String get explanation {
    switch (status) {
      case ClassificationStatus.empty:
        return '';
      case ClassificationStatus.suggested:
        return 'Suggested: ${category.label}';
      case ClassificationStatus.ambiguous:
        final names = candidates.map((c) => c.label).join(' or ');
        return 'Could be $names. Pick one below.';
      case ClassificationStatus.insufficient:
        return 'No category recognised, so this is a ${TaskCategory.general.label}. '
            'Pick one below if you like.';
    }
  }
}

/// Offline rule-based classifier.
///
/// 1. Normalise the title and description.
/// 2. For every category, add up the weights of its keywords that appear as
///    whole words or whole phrases (each keyword counts once; a title match
///    counts fully, a description-only match counts [ClassifierConfig.descriptionMultiplier]).
/// 3. Rank the categories by score (ties keep [TaskCategory] order).
/// 4. Suggest the winner only if its score reaches [ClassifierConfig.minScore]
///    and it beats the runner-up by [ClassifierConfig.minMargin]; otherwise
///    report "insufficient" or "ambiguous" and fall back to General.
class TaskClassifier {
  const TaskClassifier({this.config = const ClassifierConfig()});

  final ClassifierConfig config;

  ClassificationResult classify({required String title, String description = ''}) {
    final normTitle = normalizeText(title);
    final normDescription = normalizeText(description);
    if (normTitle.isEmpty && normDescription.isEmpty) {
      return const ClassificationResult(
        status: ClassificationStatus.empty,
        category: TaskCategory.general,
      );
    }

    // Padding with spaces makes "contains" match whole words/phrases only.
    final paddedTitle = ' $normTitle ';
    final paddedDescription = ' $normDescription ';

    final scores = <CategoryScore>[];
    for (final category in TaskCategory.values) {
      final keywords = categoryKeywords[category];
      if (keywords == null) continue; // General has no keywords.
      var score = 0.0;
      final matched = <String>[];
      for (final keyword in keywords) {
        final needle = ' ${keyword.phrase} ';
        if (paddedTitle.contains(needle)) {
          score += keyword.weight * config.titleMultiplier;
          matched.add(keyword.phrase);
        } else if (paddedDescription.contains(needle)) {
          score += keyword.weight * config.descriptionMultiplier;
          matched.add(keyword.phrase);
        }
      }
      if (score > 0) scores.add(CategoryScore(category, score, matched));
    }

    scores.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.category.index.compareTo(b.category.index);
    });

    if (scores.isEmpty || scores.first.score < config.minScore) {
      return ClassificationResult(
        status: ClassificationStatus.insufficient,
        category: TaskCategory.general,
        ranked: scores,
      );
    }

    final top = scores.first;
    final runnerUp = scores.length > 1 ? scores[1].score : 0.0;
    if (top.score - runnerUp < config.minMargin) {
      final close = scores
          .where((s) => top.score - s.score < config.minMargin)
          .map((s) => s.category)
          .toList();
      return ClassificationResult(
        status: ClassificationStatus.ambiguous,
        category: TaskCategory.general,
        ranked: scores,
        candidates: close,
      );
    }

    final total = scores.fold<double>(0, (sum, s) => sum + s.score);
    return ClassificationResult(
      status: ClassificationStatus.suggested,
      category: top.category,
      confidence: top.score / total,
      ranked: scores,
    );
  }
}
