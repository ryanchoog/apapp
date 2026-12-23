import 'package:anti_procrastination/data/database_helper.dart';
import 'package:anti_procrastination/data/schema.dart';
import 'package:anti_procrastination/data/settings_repository.dart';
import 'package:anti_procrastination/logic/theme_store.dart';
import 'package:anti_procrastination/ui/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryStorage implements ThemeStorage {
  _MemoryStorage([this.value]);
  int? value;
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<int?> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<void> write(int v) async {
    if (failWrite) throw StateError('write failed');
    value = v;
  }
}

void main() {
  group('ThemeStore', () {
    test('follows the system when nothing is saved', () async {
      final store = ThemeStore(_MemoryStorage());
      await store.load();
      expect(store.mode, ThemeMode.system);
    });

    test('loads the saved choice', () async {
      for (final m in ThemeMode.values) {
        final store = ThemeStore(_MemoryStorage(ThemeStore.encode(m)));
        await store.load();
        expect(store.mode, m);
      }
    });

    test('an unknown saved number means system', () async {
      final store = ThemeStore(_MemoryStorage(99));
      await store.load();
      expect(store.mode, ThemeMode.system);
    });

    test('a failed read keeps the system default', () async {
      final storage = _MemoryStorage(2)..failRead = true;
      final store = ThemeStore(storage);
      await store.load();
      expect(store.mode, ThemeMode.system);
    });

    test('setMode applies, saves and notifies', () async {
      final storage = _MemoryStorage();
      final store = ThemeStore(storage);
      var notified = 0;
      store.addListener(() => notified++);
      await store.setMode(ThemeMode.dark);
      expect(store.mode, ThemeMode.dark);
      expect(storage.value, 2);
      expect(notified, 1);
    });

    test('choosing the current mode does nothing', () async {
      final storage = _MemoryStorage();
      final store = ThemeStore(storage);
      var notified = 0;
      store.addListener(() => notified++);
      await store.setMode(ThemeMode.system);
      expect(notified, 0);
      expect(storage.value, isNull);
    });

    test('a failed save still applies the choice for this session', () async {
      final storage = _MemoryStorage()..failWrite = true;
      final store = ThemeStore(storage);
      await store.setMode(ThemeMode.light);
      expect(store.mode, ThemeMode.light);
    });

    test('encode and decode round-trip', () {
      for (final m in ThemeMode.values) {
        expect(ThemeStore.decode(ThemeStore.encode(m)), m);
      }
    });
  });

  group('SettingsRepository (database)', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    late DatabaseHelper helper;
    late SettingsRepository repo;

    setUp(() {
      helper = DatabaseHelper.withOpener(() => databaseFactory.openDatabase(
            inMemoryDatabasePath,
            options: OpenDatabaseOptions(
              version: databaseVersion,
              onConfigure: configureDatabase,
              onCreate: (db, v) => createSchema(db),
            ),
          ));
      repo = SettingsRepository(helper);
    });

    tearDown(() async => helper.close());

    test('nothing saved reads as null, then the value is kept', () async {
      expect(await repo.read(), isNull);
      await repo.write(2);
      expect(await repo.read(), 2);
      await repo.write(1);
      expect(await repo.read(), 1);
    });

    test('works end to end with ThemeStore and leaves tokens alone', () async {
      await ThemeStore(repo).setMode(ThemeMode.dark);
      final reloaded = ThemeStore(repo);
      await reloaded.load();
      expect(reloaded.mode, ThemeMode.dark);
      final db = await helper.database;
      final rows = await db.query('app_state',
          where: 'key = ?', whereArgs: ['snooze_tokens']);
      expect(rows, isEmpty);
    });
  });

  group('buildAppTheme', () {
    test('light and dark use the matching brightness and teal primary', () {
      final light = buildAppTheme(Brightness.light);
      final dark = buildAppTheme(Brightness.dark);
      expect(light.colorScheme.brightness, Brightness.light);
      expect(dark.colorScheme.brightness, Brightness.dark);
      expect(light.colorScheme.primary, const Color(0xFF0F766E));
      expect(dark.colorScheme.primary, const Color(0xFF2DD4BF));
    });

    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    test('text and buttons are readable (contrast at least 4.5)', () {
      for (final b in Brightness.values) {
        final s = buildAppTheme(b).colorScheme;
        expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
        expect(contrast(s.onSurface, s.surfaceContainerLow),
            greaterThanOrEqualTo(4.5));
        expect(contrast(s.onSurfaceVariant, s.surface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
        expect(contrast(s.onPrimaryContainer, s.primaryContainer),
            greaterThanOrEqualTo(4.5));
        expect(contrast(s.error, s.surfaceContainerLow),
            greaterThanOrEqualTo(4.5));
        expect(contrast(s.tertiary, s.surfaceContainerLow),
            greaterThanOrEqualTo(4.5));
      }
    });
  });
}
