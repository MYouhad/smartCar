import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:smartcar/features/notifications/data/repositories/notifications_repository_impl.dart';

void main() {
  test('parses inbox, marks items read, and registers/unregisters FCM tokens',
      () async {
    final requests = <RequestOptions>[];
    final inboxResponse = {
      'notifications': [
        {
          'id': 'n1',
          'title': 'Ride confirmed',
          'body': 'Your trip is confirmed',
          'data': {'bookingId': 'b1'},
          'readAt': null,
          'createdAt': '2026-12-03T10:00:00.000Z',
        }
      ],
    };
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      final Object data = switch ((options.method, options.path)) {
        ('GET', '/notifications/') => inboxResponse,
        ('PATCH', '/notifications/n1/read') => {
            'id': 'n1',
            'readAt': '2026-12-03T10:01:00.000Z'
          },
        _ => {'ok': true},
      };
      handler.resolve(Response<dynamic>(
          requestOptions: options, data: data, statusCode: 200));
    }));
    final repository = NotificationsRepositoryImpl(
      NotificationsRemoteDataSource(dio, () async => 'id-token'),
    );

    final items = await repository.getNotifications();
    expect(items.single.id, 'n1');
    expect(items.single.isRead, isFalse);
    expect(items.single.data['bookingId'], 'b1');
    await repository.markRead('n1');
    await repository.registerToken('fcm-token', 'android');
    await repository.unregisterToken('fcm-token');

    expect(requests.map((request) => request.method),
        ['GET', 'PATCH', 'POST', 'DELETE']);
    expect(
        requests.every(
            (request) => request.headers['Authorization'] == 'Bearer id-token'),
        isTrue);
    expect(requests[2].data, {'token': 'fcm-token', 'platform': 'android'});
    expect(requests[3].data, {'token': 'fcm-token'});
    dio.close(force: true);
  });

  test('maps server unread summary and cursor pagination parameters', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      handler.resolve(Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: {
          'notifications': [
            {
              'id': 'n2',
              'title': 'Ride started',
              'body': 'Your ride started',
              'data': {'tripId': 't2'},
              'readAt': null,
              'createdAt': '2026-12-07T10:00:00.000Z',
            },
          ],
          'unreadCount': '8',
          'hasMore': true,
          'nextCursor': 'next-cursor',
        },
      ));
    }));
    final repository = NotificationsRepositoryImpl(
      NotificationsRemoteDataSource(dio, () async => 'id-token'),
    );

    final page = await repository.getNotificationPage(
      limit: 1,
      cursor: 'previous-cursor',
    );

    expect(page.notifications.single.id, 'n2');
    expect(page.unreadCount, 8);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 'next-cursor');
    expect(requests.single.queryParameters, {
      'limit': 1,
      'cursor': 'previous-cursor',
    });
    expect(requests.single.headers['Authorization'], 'Bearer id-token');
    dio.close(force: true);
  });

  test('defaults a missing unread summary to unread items on the returned page',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.resolve(Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: {
          'notifications': [
            {
              'id': 'n1',
              'title': 'Ride confirmed',
              'body': 'Your trip is confirmed',
              'data': <String, dynamic>{},
              'readAt': null,
              'createdAt': '2026-12-03T10:00:00.000Z',
            },
          ],
        },
      ));
    }));
    final repository = NotificationsRepositoryImpl(
      NotificationsRemoteDataSource(dio, () async => 'id-token'),
    );

    final page = await repository.getNotificationPage();

    expect(page.unreadCount, 1);
    expect(page.hasMore, isFalse);
    expect(page.nextCursor, isNull);
    dio.close(force: true);
  });

  test('requires an authenticated Firebase token', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    final repository = NotificationsRepositoryImpl(
      NotificationsRemoteDataSource(dio, () async => null),
    );
    await expectLater(
        repository.getNotifications(), throwsA(isA<StateError>()));
    dio.close(force: true);
  });
}
