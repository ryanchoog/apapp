import 'package:anti_procrastination/logic/notification_service.dart';

/// Records what would have been scheduled or cancelled.
class FakeNotifications implements NotificationService {
  final scheduled = <({int id, DateTime when})>[];
  final cancelled = <int>[];
  bool failScheduling = false;
  bool permissionGranted = true;
  int permissionRequests = 0;

  @override
  bool get isSupported => true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<bool> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    if (failScheduling) return false;
    scheduled.add((id: id, when: when));
    return true;
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}
