import 'package:flutter/foundation.dart';

import '../data/reward_repository.dart';

/// Holds the snooze-token balance. Shared by the Pomodoro timer (which earns
/// tokens) and the task logic (which spends them).
class RewardStore extends ChangeNotifier {
  RewardStore(this._repo);

  final RewardRepository _repo;

  int _tokens = 0;
  int get tokens => _tokens;

  Future<void> load() async {
    try {
      _tokens = await _repo.getTokens();
    } catch (e) {
      debugPrint('Could not load snooze tokens: $e');
    }
    notifyListeners();
  }

  /// FR9: one token per completed focus session.
  ///
  /// [sessionId] identifies the session, so a repeated callback, a retry or a
  /// restart cannot award a second token. Returns true if a token was awarded.
  Future<bool> awardFocusSession({
    required String sessionId,
    required int? taskId,
    int? subtaskId,
    required int plannedSeconds,
    required int actualSeconds,
    DateTime? startedAt,
    required DateTime at,
  }) async {
    var awarded = false;
    try {
      awarded = await _repo.finalizeFocusSession(
        sessionId: sessionId,
        taskId: taskId,
        subtaskId: subtaskId,
        plannedSeconds: plannedSeconds,
        actualSeconds: actualSeconds,
        startedAt: startedAt,
        completedAt: at,
      );
    } catch (e) {
      debugPrint('Could not save focus session: $e');
    }
    await load();
    return awarded;
  }

  /// Saves a cancelled or expired session (no token).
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
    try {
      await _repo.recordUnrewardedSession(
        sessionId: sessionId,
        status: status,
        taskId: taskId,
        subtaskId: subtaskId,
        plannedSeconds: plannedSeconds,
        actualSeconds: actualSeconds,
        startedAt: startedAt,
        endedAt: endedAt,
      );
    } catch (e) {
      debugPrint('Could not save $status session: $e');
    }
  }

  /// Spends tokens for a reward snooze (see [RewardRepository.applyRewardSnooze]).
  /// Database errors are rethrown after the balance is reloaded.
  Future<SnoozeResult> applyRewardSnooze({
    required int taskId,
    required int extensionHours,
    required String requestId,
    DateTime? now,
  }) async {
    try {
      return await _repo.applyRewardSnooze(
        taskId: taskId,
        extensionHours: extensionHours,
        requestId: requestId,
        now: now ?? DateTime.now(),
      );
    } finally {
      await load();
    }
  }

  Future<int> previousSnoozeCount(int taskId) => _repo.previousSnoozeCount(taskId);

  Future<TargetChangeResult> setManualTarget({
    required int taskId,
    required DateTime? newTarget,
    DateTime? now,
  }) =>
      _repo.setManualTarget(
        taskId: taskId,
        newTarget: newTarget,
        now: now ?? DateTime.now(),
      );
}
