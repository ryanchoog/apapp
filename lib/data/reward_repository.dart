import 'package:sqflite/sqflite.dart';

import '../logic/snooze_planner.dart';
import '../logic/streak_calculator.dart' show epochDayOf;
import 'database_helper.dart';
import 'token_ledger.dart';

enum SnoozeStatus {
  /// Tokens spent and the personal target moved.
  success,

  /// The same request id was already applied; nothing changed this time.
  duplicate,

  /// A rule blocked it; nothing changed. See [SnoozeResult.plan].
  blocked,
}

class SnoozeResult {
  const SnoozeResult(this.status, [this.plan]);

  final SnoozeStatus status;

  /// The plan that was applied or blocked (null for a duplicate).
  final SnoozePlan? plan;

  bool get ok => status == SnoozeStatus.success;
}

enum TargetChangeStatus { changed, blocked, failed }

class TargetChangeResult {
  const TargetChangeResult(this.status, [this.block]);

  final TargetChangeStatus status;
  final TargetBlock? block;

  bool get ok => status == TargetChangeStatus.changed;
}

/// Pomodoro history, the snooze-token balance and snooze history
/// (Data Access Layer).
class RewardRepository {
  RewardRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  Future<int> getTokens() async {
    final db = await _helper.database;
    return readTokens(db);
  }

