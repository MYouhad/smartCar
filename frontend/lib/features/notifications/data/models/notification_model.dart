import '../../domain/entities/notification.dart';

class NotificationModel extends AppNotification {
  const NotificationModel({
    required super.id,
    required super.title,
    required super.body,
    required super.data,
    required super.createdAt,
    super.readAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel(
        id: (json['id'] ?? json['notificationId']).toString(),
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        data: json['data'] is Map
            ? Map<String, dynamic>.from(json['data'] as Map)
            : Map<String, dynamic>.from(json)
          ..remove('id')
          ..remove('notificationId')
          ..remove('title')
          ..remove('body')
          ..remove('createdAt')
          ..remove('readAt'),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        readAt: json['readAt'] == null
            ? null
            : DateTime.parse(json['readAt'].toString()),
      );
}
