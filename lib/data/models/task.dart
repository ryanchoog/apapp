import 'subtask.dart';
import 'task_category.dart';

class Task {
  final int? id;
  final String title;
  final DateTime createdAt;
  final DateTime? completedAt;

  /// The OFFICIAL deadline (the real submission time). Reward snoozes never
  /// change it; only an explicit deadline edit does.
  final DateTime? dueAt;

  /// The student's own goal for finishing, never later than [dueAt]. Null
  /// means no separate target has been set.
  final DateTime? targetAt;

  /// When the student first started working on this task (null = not yet, or
  /// unknown for tasks created before initiation tracking existed).
  final DateTime? startedAt;

  /// How it was started: 'focus', 'start_working' or 'subtask'.
  final String? startSource;

  /// Minutes before [dueAt] to notify (0 = at the deadline). Null = no reminder.
  final int? reminderMinutes;

  /// Optional free-text notes about the task.
  final String? description;
  final TaskCategory category;

  /// Null when the student did not choose a difficulty.
  final Difficulty? difficulty;
  final List<Subtask> subtasks;

  const Task({
    this.id,
    required this.title,
    required this.createdAt,
    this.completedAt,
    this.dueAt,
    this.targetAt,
    this.startedAt,
    this.startSource,
    this.reminderMinutes,
    this.description,
    this.category = TaskCategory.general,
    this.difficulty,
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
      targetAt: ts(map['target_at']),
      startedAt: ts(map['first_started_at']),
      startSource: map['start_source'] as String?,
      reminderMinutes: map['reminder_minutes'] as int?,
      description: map['description'] as String?,
      category: TaskCategory.fromId(map['category'] as String?),
      difficulty: Difficulty.fromId(map['difficulty'] as String?),
      subtasks: subtasks,
    );
  }
}