  /// Finishes a focus session exactly once: saves it, awards [tokens] and makes
  /// sure the day counts as active, all in one transaction. The session id is
  /// the idempotency key, so a repeated callback (or a restart after a crash)
  /// returns false and changes nothing.
  Future<bool> finalizeFocusSession({
    required String sessionId,
    required int? taskId,
    int? subtaskId,
    required int plannedSeconds,
    required int actualSeconds,
    DateTime? startedAt,
    required DateTime completedAt,
    int tokens = 1,
  }) async {
    final requestId = 'focus-$sessionId';
    final db = await _helper.database;
    return db.transaction((txn) async {
      if (await tokenRequestSeen(txn, requestId)) return false;
      final safeTaskId = await _existingId(txn, 'tasks', taskId);
      final safeSubtaskId = await _existingId(txn, 'subtasks', subtaskId);
      await txn.insert('pomodoro_sessions', {
        'task_id': safeTaskId,
        'subtask_id': safeSubtaskId,
        'completed_at': completedAt.millisecondsSinceEpoch,
        'started_at': startedAt?.millisecondsSinceEpoch,
        'duration_minutes': plannedSeconds ~/ 60,
        'planned_seconds': plannedSeconds,
        'actual_seconds': actualSeconds,
        'status': 'completed',
        'session_key': sessionId,
      });
      await txn.insert(
        'activity_days',
        {
          'day': epochDayOf(completedAt),
          'first_at': completedAt.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await adjustTokens(
        txn,
        delta: tokens,
        reason: 'focus_session',
        at: completedAt,
        taskId: safeTaskId,
        requestId: requestId,
      );
      return true;
    });
  }

  /// Records a focus session that earned nothing: [status] is 'cancelled'
  /// (stopped by the student, with the focus time that really happened) or
  /// 'expired' (ended while the app was away too long; no focus time).
  /// Recording the same session twice is harmless.
  Future<void> recordUnrewardedSession({
    required String sessionId,
    required String status,
    required int? taskId,
    int? subtaskId,
    required int plannedSeconds,
    required int actualSeconds,
    DateTime? startedAt,
    required DateTime endedAt,
  }) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      await txn.insert(
        'pomodoro_sessions',
        {
          'task_id': await _existingId(txn, 'tasks', taskId),
          'subtask_id': await _existingId(txn, 'subtasks', subtaskId),
          'completed_at': endedAt.millisecondsSinceEpoch,
          'started_at': startedAt?.millisecondsSinceEpoch,
          'duration_minutes': actualSeconds ~/ 60,
          'planned_seconds': plannedSeconds,
          'actual_seconds': actualSeconds,
          'status': status,
          'session_key': sessionId,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }

  /// The task or subtask may have been deleted while the timer was running.
  Future<int?> _existingId(DatabaseExecutor db, String table, int? id) async {
    if (id == null) return null;
    final rows = await db.query(table,
        columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : id;
  }

  /// How many reward snoozes this task has had (they raise the next cost).
  Future<int> previousSnoozeCount(int taskId) async {
    final db = await _helper.database;
    return _countSnoozes(db, taskId);
  }

  Future<int> _countSnoozes(DatabaseExecutor db, int taskId) async {
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS n FROM target_history "
      "WHERE task_id = ? AND kind = 'reward_snooze'",
      [taskId],
    );
    return rows.first['n'] as int;
  }

  /// Spends tokens and moves the personal target, atomically.
  ///
  /// Everything is re-checked inside the transaction against the stored data,
  /// so a stale screen cannot overspend. Token deduction, target update,
  /// token history and snooze history are saved together or not at all. A
  /// repeated [requestId] is ignored. Throws if the database fails (the
  /// transaction is then rolled back).
  Future<SnoozeResult> applyRewardSnooze({
    required int taskId,
    required int extensionHours,
    required String requestId,
    required DateTime now,
    SnoozeConfig config = defaultSnoozeConfig,
  }) async {
    final db = await _helper.database;
    return db.transaction((txn) async {
      final seen = await txn.query('target_history',
          columns: ['id'],
          where: 'request_id = ?',
          whereArgs: [requestId],
          limit: 1);
      if (seen.isNotEmpty) return const SnoozeResult(SnoozeStatus.duplicate);

      final rows = await txn.query('tasks',
          where: 'id = ?', whereArgs: [taskId], limit: 1);
      final row = rows.isEmpty ? null : rows.first;
      DateTime? ts(Object? v) =>
          v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

      final plan = planSnooze(
        taskExists: row != null,
        isCompleted: row != null && row['completed_at'] != null,
        officialDeadline: ts(row?['due_at']),
        personalTarget: ts(row?['target_at']),
        previousSnoozes: await _countSnoozes(txn, taskId),
        balance: await readTokens(txn),
        extensionHours: extensionHours,
        now: now,
        config: config,
      );
      if (!plan.allowed) return SnoozeResult(SnoozeStatus.blocked, plan);

      await txn.update(
        'tasks',
        {'target_at': plan.newTarget!.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [taskId],
      );
      await adjustTokens(
        txn,
        delta: -plan.cost,
        reason: 'snooze',
        at: now,
        taskId: taskId,
        requestId: requestId,
      );
      await txn.insert('target_history', {
        'task_id': taskId,
        'kind': 'reward_snooze',
        'old_target_at': plan.oldTarget!.millisecondsSinceEpoch,
        'new_target_at': plan.newTarget!.millisecondsSinceEpoch,
        'extension_hours': extensionHours,
        'token_cost': plan.cost,
        'request_id': requestId,
        'created_at': now.millisecondsSinceEpoch,
      });
      return SnoozeResult(SnoozeStatus.success, plan);
    });
  }

  /// Ordinary rescheduling of the personal target. Free, and recorded as
  /// 'manual_target' so it is never mistaken for a reward snooze. A null
  /// [newTarget] clears the target.
  Future<TargetChangeResult> setManualTarget({
    required int taskId,
    required DateTime? newTarget,
    required DateTime now,
  }) async {
    final db = await _helper.database;
    return db.transaction((txn) async {
      final rows = await txn.query('tasks',
          where: 'id = ?', whereArgs: [taskId], limit: 1);
      final row = rows.isEmpty ? null : rows.first;
      DateTime? ts(Object? v) =>
          v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

      final block = checkManualTarget(
        taskExists: row != null,
        isCompleted: row != null && row['completed_at'] != null,
        officialDeadline: ts(row?['due_at']),
        newTarget: newTarget,
      );
      if (block != null) {
        return TargetChangeResult(TargetChangeStatus.blocked, block);
      }
      final old = row!['target_at'] as int?;
      final next = newTarget?.millisecondsSinceEpoch;
      if (old == next) return const TargetChangeResult(TargetChangeStatus.changed);

      await txn.update('tasks', {'target_at': next},
          where: 'id = ?', whereArgs: [taskId]);
      await txn.insert('target_history', {
        'task_id': taskId,
        'kind': 'manual_target',
        'old_target_at': old,
        'new_target_at': next,
        'extension_hours': null,
        'token_cost': 0,
        'request_id': null,
        'created_at': now.millisecondsSinceEpoch,
      });
      return const TargetChangeResult(TargetChangeStatus.changed);
    });
  }

  /// Snooze history for one task, newest first.
  Future<List<Map<String, Object?>>> targetHistory(int taskId) async {
    final db = await _helper.database;
    return db.query('target_history',
        where: 'task_id = ?', whereArgs: [taskId], orderBy: 'id DESC');
  }

  /// Token history, newest first.
  Future<List<Map<String, Object?>>> tokenTransactions() async {
    final db = await _helper.database;
    return db.query('token_transactions', orderBy: 'id DESC');
  }
}
