import 'dart:async';

import 'package:flutter/foundation.dart';

import 'notification_service.dart';
import 'pomodoro_engine.dart';
import 'reward_store.dart';
import 'streak_store.dart';

/// Runs the Pomodoro engine on a one-second ticker, awards tokens, and
/// schedules notifications so phases still announce themselves when the app
/// is in the background.
class PomodoroProvider extends ChangeNotifier {
  PomodoroProvider(this._rewards, this._streaks,
      [NotificationService? notifications])
      : _notifications = notifications ?? NotificationService.instance;

  final RewardStore _rewards;
  final StreakStore _streaks;
  final NotificationService _notifications;
  final PomodoroEngine _engine = PomodoroEngine();

  // Reserved notification ids (task reminders use the task id).
  static const _focusEndId = 2000000001;
  static const _breakEndId = 2000000002;

  Timer? _ticker;
  bool _busy = false;
  bool _permissionAsked = false;
  bool _demo = false;

  final StreamController<String> _messages = StreamController.broadcast();

  /// Short messages for the screen to show (for example "+1 snooze token").
  Stream<String> get messages => _messages.stream;

  PomodoroPhase get phase => _engine.phase;
  bool get isActive => _engine.isActive;
  bool get isPaused => _engine.isPaused;
  int? get taskId => _engine.taskId;
  int get completedInSet => _engine.completedInSet;
  int get cyclesPerSet => _engine.config.cyclesBeforeLongBreak;
  Duration get remaining => _engine.remaining(DateTime.now());
  double get progress => _engine.progress(DateTime.now());
  Duration get focusLength => _engine.config.focus;
  bool get demoMode => _demo;

  /// Debug builds only: switches to seconds-long sessions. Ignored while a
  /// session is active.
  void setDemoMode(bool value) {
    if (_engine.isActive) return;
    _demo = value;
    _engine.config = value ? PomodoroConfig.demo : PomodoroConfig.standard;
    notifyListeners();
  }

  // ---- Controls ----

  Future<void> startFocus({int? taskId}) async {
    if (_engine.isActive) return;
    _engine.startFocus(DateTime.now(), taskId: taskId);
    _startTicker();
    notifyListeners();
    await _streaks.recordActivity();
    if (!_permissionAsked && _notifications.isSupported) {
      _permissionAsked = true;
      await _notifications.requestPermission();
    }
    await _syncNotifications();
  }

  Future<void> pause() async {
    _engine.pause(DateTime.now());
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> resume() async {
    _engine.resume(DateTime.now());
    notifyListeners();
    await _syncNotifications();
  }

  /// Stops the focus session. No token is earned.
  Future<void> stopFocus() async {
    _engine.cancelFocus();
    _stopTicker();
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> skipBreak() async {
    _engine.skipBreak();
    _stopTicker();
    notifyListeners();
    await _syncNotifications();
  }

  // ---- Ticking ----

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _onTick() async {
    if (_busy) return;
    _busy = true;
    try {
      final events = _engine.tick(DateTime.now());
      var earned = 0;
      for (final e in events) {
        if (e.kind == PomodoroEventKind.focusCompleted) {
          earned++;
          await _rewards.awardFocusSession(
            taskId: e.taskId,
            minutes: e.focusMinutes,
            at: e.at,
          );
        }
      }
      if (earned > 0) {
        final tokenText = earned == 1 ? '+1 snooze token' : '+$earned snooze tokens';
        final next = _engine.phase == PomodoroPhase.longBreak
            ? ' Long break time!'
            : _engine.phase == PomodoroPhase.shortBreak
                ? ' Take a short break.'
                : '';
        _messages.add('Focus session complete! $tokenText.$next');
      }
      if (!_engine.isActive) _stopTicker();
    } finally {
      _busy = false;
    }
    notifyListeners();
  }

  // ---- Notifications ----

  /// Cancels and re-creates the pending notifications to match the engine,
  /// so the alerts are right after a start, pause, resume, stop or skip.
  Future<void> _syncNotifications() async {
    await _notifications.cancel(_focusEndId);
    await _notifications.cancel(_breakEndId);
    final ends = _engine.endsAt;
    if (ends == null) return;
    final now = DateTime.now();

    Future<void> schedule(int id, String title, String body, DateTime when) async {
      if (when.isAfter(now)) {
        await _notifications.scheduleReminder(
          id: id,
          title: title,
          body: body,
          when: when,
        );
      }
    }

    if (_engine.phase == PomodoroPhase.focus) {
      final breakLength = _engine.upcomingBreak;
      await schedule(
        _focusEndId,
        'Focus session complete',
        'Open the app to collect your snooze token, then take a '
            '${breakLength.inMinutes}-minute break.',
        ends,
      );
      await schedule(
        _breakEndId,
        'Break is over',
        'Ready for another focus session?',
        ends.add(breakLength),
      );
    } else {
      await schedule(
        _breakEndId,
        'Break is over',
        'Ready for another focus session?',
        ends,
      );
    }
  }

  @override
  void dispose() {
    _stopTicker();
    _messages.close();
    super.dispose();
  }
}
