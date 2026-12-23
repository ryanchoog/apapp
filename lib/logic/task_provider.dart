import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/subtask.dart';
import '../data/models/task.dart';
import '../data/models/task_category.dart';
import '../data/reward_repository.dart';
import '../data/task_repository.dart';
import 'due_format.dart';
import 'notification_service.dart';
import 'reward_store.dart';
import 'snooze_planner.dart';
import 'streak_store.dart';

enum SnoozeOutcomeStatus {
  success,

  /// This request was already applied (a repeated tap or callback).
  duplicate,

  /// A rule blocked it. See [SnoozeOutcome.plan].
  blocked,

  /// The database failed; nothing was saved and no tokens were spent.
  failed,

  /// Another snooze for the same task is still being saved.
  busy,
}

class SnoozeOutcome {
  const SnoozeOutcome(this.status, {this.plan, this.reminderScheduled = true});

  final SnoozeOutcomeStatus status;
  final SnoozePlan? plan;

  /// False when the target moved but its reminder could not be scheduled.
  /// The tokens are NOT refunded or charged again; the reminder is re-armed
  /// the next time the app starts.
  final bool reminderScheduled;

  bool get ok => status == SnoozeOutcomeStatus.success;
}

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

  /// Notification ids: the official-deadline reminder uses the task id, the
  /// personal-target reminder uses the task id plus this offset, so the two
  /// never replace each other.
  static const int targetReminderIdOffset = 0x20000000;
  static int targetReminderId(int taskId) => taskId + targetReminderIdOffset;

  /// Tasks with a snooze being saved right now (blocks rapid double taps).
  final Set<int> _snoozing = {};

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
      if (!t.isCompleted) {
        if (t.reminderAt != null) await _applyReminder(t);
        if (t.targetAt != null) await _applyTargetReminder(t);
      }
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
      await _notifications.cancel(targetReminderId(taskId));
    } else {
      await _applyReminder(task);
      await _applyTargetReminder(task);
    }
  }

  /// Reminder for the personal target. Returns false only when a reminder
  /// should exist but could not be scheduled on a platform that supports them.
  Future<bool> _applyTargetReminder(Task task) async {
    final id = targetReminderId(task.id!);
    final when = task.targetAt;
    if (task.isCompleted || when == null || !when.isAfter(DateTime.now())) {
      await _notifications.cancel(id);
      return true;
    }
    final scheduled = await _notifications.scheduleReminder(
      id: id,
      title: task.title,
      body: 'Your personal target is now. Start with one small step!',
      when: when,
    );
    return scheduled || !_notifications.isSupported;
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

  Future<int> addTask(String title) => createTask(title: title);

  /// Creates a task together with any accepted steps, atomically.
  Future<int> createTask({
    required String title,
    String? description,
    TaskCategory category = TaskCategory.general,
    Difficulty? difficulty,
    List<NewSubtask> subtasks = const [],
  }) async {
    final id = await _repo.createTaskWithSubtasks(
      title: title.trim(),
      description: description,
      category: category,
      difficulty: difficulty,
      subtasks: subtasks,
    );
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
    await _notifications.cancel(targetReminderId(id));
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

  /// Number of reward snoozes this task already has (raises the next cost).
  Future<int> previousSnoozeCount(int taskId) =>
      _rewards.previousSnoozeCount(taskId);

  /// Reward snooze: spends tokens and moves the PERSONAL TARGET (never the
  /// official deadline). [requestId] must be created once per confirmation;
  /// repeating the same id never spends twice.
  Future<SnoozeOutcome> rewardSnooze({
    required int taskId,
    required int extensionHours,
    required String requestId,
  }) async {
    if (!_snoozing.add(taskId)) {
      return const SnoozeOutcome(SnoozeOutcomeStatus.busy);
    }
    try {
      final SnoozeResult result;
      try {
        result = await _rewards.applyRewardSnooze(
          taskId: taskId,
          extensionHours: extensionHours,
          requestId: requestId,
        );
      } catch (e) {
        debugPrint('Snooze failed: $e');
        return const SnoozeOutcome(SnoozeOutcomeStatus.failed);
      }
      await load();
      switch (result.status) {
        case SnoozeStatus.duplicate:
          return const SnoozeOutcome(SnoozeOutcomeStatus.duplicate);
        case SnoozeStatus.blocked:
          return SnoozeOutcome(SnoozeOutcomeStatus.blocked, plan: result.plan);
        case SnoozeStatus.success:
          // Tokens are already spent and saved. If the reminder cannot be
          // scheduled we report that; we never charge again.
          var reminderOk = true;
          final task = taskById(taskId);
          if (task != null) reminderOk = await _applyTargetReminder(task);
          return SnoozeOutcome(
            SnoozeOutcomeStatus.success,
            plan: result.plan,
            reminderScheduled: reminderOk,
          );
      }
    } finally {
      _snoozing.remove(taskId);
    }
  }

  /// Ordinary (free) change of the personal target. Null clears it.
  Future<TargetChangeResult> setPersonalTarget(int taskId, DateTime? target) async {
    try {
      final result = await _rewards.setManualTarget(
        taskId: taskId,
        newTarget: target,
      );
      await load();
      if (result.ok) {
        final task = taskById(taskId);
        if (task != null) await _applyTargetReminder(task);
      }
      return result;
    } catch (e) {
      debugPrint('Setting target failed: $e');
      return const TargetChangeResult(TargetChangeStatus.failed);
    }
  }

  /// Records that the student started working on [taskId] (first time only).
  /// Sources: 'focus', 'start_working', 'subtask'.
  Future<void> markStarted(int taskId, String source) async {
    try {
      final changed = await _repo.markTaskStarted(taskId, source, DateTime.now());
      if (changed) await load();
    } catch (e) {
      debugPrint('Could not record task start: $e');
    }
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
    if (done) {
      await _streaks.recordActivity();
      await _repo.markTaskStarted(taskId, 'subtask', DateTime.now());
    }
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
