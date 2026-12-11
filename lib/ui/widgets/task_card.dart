import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/task.dart';
import '../../data/models/task_category.dart';
import '../../logic/due_format.dart';
import '../../logic/task_provider.dart';
import '../task_detail_screen.dart';
import 'dialogs.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progressText = task.subtasks.isEmpty
        ? 'No steps yet - tap to break it down'
        : '${task.doneCount} of ${task.subtasks.length} steps done';
    final subtitle = task.category == TaskCategory.general
        ? progressText
        : '${task.category.label} | $progressText';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TaskDetailScreen(taskId: task.id!),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        decoration:
                            task.isCompleted ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                    if (task.dueAt != null && !task.isCompleted) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            task.isOverdue ? Icons.warning_amber_rounded : Icons.schedule,
                            size: 14,
                            color: task.isOverdue ? theme.colorScheme.error : null,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            relativeDue(task.dueAt!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: task.isOverdue ? theme.colorScheme.error : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: task.progress,
                        minHeight: 6,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) => _onMenu(context, value),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onMenu(BuildContext context, String value) async {
    final provider = context.read<TaskProvider>();
    if (value == 'edit') {
      final title = await promptText(
        context,
        title: 'Rename task',
        initial: task.title,
      );
      if (title != null) await provider.renameTask(task.id!, title);
    } else if (value == 'delete') {
      final ok = await confirmDelete(
        context,
        title: 'Delete task?',
        message: 'This also deletes all of its steps.',
      );
      if (ok) await provider.deleteTask(task.id!);
    }
  }
}
