import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// Owns the single SQLite connection (Data Access Layer). The schema itself
/// lives in `schema.dart` so tests can run the same create/migrate code.
class DatabaseHelper {
  DatabaseHelper._(this._opener);

  static final DatabaseHelper instance = DatabaseHelper._(_openDefault);

  /// Lets tests supply their own (for example in-memory) database.
  @visibleForTesting
  factory DatabaseHelper.withOpener(Future<Database> Function() opener) =>
      DatabaseHelper._(opener);

  static const _dbName = 'anti_procrastination.db';

  final Future<Database> Function() _opener;

  // Cache the *future*, so two callers that ask at the same moment
  // (e.g. tasks and tokens loading at startup) share one open call.
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _opener();

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) {
      final db = await opening;
      await db.close();
    }
  }

  static Future<Database> _openDefault() async {
    final path = join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: databaseVersion,
      onConfigure: configureDatabase,
      onCreate: (db, version) => createSchema(db),
      onUpgrade: migrateSchema,
    );
  }
}
