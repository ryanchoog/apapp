class Subtask {
  final int? id;
  final int taskId;
  final String title;
  final bool isDone;
  final int position;

  const Subtask({
    this.id,
    required this.taskId,
    required this.title,
    this.isDone = false,
    this.position = 0,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'title': title,
        'is_done': isDone ? 1 : 0,
        'position': position,
      };

  factory Subtask.fromMap(Map<String, Object?> map) => Subtask(
        id: map['id'] as int,
        taskId: map['task_id'] as int,
        title: map['title'] as String,
        isDone: (map['is_done'] as int) == 1,
        position: map['position'] as int,
      );
}
