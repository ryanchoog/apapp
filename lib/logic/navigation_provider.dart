import 'package:flutter/foundation.dart';

/// The bottom-bar tabs, in display order. To add a feature later, add a value
/// here and a matching entry in `lib/ui/app_shell.dart`.
enum AppTab { tasks, focus, streaks }

/// Which tab is showing, plus a hand-off for "focus on this task" requests
/// that come from other screens.
class NavigationProvider extends ChangeNotifier {
  int _index = AppTab.tasks.index;
  int? _pendingFocusTaskId;

  int get index => _index;
  int? get pendingFocusTaskId => _pendingFocusTaskId;

  void select(int index) {
    if (index == _index) return;
    _index = index;
    notifyListeners();
  }

  /// Opens the Focus tab with [taskId] pre-selected.
  void focusOnTask(int taskId) {
    _pendingFocusTaskId = taskId;
    _index = AppTab.focus.index;
    notifyListeners();
  }

  /// Returns the requested task once, then forgets it. Does not notify.
  int? takePendingFocusTask() {
    final id = _pendingFocusTaskId;
    _pendingFocusTaskId = null;
    return id;
  }
}
