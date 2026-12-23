import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models/subtask.dart';
import '../data/models/task.dart';
import '../data/models/task_category.dart';
import '../data/reward_repository.dart' show TargetChangeStatus;
import '../logic/due_format.dart';
import '../logic/navigation_provider.dart';
import '../logic/planning/duration_rules.dart';
import '../logic/reward_store.dart';
import '../logic/snooze_planner.dart';
import '../logic/target_presets.dart';
import '../logic/task_provider.dart';
import 'widgets/deadline_dialog.dart';
import 'widgets/dialogs.dart';
import 'widgets/snooze_dialog.dart';

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.taskId});

  final int taskId;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _addSubtask() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    await context.read<TaskProvider>().addSubtask(widget.taskId, text);
    if (mounted) _focus.requestFocus();
  }

  Future<void> _renameTask(Task task) async {
    final provider = context.read<TaskProvider>();
    final title =
        await promptText(context, title: 'Rename task', initial: task.title);
    if (title != null) await provider.renameTask(task.id!, title);
  }

  Future<void> _deleteTask(Task task) async {
    final provider = context.read<TaskProvider>();
    final navigator = Navigator.of(context);
    final ok = await confirmDelete(
      context,
      title: 'Delete task?',
      message: 'This also deletes all of its steps.',
    );
    if (!ok) return;
    navigator.pop();
    await provider.deleteTask(task.id!);
  }

  Future<void> _editSubtask(Subtask s) async {
    final provider = context.read<TaskProvider>();
    final title =
        await promptText(context, title: 'Edit step', initial: s.title);
    if (title != null) await provider.renameSubtask(s.id!, title);
  }

  /// Switches to the Focus tab with this task selected.
  void _focusOn(Task task) {
    context.read<NavigationProvider>().focusOnTask(task.id!);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _snooze(Task task) async {
    final provider = context.read<TaskProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final balance = context.read<RewardStore>().tokens;
    final previous = await provider.previousSnoozeCount(task.id!);
    if (!mounted) return;

    final choice = await showSnoozeDialog(
      context,
      task: task,
      balance: balance,
      previousSnoozes: previous,
    );
    if (choice == null) return;
    if (choice.goToTimer) {
      _focusOn(task);
      return;
    }
    if (choice.setTarget) {
      await _editTarget(task);
      return;
    }
    final outcome = await provider.rewardSnooze(
      taskId: task.id!,
      extensionHours: choice.extensionHours,
      requestId: choice.requestId,
    );
    final String text;
    switch (outcome.status) {
      case SnoozeOutcomeStatus.success:
        text = outcome.reminderScheduled
            ? 'Personal target moved by ${choice.extensionHours} h '
                '(${outcome.plan!.cost} tokens).'
            : 'Target moved and tokens spent, but the reminder could not be '
                'scheduled. It will be retried when you reopen the app.';
      case SnoozeOutcomeStatus.duplicate:
      case SnoozeOutcomeStatus.busy:
        text = 'That snooze is already being applied.';
      case SnoozeOutcomeStatus.blocked:
        text = describeSnoozeBlock(outcome.plan!.block!);
      case SnoozeOutcomeStatus.failed:
        text = 'Could not snooze. Nothing was changed and no tokens were spent.';
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  /// Free, ordinary change of the personal target (never costs tokens).
  /// The student picks a ready-made time, or chooses their own date and time.
  Future<void> _editTarget(Task task) async {
    final provider = context.read<TaskProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final due = task.dueAt;
    if (due == null || task.isCompleted) return;
    final now = DateTime.now();
    if (!due.isAfter(now)) {
      messenger.showSnackBar(const SnackBar(
        content: Text('The official deadline has passed. Edit the deadline first.'),
      ));
      return;
    }

    final pick = await _showTargetSheet(task, now, due);
    if (pick == null || !mounted) return;

    DateTime? target;
    if (pick.clear) {
      await provider.setPersonalTarget(task.id!, null);
      return;
    } else if (pick.custom) {
      target = await _pickCustomTarget(task, now, due);
      if (target == null || !mounted) return;
    } else {
      target = pick.time;
    }

    if (!target!.isAfter(DateTime.now())) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Please choose a time in the future.')));
      return;
    }
    final result = await provider.setPersonalTarget(task.id!, target);
    if (!result.ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(result.status == TargetChangeStatus.failed
            ? 'Could not save the target.'
            : 'Your target cannot be later than the official deadline.'),
      ));
    }
  }

  /// Bottom sheet with the preset times, "pick your own" and "remove".
  Future<_TargetPick?> _showTargetSheet(Task task, DateTime now, DateTime due) {
    final presets = targetPresets(now: now, deadline: due);
    final loc = MaterialLocalizations.of(context);
    String when(DateTime t) =>
        '${loc.formatMediumDate(t)}, ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(t))}';

    return showModalBottomSheet<_TargetPick>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text('Set your personal target',
                    style: Theme.of(ctx).textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'When would you like to finish? Official deadline: ${when(due)}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ),
              if (presets.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'The deadline is less than a day away, so pick your own time.',
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                ),
              for (final p in presets)
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(presetLabel(p.kind)),
                  subtitle: Text(when(p.time)),
                  onTap: () => Navigator.pop(ctx, _TargetPick(time: p.time)),
                ),
              ListTile(
                leading: const Icon(Icons.edit_calendar_outlined),
                title: const Text('Pick date and time...'),
                onTap: () => Navigator.pop(ctx, const _TargetPick(custom: true)),
              ),
              if (task.targetAt != null)
                ListTile(
                  leading: Icon(Icons.close, color: Theme.of(ctx).colorScheme.error),
                  title: const Text('Remove target'),
                  onTap: () => Navigator.pop(ctx, const _TargetPick(clear: true)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The manual way: a date picker, then a time picker.
  Future<DateTime?> _pickCustomTarget(Task task, DateTime now, DateTime due) async {
    final today = DateTime(now.year, now.month, now.day);
    final lastDay = DateTime(due.year, due.month, due.day);
    final initial = task.targetAt ?? due.subtract(const Duration(hours: 2));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today)
          ? today
          : (initial.isAfter(lastDay) ? lastDay : initial),
      firstDate: today,
      lastDate: lastDay,
      helpText: 'Personal target date',
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Personal target time',
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _editDeadline(Task task) async {
    final provider = context.read<TaskProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showDeadlineDialog(
      context,
      initialDue: task.dueAt,
      initialReminder: task.reminderMinutes,
      remindersSupported: provider.remindersSupported,
    );
    if (choice == null) return;
    final ok = await provider.setDeadline(
      task.id!,
      choice.dueAt,
      choice.reminderMinutes,
    );
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are turned off for this app, so the reminder will not appear.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TaskProvider>();
    final task = provider.taskById(widget.taskId);

    if (task == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Task not found')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(task.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Focus on this task',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => _focusOn(task),
          ),
          IconButton(
            tooltip: 'Rename task',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _renameTask(task),
          ),
          IconButton(
            tooltip: 'Delete task',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _deleteTask(task),
          ),
        ],
      ),
      body: Column(
        children: [
          _TaskInfo(task: task),
          _ProgressHeader(task: task),
          _DeadlineTile(task: task, onTap: () => _editDeadline(task)),
          if (task.dueAt != null && !task.isCompleted)
            _TargetTile(task: task, onTap: () => _editTarget(task)),
          if (task.dueAt != null && !task.isCompleted)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: TextButton.icon(
                  onPressed: () => _snooze(task),
                  icon: const Icon(Icons.snooze, size: 18),
                  label: Text(
                    'Snooze target (${context.watch<RewardStore>().tokens} tokens)',
                  ),
                ),
              ),
            ),
          Expanded(child: _buildSteps(context, provider, task)),
          _AddStepBar(
            controller: _controller,
            focusNode: _focus,
            onAdd: _addSubtask,
          ),
        ],
      ),
    );
  }

  Widget _buildSteps(BuildContext context, TaskProvider provider, Task task) {
    if (task.subtasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Break it down.\nWhat is the very first small step you could take?',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () =>
                    provider.setTaskCompleted(task.id!, !task.isCompleted),
                icon: Icon(task.isCompleted
                    ? Icons.undo
                    : Icons.check_circle_outline),
                label: Text(task.isCompleted
                    ? 'Mark as not done'
                    : 'Mark task as done'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: task.subtasks.length,
      itemBuilder: (context, i) {
        final s = task.subtasks[i];
        return ListTile(
          key: ValueKey('subtask-${s.id}'),
          leading: Checkbox(
            value: s.isDone,
            onChanged: (v) =>
                provider.setSubtaskDone(task.id!, s.id!, v ?? false),
          ),
          title: Text(
            s.title,
            style: TextStyle(
              decoration: s.isDone ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: s.estimatedMinutes == null
              ? null
              : Text('About ${formatMinutes(s.estimatedMinutes!)}'),
          onTap: () => provider.setSubtaskDone(task.id!, s.id!, !s.isDone),
          trailing: PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') {
                _editSubtask(s);
              } else {
                provider.deleteSubtask(task.id!, s.id!);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        );
      },
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final percent = (task.progress * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(task.isCompleted ? 'Completed' : 'Progress'),
              Text('$percent%'),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: task.progress, minHeight: 8),
          ),
        ],
      ),
    );
  }
}

