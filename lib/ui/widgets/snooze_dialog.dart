import 'package:flutter/material.dart';

import '../../data/models/task.dart';
import '../../logic/snooze_planner.dart';

/// What the student chose in the snooze dialog.
class SnoozeChoice {
  const SnoozeChoice({
    this.extensionHours = 0,
    this.requestId = '',
    this.goToTimer = false,
    this.setTarget = false,
  });

  /// Hours to extend the personal target by (0 for the other choices).
  final int extensionHours;

  /// Created once per dialog, so the same confirmation can never be applied
  /// twice.
  final String requestId;
  final bool goToTimer;
  final bool setTarget;
}

String _fmt(BuildContext context, DateTime t) {
  final loc = MaterialLocalizations.of(context);
  return '${loc.formatMediumDate(t)}, ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(t))}';
}

/// Returns null if cancelled.
Future<SnoozeChoice?> showSnoozeDialog(
  BuildContext context, {
  required Task task,
  required int balance,
  required int previousSnoozes,
  SnoozeConfig config = defaultSnoozeConfig,
}) {
  return showDialog<SnoozeChoice>(
    context: context,
    builder: (_) => _SnoozeDialog(
      task: task,
      balance: balance,
      previousSnoozes: previousSnoozes,
      config: config,
    ),
  );
}

class _SnoozeDialog extends StatefulWidget {
  const _SnoozeDialog({
    required this.task,
    required this.balance,
    required this.previousSnoozes,
    required this.config,
  });

  final Task task;
  final int balance;
  final int previousSnoozes;
  final SnoozeConfig config;

  @override
  State<_SnoozeDialog> createState() => _SnoozeDialogState();
}

class _SnoozeDialogState extends State<_SnoozeDialog> {
  late final String _requestId =
      'snooze-${widget.task.id}-${DateTime.now().microsecondsSinceEpoch}';
  late int _hours = widget.config.extensionHoursOptions.first;
  bool _done = false;

  SnoozePlan _plan(int hours) => planSnooze(
        taskExists: true,
        isCompleted: widget.task.isCompleted,
        officialDeadline: widget.task.dueAt,
        personalTarget: widget.task.targetAt,
        previousSnoozes: widget.previousSnoozes,
        balance: widget.balance,
        extensionHours: hours,
        now: DateTime.now(),
        config: widget.config,
      );

  /// Closes the dialog once. A second tap during the closing animation is
  /// ignored instead of popping another route.
  void _finish(SnoozeChoice? choice) {
    if (_done) return;
    _done = true;
    Navigator.pop(context, choice);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.task;

    if (task.targetAt == null) {
      return AlertDialog(
        title: const Text('Set a personal target first'),
        content: const Text(
          'A snooze moves your personal target, not the official deadline. '
          'Pick the time you would like to finish by, then you can snooze it '
          'with tokens if you need more time.',
        ),
        actions: [
          TextButton(onPressed: () => _finish(null), child: const Text('Close')),
          FilledButton(
            onPressed: () => _finish(const SnoozeChoice(setTarget: true)),
            child: const Text('Set target'),
          ),
        ],
      );
    }

    final options = widget.config.extensionHoursOptions;
    final plans = {for (final h in options) h: _plan(h)};
    final cheapest = plans.values.first.cost;
    if (widget.balance < cheapest && plans.values.every((p) => p.block == SnoozeBlock.insufficientTokens)) {
      return AlertDialog(
        title: const Text('Not enough tokens yet'),
        content: Text(
          'You have ${widget.balance} token${widget.balance == 1 ? '' : 's'}; '
          'the smallest snooze costs $cheapest. '
          'Finish a full focus session to earn a token.',
        ),
        actions: [
          TextButton(onPressed: () => _finish(null), child: const Text('Close')),
          FilledButton(
            onPressed: () => _finish(const SnoozeChoice(goToTimer: true)),
            child: const Text('Start focus'),
          ),
        ],
      );
    }

    final plan = plans[_hours]!;
    final buffer = plan.buffer;

    return AlertDialog(
      title: const Text('Snooze your target'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(theme, 'Official deadline', _fmt(context, task.dueAt!)),
            _row(theme, 'Personal target', _fmt(context, task.targetAt!)),
            _row(theme, 'Your tokens', '${widget.balance}'),
            _row(theme, 'Earlier snoozes', '${widget.previousSnoozes}'),
            const SizedBox(height: 12),
            Text('Extend my target by', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final h in options)
                  ChoiceChip(
                    label: Text('$h h  |  ${plans[h]!.cost} tokens'),
                    selected: _hours == h,
                    onSelected: (_) => setState(() => _hours = h),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (plan.allowed) ...[
              _row(theme, 'Cost', '${plan.cost} token${plan.cost == 1 ? '' : 's'}'),
              _row(theme, 'New target', _fmt(context, plan.newTarget!)),
              if (buffer != null)
                _row(theme, 'Time before deadline', formatBuffer(buffer)),
              if (plan.isLowBuffer(widget.config))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'That leaves very little time before the official deadline.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.tertiary),
                  ),
                ),
            ] else
              Text(
                describeSnoozeBlock(plan.block!),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            const SizedBox(height: 8),
            Text(
              'Snoozing never changes the official deadline.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => _finish(null), child: const Text('Cancel')),
        FilledButton(
          onPressed: plan.allowed && !_done
              ? () => _finish(SnoozeChoice(
                    extensionHours: _hours,
                    requestId: _requestId,
                  ))
              : null,
          child: Text(plan.allowed ? 'Spend ${plan.cost}' : 'Snooze'),
        ),
      ],
    );
  }

  Widget _row(ThemeData theme, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 130, child: Text(label, style: theme.textTheme.bodySmall)),
            Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
          ],
        ),
      );
}
