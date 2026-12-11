class Subtask {
  final int? id;
  final int taskId;
  final String title;
  final bool isDone;
  final int position;

  /// Estimated minutes of work, or null when unknown (manual steps and
  /// steps created before iteration 5).
  final int? estimatedMinutes;

  const Subtask({
    this.id,
    required this.taskId,
    required this.title,
    this.isDone = false,
    this.position = 0,
    this.estimatedMinutes,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'title': title,
        'is_done': isDone ? 1 : 0,
        'position': position,
        'estimated_minutes': estimatedMinutes,
      };

  factory Subtask.fromMap(Map<String, Object?> map) => Subtask(
        id: map['id'] as int,
        taskId: map['task_id'] as int,
        title: map['title'] as String,
        isDone: (map['is_done'] as int) == 1,
        position: map['position'] as int,
        estimatedMinutes: map['estimated_minutes'] as int?,
      );
}

/// A step that has not been saved yet (for example an accepted suggestion).
class NewSubtask {
  const NewSubtask({required this.title, this.estimatedMinutes});

  final String title;
  final int? estimatedMinutes;
}
