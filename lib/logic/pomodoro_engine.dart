/// Pure-Dart Pomodoro state machine (FR7, FR8). No Flutter or database
/// imports, and the clock is always passed in, so it is easy to unit-test.

enum PomodoroPhase { idle, focus, shortBreak, longBreak }

class PomodoroConfig {
  const PomodoroConfig({
    this.focus = const Duration(minutes: 25),
    this.shortBreak = const Duration(minutes: 5),
    this.longBreak = const Duration(minutes: 15),
    this.cyclesBeforeLongBreak = 4,
  });

  final Duration focus;
  final Duration shortBreak;
  final Duration longBreak;
  final int cyclesBeforeLongBreak;

  /// The values from the proposal.
  static const standard = PomodoroConfig();

  /// Seconds instead of minutes, for demos and manual testing (debug only).
  static const demo = PomodoroConfig(
    focus: Duration(seconds: 20),
    shortBreak: Duration(seconds: 5),
    longBreak: Duration(seconds: 10),
  );
}

enum PomodoroEventKind { focusCompleted, breakCompleted }

class PomodoroEvent {
  const PomodoroEvent({
    required this.kind,
    required this.at,
    this.taskId,
    this.focusMinutes = 0,
  });

  final PomodoroEventKind kind;

  /// The moment the phase really ended (can be earlier than "now" if the
  /// app was in the background).
  final DateTime at;
  final int? taskId;
  final int focusMinutes;
}

class PomodoroEngine {
  PomodoroEngine([this.config = PomodoroConfig.standard]);

  PomodoroConfig config;

  PomodoroPhase _phase = PomodoroPhase.idle;
  int _cycles = 0; // finished focus sessions in the current set of four
  DateTime _endsAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration? _pausedRemaining;
  int? _taskId;

  PomodoroPhase get phase => _phase;
  bool get isActive => _phase != PomodoroPhase.idle;
  bool get isPaused => _pausedRemaining != null;
  bool get isRunning => isActive && !isPaused;
  int? get taskId => _taskId;

  /// Finished focus sessions in this set. Shows a full set during the long
  /// break that follows it.
  int get completedInSet => _phase == PomodoroPhase.longBreak
      ? config.cyclesBeforeLongBreak
      : _cycles;

  /// When the running phase ends, or null while idle or paused.
  DateTime? get endsAt => isRunning ? _endsAt : null;

  Duration get phaseDuration {
    switch (_phase) {
      case PomodoroPhase.focus:
        return config.focus;
      case PomodoroPhase.shortBreak:
        return config.shortBreak;
      case PomodoroPhase.longBreak:
        return config.longBreak;
      case PomodoroPhase.idle:
        return Duration.zero;
    }
  }

  /// The break that follows the focus session that is running now.
  Duration get upcomingBreak => _cycles + 1 >= config.cyclesBeforeLongBreak
      ? config.longBreak
      : config.shortBreak;

  Duration remaining(DateTime now) {
    if (!isActive) return Duration.zero;
    if (isPaused) return _pausedRemaining!;
    final left = _endsAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// 0.0 (just started) to 1.0 (finished).
  double progress(DateTime now) {
    final total = phaseDuration.inMilliseconds;
    if (total == 0) return 0;
    final left = remaining(now).inMilliseconds;
    return (1 - left / total).clamp(0.0, 1.0);
  }

  void startFocus(DateTime now, {int? taskId}) {
    if (isActive) return;
    _taskId = taskId;
    _begin(PomodoroPhase.focus, now);
  }

  void pause(DateTime now) {
    if (!isRunning) return;
    _pausedRemaining = remaining(now);
  }

  void resume(DateTime now) {
    if (!isPaused) return;
    _endsAt = now.add(_pausedRemaining!);
    _pausedRemaining = null;
  }

  /// Abandons a focus session: no token, and it does not count as a cycle.
  void cancelFocus() {
    if (_phase != PomodoroPhase.focus) return;
    _toIdle();
  }

  void skipBreak() {
    if (_phase != PomodoroPhase.shortBreak && _phase != PomodoroPhase.longBreak) {
      return;
    }
    _toIdle();
  }

  /// Moves the machine forward to [now]. Handles several phases ending at
  /// once, for example when the phone was locked for a long time.
  List<PomodoroEvent> tick(DateTime now) {
    final events = <PomodoroEvent>[];
    while (isRunning && !_endsAt.isAfter(now)) {
      final at = _endsAt;
      if (_phase == PomodoroPhase.focus) {
        events.add(PomodoroEvent(
          kind: PomodoroEventKind.focusCompleted,
          at: at,
          taskId: _taskId,
          focusMinutes: config.focus.inMinutes,
        ));
        _cycles++;
        if (_cycles >= config.cyclesBeforeLongBreak) {
          _cycles = 0;
          _begin(PomodoroPhase.longBreak, at);
        } else {
          _begin(PomodoroPhase.shortBreak, at);
        }
      } else {
        events.add(PomodoroEvent(kind: PomodoroEventKind.breakCompleted, at: at));
        _toIdle();
      }
    }
    return events;
  }

  void _begin(PomodoroPhase phase, DateTime start) {
    _phase = phase;
    _pausedRemaining = null;
    _endsAt = start.add(phaseDuration);
  }

  void _toIdle() {
    _phase = PomodoroPhase.idle;
    _pausedRemaining = null;
  }
}
