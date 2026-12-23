import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/due_format.dart';
import '../../logic/navigation_provider.dart';
import '../../logic/pomodoro_provider.dart';
import '../../logic/recommendation/candidate_builder.dart';
import '../../logic/recommendation/recommendation_config.dart';
import '../../logic/recommendation/recommendation_engine.dart';
import '../../logic/recommendation/recommendation_text.dart';
import '../../logic/recommendation_provider.dart';
import '../../logic/task_provider.dart';
import '../task_detail_screen.dart';

/// "What should I do next?" card at the top of the Tasks screen.
///
/// Everything is recalculated from the current tasks each time the card is
/// drawn, so it always matches the latest state. The card never changes
/// deadlines and never completes anything.
class RecommendationCard extends StatelessWidget {
  const RecommendationCard({super.key});

  static const _engine = RecommendationEngine();

  @override
  Widget build(BuildContext context) {
    final tasks = context.watch<TaskProvider>();
    final session = context.watch<RecommendationProvider>();
    final theme = Theme.of(context);
    final now = DateTime.now();

    final candidates = buildCandidates(tasks.tasks);
    final ranked = _engine.rank(candidates, mode: session.mode, now: now);
    final shown = ranked.isEmpty ? null : ranked[session.indexFor(ranked.length)];
    final urgent = mostUrgentCandidate(candidates, now);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Suggested next step',
                      style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<RecommendationMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: RecommendationMode.priority,
                  label: Text('Priority'),
                ),
                ButtonSegment(
                  value: RecommendationMode.quickStart,
                  label: Text('Quick start'),
                ),
              ],
              selected: {session.mode},
              onSelectionChanged: (s) =>
                  context.read<RecommendationProvider>().setMode(s.first),
            ),
            const SizedBox(height: 12),
            if (shown == null)
              _empty(theme)
            else
              _recommendation(context, theme, shown, ranked.length,
                  session.indexFor(ranked.length), now),
            if (shown != null && urgent != null && urgent.taskId != shown.taskId)
              _urgentReminder(theme, urgent, now),
          ],
        ),
      ),
    );
  }

  Widget _empty(ThemeData theme) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Nothing to start right now. Add a task or a step, or enjoy being '
          'all caught up.',
          style: theme.textTheme.bodyMedium,
        ),
      );

  Widget _recommendation(BuildContext context, ThemeData theme,
      Recommendation r, int count, int index, DateTime now) {
    final c = r.candidate;
    final due = c.dueAt;
    final overdue = due != null && due.isBefore(now);
    final deadlineText = due == null ? 'No deadline' : relativeDue(due, now: now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(c.title, style: theme.textTheme.titleLarge),
        if (c.isSubtask)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('From: ${c.taskTitle}', style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Chip(
              avatar: const Icon(Icons.schedule, size: 16),
              label: Text(effortText(c.estimatedMinutes)),
              visualDensity: VisualDensity.compact,
            ),
            Chip(
              avatar: Icon(Icons.event, size: 16,
                  color: overdue ? theme.colorScheme.error : null),
              label: Text(deadlineText,
                  style: overdue ? TextStyle(color: theme.colorScheme.error) : null),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final reason in r.reasons)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline, size: 16),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(reasonText(reason), style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => _startFocus(context, r),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start focus'),
            ),
            OutlinedButton(
              onPressed: () => _startWorking(context, r),
              child: const Text('Start working'),
            ),
            if (count > 1)
              TextButton(
                onPressed: () => context.read<RecommendationProvider>().showAnother(),
                child: Text('Show another (${index + 1} of $count)'),
              ),
          ],
        ),
      ],
    );
  }

  /// Keeps the most urgent deadline in view even when the recommendation is
  /// something short and less urgent.
  Widget _urgentReminder(ThemeData theme, Candidate urgent, DateTime now) {
    final due = urgent.dueAt;
    final text = due == null ? urgent.taskTitle : '${urgent.taskTitle}: ${relativeDue(due, now: now)}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.error),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Most urgent: $text', style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  Future<void> _startFocus(BuildContext context, Recommendation r) async {
    final pomodoro = context.read<PomodoroProvider>();
    final nav = context.read<NavigationProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (pomodoro.isActive) {
      messenger.showSnackBar(const SnackBar(
        content: Text('A focus session is already running.'),
      ));
      nav.select(AppTab.focus.index);
      return;
    }
    final started = pomodoro.startFocus(taskId: r.taskId, subtaskId: r.subtaskId);
    nav.select(AppTab.focus.index);
    await started;
  }

  Future<void> _startWorking(BuildContext context, Recommendation r) async {
    final tasks = context.read<TaskProvider>();
    final navigator = Navigator.of(context);
    await tasks.markStarted(r.taskId, 'start_working');
    navigator.push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: r.taskId)),
    );
  }
}
