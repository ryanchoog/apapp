import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/activity_repository.dart';
import 'data/db_init.dart';
import 'data/reward_repository.dart';
import 'data/task_repository.dart';
import 'logic/navigation_provider.dart';
import 'logic/pomodoro_provider.dart';
import 'logic/reward_store.dart';
import 'logic/streak_store.dart';
import 'logic/task_provider.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDatabaseFactory();

  // Shared by the task logic (spends tokens) and the timer (earns them).
  final rewards = RewardStore(RewardRepository())..load();
  final streaks = StreakStore(ActivityRepository())..load();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RewardStore>.value(value: rewards),
        ChangeNotifierProvider<StreakStore>.value(value: streaks),
        ChangeNotifierProvider(
          create: (_) => TaskProvider(TaskRepository(), rewards, streaks)..init(),
        ),
        ChangeNotifierProvider(
          create: (_) => PomodoroProvider(rewards, streaks)
            ..init()
            ..attachLifecycleObserver(),
        ),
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
    return MaterialApp(
      title: 'Anti-Procrastination',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5)),
        useMaterial3: true,
      ),
      home: const AppShell(),
    );
  }
}