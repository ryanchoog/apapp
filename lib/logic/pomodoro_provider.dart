import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../data/pomodoro_state_repository.dart';
import 'notification_service.dart';
import 'pomodoro_engine.dart';
import 'reward_store.dart';
import 'streak_store.dart';

/// Runs the Pomodoro engine, saves its state after every change so a restart
/// can recover it, awards tokens exactly once per session, and schedules
/// notifications that match the current state.
///
/// The one-second ticker only redraws the screen: the time shown is always
/// `endsAt - now`. Notifications are a best effort. The operating system may
/// delay or drop them (battery saver, do-not-disturb, permission denied), and
/// the timer itself does not run in the background; it catches up from the
/// saved end time when the app is opened again.
class PomodoroProvider extends ChangeNotifier with WidgetsBindingObserver {
  PomodoroProvider(
    this._rewards,
    this._streaks, {
    NotificationService? notifications,
    PomodoroStateRepository? stateRepository,
    DateTime Function()? clock,
    bool autoTick = true,
    Future<void> Function(int taskId)? onTaskStarted,
  })  : _onTaskStarted = onTaskStarted,
        _notifications = notifications ?? NotificationService.instance,
        _state = stateRepository ?? PomodoroStateRepository(),
        _clock = clock ?? DateTime.now,
        _autoTick = autoTick;

  final RewardStore _rewards;
  final StreakStore _streaks;
  final NotificationService _notifications;
  final PomodoroStateRepository _state;
  final DateTime Function() _clock;
  final bool _autoTick;

  /// Called when a focus session linked to a task starts, so the task can be
  /// marked as "started".
  final Future<void> Function(int taskId)? _onTaskStarted;
  final PomodoroEngine _engine = PomodoroEngine();

  // Reserved notification ids (task reminders use the task id).
  static const _focusEndId = 2000000001;
  static const _breakEndId = 2000000002;

  Timer? _ticker;
  bool _busy = false;
  bool _permissionAsked = false;
  bool _demo = false;
  int _sessionCounter = 0;

  final StreamController<String> _messages = StreamController.broadcast();

  /// Short messages for the screen to show (for example "+1 snooze token").
  Stream<String> get messages => _messages.stream;

  PomodoroPhase get phase => _engine.phase;
  bool get isActive => _engine.isActive;
  bool get isPaused => _engine.isPaused;
  int? get taskId => _engine.taskId;
  int? get subtaskId => _engine.subtaskId;
  int get completedInSet => _engine.completedInSet;
  int get cyclesPerSet => _engine.config.cyclesBeforeLongBreak;
  Duration get remaining => _engine.remaining(_clock());
  double get progress => _engine.progress(_clock());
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

  // ---- Start-up and app lifecycle ----

  /// Call once at start-up: loads the saved timer and catches up to now.
  Future<void> init() async {
    PomodoroSnapshot? saved;
    try {
      saved = await _state.load();
    } catch (e) {
      debugPrint('Could not load timer state: $e');
    }
    if (saved == null) return;

    final now = _clock();
    final result = _engine.restore(saved, now);
    if (result.status == RestoreStatus.invalid) {
      await _persist();
      return;
    }
    await _handleEvents(result.events, recovered: true);
    if (result.clockAdjusted) {
      _messages.add('Your device clock changed, so the timer was adjusted.');
    }
    if (_engine.isActive) _startTicker();
    await _persist();
    await _syncNotifications();
    notifyListeners();
  }

  bool _observing = false;

