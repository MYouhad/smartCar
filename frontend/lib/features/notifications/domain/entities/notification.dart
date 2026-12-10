class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.data,
    required this.createdAt,
    this.readAt,
  });

  final String id;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final DateTime? readAt;
  bool get isRead => readAt != null;
}

class NotificationPage {
  const NotificationPage({
    required this.notifications,
    required this.unreadCount,
    required this.hasMore,
    this.nextCursor,
  });

  final List<AppNotification> notifications;
  final int unreadCount;
  final bool hasMore;
  final String? nextCursor;
}
