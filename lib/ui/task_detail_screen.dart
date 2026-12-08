import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models/subtask.dart';
import '../data/models/task.dart';
import '../logic/due_format.dart';
import '../logic/navigation_provider.dart';
import '../logic/reward_store.dart';
import '../logic/snooze_rules.dart';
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

    final choice = await showSnoozeDialog(context, task: task, balance: balance);
    if (choice == null) return;
    if (choice.goToTimer) {
      _focusOn(task);
      return;
    }
    final ok = await provider.snoozeTask(task.id!, choice.tokens);
    messenger.showSnackBar(SnackBar(
      content: Text(ok
          ? 'Deadline extended by ${describeExtension(choice.tokens)}.'
          : 'Could not snooze. Check your token balance.'),
    ));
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
          _ProgressHeader(task: task),
          _DeadlineTile(task: task, onTap: () => _editDeadline(task)),
          if (task.dueAt != null && !task.isCompleted)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: TextButton.icon(
                  onPressed: () => _snooze(task),
                  icon: const Icon(Icons.snooze, size: 18),
                  label: Text(
                    'Snooze deadline (${context.watch<RewardStore>().tokens} tokens)',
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
      title = 'Set a deadline';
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
