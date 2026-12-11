import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/navigation_provider.dart';
import '../logic/pomodoro_engine.dart';
import '../logic/pomodoro_provider.dart';
import '../logic/reward_store.dart';
import '../logic/snooze_rules.dart';
import '../logic/task_provider.dart';

class PomodoroScreen extends StatefulWidget {
  const PomodoroScreen({super.key});

  @override
  State<PomodoroScreen> createState() => _PomodoroScreenState();
}

class _PomodoroScreenState extends State<PomodoroScreen> {
  int? _selectedTaskId;
  int? _selectedSubtaskId;
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = context.read<PomodoroProvider>().messages.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _confirmStop() async {
    final pomodoro = context.read<PomodoroProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop this session?'),
        content: const Text('You will not earn a snooze token for it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (ok == true) await pomodoro.stopFocus();
  }

  @override
  Widget build(BuildContext context) {
    final pomodoro = context.watch<PomodoroProvider>();
    final tasks = context.watch<TaskProvider>();
    final rewards = context.watch<RewardStore>();
    final theme = Theme.of(context);

    // "Focus on this task" requests from other screens arrive here.
    final pendingTask =
        context.select<NavigationProvider, int?>((n) => n.pendingFocusTaskId);
    if (pendingTask != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final id = context.read<NavigationProvider>().takePendingFocusTask();
        if (id != null && !context.read<PomodoroProvider>().isActive) {
          setState(() {
            _selectedTaskId = id;
            _selectedSubtaskId = null;
          });
        }
      });
    }

    final phase = pomodoro.phase;
    final active = pomodoro.isActive;
    final isBreak =
        phase == PomodoroPhase.shortBreak || phase == PomodoroPhase.longBreak;

    final activeTasks = tasks.activeTasks;
    // While a session runs, show the task it was started with.
    final shownTaskId = active ? pomodoro.taskId : _selectedTaskId;
    final dropdownValue =
        activeTasks.any((t) => t.id == shownTaskId) ? shownTaskId : null;
    final selectedTask = dropdownValue == null ? null : tasks.taskById(dropdownValue);
    final openSteps =
        selectedTask?.subtasks.where((s) => !s.isDone).toList() ?? const [];
    final shownSubtaskId = active ? pomodoro.subtaskId : _selectedSubtaskId;
    final subtaskValue =
        openSteps.any((s) => s.id == shownSubtaskId) ? shownSubtaskId : null;

    final label = switch (phase) {
      PomodoroPhase.idle => 'Ready to focus',
      PomodoroPhase.focus => pomodoro.isPaused ? 'Focus (paused)' : 'Focus',
      PomodoroPhase.shortBreak => 'Short break',
      PomodoroPhase.longBreak => 'Long break',
    };
    final clock = active ? pomodoro.remaining : pomodoro.focusLength;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus timer'),
        actions: [_TokenChip(count: rewards.tokens)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(
                label,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: isBreak ? theme.colorScheme.tertiary : theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: 240,
                height: 240,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: active ? pomodoro.progress : 0,
                        strokeWidth: 10,
                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    Text(
                      formatClock(clock),
                      style: theme.textTheme.displayMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _CycleDots(done: pomodoro.completedInSet, total: pomodoro.cyclesPerSet),
              const SizedBox(height: 4),
              Text(
                '${pomodoro.completedInSet} of ${pomodoro.cyclesPerSet} sessions before a long break',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Working on',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    isExpanded: true,
                    value: dropdownValue,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No specific task'),
                      ),
                      for (final t in activeTasks)
                        DropdownMenuItem<int?>(
                          value: t.id,
                          child: Text(t.title, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: active
                        ? null
                        : (v) => setState(() {
                              _selectedTaskId = v;
                              _selectedSubtaskId = null;
                            }),
                  ),
                ),
              ),
              if (openSteps.isNotEmpty) ...[
                const SizedBox(height: 12),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Step (optional)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      value: subtaskValue,
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Whole task'),
                        ),
                        for (final s in openSteps)
                          DropdownMenuItem<int?>(
                            value: s.id,
                            child: Text(s.title, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: active
                          ? null
                          : (v) => setState(() => _selectedSubtaskId = v),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              _buildControls(pomodoro, dropdownValue, subtaskValue),
              const SizedBox(height: 24),
              Text(
                'Finish a full focus session to earn 1 snooze token. '
                'Tokens buy extra time on your personal target (${describeExtension(1)} costs 1 token at first). '
                'Your timer is saved, so it survives closing the app. '
                'Alerts depend on your device settings and may be delayed.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  dense: true,
                  title: const Text('Demo speed (debug only)'),
                  subtitle: const Text('20 s focus, 5 s break, 10 s long break'),
                  value: pomodoro.demoMode,
                  onChanged: active ? null : pomodoro.setDemoMode,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls(PomodoroProvider pomodoro, int? taskId, int? subtaskId) {
    final phase = pomodoro.phase;

    if (!pomodoro.isActive) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () => pomodoro.startFocus(taskId: taskId, subtaskId: subtaskId),
          icon: const Icon(Icons.play_arrow),
          label: Text('Start focus (${formatClock(pomodoro.focusLength)})'),
        ),
      );
    }

    final isFocus = phase == PomodoroPhase.focus;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: pomodoro.isPaused ? pomodoro.resume : pomodoro.pause,
            icon: Icon(pomodoro.isPaused ? Icons.play_arrow : Icons.pause),
            label: Text(pomodoro.isPaused ? 'Resume' : 'Pause'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: isFocus
              ? OutlinedButton.icon(
                  onPressed: _confirmStop,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop'),
                )
              : OutlinedButton.icon(
                  onPressed: pomodoro.skipBreak,
                  icon: const Icon(Icons.skip_next),
                  label: const Text('Skip break'),
                ),
        ),
      ],
    );
  }
}

class _CycleDots extends StatelessWidget {
  const _CycleDots({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              i < done ? Icons.circle : Icons.circle_outlined,
              size: 14,
              color: color,
            ),
          ),
      ],
    );
  }
}

/// Snooze-token balance, shown in app bars.
class _TokenChip extends StatelessWidget {
  const _TokenChip({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Tooltip(
        message: 'Snooze tokens',
        child: Chip(
          avatar: const Icon(Icons.snooze, size: 18),
          label: Text('$count'),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}
