import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models/subtask.dart';
import '../data/models/task.dart';
import '../logic/task_provider.dart';
import 'widgets/dialogs.dart';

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
