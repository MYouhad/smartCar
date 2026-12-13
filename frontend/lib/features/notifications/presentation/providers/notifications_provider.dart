import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/network/dio_client.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../data/datasources/notifications_remote_datasource.dart';
import '../../data/repositories/notifications_repository_impl.dart';
import '../../data/services/fcm_lifecycle_service.dart';
import '../../data/services/notification_socket_service.dart';
import '../../data/models/notification_model.dart';
import '../../domain/entities/notification.dart';
import '../../domain/usecases/get_notifications.dart';
import '../../domain/usecases/mark_notification_read.dart';

final _lastFirebaseBearerProvider = StateProvider<String?>((ref) => null);

final notificationsRepositoryProvider =
    Provider<NotificationsRepositoryImpl>((ref) {
  return NotificationsRepositoryImpl(NotificationsRemoteDataSource(
    ref.watch(driverApiDioProvider),
    () async =>
        FirebaseAuth.instance.currentUser?.getIdToken() ??
        ref.read(_lastFirebaseBearerProvider),
  ));
});

final getNotificationsProvider = Provider(
    (ref) => GetNotifications(ref.watch(notificationsRepositoryProvider)));
final markNotificationReadProvider = Provider(
    (ref) => MarkNotificationRead(ref.watch(notificationsRepositoryProvider)));
final notificationsProvider = StateNotifierProvider.autoDispose<
    NotificationsInboxController, AsyncValue<NotificationInboxState>>((ref) {
  ref.watch(notificationRuntimeProvider);
  final controller = NotificationsInboxController(
    getNotifications: ref.watch(getNotificationsProvider),
    markNotificationRead: ref.watch(markNotificationReadProvider),
  );
  unawaited(controller.refresh());
  return controller;
});

final notificationRuntimeProvider = Provider<NotificationRuntime>((ref) {
  final runtime = NotificationRuntime(ref);
  ref.listen(foregroundNotificationProvider, (previous, next) {
    next.whenData(runtime.handleFcm);
  });
  ref.listen(authProvider.select((state) => state.user?.id), (previous, next) {
    if (next != null) runtime.start();
    if (previous != null && next == null) unawaited(runtime.stop());
  }, fireImmediately: true);
  ref.onDispose(runtime.dispose);
  return runtime;
});

final fcmLifecycleProvider = Provider<FcmLifecycleService>((ref) {
  final service = FcmLifecycleService(
    fcm: FirebaseFcmAdapter(FirebaseMessaging.instance),
    repository: ref.watch(notificationsRepositoryProvider),
    getBearerToken: () async =>
        FirebaseAuth.instance.currentUser?.getIdToken() ??
        ref.read(_lastFirebaseBearerProvider),
    platform: kIsWeb
        ? 'web'
        : defaultTargetPlatform == TargetPlatform.iOS
            ? 'ios'
            : 'android',
  );
  ref.onDispose(service.dispose);
  return service;
});

final notificationTapProvider = StreamProvider<Map<String, dynamic>>(
  (ref) => ref.watch(fcmLifecycleProvider).openedMessages,
);

final foregroundNotificationProvider = StreamProvider<Map<String, dynamic>>(
  (ref) => ref.watch(fcmLifecycleProvider).foregroundMessages,
);

final notificationLifecycleProvider = Provider<void>((ref) {
  ref.watch(notificationRuntimeProvider);
});

final matchSignalProvider = StateProvider<String?>((_) => null);

final confirmedRideSignalProvider =
    StateProvider<({String notificationId, String? reservationId})?>(
        (_) => null);

class NotificationRuntime {
  NotificationRuntime(this._ref);
  final Ref _ref;
  bool _started = false;
  NotificationSocketService? _socket;

  Future<void> start() async {
    if (_started) return;
    final bearer = await FirebaseAuth.instance.currentUser?.getIdToken();
    _ref.read(_lastFirebaseBearerProvider.notifier).state = bearer;

    final dio = _ref.read(driverApiDioProvider);
    final baseUri = Uri.parse(dio.options.baseUrl);
    final serverUrl =
        baseUri.replace(path: '', query: '', fragment: '').toString();
    _socket = NotificationSocketService(
      socket: SocketIoNotificationAdapter(),
      getToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
      serverUrl: serverUrl,
      onNotification: _ingest,
    );
    await _socket!.start();
    _started = true;
    // Socket delivery works even if the browser denies push permission.
    try {
      await _ref.read(fcmLifecycleProvider).start();
    } catch (_) {
      debugPrint('Push unavailable. Using the notification socket.');
    }
  }

