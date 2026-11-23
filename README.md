# Anti-Procrastination App - MVP (Iteration 1)

Implements FR1, FR2, FR3, FR13, FR14, FR15, FR16, plus the per-task progress bar (FR10).

## Setup

1. Create a fresh Flutter project to generate the platform folders:

       flutter create anti_procrastination
       cd anti_procrastination

2. Copy `pubspec.yaml`, `lib/` and `test/` from this folder over the generated ones
   (`test/widget_test.dart` replaces the default counter test).

3. Install packages:

       flutter pub get

4. Running in Chrome only (one time) - downloads sqlite3.wasm and the worker into `web/`:

       dart run sqflite_common_ffi_web:setup

5. Run:

       flutter run -d chrome      # or: flutter run   (phone / emulator / Windows)

## Structure

    lib/data/    database_helper.dart (schema), task_repository.dart (SQL), models/
    lib/logic/   task_provider.dart (state + rules, e.g. auto-complete a task when all steps are done)
    lib/ui/      home, create task, task detail (breakdown) screens

Next iteration plugs into `lib/logic/` and the schema version in `database_helper.dart`.
