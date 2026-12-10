import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../../domain/repositories/notifications_repository.dart';

abstract interface class FcmAdapter {
  Future<void> requestPermission();
  Future<void> setForegroundPresentation();
  Future<String?> getToken();
  Stream<String> get tokenRefreshes;
  Stream<Map<String, dynamic>> get foregroundMessages;
  Stream<Map<String, dynamic>> get openedMessages;
  Future<Map<String, dynamic>?> getInitialMessage();
}

class FirebaseFcmAdapter implements FcmAdapter {
  FirebaseFcmAdapter(this._messaging);
  final FirebaseMessaging _messaging;

  @override
  Future<void> requestPermission() async {
    await _messaging.requestPermission(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> setForegroundPresentation() async {
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  @override
  Future<String?> getToken() => _messaging.getToken();
  @override
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;
  @override
  Stream<Map<String, dynamic>> get foregroundMessages =>
      FirebaseMessaging.onMessage.map(_messagePayload);
  @override
  Stream<Map<String, dynamic>> get openedMessages =>
      FirebaseMessaging.onMessageOpenedApp.map(_messagePayload);
  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _messagePayload(message);
  }

  Map<String, dynamic> _messagePayload(RemoteMessage message) => safePayload({
        ...message.data,
        if (message.notification?.title != null)
          'title': message.notification!.title!,
        if (message.notification?.body != null)
          'body': message.notification!.body!,
      });
}

Map<String, dynamic> safePayload(Map<dynamic, dynamic> input) {
  final result = <String, dynamic>{};
  for (final entry in input.entries) {
    if (entry.key is String && entry.value is String) {
      final key = entry.key as String;
      if (key.length <= 128 && (entry.value as String).length <= 2048) {
        result[key] = entry.value;
      }
    }
  }
  return result;
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Notification payloads are displayed by FCM in the background. Data is
  // deliberately validated here; the persistent inbox remains the source of truth.
  safePayload(message.data);
}

class FcmLifecycleService {
  FcmLifecycleService({
    required FcmAdapter fcm,
    required NotificationsRepository repository,
    required Future<String?> Function() getBearerToken,
    required String platform,
  })  : _fcm = fcm,
        _repository = repository,
        _getBearerToken = getBearerToken,
        _platform = platform;

  final FcmAdapter _fcm;
  final NotificationsRepository _repository;
  final Future<String?> Function() _getBearerToken;
  final String _platform;
  final foreground = StreamController<Map<String, dynamic>>.broadcast();
  final opened = StreamController<Map<String, dynamic>>.broadcast();
  StreamSubscription<String>? _refresh;
  StreamSubscription<Map<String, dynamic>>? _foregroundSubscription;
  StreamSubscription<Map<String, dynamic>>? _openedSubscription;
  String? _fcmToken;
  String? _cachedBearer;
  Future<Map<String, dynamic>?>? _startFuture;
  Future<void> _tokenQueue = Future<void>.value();
  bool _stopping = false;

  Stream<Map<String, dynamic>> get foregroundMessages => foreground.stream;
  Stream<Map<String, dynamic>> get openedMessages => opened.stream;

  Future<Map<String, dynamic>?> start() {
    final current = _startFuture;
    if (current != null) return current;
    final attempt = _start();
    _startFuture = attempt.then(
      (value) => value,
      onError: (Object error, StackTrace stackTrace) async {
        await stop();
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    return _startFuture!;
  }

  Future<Map<String, dynamic>?> _start() async {
    _stopping = false;
    await _fcm.requestPermission();
    await _fcm.setForegroundPresentation();
    _cachedBearer = await _getBearerToken();
    final token = await _fcm.getToken();
    if (token != null) await _enqueueRegistration(token);
    _refresh = _fcm.tokenRefreshes.listen((value) {
      unawaited(_enqueueRegistration(value).catchError((_) {}));
    });
    _foregroundSubscription = _fcm.foregroundMessages
        .listen((payload) => foreground.add(safePayload(payload)));
    _openedSubscription = _fcm.openedMessages
        .listen((payload) => opened.add(safePayload(payload)));
    final initial = await _fcm.getInitialMessage();
    if (initial != null) opened.add(safePayload(initial));
    return initial;
  }

  Future<void> _register(String token) async {
    if (_stopping ||
        token.isEmpty ||
        token.length > 512 ||
        token == _fcmToken) {
      return;
    }
    await _repository.registerToken(token, _platform);
    final previous = _fcmToken;
    _fcmToken = token;
    if (previous != null && previous != token) {
      await _repository.unregisterToken(previous);
    }
  }

  Future<void> _enqueueRegistration(String token) {
    final operation = _tokenQueue.then((_) => _register(token));
    _tokenQueue = operation.catchError((_) {});
    return operation;
  }

  Future<void> stop() async {
    _stopping = true;
    await _refresh?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    await _tokenQueue;
    final token = _fcmToken;
    if (token != null && _cachedBearer != null) {
      await _repository.unregisterToken(token);
    }
    _fcmToken = null;
    _cachedBearer = null;
    _startFuture = null;
  }

  Future<void> dispose() async {
    await stop();
    await foreground.close();
    await opened.close();
  }
}