  void handleFcm(Map<String, dynamic> payload) {
    if (payload['notificationId'] == null && payload['id'] == null) return;
    try {
      _ingest(NotificationModel.fromJson(payload));
    } catch (_) {
      // Invalid data-only pushes are ignored and recovered through REST.
    }
  }

  void _ingest(NotificationModel notification) {
    if (notification.data['event'] == 'quote') {
      _ref.read(matchSignalProvider.notifier).state = notification.id;
    } else if (notification.data['event'] == 'confirmed' ||
        notification.data['event'] == 'request_driver_confirmed') {
      _ref.read(confirmedRideSignalProvider.notifier).state = (
        notificationId: notification.id,
        reservationId: notification.data['reservationId']?.toString(),
      );
    }
    _ref.read(notificationsProvider.notifier).receive(notification);
  }

  Future<void> markRead(String id) async {
    await _ref.read(notificationsProvider.notifier).markRead(id);
  }

  Future<void> stop() async {
    _socket?.dispose();
    _socket = null;
    await _ref.read(fcmLifecycleProvider).stop();
    _ref.read(_lastFirebaseBearerProvider.notifier).state = null;
    _started = false;
  }

  void dispose() {
    _socket?.dispose();
    unawaited(_ref.read(fcmLifecycleProvider).dispose());
  }
}

class NotificationInboxState {
  NotificationInboxState({
    required List<AppNotification> notifications,
    required this.unreadCount,
    required this.hasMore,
    this.nextCursor,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.refreshError,
    this.loadMoreError,
  }) : notifications = List.unmodifiable(notifications);

  final List<AppNotification> notifications;
  final int unreadCount;
  final bool hasMore;
  final String? nextCursor;
  final bool isRefreshing;
  final bool isLoadingMore;
  final Object? refreshError;
  final Object? loadMoreError;

  NotificationInboxState copyWith({
    List<AppNotification>? notifications,
    int? unreadCount,
    bool? hasMore,
    String? nextCursor,
    bool? isRefreshing,
    bool? isLoadingMore,
    Object? refreshError,
    bool clearRefreshError = false,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) =>
      NotificationInboxState(
        notifications: notifications ?? this.notifications,
        unreadCount: unreadCount ?? this.unreadCount,
        hasMore: hasMore ?? this.hasMore,
        nextCursor: nextCursor ?? this.nextCursor,
        isRefreshing: isRefreshing ?? this.isRefreshing,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        refreshError:
            clearRefreshError ? null : refreshError ?? this.refreshError,
        loadMoreError:
            clearLoadMoreError ? null : loadMoreError ?? this.loadMoreError,
      );
}

class NotificationsInboxController
    extends StateNotifier<AsyncValue<NotificationInboxState>> {
  NotificationsInboxController({
    required GetNotifications getNotifications,
    required MarkNotificationRead markNotificationRead,
  })  : _getNotifications = getNotifications,
        _markNotificationRead = markNotificationRead,
        super(const AsyncLoading());

  final GetNotifications _getNotifications;
  final MarkNotificationRead _markNotificationRead;
  final Set<String> _markingRead = {};
  int _requestGeneration = 0;
  bool _loadMoreInFlight = false;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_disposed) return;
    final generation = ++_requestGeneration;
    _loadMoreInFlight = false;
    final previous = state.valueOrNull;
    if (previous == null) {
      state = const AsyncLoading();
    } else {
      state = AsyncData(previous.copyWith(
        isRefreshing: true,
        isLoadingMore: false,
        clearRefreshError: true,
        clearLoadMoreError: true,
      ));
    }

