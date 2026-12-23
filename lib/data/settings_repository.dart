import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

/// Where [ThemeStore] keeps the chosen theme (an interface, so tests can use
/// a plain in-memory version).
abstract class ThemeStorage {
  Future<int?> read();
  Future<void> write(int value);
}

/// Small saved settings, kept in the existing `app_state` key/value table
/// (Data Access Layer). No schema change is needed.
class SettingsRepository implements ThemeStorage {
  SettingsRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const themeKey = 'theme_mode';

  Future<int?> getInt(String key) async {
    final db = await _helper.database;
    final rows = await db.query(
      'app_state',
      columns: ['int_value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['int_value'] as int;
  }

  Future<void> setInt(String key, int value) async {
    final db = await _helper.database;
    await db.insert(
      'app_state',
      {'key': key, 'int_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<int?> read() => getInt(themeKey);

  @override
  Future<void> write(int value) => setInt(themeKey, value);
}
