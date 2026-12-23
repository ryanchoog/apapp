import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/reward_store.dart';
import '../logic/streak_store.dart';
import '../logic/task_provider.dart';
import 'create_task_screen.dart';
import 'widgets/recommendation_card.dart';
import 'widgets/task_card.dart';
import 'widgets/theme_menu.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TaskProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tasks'),
        actions: [
          const ThemeMenu(),
          Consumer<StreakStore>(
            builder: (_, streaks, __) => Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Tooltip(
                message: 'Day streak',
                child: Row(
                  children: [
                    const Icon(Icons.local_fire_department, size: 18),
                    const SizedBox(width: 4),
                    Text('${streaks.info.current}'),
                  ],
                ),
              ),
            ),
          ),
          Consumer<RewardStore>(
            builder: (_, rewards, __) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Tooltip(
                message: 'Snooze tokens',
                child: Row(
                  children: [
                    const Icon(Icons.snooze, size: 18),
                    const SizedBox(width: 4),
                    Text('${rewards.tokens}'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: _buildBody(context, provider),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CreateTaskScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TaskProvider provider) {
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null) {
      return Center(child: Text(provider.error!));
    }
    if (provider.tasks.isEmpty) {
      return const _EmptyState();
    }

    final active = provider.activeTasks;
    final done = provider.completedTasks;

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        const RecommendationCard(),
        if (active.isNotEmpty) const _SectionHeader('Active'),
        for (final t in active) TaskCard(key: ValueKey('task-${t.id}'), task: t),
        if (done.isNotEmpty) const _SectionHeader('Completed'),
        for (final t in done) TaskCard(key: ValueKey('task-${t.id}'), task: t),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checklist_rounded,
                size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Nothing here yet', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Add a task, then break it into small steps so it is easy to start.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
