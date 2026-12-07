/// No-op implementation used where notifications are unavailable (e.g. Chrome).
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  bool get isSupported => false;

  Future<void> init() async {}

  Future<bool> requestPermission() async => false;

  Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {}

  Future<void> cancel(int id) async {}
}
