import 'database_helper.dart';
import 'models/subtask.dart';
import 'models/task.dart';
import 'models/task_category.dart';

/// All SQL lives here so the UI and logic layers never touch the database.
class TaskRepository {
  TaskRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  // ---- Tasks ----

  Future<List<Task>> getAllTasks() async {
    final db = await _helper.database;
    final taskRows = await db.query('tasks', orderBy: 'created_at DESC');
    final subRows = await db.query('subtasks', orderBy: 'position ASC, id ASC');

    final byTask = <int, List<Subtask>>{};
    for (final row in subRows) {
      final s = Subtask.fromMap(row);
      (byTask[s.taskId] ??= []).add(s);
    }
    return taskRows
        .map((r) =>
            Task.fromMap(r, subtasks: byTask[r['id'] as int] ?? const []))
        .toList();
  }

  Future<int> insertTask(
    String title, {
    String? description,
    TaskCategory category = TaskCategory.general,
    Difficulty? difficulty,
  }) async {
    final db = await _helper.database;
    return db.insert('tasks', _taskRow(title, description, category, difficulty));
  }

  /// Saves a task and its steps in one transaction: either everything is
  /// stored or, if any step fails, nothing is.
  Future<int> createTaskWithSubtasks({
    required String title,
    String? description,
    TaskCategory category = TaskCategory.general,
    Difficulty? difficulty,
    List<NewSubtask> subtasks = const [],
  }) async {
    final db = await _helper.database;
    return db.transaction<int>((txn) async {
      final taskId = await txn.insert(
        'tasks',
        _taskRow(title, description, category, difficulty),
      );
      for (var i = 0; i < subtasks.length; i++) {
        await txn.insert('subtasks', {
          'task_id': taskId,
          'title': subtasks[i].title,
          'is_done': 0,
          'position': i,
          'estimated_minutes': subtasks[i].estimatedMinutes,
        });
      }
      return taskId;
    });
  }

  Map<String, Object?> _taskRow(
    String title,
    String? description,
    TaskCategory category,
    Difficulty? difficulty,
  ) {
    final notes = description?.trim();
    return {
      'title': title,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'description': (notes == null || notes.isEmpty) ? null : notes,
      'category': category.id,
      'difficulty': difficulty?.id,
    };
  }

  Future<void> updateTaskTitle(int id, String title) async {
    final db = await _helper.database;
    await db.update('tasks', {'title': title}, where: 'id = ?', whereArgs: [id]);
  }

  /// Pass a null [dueAt] to clear the deadline (and its reminder).
  Future<void> setTaskDeadline(
    int id,
    DateTime? dueAt,
    int? reminderMinutes,
  ) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      await txn.update(
        'tasks',
        {
          'due_at': dueAt?.millisecondsSinceEpoch,
          'reminder_minutes': dueAt == null ? null : reminderMinutes,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      // The personal target may never be later than the official deadline.
      if (dueAt == null) {
        await txn.update('tasks', {'target_at': null},
            where: 'id = ?', whereArgs: [id]);
      } else {
        await txn.update('tasks', {'target_at': dueAt.millisecondsSinceEpoch},
            where: 'id = ? AND target_at > ?',
            whereArgs: [id, dueAt.millisecondsSinceEpoch]);
      }
    });
  }

  /// Records the first time the student started working on a task. Only the
  /// first call counts; later calls change nothing. Returns true if this call
  /// recorded the start.
  Future<bool> markTaskStarted(int id, String source, DateTime at) async {
    final db = await _helper.database;
    final changed = await db.rawUpdate(
      'UPDATE tasks SET first_started_at = ?, start_source = ? '
      'WHERE id = ? AND first_started_at IS NULL',
      [at.millisecondsSinceEpoch, source, id],
    );
    return changed > 0;
  }

  /// Subtasks are removed automatically (ON DELETE CASCADE).
  Future<void> deleteTask(int id) async {
    final db = await _helper.database;
    await db.delete('tasks', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setTaskCompleted(int id, bool done) async {
    final db = await _helper.database;
    if (done) {
      // Keep the original completion time if it is already set.
      await db.rawUpdate(
        'UPDATE tasks SET completed_at = COALESCE(completed_at, ?) WHERE id = ?',
        [DateTime.now().millisecondsSinceEpoch, id],
      );
    } else {
      await db.update('tasks', {'completed_at': null},
          where: 'id = ?', whereArgs: [id]);
    }
  }

  /// A task with subtasks is complete exactly when all of them are done.
  Future<void> syncTaskCompletion(int taskId) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total, COALESCE(SUM(is_done), 0) AS done '
      'FROM subtasks WHERE task_id = ?',
      [taskId],
    );
    final total = (rows.first['total'] as num).toInt();
    final done = (rows.first['done'] as num).toInt();
    if (total == 0) return;
    await setTaskCompleted(taskId, done == total);
  }

  // ---- Subtasks ----

  Future<int> insertSubtask(
    int taskId,
    String title, {
    int? estimatedMinutes,
  }) async {
    final db = await _helper.database;
    final res = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next '
      'FROM subtasks WHERE task_id = ?',
      [taskId],
    );
    final next = (res.first['next'] as num).toInt();
    return db.insert('subtasks', {
      'task_id': taskId,
      'title': title,
      'is_done': 0,
      'position': next,
      'estimated_minutes': estimatedMinutes,
    });
  }

  Future<void> updateSubtaskTitle(int id, String title) async {
    final db = await _helper.database;
    await db.update('subtasks', {'title': title},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setSubtaskDone(int id, bool done) async {
    final db = await _helper.database;
    await db.update('subtasks', {'is_done': done ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteSubtask(int id) async {
    final db = await _helper.database;
    await db.delete('subtasks', where: 'id = ?', whereArgs: [id]);
  }
}
