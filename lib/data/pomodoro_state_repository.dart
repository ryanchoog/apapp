import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../logic/pomodoro_engine.dart';
import 'database_helper.dart';

/// Saves the one running or paused timer so it survives a restart
/// (Data Access Layer).
class PomodoroStateRepository {
  PomodoroStateRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static String _phaseId(PomodoroPhase p) => p.name;

  static PomodoroPhase? _phaseFromId(Object? id) {
    for (final p in PomodoroPhase.values) {
      if (p.name == id) return p;
    }
    return null;
  }

  Future<void> save(PomodoroSnapshot s) async {
    final db = await _helper.database;
    await db.insert(
      'active_timer',
      {
        'id': 1,
        'session_id': s.sessionId,
        'phase': _phaseId(s.phase),
        'is_paused': s.isPaused ? 1 : 0,
        'ends_at': s.endsAt?.millisecondsSinceEpoch,
        'paused_remaining_ms': s.pausedRemaining?.inMilliseconds,
        'cycles': s.cycles,
        'task_id': s.taskId,
        'subtask_id': s.subtaskId,
        'reward_awarded': s.rewardAwarded ? 1 : 0,
        'accumulated_focus_ms': s.accumulatedFocus.inMilliseconds,
        'started_at': s.startedAt?.millisecondsSinceEpoch,
        'saved_at': s.savedAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clear() async {
    final db = await _helper.database;
    await db.delete('active_timer');
  }

  /// The saved timer, or null if there is none or the row is unreadable (an
  /// unreadable row is deleted so it cannot cause trouble again).
  Future<PomodoroSnapshot?> load() async {
    final db = await _helper.database;
    final rows = await db.query('active_timer', limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    try {
      final phase = _phaseFromId(r['phase']);
      if (phase == null) throw const FormatException('unknown phase');
      DateTime? ts(Object? v) =>
          v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
      final paused = r['paused_remaining_ms'] as int?;
      return PomodoroSnapshot(
        sessionId: r['session_id'] as String,
        phase: phase,
        isPaused: (r['is_paused'] as int) == 1,
        endsAt: ts(r['ends_at']),
        pausedRemaining: paused == null ? null : Duration(milliseconds: paused),
        cycles: r['cycles'] as int,
        taskId: r['task_id'] as int?,
        subtaskId: r['subtask_id'] as int?,
        rewardAwarded: (r['reward_awarded'] as int) == 1,
        accumulatedFocus:
            Duration(milliseconds: r['accumulated_focus_ms'] as int),
        startedAt: ts(r['started_at']),
        savedAt: ts(r['saved_at'])!,
      );
    } catch (e) {
      debugPrint('Discarding unreadable timer state: $e');
      await db.delete('active_timer');
      return null;
    }
  }
}
