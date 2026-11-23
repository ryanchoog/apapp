import 'package:flutter/foundation.dart';

import '../data/models/task.dart';
import '../data/task_repository.dart';

/// Business Logic Layer: holds app state and coordinates the repository.
class TaskProvider extends ChangeNotifier {
  TaskProvider(this._repo);

  final TaskRepository _repo;

  List<Task> _tasks = [];
  bool _loading = true;
  String? _error;

  bool get isLoading => _loading;
  String? get error => _error;
  List<Task> get tasks => List.unmodifiable(_tasks);
  List<Task> get activeTasks => _tasks.where((t) => !t.isCompleted).toList();
  List<Task> get completedTasks => _tasks.where((t) => t.isCompleted).toList();

  Task? taskById(int id) {
    for (final t in _tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> load() async {
    try {
      _tasks = await _repo.getAllTasks();
      _error = null;
    } catch (e) {
      _error = 'Could not load tasks: $e';
    }
    _loading = false;
    notifyListeners();
  }

  // ---- Tasks ----

  Future<int> addTask(String title) async {
    final id = await _repo.insertTask(title.trim());
    await load();
    return id;
  }

  Future<void> renameTask(int id, String title) async {
    await _repo.updateTaskTitle(id, title.trim());
    await load();
  }

  Future<void> deleteTask(int id) async {
    await _repo.deleteTask(id);
    await load();
  }

  /// Only used for tasks that have no subtasks.
  Future<void> setTaskCompleted(int id, bool done) async {
    await _repo.setTaskCompleted(id, done);
    await load();
  }

  // ---- Subtasks ----

  Future<void> addSubtask(int taskId, String title) async {
    await _repo.insertSubtask(taskId, title.trim());
    await _repo.syncTaskCompletion(taskId);
    await load();
  }

  Future<void> renameSubtask(int id, String title) async {
    await _repo.updateSubtaskTitle(id, title.trim());
    await load();
  }

  Future<void> setSubtaskDone(int taskId, int subtaskId, bool done) async {
    await _repo.setSubtaskDone(subtaskId, done);
    await _repo.syncTaskCompletion(taskId);
    await load();
  }

  Future<void> deleteSubtask(int taskId, int subtaskId) async {
    await _repo.deleteSubtask(subtaskId);
    await _repo.syncTaskCompletion(taskId);
    await load();
  }
}