  /// Call once from main.dart. Coming back to the app then recalculates
  /// everything from the saved end time. Removed again in [dispose].
  void attachLifecycleObserver() {
    if (_observing) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(onAppResumed());
    } else if (state == AppLifecycleState.paused) {
      unawaited(_persist());
    }
  }

  Future<void> onAppResumed() async {
    await tick();
    if (_engine.isActive) {
      _startTicker();
      await _syncNotifications();
    }
  }

  // ---- Controls ----

  Future<void> startFocus({int? taskId, int? subtaskId}) async {
    if (_engine.isActive) return;
    final now = _clock();
    _sessionCounter++;
    _engine.startFocus(
      now,
      taskId: taskId,
      subtaskId: subtaskId,
      sessionId: 'f${now.microsecondsSinceEpoch}-$_sessionCounter',
    );
    _startTicker();
    notifyListeners();
    await _persist();
    await _streaks.recordActivity();
    if (taskId != null) {
      try {
        await _onTaskStarted?.call(taskId);
      } catch (e) {
        debugPrint('Could not record task start: $e');
      }
    }
    if (!_permissionAsked && _notifications.isSupported) {
      _permissionAsked = true;
      final granted = await _notifications.requestPermission();
      if (!granted) {
        _messages.add('Notifications are off, so you will not be alerted when '
            'the timer ends. The timer still works while the app is open.');
      }
    }
    await _syncNotifications();
  }

  Future<void> pause() async {
    _engine.pause(_clock());
    notifyListeners();
    await _persist();
    await _syncNotifications();
  }

  Future<void> resume() async {
    _engine.resume(_clock());
    notifyListeners();
    await _persist();
    await _syncNotifications();
  }

  /// Stops the focus session. No token is earned; the focus time that really
  /// happened (paused time excluded) is saved if it was at least a minute.
  Future<void> stopFocus() async {
    final event = _engine.cancelFocus(_clock());
    _stopTicker();
    notifyListeners();
    if (event != null) await _handleEvents([event]);
    await _persist();
    await _syncNotifications();
  }

  Future<void> skipBreak() async {
    _engine.skipBreak();
    _stopTicker();
    notifyListeners();
    await _persist();
    await _syncNotifications();
  }

  // ---- Ticking ----

  void _startTicker() {
    if (!_autoTick) return;
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Moves the timer forward to the current time. Public so tests (and the
  /// lifecycle hook) can drive it with an injected clock.
  Future<void> tick() async {
    if (_busy) return;
    _busy = true;
    try {
      final events = _engine.tick(_clock());
      if (events.isNotEmpty) {
        await _handleEvents(events);
        await _persist();
      }
      if (!_engine.isActive) _stopTicker();
    } finally {
      _busy = false;
    }
    notifyListeners();
  }

  /// Rewards and records what the engine reported. Safe to run twice for the
  /// same session: the database ignores the repeat.
  Future<void> _handleEvents(List<PomodoroEvent> events,
      {bool recovered = false}) async {
    var earned = 0;
    var expired = false;
    for (final e in events) {
      final planned = _engine.config.focus.inSeconds;
      switch (e.kind) {
        case PomodoroEventKind.focusCompleted:
          final awarded = await _rewards.awardFocusSession(
            sessionId: e.sessionId ?? 'focus-${e.at.microsecondsSinceEpoch}',
            taskId: e.taskId,
            subtaskId: e.subtaskId,
            plannedSeconds: planned,
            actualSeconds: e.actualSeconds,
            startedAt: e.startedAt,
            at: e.at,
          );
          if (awarded) earned++;
        case PomodoroEventKind.focusCancelled:
          if (e.actualSeconds >= minRecordedCancelSeconds && e.sessionId != null) {
            await _rewards.recordUnrewardedSession(
              sessionId: e.sessionId!,
              status: 'cancelled',
              taskId: e.taskId,
              subtaskId: e.subtaskId,
              plannedSeconds: planned,
              actualSeconds: e.actualSeconds,
              startedAt: e.startedAt,
              endedAt: e.at,
            );
          }
        case PomodoroEventKind.focusExpired:
          expired = true;
          if (e.sessionId != null) {
            await _rewards.recordUnrewardedSession(
              sessionId: e.sessionId!,
              status: 'expired',
              taskId: e.taskId,
              subtaskId: e.subtaskId,
              plannedSeconds: planned,
              actualSeconds: 0,
              startedAt: e.startedAt,
              endedAt: e.at,
            );
          }
        case PomodoroEventKind.breakCompleted:
          break;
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
      await _streaks.load();
    }
    if (expired) {
      _messages.add('A focus session ended while the app was closed for a '
          'long time, so it was not counted.');
    }
  }

  /// Cancelled sessions shorter than this are not worth recording.
  static const int minRecordedCancelSeconds = 60;

  // ---- Saved state ----

  /// Writes the timer state, or clears it when nothing is running. Failing to
  /// save never stops the timer.
  Future<void> _persist() async {
    try {
      final snapshot = _engine.snapshot(_clock());
      if (snapshot == null) {
        await _state.clear();
      } else {
        await _state.save(snapshot);
      }
    } catch (e) {
      debugPrint('Could not save timer state: $e');
    }
  }

  // ---- Notifications ----

  /// Cancels and re-creates the pending notifications to match the engine,
  /// so the alerts are right after a start, pause, resume, stop, skip or
  /// recovery.
  Future<void> _syncNotifications() async {
    await _notifications.cancel(_focusEndId);
    await _notifications.cancel(_breakEndId);
    final ends = _engine.endsAt;
    if (ends == null) return; // idle or paused: nothing should fire
    final now = _clock();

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
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _stopTicker();
    _messages.close();
    super.dispose();
  }
}
