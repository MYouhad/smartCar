import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/notifications/domain/entities/notification.dart';
import 'package:smartcar/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:smartcar/features/notifications/domain/usecases/get_notifications.dart';
import 'package:smartcar/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:smartcar/features/notifications/presentation/providers/notifications_provider.dart';

class _Repository implements PaginatedNotificationsRepository {
  _Repository(this.pages);

  final Map<String?, NotificationPage> pages;
  final requestedCursors = <String?>[];
  final markedRead = <String>[];
  int failNextPageRequests = 0;
  bool n1Read = false;
  int? mutableUnreadCount;

  @override
  Future<List<AppNotification>> getNotifications() async =>
      pages[null]!.notifications;

  @override
  Future<NotificationPage> getNotificationPage({
    String? cursor,
    int limit = 20,
  }) async {
    requestedCursors.add(cursor);
    if (cursor != null && failNextPageRequests > 0) {
      failNextPageRequests--;
      throw StateError('temporary page failure');
    }
    if (mutableUnreadCount != null) {
      return NotificationPage(
        notifications: [
          _notification('n1', 8,
              readAt: n1Read ? DateTime.utc(2026, 12, 8) : null),
        ],
        unreadCount: mutableUnreadCount!,
        hasMore: false,
      );
    }
    return pages[cursor]!;
  }

  @override
  Future<void> markRead(String id) async {
    markedRead.add(id);
    if (id == 'n1') {
      n1Read = true;
      if (mutableUnreadCount != null && mutableUnreadCount! > 0) {
        mutableUnreadCount = mutableUnreadCount! - 1;
      }
    }
  }

  @override
  Future<void> registerToken(String token, String platform) async {}

  @override
  Future<void> unregisterToken(String token) async {}
}

AppNotification _notification(String id, int day, {DateTime? readAt}) =>
    AppNotification(
      id: id,
      title: 'Notification $id',
      body: 'Trip update',
      data: const {},
      createdAt: DateTime.utc(2026, 12, day),
      readAt: readAt,
    );

NotificationsInboxController _controller(_Repository repository) =>
    NotificationsInboxController(
      getNotifications: GetNotifications(repository),
      markNotificationRead: MarkNotificationRead(repository),
    );

void main() {
  test(
      'loads pages once, deduplicates overlaps, and keeps server ordering/count',
      () async {
    final repository = _Repository({
      null: NotificationPage(
        notifications: [
          _notification('n2', 8),
          _notification('n1', 8),
        ],
        unreadCount: 6,
        hasMore: true,
        nextCursor: 'cursor-1',
      ),
      'cursor-1': NotificationPage(
        notifications: [
          _notification('n1', 8),
          _notification('n0', 7),
        ],
        unreadCount: 6,
        hasMore: false,
      ),
    });
    final controller = _controller(repository);
    addTearDown(controller.dispose);

    await controller.refresh();
    await controller.loadMore();

    final state = controller.state.valueOrNull!;
    expect(state.notifications.map((item) => item.id), ['n2', 'n1', 'n0']);
    expect(state.unreadCount, 6);
    expect(state.hasMore, isFalse);
    expect(state.nextCursor, isNull);
    expect(repository.requestedCursors, [null, 'cursor-1']);
  });

  test('keeps current items on a page error and retries the same cursor',
      () async {
    final repository = _Repository({
      null: NotificationPage(
        notifications: [_notification('n2', 8)],
        unreadCount: 2,
        hasMore: true,
        nextCursor: 'cursor-1',
      ),
      'cursor-1': NotificationPage(
        notifications: [_notification('n1', 7)],
        unreadCount: 2,
        hasMore: false,
      ),
    })
      ..failNextPageRequests = 1;
    final controller = _controller(repository);
    addTearDown(controller.dispose);

    await controller.refresh();
    final failedFirstRequest = controller.loadMore();
    final duplicateRequest = controller.loadMore();
    await Future.wait([failedFirstRequest, duplicateRequest]);

    expect(controller.state.valueOrNull!.notifications.map((item) => item.id),
        ['n2']);
    expect(controller.state.valueOrNull!.loadMoreError, isA<StateError>());
    expect(repository.requestedCursors, [null, 'cursor-1']);

    await controller.loadMore();

    expect(controller.state.valueOrNull!.notifications.map((item) => item.id),
        ['n2', 'n1']);
    expect(controller.state.valueOrNull!.loadMoreError, isNull);
    expect(repository.requestedCursors, [null, 'cursor-1', 'cursor-1']);
  });

  test('marks a notification read and reconciles the server unread summary',
      () async {
    final repository = _Repository({
      null: NotificationPage(
        notifications: [_notification('n1', 8)],
        unreadCount: 3,
        hasMore: false,
      ),
    })
      ..mutableUnreadCount = 3;
    final controller = _controller(repository);
    addTearDown(controller.dispose);

    await controller.refresh();
    await controller.markRead('n1');
    await controller.markRead('n1');

    expect(controller.state.valueOrNull!.unreadCount, 2);
    expect(controller.state.valueOrNull!.notifications.single.isRead, isTrue);
    expect(repository.markedRead, ['n1']);
    expect(repository.requestedCursors, [null, null]);
  });

  test('retains loaded pages when a server refresh updates the summary',
      () async {
    final repository = _Repository({
      null: NotificationPage(
        notifications: [_notification('n2', 8)],
        unreadCount: 4,
        hasMore: true,
        nextCursor: 'cursor-1',
      ),
      'cursor-1': NotificationPage(
        notifications: [_notification('n1', 7)],
        unreadCount: 4,
        hasMore: false,
      ),
    });
    final controller = _controller(repository);
    addTearDown(controller.dispose);

    await controller.refresh();
    await controller.loadMore();
    repository.pages[null] = NotificationPage(
      notifications: [_notification('n3', 9), _notification('n2', 8)],
      unreadCount: 5,
      hasMore: true,
      nextCursor: 'cursor-new',
    );
    await controller.refresh();

    expect(controller.state.valueOrNull!.notifications.map((item) => item.id), [
      'n3',
      'n2',
      'n1',
    ]);
    expect(controller.state.valueOrNull!.unreadCount, 5);
    expect(controller.state.valueOrNull!.nextCursor, 'cursor-new');
  });

  test('immediately inserts socket/FCM notifications and reconciles by ID',
      () async {
    final repository = _Repository({
      null: NotificationPage(
        notifications: [_notification('rest-1', 8)],
        unreadCount: 2,
        hasMore: true,
        nextCursor: 'cursor-1',
      ),
    });
    final controller = _controller(repository);
    addTearDown(controller.dispose);
    await controller.refresh();

    final event = _notification('socket-1', 9);
    controller.receive(event);
    controller.receive(event); // Same persistent ID arriving through FCM.
    expect(controller.state.valueOrNull!.notifications.map((item) => item.id),
        ['socket-1', 'rest-1']);
    expect(controller.state.valueOrNull!.unreadCount, 3);
    expect(controller.state.valueOrNull!.hasMore, isTrue);
    expect(controller.state.valueOrNull!.nextCursor, 'cursor-1');

    repository.pages[null] = NotificationPage(
      notifications: [event, _notification('rest-1', 8)],
      unreadCount: 3,
      hasMore: false,
    );
    await controller.refresh();
    expect(
        controller.state.valueOrNull!.notifications
            .where((item) => item.id == 'socket-1'),
        hasLength(1));
    expect(controller.state.valueOrNull!.unreadCount, 3);
  });
}
