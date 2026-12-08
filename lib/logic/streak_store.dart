import 'package:flutter/foundation.dart';

import '../data/activity_repository.dart';
import 'streak_calculator.dart';

/// Records the days the user was active and exposes the resulting streaks.
class StreakStore extends ChangeNotifier {
  StreakStore(this._repo);

  final ActivityRepository _repo;

  Set<int> _days = {};

  /// Worked out from the current time on every read, so "active today" is
  /// right even if the app stays open past midnight.
  StreakInfo get info => computeStreaks(_days, DateTime.now());

  Future<void> load() async {
    try {
      _days = await _repo.getDays();
    } catch (e) {
      debugPrint('Could not load streak data: $e');
    }
    notifyListeners();
  }

  /// FR11: call whenever the user starts real work (starts a focus session,
  /// ticks off a step, finishes a task). Only the first call each day writes.
  Future<void> recordActivity() async {
    final now = DateTime.now();
    final today = epochDayOf(now);
    if (_days.contains(today)) return;
    try {
      await _repo.recordDay(today, now);
      _days = {..._days, today};
    } catch (e) {
      debugPrint('Could not save streak day: $e');
      return;
    }
    notifyListeners();
  }
}
