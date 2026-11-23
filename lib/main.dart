import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/db_init.dart';
import 'data/task_repository.dart';
import 'logic/task_provider.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDatabaseFactory();
  runApp(
    ChangeNotifierProvider(
      create: (_) => TaskProvider(TaskRepository())..load(),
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
      home: const HomeScreen(),
    );
  }
}
