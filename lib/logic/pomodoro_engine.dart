/// Pure-Dart Pomodoro state machine (FR7, FR8). No Flutter or database
/// imports, and the clock is always passed in, so it is easy to unit-test.
///
/// The end timestamp is the source of truth: the remaining time is always
/// `endsAt - now`, never a counter. A paused session stores its remaining
/// time instead, and resuming computes a new end timestamp.
///
/// Recovery policy (Iteration 10). When time has passed that the app did not
/// watch (backgrounded or closed):
///  * at most ONE focus session is ever finished, because breaks end in idle
///    and never start another focus session by themselves;
///  * a focus session that ended no more than [PomodoroConfig.unattendedGrace]
///    ago is rewarded; one that ended longer ago is "expired" with no reward
///    and no focus time, since we cannot know the student kept working;
///  * a paused session stays paused;
///  * a break that has run out simply returns to idle.
library;

enum PomodoroPhase { idle, focus, shortBreak, longBreak }

class PomodoroConfig {
  const PomodoroConfig({
    this.focus = const Duration(minutes: 25),
    this.shortBreak = const Duration(minutes: 5),
    this.longBreak = const Duration(minutes: 15),
    this.cyclesBeforeLongBreak = 4,
    this.unattendedGrace = const Duration(minutes: 30),
  });

  final Duration focus;
  final Duration shortBreak;
  final Duration longBreak;
  final int cyclesBeforeLongBreak;

  /// A focus session that ended while nobody was watching is still rewarded
  /// if the app comes back within this time. Later than that it expires.
  final Duration unattendedGrace;

  /// The values from the proposal.
  static const standard = PomodoroConfig();

  /// Seconds instead of minutes, for demos and manual testing (debug only).
  static const demo = PomodoroConfig(
    focus: Duration(seconds: 20),
    shortBreak: Duration(seconds: 5),
    longBreak: Duration(seconds: 10),
    unattendedGrace: Duration(seconds: 30),
  );
}

enum PomodoroEventKind {
  /// A focus session ran to its end: reward it (exactly once, by sessionId).
  focusCompleted,
  breakCompleted,

  /// The student stopped a focus session. [PomodoroEvent.actualSeconds] is
  /// the focus time that really happened (paused time excluded).
  focusCancelled,

  /// A focus session ended while the app was away for longer than the grace
  /// period. No reward and no focus time.
  focusExpired,
}

class PomodoroEvent {
  const PomodoroEvent({
    required this.kind,
    required this.at,
    this.taskId,
    this.focusMinutes = 0,
    this.sessionId,
    this.subtaskId,
    this.startedAt,
    this.actualSeconds = 0,
  });

  final PomodoroEventKind kind;

  /// The moment the phase really ended (can be earlier than "now" if the
  /// app was in the background).
  final DateTime at;
  final int? taskId;
  final int focusMinutes;

  /// Identifies the focus session. Rewards use it as an idempotency key.
  final String? sessionId;
  final int? subtaskId;
  final DateTime? startedAt;

  /// Focus time that really happened, in seconds. Paused time is excluded.
  final int actualSeconds;
}

/// Everything needed to rebuild a running or paused timer after a restart.
class PomodoroSnapshot {
  const PomodoroSnapshot({
    required this.sessionId,
    required this.phase,
    required this.isPaused,
    required this.cycles,
    required this.rewardAwarded,
    required this.accumulatedFocus,
    required this.savedAt,
    this.endsAt,
    this.pausedRemaining,
    this.taskId,
    this.subtaskId,
    this.startedAt,
  });

  final String sessionId;
  final PomodoroPhase phase;
  final bool isPaused;

  /// Expected end (running timers only).
  final DateTime? endsAt;

  /// Time left (paused timers only).
  final Duration? pausedRemaining;

  /// Finished focus sessions in the current set.
  final int cycles;
  final int? taskId;
  final int? subtaskId;

  /// True once this session's focus reward was handed out (break phases).
  final bool rewardAwarded;

  /// Focus time done so far in this session, paused time excluded.
  final Duration accumulatedFocus;
  final DateTime? startedAt;

  /// When the snapshot was written; used to detect a clock set backwards.
  final DateTime savedAt;
}

enum RestoreStatus {
  /// State rebuilt (events may describe what happened while away).
  restored,

  /// The saved state made no sense and was dropped. Nothing is rewarded.
  invalid,
}

class RestoreResult {
  const RestoreResult(this.status,
      {this.events = const [], this.clockAdjusted = false});

  final RestoreStatus status;
  final List<PomodoroEvent> events;

  /// The saved time was in the future, so the clock was probably set back.
  final bool clockAdjusted;
}

class PomodoroEngine {
  PomodoroEngine([this.config = PomodoroConfig.standard]);

  PomodoroConfig config;

  PomodoroPhase _phase = PomodoroPhase.idle;
  int _cycles = 0; // finished focus sessions in the current set of four
  DateTime _endsAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration? _pausedRemaining;
  int? _taskId;
  int? _subtaskId;
  String? _sessionId;
  DateTime? _startedAt;
  bool _rewardAwarded = false;

  PomodoroPhase get phase => _phase;
  bool get isActive => _phase != PomodoroPhase.idle;
  bool get isPaused => _pausedRemaining != null;
  bool get isRunning => isActive && !isPaused;
  int? get taskId => _taskId;
  int? get subtaskId => _subtaskId;
  String? get sessionId => _sessionId;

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

