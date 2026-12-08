import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/streak_calculator.dart';
import '../logic/streak_store.dart';

class StreaksScreen extends StatelessWidget {
  const StreaksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final info = context.watch<StreakStore>().info;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Streaks')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Hero(info: info),
          const SizedBox(height: 16),
          _WeekCard(info: info),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatCard(label: 'Longest streak', value: info.longest, unit: 'days'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(label: 'Active days', value: info.totalActiveDays, unit: 'total'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'A day counts when you start a focus session or tick off a step.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.info});

  final StreakInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          children: [
            Icon(
              Icons.local_fire_department,
              size: 64,
              color: info.activeToday
                  ? Colors.deepOrange
                  : theme.colorScheme.onSurfaceVariant,
            ),
            Text('${info.current}', style: theme.textTheme.displayLarge),
            Text('day streak', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Text(
              streakMessage(info),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.info});

  final StreakInfo info;

  static const _labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeCount = info.week.where((d) => d).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This week', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 7; i++)
                  _DayDot(
                    label: _labels[i],
                    active: info.week[i],
                    isToday: i == info.todayWeekIndex,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$activeCount of 7 days active',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.label, required this.active, required this.isToday});

  final String label;
  final bool active;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? scheme.primary : scheme.surfaceContainerHighest,
            border: isToday ? Border.all(color: scheme.primary, width: 2) : null,
          ),
          child: active
              ? Icon(Icons.check, size: 20, color: scheme.onPrimary)
              : null,
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.unit});

  final String label;
  final int value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            Text('$value', style: theme.textTheme.headlineMedium),
            Text(unit, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
