import 'subtask.dart';

class Task {
  final int? id;
  final String title;
  final DateTime createdAt;
  final DateTime? completedAt;
  final DateTime? dueAt;

  /// Minutes before [dueAt] to notify (0 = at the deadline). Null = no reminder.
  final int? reminderMinutes;
  final List<Subtask> subtasks;

  const Task({
    this.id,
    required this.title,
    required this.createdAt,
    this.completedAt,
    this.dueAt,
    this.reminderMinutes,
    this.subtasks = const [],
  });

  bool get isCompleted => completedAt != null;

  bool get isOverdue =>
      !isCompleted && dueAt != null && dueAt!.isBefore(DateTime.now());

  /// When the reminder notification should fire, or null if none is set.
  DateTime? get reminderAt {
    if (dueAt == null || reminderMinutes == null) return null;
    return dueAt!.subtract(Duration(minutes: reminderMinutes!));
  }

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
    DateTime? ts(Object? v) =>
        v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

    return Task(
      id: map['id'] as int,
      title: map['title'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      completedAt: ts(map['completed_at']),
      dueAt: ts(map['due_at']),
      reminderMinutes: map['reminder_minutes'] as int?,
      subtasks: subtasks,
    );
  }
}
