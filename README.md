# Anti-Procrastination App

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
