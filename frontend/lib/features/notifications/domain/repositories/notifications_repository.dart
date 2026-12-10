import '../entities/notification.dart';

abstract interface class NotificationsRepository {
  Future<List<AppNotification>> getNotifications();
  Future<void> markRead(String id);
  Future<void> registerToken(String token, String platform);
  Future<void> unregisterToken(String token);
}

abstract interface class PaginatedNotificationsRepository
    implements NotificationsRepository {
  Future<NotificationPage> getNotificationPage({
    String? cursor,
    int limit = 20,
  });
}