  /// Focus time done so far in the current focus session (paused time is
  /// not counted). Zero outside a focus session.
  Duration focusElapsed(DateTime now) {
    if (_phase != PomodoroPhase.focus) return Duration.zero;
    final done = config.focus - remaining(now);
    return done.isNegative ? Duration.zero : done;
  }

  void startFocus(DateTime now, {int? taskId, int? subtaskId, String? sessionId}) {
    if (isActive) return;
    _taskId = taskId;
    _subtaskId = subtaskId;
    _sessionId = sessionId ?? 'focus-${now.microsecondsSinceEpoch}';
    _startedAt = now;
    _rewardAwarded = false;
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
  /// Returns an event describing the focus time that really happened.
  PomodoroEvent? cancelFocus([DateTime? now]) {
    if (_phase != PomodoroPhase.focus) return null;
    final at = now ?? DateTime.now();
    final event = PomodoroEvent(
      kind: PomodoroEventKind.focusCancelled,
      at: at,
      taskId: _taskId,
      focusMinutes: config.focus.inMinutes,
      sessionId: _sessionId,
      subtaskId: _subtaskId,
      startedAt: _startedAt,
      actualSeconds: focusElapsed(at).inSeconds,
    );
    _toIdle();
    return event;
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
        if (now.difference(at) > config.unattendedGrace) {
          // Nobody was watching for too long: do not guess that the student
          // kept working. No reward, no focus time, no cycle.
          events.add(PomodoroEvent(
            kind: PomodoroEventKind.focusExpired,
            at: at,
            taskId: _taskId,
            focusMinutes: config.focus.inMinutes,
            sessionId: _sessionId,
            subtaskId: _subtaskId,
            startedAt: _startedAt,
          ));
          _toIdle();
          break;
        }
        events.add(PomodoroEvent(
          kind: PomodoroEventKind.focusCompleted,
          at: at,
          taskId: _taskId,
          focusMinutes: config.focus.inMinutes,
          sessionId: _sessionId,
          subtaskId: _subtaskId,
          startedAt: _startedAt,
          actualSeconds: config.focus.inSeconds,
        ));
        _rewardAwarded = true;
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

  /// The state to save. Null while idle (nothing to recover).
  PomodoroSnapshot? snapshot(DateTime now) {
    if (!isActive || _sessionId == null) return null;
    return PomodoroSnapshot(
      sessionId: _sessionId!,
      phase: _phase,
      isPaused: isPaused,
      endsAt: isRunning ? _endsAt : null,
      pausedRemaining: _pausedRemaining,
      cycles: _cycles,
      taskId: _taskId,
      subtaskId: _subtaskId,
      rewardAwarded: _rewardAwarded,
      accumulatedFocus: focusElapsed(now),
      startedAt: _startedAt,
      savedAt: now,
    );
  }

  /// Why [s] cannot be restored, or null if it is consistent.
  String? validate(PomodoroSnapshot s) {
    if (s.phase == PomodoroPhase.idle) return 'idle phase';
    if (s.sessionId.isEmpty) return 'no session id';
    if (s.cycles < 0 || s.cycles >= config.cyclesBeforeLongBreak) {
      return 'cycle count out of range';
    }
    final isFocus = s.phase == PomodoroPhase.focus;
    if (isFocus && s.rewardAwarded) return 'focus already rewarded';
    if (!isFocus && !s.rewardAwarded) return 'break without a finished focus';
    final length = switch (s.phase) {
      PomodoroPhase.focus => config.focus,
      PomodoroPhase.shortBreak => config.shortBreak,
      _ => config.longBreak,
    };
    if (s.isPaused) {
      final left = s.pausedRemaining;
      if (left == null || left.isNegative || left > length) {
        return 'paused time out of range';
      }
    } else if (s.endsAt == null) {
      return 'running without an end time';
    }
    return null;
  }

  /// Rebuilds the engine from [s] and then catches up to [now] using the
  /// recovery policy described at the top of this file.
  RestoreResult restore(PomodoroSnapshot s, DateTime now) {
    _toIdle();
    if (validate(s) != null) return const RestoreResult(RestoreStatus.invalid);

    _phase = s.phase;
    _cycles = s.cycles;
    _taskId = s.taskId;
    _subtaskId = s.subtaskId;
    _sessionId = s.sessionId;
    _startedAt = s.startedAt;
    _rewardAwarded = s.rewardAwarded;

    if (s.isPaused) {
      _pausedRemaining = s.pausedRemaining;
      return const RestoreResult(RestoreStatus.restored);
    }

    _pausedRemaining = null;
    _endsAt = s.endsAt!;
    // Saved "in the future": the clock was probably moved back. A phase can
    // never last longer than its length, so cap the wait.
    var adjusted = false;
    if (s.savedAt.isAfter(now.add(const Duration(minutes: 1)))) {
      final latest = now.add(phaseDuration);
      if (_endsAt.isAfter(latest)) {
        _endsAt = latest;
        adjusted = true;
      }
    }
    final events = tick(now);
    return RestoreResult(RestoreStatus.restored,
        events: events, clockAdjusted: adjusted);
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
