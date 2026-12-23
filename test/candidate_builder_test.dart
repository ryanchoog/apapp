import 'package:anti_procrastination/data/models/subtask.dart';
import 'package:anti_procrastination/data/models/task.dart';
import 'package:anti_procrastination/logic/recommendation/candidate_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026, 12, 1);
  final due = DateTime(2026, 12, 9);

  Subtask step(int id, {bool done = false, int? minutes, int taskId = 1}) => Subtask(
        id: id,
        taskId: taskId,
        title: 'Step $id',
        isDone: done,
        position: id,
        estimatedMinutes: minutes,
      );

  Task task(int id,
          {List<Subtask> subtasks = const [],
          DateTime? completedAt,
          DateTime? startedAt,
          DateTime? dueAt}) =>
      Task(
        id: id,
        title: 'Task $id',
        createdAt: created,
        completedAt: completedAt,
        dueAt: dueAt,
        startedAt: startedAt,
        subtasks: subtasks,
      );

  test('completed tasks are excluded, even with unfinished steps', () {
    final result = buildCandidates([
      task(1, completedAt: DateTime(2026, 12, 2)),
      task(2, completedAt: DateTime(2026, 12, 2), subtasks: [step(1, taskId: 2)]),
    ]);
    expect(result, isEmpty);
  });

  test('completed steps are excluded', () {
    final result = buildCandidates([
      task(1, subtasks: [step(1, done: true), step(2), step(3, done: true)]),
    ]);
    expect(result.map((c) => c.subtaskId), [2]);
  });

  test('a task without steps is a candidate itself', () {
    final c = buildCandidates([task(1, dueAt: due)]).single;
    expect(c.taskId, 1);
    expect(c.subtaskId, isNull);
    expect(c.isSubtask, isFalse);
    expect(c.dueAt, due);
    expect(c.estimatedMinutes, isNull);
    expect(c.title, 'Task 1');
  });

  test('a task with steps contributes each unfinished step, not itself', () {
    final result = buildCandidates([
      task(1, dueAt: due, subtasks: [step(1, minutes: 10), step(2, minutes: 20)]),
    ]);
    expect(result.map((c) => c.subtaskId), [1, 2]);
    expect(result.every((c) => c.taskId == 1 && c.taskTitle == 'Task 1'), isTrue);
    expect(result.every((c) => c.dueAt == due), isTrue);
    expect(result.map((c) => c.estimatedMinutes), [10, 20]);
  });

  test('remaining minutes add up the open steps, unknown ones count as 30', () {
    final c = buildCandidates([
      task(1, subtasks: [step(1, minutes: 10), step(2), step(3, done: true, minutes: 99)]),
    ]);
    expect(c.first.remainingMinutes, 40);
    expect(c.first.progress, closeTo(1 / 3, 1e-9));
  });

  test('"started" comes from the stored start time or from finished steps', () {
    expect(buildCandidates([task(1)]).single.startedAt, isNull);
    final stored = DateTime(2026, 12, 3);
    expect(buildCandidates([task(1, startedAt: stored)]).single.startedAt, stored);
    final viaProgress = buildCandidates([
      task(1, subtasks: [step(1, done: true), step(2)]),
    ]).single;
    expect(viaProgress.startedAt, isNotNull);
  });

  test('a task whose steps are all done produces nothing', () {
    expect(buildCandidates([task(1, subtasks: [step(1, done: true)])]), isEmpty);
  });
}
