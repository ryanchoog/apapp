import 'package:flutter/material.dart';

import '../../logic/due_format.dart';

/// Result of the dialog. A choice with a null [dueAt] means "remove deadline".
class DeadlineChoice {
  const DeadlineChoice({this.dueAt, this.reminderMinutes});

  final DateTime? dueAt;
  final int? reminderMinutes;
}

/// Returns null if the user cancelled.
Future<DeadlineChoice?> showDeadlineDialog(
  BuildContext context, {
  DateTime? initialDue,
  int? initialReminder,
  required bool remindersSupported,
}) {
  return showDialog<DeadlineChoice>(
    context: context,
    builder: (_) => _DeadlineDialog(
      initialDue: initialDue,
      initialReminder: initialReminder,
      remindersSupported: remindersSupported,
    ),
  );
}

class _DeadlineDialog extends StatefulWidget {
  const _DeadlineDialog({
    required this.initialDue,
    required this.initialReminder,
    required this.remindersSupported,
  });

  final DateTime? initialDue;
  final int? initialReminder;
  final bool remindersSupported;

  @override
  State<_DeadlineDialog> createState() => _DeadlineDialogState();
}

class _DeadlineDialogState extends State<_DeadlineDialog> {
  late DateTime _due;
  int? _reminder;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Default for a new deadline: 1-2 hours from now, on the hour.
    _due = widget.initialDue ??
        DateTime(now.year, now.month, now.day, now.hour)
            .add(const Duration(hours: 2));
    _reminder = widget.initialDue == null ? 15 : widget.initialReminder;
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _due.isBefore(first) ? first : _due,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365 * 3)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _due = DateTime(picked.year, picked.month, picked.day, _due.hour, _due.minute);
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_due),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _due = DateTime(_due.year, _due.month, _due.day, picked.hour, picked.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final inPast = !_due.isAfter(now);
    final reminderPassed = !inPast &&
        _reminder != null &&
        !_due.subtract(Duration(minutes: _reminder!)).isAfter(now);

    return AlertDialog(
      title: const Text('Deadline'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(loc.formatMediumDate(_due)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule, size: 18),
              label: Text(loc.formatTimeOfDay(TimeOfDay.fromDateTime(_due))),
            ),
            if (inPast)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Pick a time in the future.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            Text('Reminder', style: theme.textTheme.labelLarge),
            DropdownButton<int?>(
              isExpanded: true,
              value: _reminder,
              items: [
                for (final option in reminderOptions)
                  DropdownMenuItem<int?>(
                    value: option,
                    child: Text(reminderLabel(option)),
                  ),
              ],
              onChanged: (v) => setState(() => _reminder = v),
            ),
            if (reminderPassed)
              Text(
                'That reminder time has already passed, so no notification will be sent.',
                style: theme.textTheme.bodySmall,
              ),
            if (!widget.remindersSupported)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Notifications are not available on this platform (for example '
                  'in Chrome). The deadline is still tracked inside the app.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (widget.initialDue != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const DeadlineChoice()),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: inPast
              ? null
              : () => Navigator.pop(
                    context,
                    DeadlineChoice(dueAt: _due, reminderMinutes: _reminder),
                  ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
