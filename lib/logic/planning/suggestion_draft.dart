import '../../data/models/subtask.dart';
import 'duration_rules.dart';
import 'task_decomposer.dart';

/// A suggestion while the student is reviewing it. Nothing here is saved to
/// the database until the student confirms the new task.
class SuggestionDraft {
  SuggestionDraft({
    required this.id,
    required this.title,
    required this.minutes,
    required this.isFirstStep,
    this.selected = true,
  });

  /// Identifies the row in the UI (stable across edits).
  final int id;
  String title;

  /// Null while the duration field holds something invalid.
  int? minutes;
  final bool isFirstStep;
  bool selected;

  bool get hasValidTitle => title.trim().isNotEmpty;
  bool get hasValidMinutes => minutes != null;
  bool get isValid => hasValidTitle && hasValidMinutes;
}

List<SuggestionDraft> draftsFromSuggestions(
  List<SubtaskSuggestion> suggestions, {
  int startId = 0,
}) =>
    [
      for (var i = 0; i < suggestions.length; i++)
        SuggestionDraft(
          id: startId + i,
          title: suggestions[i].title,
          minutes: suggestions[i].minutes,
          isFirstStep: suggestions[i].isFirstStep,
        ),
    ];

int selectedDraftCount(Iterable<SuggestionDraft> drafts) =>
    drafts.where((d) => d.selected).length;

/// Sum of the selected drafts that have a valid duration.
int draftsTotalMinutes(Iterable<SuggestionDraft> drafts) => sumMinutes(
      drafts.where((d) => d.selected && d.hasValidMinutes).map((d) => d.minutes!),
    );

/// The task can be created when every selected draft is valid. Having none
/// selected is fine: the task is then created without suggested steps.
bool draftsCanBeSaved(Iterable<SuggestionDraft> drafts) =>
    drafts.where((d) => d.selected).every((d) => d.isValid);

/// The accepted steps in order. Unselected or invalid drafts are left out.
List<NewSubtask> draftsToNewSubtasks(Iterable<SuggestionDraft> drafts) => [
      for (final d in drafts)
        if (d.selected && d.isValid)
          NewSubtask(title: d.title.trim(), estimatedMinutes: d.minutes),
    ];
