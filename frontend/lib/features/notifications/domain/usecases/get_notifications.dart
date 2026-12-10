import '../entities/notification.dart';
import '../repositories/notifications_repository.dart';

class GetNotifications {
  const GetNotifications(this._repository);
  final PaginatedNotificationsRepository _repository;
  Future<List<AppNotification>> call() => _repository.getNotifications();

  Future<NotificationPage> page({String? cursor, int limit = 20}) =>
      _repository.getNotificationPage(cursor: cursor, limit: limit);
}
