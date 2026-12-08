import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

/// Which calendar days the user was active (Data Access Layer).
class ActivityRepository {
  ActivityRepository([DatabaseHelper? helper])
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  /// Active days as epoch-day numbers (see `epochDayOf`).
  Future<Set<int>> getDays() async {
    final db = await _helper.database;
    final rows = await db.query('activity_days', columns: ['day']);
    return {for (final r in rows) r['day'] as int};
  }

  /// Recording the same day twice is harmless.
  Future<void> recordDay(int epochDay, DateTime at) async {
    final db = await _helper.database;
    await db.insert(
      'activity_days',
      {'day': epochDay, 'first_at': at.millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }
}
