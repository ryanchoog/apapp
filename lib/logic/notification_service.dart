// Web has no scheduled notifications, so it gets a no-op version.
export 'notification_service_stub.dart'
    if (dart.library.io) 'notification_service_io.dart';
