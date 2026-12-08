import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

/// Pomodoro history and the snooze-token balance (Data Access Layer).
class RewardRepository {
  RewardRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const _tokensKey = 'snooze_tokens';

  Future<int> getTokens() async {
    final db = await _helper.database;
    return _readTokens(db);
  }

  Future<int> _readTokens(DatabaseExecutor db) async {
    final rows = await db.query(
      'app_state',
      columns: ['int_value'],
      where: 'key = ?',
      whereArgs: [_tokensKey],
    );
    return rows.isEmpty ? 0 : rows.first['int_value'] as int;
  }

  Future<void> _writeTokens(DatabaseExecutor db, int value) async {
    await db.insert(
      'app_state',
      {'key': _tokensKey, 'int_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Saves a finished focus session and awards [tokens] in one transaction,
  /// so a session can never be recorded without its token (or the reverse).
  Future<void> recordFocusSession({
    required int? taskId,
    required int minutes,
    required DateTime completedAt,
    int tokens = 1,
  }) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      // The task may have been deleted while the timer was running.
      int? safeTaskId;
      if (taskId != null) {
        final exists = await txn.query('tasks',
            columns: ['id'], where: 'id = ?', whereArgs: [taskId], limit: 1);
        if (exists.isNotEmpty) safeTaskId = taskId;
      }
      await txn.insert('pomodoro_sessions', {
        'task_id': safeTaskId,
        'completed_at': completedAt.millisecondsSinceEpoch,
        'duration_minutes': minutes,
      });
      await _writeTokens(txn, await _readTokens(txn) + tokens);
    });
  }

  /// Spends [tokens] and moves the task's deadline, atomically.
  /// Returns false (and changes nothing) if the balance is too low.
  Future<bool> spendTokensToExtend({
    required int taskId,
    required int tokens,
    required DateTime newDueAt,
  }) async {
    final db = await _helper.database;
    return db.transaction((txn) async {
      final balance = await _readTokens(txn);
      if (tokens < 1 || balance < tokens) return false;
      final updated = await txn.update(
        'tasks',
        {'due_at': newDueAt.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [taskId],
      );
      if (updated == 0) return false;
      await _writeTokens(txn, balance - tokens);
      return true;
    });
  }
}