    try {
      final page = await _getNotifications.page();
      if (_disposed || generation != _requestGeneration) return;
      state = AsyncData(_fromPage(page, previous?.notifications ?? const []));
    } catch (error, stackTrace) {
      if (_disposed || generation != _requestGeneration) return;
      if (previous == null) {
        state = AsyncError(error, stackTrace);
      } else {
        state = AsyncData(previous.copyWith(
          isRefreshing: false,
          isLoadingMore: false,
          refreshError: error,
        ));
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (_disposed ||
        current == null ||
        current.isRefreshing ||
        !current.hasMore ||
        current.nextCursor == null ||
        _loadMoreInFlight) {
      return;
    }

    _loadMoreInFlight = true;
    final generation = _requestGeneration;
    state = AsyncData(current.copyWith(
      isLoadingMore: true,
      clearLoadMoreError: true,
    ));
    try {
      final page = await _getNotifications.page(cursor: current.nextCursor);
      if (_disposed || generation != _requestGeneration) return;
      final latest = state.valueOrNull ?? current;
      state = AsyncData(_fromPage(page, latest.notifications));
    } catch (error) {
      if (_disposed || generation != _requestGeneration) return;
      final latest = state.valueOrNull ?? current;
      state = AsyncData(latest.copyWith(
        isLoadingMore: false,
        loadMoreError: error,
      ));
    } finally {
      if (generation == _requestGeneration) _loadMoreInFlight = false;
    }
  }

  Future<void> markRead(String id) async {
    final current = state.valueOrNull;
    final notification = _findNotification(current?.notifications, id);
    if (_disposed ||
        current == null ||
        notification == null ||
        notification.isRead) {
      return;
    }
    if (!_markingRead.add(id)) return;
    try {
      await _markNotificationRead.call(id);
      if (_disposed) return;
      final latest = state.valueOrNull;
      final latestNotification = _findNotification(latest?.notifications, id);
      if (latest != null &&
          latestNotification != null &&
          !latestNotification.isRead) {
        final readAt = DateTime.now();
        state = AsyncData(latest.copyWith(
          notifications: latest.notifications
              .map((item) => item.id == id ? _withReadAt(item, readAt) : item)
              .toList(),
          unreadCount: latest.unreadCount > 0 ? latest.unreadCount - 1 : 0,
        ));
      }
      await refresh();
    } finally {
      _markingRead.remove(id);
    }
  }

  void receive(AppNotification notification) {
    if (_disposed) return;
    final current = state.valueOrNull;
    final existing = _findNotification(current?.notifications, notification.id);
    if (existing != null) {
      final merged =
          _mergeNotifications([notification], current!.notifications);
      state = AsyncData(current.copyWith(notifications: merged));
      return;
    }
    final updated = NotificationInboxState(
      notifications: _mergeNotifications(
          [notification], current?.notifications ?? const []),
      unreadCount: (current?.unreadCount ?? 0) + (notification.isRead ? 0 : 1),
      hasMore: current?.hasMore ?? false,
      nextCursor: current?.nextCursor,
    );
    _requestGeneration++;
    _loadMoreInFlight = false;
    state = AsyncData(updated);
  }

  NotificationInboxState _fromPage(
    NotificationPage page,
    List<AppNotification> existing,
  ) =>
      NotificationInboxState(
        notifications: _mergeNotifications(page.notifications, existing),
        unreadCount: page.unreadCount,
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
      );

  List<AppNotification> _mergeNotifications(
    List<AppNotification> incoming,
    List<AppNotification> existing,
  ) {
    final byId = <String, AppNotification>{
      for (final notification in existing) notification.id: notification,
    };
    for (final notification in incoming) {
      final previous = byId[notification.id];
      byId[notification.id] =
          previous?.readAt != null && notification.readAt == null
              ? _withReadAt(notification, previous!.readAt!)
              : notification;
    }
    final merged = byId.values.toList()
      ..sort((left, right) {
        final byCreatedAt = right.createdAt.compareTo(left.createdAt);
        return byCreatedAt == 0 ? right.id.compareTo(left.id) : byCreatedAt;
      });
    return List.unmodifiable(merged);
  }

  AppNotification? _findNotification(List<AppNotification>? items, String id) {
    if (items == null) return null;
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  AppNotification _withReadAt(AppNotification notification, DateTime readAt) =>
      AppNotification(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        data: notification.data,
        createdAt: notification.createdAt,
        readAt: readAt,
      );

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _requestGeneration++;
    super.dispose();
  }
}
