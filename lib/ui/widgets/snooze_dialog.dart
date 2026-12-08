import 'package:flutter/material.dart';

import '../../data/models/task.dart';
import '../../logic/snooze_rules.dart';

class SnoozeChoice {
  const SnoozeChoice({this.tokens = 0, this.goToTimer = false});

  /// Tokens to spend (0 when the user chose to open the timer instead).
  final int tokens;
  final bool goToTimer;
}

/// Returns null if cancelled.
Future<SnoozeChoice?> showSnoozeDialog(
  BuildContext context, {
  required Task task,
  required int balance,
}) {
  return showDialog<SnoozeChoice>(
    context: context,
    builder: (_) => _SnoozeDialog(task: task, balance: balance),
  );
}

class _SnoozeDialog extends StatefulWidget {
  const _SnoozeDialog({required this.task, required this.balance});

  final Task task;
  final int balance;

  @override
  State<_SnoozeDialog> createState() => _SnoozeDialogState();
}

class _SnoozeDialogState extends State<_SnoozeDialog> {
  int _tokens = 1;

  @override
  Widget build(BuildContext context) {
    if (widget.balance < 1) {
      return AlertDialog(
        title: const Text('No snooze tokens yet'),
        content: Text(
          'Finish a full focus session to earn a token. '
          'Each token adds ${describeExtension(1)} to a deadline.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, const SnoozeChoice(goToTimer: true)),
            child: const Text('Start focus'),
          ),
        ],
      );
    }

    final loc = MaterialLocalizations.of(context);
    final maxSpend =
        widget.balance < maxTokensPerSnooze ? widget.balance : maxTokensPerSnooze;
    final newDue = snoozedDeadline(widget.task.dueAt!, DateTime.now(), _tokens);
    final newDueText =
        '${loc.formatMediumDate(newDue)}, ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(newDue))}';

    return AlertDialog(
      title: const Text('Snooze deadline'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('You have ${widget.balance} snooze '
              'token${widget.balance == 1 ? '' : 's'}. How many do you want to spend?'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (var n = 1; n <= maxSpend; n++)
                ChoiceChip(
                  label: Text('$n'),
                  selected: _tokens == n,
                  onSelected: (_) => setState(() => _tokens = n),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Adds ${describeExtension(_tokens)}',
              style: Theme.of(context).textTheme.titleSmall),
          Text('New deadline: $newDueText'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, SnoozeChoice(tokens: _tokens)),
          child: Text('Spend $_tokens'),
        ),
      ],
    );
  }
}
