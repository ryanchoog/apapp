import 'package:flutter/foundation.dart';

import 'recommendation/recommendation_config.dart';

/// Remembers which mode the student picked and how many "show another"
/// steps they have taken. The recommendations themselves are recalculated
/// from the current tasks every time the card is drawn, so they always match
/// the latest task state.
class RecommendationProvider extends ChangeNotifier {
  RecommendationMode _mode = RecommendationMode.priority;
  int _offset = 0;
  int _lastCount = 0;

  RecommendationMode get mode => _mode;

  void setMode(RecommendationMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    _offset = 0;
    notifyListeners();
  }

  /// Moves to the next-best recommendation (wrapping around).
  void showAnother() {
    _offset++;
    notifyListeners();
  }

  /// Which entry of a ranked list of [count] items to show. Starts again from
  /// the best when the number of candidates changed (a task was added,
  /// finished or started), so the card never points at a stale position.
  int indexFor(int count) {
    if (count <= 0) return 0;
    if (count != _lastCount) {
      _lastCount = count;
      _offset = 0;
    }
    return _offset % count;
  }
}
