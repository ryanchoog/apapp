import 'subtask.dart';

class Task {
  final int? id;
  final String title;
  final DateTime createdAt;
  final DateTime? completedAt;
  final List<Subtask> subtasks;

  const Task({
    this.id,
    required this.title,
    required this.createdAt,
    this.completedAt,
    this.subtasks = const [],
  });

  bool get isCompleted => completedAt != null;

  int get doneCount => subtasks.where((s) => s.isDone).length;

  /// 0.0 - 1.0. A task with no subtasks is 0% until it is marked complete.
  double get progress {
    if (subtasks.isEmpty) return isCompleted ? 1.0 : 0.0;
    return doneCount / subtasks.length;
  }

  factory Task.fromMap(
    Map<String, Object?> map, {
    List<Subtask> subtasks = const [],
  }) {
    final completed = map['completed_at'] as int?;
    return Task(
      id: map['id'] as int,
      title: map['title'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      completedAt: completed == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(completed),
      subtasks: subtasks,
    );
  }
}
