// Picks the right database setup for the platform being compiled for.
export 'db_init_stub.dart'
    if (dart.library.io) 'db_init_io.dart'
    if (dart.library.js_interop) 'db_init_web.dart';
