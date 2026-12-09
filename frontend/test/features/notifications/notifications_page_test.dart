import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/notifications/domain/entities/notification.dart';
import 'package:smartcar/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:smartcar/features/notifications/domain/usecases/get_notifications.dart';
import 'package:smartcar/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:smartcar/features/notifications/presentation/pages/notifications_page.dart';
import 'package:smartcar/features/notifications/presentation/providers/notifications_provider.dart';

class _Repository implements PaginatedNotificationsRepository {
  int unreadCount = 3;
  bool firstRead = false;
  bool emptyInbox = false;
  int failInitialRequests = 0;
  int pageRequests = 0;
  final markedRead = <String>[];

  @override
  Future<List<AppNotification>> getNotifications() async =>
      (await getNotificationPage()).notifications;

  @override
  Future<NotificationPage> getNotificationPage({
    String? cursor,
    int limit = 20,
  }) async {
    pageRequests++;
    if (cursor == null && failInitialRequests > 0) {
      failInitialRequests--;
      throw StateError('temporary inbox failure');
    }
    if (cursor == null) {
      if (emptyInbox) {
        return const NotificationPage(
          notifications: [],
          unreadCount: 0,
          hasMore: false,
        );
      }
      return NotificationPage(
        notifications: [
          _notification(
            'n1',
            'First alert',
            'First notification body',
            8,
            readAt: firstRead ? DateTime.utc(2026, 12, 8, 12) : null,
          ),
        ],
        unreadCount: unreadCount,
        hasMore: true,
        nextCursor: 'cursor-1',
      );
    }
    return NotificationPage(
      notifications: [
        _notification(
          'n1',
          'First alert',
          'First notification body',
          8,
          readAt: firstRead ? DateTime.utc(2026, 12, 8, 12) : null,
        ),
        _notification('n0', 'Older alert', 'Older notification body', 7),
      ],
      unreadCount: unreadCount,
      hasMore: false,
    );
  }

  @override
  Future<void> markRead(String id) async {
    markedRead.add(id);
    if (id == 'n1' && !firstRead) {
      firstRead = true;
      if (unreadCount > 0) unreadCount--;
    }
  }

  @override
  Future<void> registerToken(String token, String platform) async {}

  @override
  Future<void> unregisterToken(String token) async {}
}

AppNotification _notification(
  String id,
  String title,
  String body,
  int day, {
  DateTime? readAt,
}) =>
    AppNotification(
      id: id,
      title: title,
      body: body,
      data: const {},
      createdAt: DateTime.utc(2026, 12, day),
      readAt: readAt,
    );

NotificationsInboxController _controller(_Repository repository) =>
    NotificationsInboxController(
      getNotifications: GetNotifications(repository),
      markNotificationRead: MarkNotificationRead(repository),
    );

Future<void> _mountInbox(
  WidgetTester tester,
  NotificationsInboxController controller,
  StreamController<Map<String, dynamic>> opened,
  StreamController<Map<String, dynamic>> foreground,
) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      notificationsProvider.overrideWith((ref) => controller),
      notificationTapProvider.overrideWith((ref) => opened.stream),
      foregroundNotificationProvider.overrideWith((ref) => foreground.stream),
    ],
    child: const MaterialApp(home: NotificationsPage()),
  ));
  await tester.pumpAndSettle();
}

Future<void> _unmountInbox(
  WidgetTester tester,
  StreamController<Map<String, dynamic>> opened,
  StreamController<Map<String, dynamic>> foreground,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await opened.close();
  await foreground.close();
}

void main() {
  testWidgets('paginates, marks read, and reconciles duplicate open events',
      (tester) async {
    final repository = _Repository();
    final controller = _controller(repository);
    await controller.refresh();
    final opened = StreamController<Map<String, dynamic>>.broadcast();
    final foreground = StreamController<Map<String, dynamic>>.broadcast();
    await _mountInbox(tester, controller, opened, foreground);
    addTearDown(() async {
      await _unmountInbox(tester, opened, foreground);
    });

    expect(find.text('3 unread'), findsOneWidget);
    expect(find.text('First alert'), findsOneWidget);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('Older alert'), findsOneWidget);
    expect(find.text('First alert'), findsOneWidget);

    await tester.tap(find.text('First alert'));
    await tester.pumpAndSettle();
    expect(repository.markedRead, ['n1']);
    expect(find.text('2 unread'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none), findsOneWidget);

    opened.add({'notificationId': 'n1'});
    opened.add({'notificationId': 'n1'});
    await tester.pumpAndSettle();
    expect(find.text('2 unread'), findsOneWidget);
    expect(repository.unreadCount, 2);

    foreground.add({
      'data': {'notificationId': 'n1'}
    });
    await tester.pumpAndSettle();
    expect(find.text('2 unread'), findsOneWidget);
    expect(repository.unreadCount, 2);
  });

  testWidgets('shows an empty inbox and retries an initial load error',
      (tester) async {
    final repository = _Repository()
      ..failInitialRequests = 1
      ..emptyInbox = true;
    final controller = _controller(repository);
    await controller.refresh();
    final opened = StreamController<Map<String, dynamic>>.broadcast();
    final foreground = StreamController<Map<String, dynamic>>.broadcast();
    await _mountInbox(tester, controller, opened, foreground);
    addTearDown(() async {
      await _unmountInbox(tester, opened, foreground);
    });

    expect(find.text('Could not load notifications. Tap to retry.'),
        findsOneWidget);
    await tester.tap(find.text('Could not load notifications. Tap to retry.'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet.'), findsOneWidget);
    expect(find.text('0 unread'), findsOneWidget);
  });
}
