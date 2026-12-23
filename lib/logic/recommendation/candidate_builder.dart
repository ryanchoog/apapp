import '../../data/models/task.dart';
import 'recommendation_config.dart';
import 'recommendation_engine.dart';

/// Turns the app's tasks into things the engine can score.
///
///  * completed tasks are skipped (and with them all of their steps);
///  * a task with steps contributes each UNFINISHED step;
///  * a task without steps contributes the task itself.
///
/// A task counts as started if a start time was recorded OR some step is
/// already done (tasks from before initiation tracking have no start time,
/// and we do not invent one). Steps inherit the task's deadline, progress and
/// creation time because steps have none of their own.
///
/// No dependencies between steps are modelled.
List<Candidate> buildCandidates(Iterable<Task> tasks) {
  final result = <Candidate>[];
  for (final task in tasks) {
    if (task.isCompleted || task.id == null) continue;

    final subtasks = task.subtasks;
    final open = subtasks.where((s) => !s.isDone && s.id != null).toList();
    final hasProgress = subtasks.any((s) => s.isDone);

    // "Started" for the age factor. A task with finished steps was started
    // even if no start time was stored; use the creation time as a stand-in
    // only so the value is non-null (the engine just needs "started or not").
    final startedAt = task.startedAt ?? (hasProgress ? task.createdAt : null);

    if (subtasks.isEmpty) {
      result.add(Candidate(
        taskId: task.id!,
        title: task.title,
        taskTitle: task.title,
        dueAt: task.dueAt,
        estimatedMinutes: null,
        remainingMinutes: null,
        progress: 0,
        createdAt: task.createdAt,
        startedAt: startedAt,
      ));
      continue;
    }

    if (open.isEmpty) continue;
    final remaining = open.fold<int>(
      0,
      (sum, s) => sum + (s.estimatedMinutes ?? unknownStepMinutes),
    );
    for (final s in open) {
      result.add(Candidate(
        taskId: task.id!,
        subtaskId: s.id,
        title: s.title,
        taskTitle: task.title,
        dueAt: task.dueAt,
        estimatedMinutes: s.estimatedMinutes,
        remainingMinutes: remaining,
        progress: task.progress,
        createdAt: task.createdAt,
        startedAt: startedAt,
      ));
    }
  }
  return result;
}
