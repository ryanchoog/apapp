import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/theme_store.dart';

/// App bar button for choosing light, dark or system theme.
class ThemeMenu extends StatelessWidget {
  const ThemeMenu({super.key});

  static IconData iconFor(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return Icons.brightness_auto;
      case ThemeMode.light:
        return Icons.light_mode;
      case ThemeMode.dark:
        return Icons.dark_mode;
    }
  }

  static String labelFor(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 'System default';
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ThemeStore>();
    return PopupMenuButton<ThemeMode>(
      tooltip: 'Theme',
      icon: Icon(iconFor(store.mode)),
      onSelected: store.setMode,
      itemBuilder: (_) => [
        for (final m in ThemeMode.values)
          CheckedPopupMenuItem<ThemeMode>(
            value: m,
            checked: m == store.mode,
            child: Text(labelFor(m)),
          ),
      ],
    );
  }
}
