import 'dart:math' as math;

import '../../data/models/task_category.dart';
import 'duration_rules.dart';
import 'template_data.dart';

/// One suggested step, before the student edits or accepts it.
class SubtaskSuggestion {
  const SubtaskSuggestion({
    required this.title,
    required this.minutes,
    required this.isFirstStep,
  });

  final String title;
  final int minutes;

  /// The small "start here" step.
  final bool isFirstStep;
}

class DecomposerConfig {
  const DecomposerConfig({
    this.difficultyFactors = const {
      Difficulty.easy: 0.75,
      Difficulty.medium: 1.0,
      Difficulty.hard: 1.5,
    },
    this.roundTo = 5,
  });

  /// Multiplies every step except the first. No difficulty chosen means 1.0.
  final Map<Difficulty, double> difficultyFactors;

  /// Estimates are rounded to a multiple of this many minutes.
  final int roundTo;
}

/// Offline template-based decomposition: looks up the steps for a category
/// and scales their durations by difficulty. No network and no AI service.
class TaskDecomposer {
  const TaskDecomposer({this.config = const DecomposerConfig()});

  final DecomposerConfig config;

  /// Returns the suggested steps, or an empty list when [title] is blank.
  /// The first step is always the short template step, never scaled, so that
  /// starting stays easy on a hard task too.
  List<SubtaskSuggestion> generate({
    required String title,
    required TaskCategory category,
    Difficulty? difficulty,
  }) {
    if (title.trim().isEmpty) return const [];
    final templates =
        stepTemplates[category] ?? stepTemplates[TaskCategory.general]!;
    return [
      for (var i = 0; i < templates.length; i++)
        SubtaskSuggestion(
          title: templates[i].title,
          minutes: i == 0
              ? templates[i].minutes
              : scaleMinutes(templates[i].minutes, difficulty),
          isFirstStep: i == 0,
        ),
    ];
  }

  /// base x factor, rounded to the nearest [DecomposerConfig.roundTo], never
  /// below one rounding step and never above [maxStepMinutes].
  int scaleMinutes(int baseMinutes, Difficulty? difficulty) {
    final factor = difficulty == null
        ? 1.0
        : (config.difficultyFactors[difficulty] ?? 1.0);
    final step = config.roundTo;
    final rounded = (baseMinutes * factor / step).round() * step;
    return math.min(math.max(rounded, step), maxStepMinutes);
  }
}

/// Total estimated minutes of a list of suggestions.
int totalSuggestedMinutes(Iterable<SubtaskSuggestion> suggestions) =>
    sumMinutes(suggestions.map((s) => s.minutes));
