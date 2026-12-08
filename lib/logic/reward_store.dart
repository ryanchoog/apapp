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
  Future<void> awardFocusSession({
    required int? taskId,
    required int minutes,
    required DateTime at,
  }) async {
    try {
      await _repo.recordFocusSession(
        taskId: taskId,
        minutes: minutes,
        completedAt: at,
      );
    } catch (e) {
      debugPrint('Could not save focus session: $e');
    }
    await load();
  }

  Future<bool> spendForExtension({
    required int taskId,
    required int tokens,
    required DateTime newDueAt,
  }) async {
    var ok = false;
    try {
      ok = await _repo.spendTokensToExtend(
        taskId: taskId,
        tokens: tokens,
        newDueAt: newDueAt,
      );
    } catch (e) {
      debugPrint('Snooze failed: $e');
    }
    await load();
    return ok;
  }
}
