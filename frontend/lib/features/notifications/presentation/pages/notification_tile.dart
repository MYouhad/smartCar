import 'package:flutter/material.dart';

import '../../domain/entities/notification.dart';

class NotificationTile extends StatelessWidget {
  const NotificationTile(
      {required this.notification, required this.onTap, super.key});
  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        leading: Icon(notification.isRead
            ? Icons.notifications_none
            : Icons.notifications_active),
        title: Text(notification.title,
            style: TextStyle(
                fontWeight:
                    notification.isRead ? FontWeight.normal : FontWeight.bold)),
        subtitle: Text(notification.body),
        trailing:
            Text(notification.createdAt.toLocal().toString().substring(0, 16)),
      );
}
