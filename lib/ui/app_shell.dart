import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/navigation_provider.dart';
import '../logic/pomodoro_provider.dart';
import '../logic/snooze_rules.dart';
import 'home_screen.dart';
import 'pomodoro_screen.dart';
import 'streaks_screen.dart';

class _TabSpec {
  const _TabSpec({
    required this.tab,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.screen,
  });

  final AppTab tab;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget screen;
}

/// Hosts the bottom navigation bar. Every tab stays alive (IndexedStack), so
/// switching tabs never loses scroll position or a running timer's screen.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  // Keep this list in the same order as the AppTab enum.
  static const _tabs = <_TabSpec>[
    _TabSpec(
      tab: AppTab.tasks,
      label: 'Tasks',
      icon: Icons.checklist_outlined,
      selectedIcon: Icons.checklist,
      screen: HomeScreen(),
    ),
    _TabSpec(
      tab: AppTab.focus,
      label: 'Focus',
      icon: Icons.timer_outlined,
      selectedIcon: Icons.timer,
      screen: PomodoroScreen(),
    ),
    _TabSpec(
      tab: AppTab.streaks,
      label: 'Streaks',
      icon: Icons.local_fire_department_outlined,
      selectedIcon: Icons.local_fire_department,
      screen: StreaksScreen(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<NavigationProvider>();

    return PopScope(
      // Back on any other tab returns to Tasks before leaving the app.
      canPop: nav.index == AppTab.tasks.index,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.select(AppTab.tasks.index);
      },
      child: Scaffold(
        body: IndexedStack(
          index: nav.index,
          children: [for (final t in _tabs) t.screen],
        ),
        bottomNavigationBar: Consumer<PomodoroProvider>(
          builder: (context, pomodoro, _) => NavigationBar(
            selectedIndex: nav.index,
            onDestinationSelected: nav.select,
            destinations: [
              for (final t in _tabs)
                NavigationDestination(
                  icon: Icon(t.icon),
                  selectedIcon: Icon(t.selectedIcon),
                  // The Focus tab doubles as a live countdown while running.
                  label: t.tab == AppTab.focus && pomodoro.isActive
                      ? formatClock(pomodoro.remaining)
                      : t.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
