import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/activity_repository.dart';
import 'data/db_init.dart';
import 'data/reward_repository.dart';
import 'data/settings_repository.dart';
import 'data/task_repository.dart';
import 'logic/navigation_provider.dart';
import 'logic/pomodoro_provider.dart';
import 'logic/recommendation_provider.dart';
import 'logic/reward_store.dart';
import 'logic/streak_store.dart';
import 'logic/task_provider.dart';
import 'logic/theme_store.dart';
import 'ui/app_shell.dart';
import 'ui/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDatabaseFactory();

  // Shared by the task logic (spends tokens) and the timer (earns them).
  final rewards = RewardStore(RewardRepository())..load();
  final streaks = StreakStore(ActivityRepository())..load();
  final theme = ThemeStore(SettingsRepository())..load();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RewardStore>.value(value: rewards),
        ChangeNotifierProvider<StreakStore>.value(value: streaks),
        ChangeNotifierProvider<ThemeStore>.value(value: theme),
        ChangeNotifierProvider(
          create: (_) => TaskProvider(TaskRepository(), rewards, streaks)..init(),
        ),
        ChangeNotifierProvider(
          create: (context) => PomodoroProvider(
            rewards,
            streaks,
            // A focus session linked to a task counts as starting that task.
            onTaskStarted: (id) =>
                context.read<TaskProvider>().markStarted(id, 'focus'),
          )
            ..init()
            ..attachLifecycleObserver(),
        ),
        ChangeNotifierProvider(create: (_) => RecommendationProvider()),
        ChangeNotifierProvider(create: (_) => NavigationProvider()),
      ],
      child: const AntiProcrastinationApp(),
    ),
  );
}

class AntiProcrastinationApp extends StatelessWidget {
  const AntiProcrastinationApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeStore>().mode;
    return MaterialApp(
      title: 'Anti-Procrastination',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: themeMode,
      home: const AppShell(),
    );
  }
}
