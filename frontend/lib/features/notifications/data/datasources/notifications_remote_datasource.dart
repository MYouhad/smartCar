import 'package:dio/dio.dart';

import '../../domain/entities/notification.dart';
import '../models/notification_model.dart';

class NotificationsRemoteDataSource {
  NotificationsRemoteDataSource(this._dio, this._getIdToken);
  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _auth() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in to manage notifications.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<NotificationPage> getNotificationPage({
    String? cursor,
    int limit = 20,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications/',
      queryParameters: {
        'limit': limit,
        if (cursor != null) 'cursor': cursor,
      },
      options: await _auth(),
    );
    final body = response.data ?? const <String, dynamic>{};
    final notifications = ((body['notifications'] as List?) ?? const [])
        .map((value) =>
            NotificationModel.fromJson(Map<String, dynamic>.from(value as Map)))
        .toList();
    final rawUnreadCount = body['unreadCount'];
    final parsedUnreadCount = rawUnreadCount is int
        ? rawUnreadCount
        : int.tryParse(rawUnreadCount?.toString() ?? '');
    final unreadCount = parsedUnreadCount == null
        ? notifications.where((notification) => !notification.isRead).length
        : parsedUnreadCount.clamp(0, 0x7fffffff).toInt();
    final rawNextCursor = body['nextCursor'];
    final nextCursor = rawNextCursor is String && rawNextCursor.isNotEmpty
        ? rawNextCursor
        : null;
    return NotificationPage(
      notifications: notifications,
      unreadCount: unreadCount,
      hasMore: body['hasMore'] == true && nextCursor != null,
      nextCursor: nextCursor,
    );
  }

  Future<List<NotificationModel>> getNotifications() async =>
      (await getNotificationPage()).notifications.cast<NotificationModel>();

  Future<void> markRead(String id) async {
    await _dio.patch('/notifications/${Uri.encodeComponent(id)}/read',
        options: await _auth());
  }

  Future<void> registerToken(String token, String platform) async {
    await _dio.post('/notifications/device-tokens',
        data: {'token': token, 'platform': platform}, options: await _auth());
  }

  Future<void> unregisterToken(String token) async {
    await _dio.delete('/notifications/device-tokens',
        data: {'token': token}, options: await _auth());
  }
}