class _AddStepBar extends StatelessWidget {
  const _AddStepBar({
    required this.controller,
    required this.focusNode,
    required this.onAdd,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'Add a small step...',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => onAdd(),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Add step',
              onPressed: onAdd,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeadlineTile extends StatelessWidget {
  const _DeadlineTile({required this.task, required this.onTap});

  final Task task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final due = task.dueAt;
    final color = task.isOverdue ? theme.colorScheme.error : null;

    String title;
    String? subtitle;
    if (due == null) {
      title = 'Set the official deadline';
    } else {
      final time = loc.formatTimeOfDay(TimeOfDay.fromDateTime(due));
      title = '${loc.formatMediumDate(due)}, $time';
      final parts = <String>[];
      if (!task.isCompleted) parts.add(relativeDue(due));
      if (task.reminderMinutes != null) {
        parts.add('Reminder: ${reminderLabel(task.reminderMinutes).toLowerCase()}');
      }
      subtitle = parts.isEmpty ? null : parts.join(' | ');
    }

    return ListTile(
      dense: true,
      leading: Icon(due == null ? Icons.event_outlined : Icons.event, color: color),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: color)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// The student's own target, shown under the official deadline.
class _TargetTile extends StatelessWidget {
  const _TargetTile({required this.task, required this.onTap});

  final Task task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final target = task.targetAt;
    final due = task.dueAt!;
    String title;
    String? subtitle;
    if (target == null) {
      title = 'Set a personal target (optional)';
      subtitle = 'Aim to finish before the official deadline';
    } else {
      title = 'Target: ${loc.formatMediumDate(target)}, '
          '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(target))}';
      final buffer = due.difference(target);
      subtitle = '${formatBuffer(buffer)} before the official deadline';
    }
    return ListTile(
      dense: true,
      leading: const Icon(Icons.flag_outlined),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// Category, difficulty and notes entered when the task was created.
/// Shows nothing for plain tasks, so older tasks look exactly as before.
class _TaskInfo extends StatelessWidget {
  const _TaskInfo({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final notes = task.description;
    final hasNotes = notes != null && notes.isNotEmpty;
    final hasCategory = task.category != TaskCategory.general;
    final difficulty = task.difficulty;
    if (!hasNotes && !hasCategory && difficulty == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasCategory || difficulty != null)
            Wrap(
              spacing: 8,
              children: [
                if (hasCategory)
                  Chip(
                    label: Text(task.category.label),
                    visualDensity: VisualDensity.compact,
                  ),
                if (difficulty != null)
                  Chip(
                    label: Text('${difficulty.label} difficulty'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          if (hasNotes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                notes,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}

/// What the student chose in the target sheet.
class _TargetPick {
  const _TargetPick({this.time, this.custom = false, this.clear = false});

  /// A ready-made time.
  final DateTime? time;

  /// "Pick date and time..."
  final bool custom;

  /// "Remove target"
  final bool clear;
}
