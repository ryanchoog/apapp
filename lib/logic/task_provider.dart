import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/task.dart';
import '../data/task_repository.dart';
import 'due_format.dart';
import 'notification_service.dart';
import 'reward_store.dart';
import 'snooze_rules.dart';
import 'streak_store.dart';

/// Business Logic Layer: holds app state and coordinates the repository
/// and the reminder notifications.
class TaskProvider extends ChangeNotifier {
  TaskProvider(this._repo, this._rewards, this._streaks,
      [NotificationService? notifications])
      : _notifications = notifications ?? NotificationService.instance;

  final TaskRepository _repo;
  final RewardStore _rewards;
  final StreakStore _streaks;
  final NotificationService _notifications;

  List<Task> _tasks = [];
  bool _loading = true;
  String? _error;

  bool get isLoading => _loading;
  String? get error => _error;
  bool get remindersSupported => _notifications.isSupported;
  List<Task> get tasks => List.unmodifiable(_tasks);
  List<Task> get completedTasks => _tasks.where((t) => t.isCompleted).toList();

  /// Active tasks: nearest deadline first, tasks without a deadline last.
  List<Task> get activeTasks {
    final list = _tasks.where((t) => !t.isCompleted).toList();
    list.sort((a, b) {
      final ad = a.dueAt, bd = b.dueAt;
      if (ad != null && bd != null) return ad.compareTo(bd);
      if (ad != null) return -1;
      if (bd != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  Task? taskById(int id) {
    for (final t in _tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Timer? _clock;

  /// "Due in 2 hours" and the overdue state depend on the current time, so
  /// nudge the screens to redraw regularly. Skipped when no unfinished task
  /// has a deadline, so an idle app does no work.
  void _startClock() {
    _clock ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_tasks.any((t) => !t.isCompleted && t.dueAt != null)) {
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  /// Call once at startup.
  Future<void> init() async {
    _startClock();
    await _notifications.init();
    await load();
    // Re-arm reminders (covers app updates and cleared notification state).
    for (final t in _tasks) {
      if (!t.isCompleted && t.reminderAt != null) await _applyReminder(t);
    }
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

  // ---- Reminders ----

  Future<void> _syncReminder(int taskId) async {
    final task = taskById(taskId);
    if (task == null) {
      await _notifications.cancel(taskId);
    } else {
      await _applyReminder(task);
    }
  }

  Future<void> _applyReminder(Task task) async {
    final when = task.reminderAt;
    if (task.isCompleted || when == null || !when.isAfter(DateTime.now())) {
      await _notifications.cancel(task.id!);
      return;
    }
    final lead = task.reminderMinutes!;
    final body = lead == 0
        ? 'This task is due now. Start with one small step!'
        : 'Due in ${reminderLeadText(lead)}. Start with one small step!';
    await _notifications.scheduleReminder(
      id: task.id!,
      title: task.title,
      body: body,
      when: when,
    );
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
    await _syncReminder(id); // the notification shows the title
  }

  Future<void> deleteTask(int id) async {
    await _repo.deleteTask(id);
    await _notifications.cancel(id);
    await load();
  }

  /// Only used for tasks that have no subtasks.
  Future<void> setTaskCompleted(int id, bool done) async {
    await _repo.setTaskCompleted(id, done);
    if (done) await _streaks.recordActivity();
    await load();
    await _syncReminder(id);
  }

  /// Sets or clears (null [dueAt]) the deadline and its reminder.
  /// Returns false if a reminder was requested but notifications are blocked.
  Future<bool> setDeadline(int id, DateTime? dueAt, int? reminderMinutes) async {
    await _repo.setTaskDeadline(id, dueAt, reminderMinutes);
    var permitted = true;
    if (dueAt != null && reminderMinutes != null && _notifications.isSupported) {
      permitted = await _notifications.requestPermission();
    }
    await load();
    await _syncReminder(id);
    return permitted;
  }

  /// FR6: spends [tokens] snooze tokens to push the deadline back.
  /// Returns false if the task cannot be snoozed or the balance is too low.
  Future<bool> snoozeTask(int taskId, int tokens) async {
    final task = taskById(taskId);
    if (task == null || task.dueAt == null || task.isCompleted || tokens < 1) {
      return false;
    }
    final newDue = snoozedDeadline(task.dueAt!, DateTime.now(), tokens);
    final ok = await _rewards.spendForExtension(
      taskId: taskId,
      tokens: tokens,
      newDueAt: newDue,
    );
    await load();
    await _syncReminder(taskId);
    return ok;
  }

  // ---- Subtasks ----

  Future<void> addSubtask(int taskId, String title) async {
    await _repo.insertSubtask(taskId, title.trim());
    await _repo.syncTaskCompletion(taskId);
    await load();
    await _syncReminder(taskId);
  }

  Future<void> renameSubtask(int id, String title) async {
    await _repo.updateSubtaskTitle(id, title.trim());
    await load();
  }

  Future<void> setSubtaskDone(int taskId, int subtaskId, bool done) async {
    await _repo.setSubtaskDone(subtaskId, done);
    if (done) await _streaks.recordActivity();
    await _repo.syncTaskCompletion(taskId);
    await load();
    await _syncReminder(taskId);
  }

  Future<void> deleteSubtask(int taskId, int subtaskId) async {
    await _repo.deleteSubtask(subtaskId);
    await _repo.syncTaskCompletion(taskId);
    await load();
    await _syncReminder(taskId);
  }
}
