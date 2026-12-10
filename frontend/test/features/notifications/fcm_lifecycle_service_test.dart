import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/notifications/data/services/fcm_lifecycle_service.dart';
import 'package:smartcar/features/notifications/domain/entities/notification.dart';
import 'package:smartcar/features/notifications/domain/repositories/notifications_repository.dart';

class FakeFcm implements FcmAdapter {
  final refreshes = StreamController<String>.broadcast();
  final foreground = StreamController<Map<String, dynamic>>.broadcast();
  final opened = StreamController<Map<String, dynamic>>.broadcast();
  var permissionRequested = false;
  var permissionRequestCount = 0;
  var permissionFailures = 0;
  var presentationEnabled = false;
  String? token = 'token-1';
  Map<String, dynamic>? initialMessage = {'notificationId': 'n1'};

  @override
  Future<void> requestPermission() async {
    permissionRequested = true;
    permissionRequestCount++;
    if (permissionFailures > 0) {
      permissionFailures--;
      throw StateError('permission service temporarily unavailable');
    }
  }

  @override
  Future<void> setForegroundPresentation() async => presentationEnabled = true;
  @override
  Future<String?> getToken() async => token;
  @override
  Stream<String> get tokenRefreshes => refreshes.stream;
  @override
  Stream<Map<String, dynamic>> get foregroundMessages => foreground.stream;
  @override
  Stream<Map<String, dynamic>> get openedMessages => opened.stream;
  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => initialMessage;
}

class FakeRepository implements NotificationsRepository {
  final registered = <String>[];
  final unregistered = <String>[];
  Completer<void>? token2Registration;
  @override
  Future<List<AppNotification>> getNotifications() async => [];
  @override
  Future<void> markRead(String id) async => throw UnimplementedError();
  @override
  Future<void> registerToken(String token, String platform) async {
    registered.add('$token:$platform');
    if (token == 'token-2' && token2Registration != null) {
      await token2Registration!.future;
    }
  }

  @override
  Future<void> unregisterToken(String token) async {
    unregistered.add(token);
  }
}

void main() {
  test(
      'requests permission, registers/refreshes token, handles messages/taps, unregisters on logout',
      () async {
    final fcm = FakeFcm();
    final repository = FakeRepository();
    final service = FcmLifecycleService(
      fcm: fcm,
      repository: repository,
      getBearerToken: () async => 'firebase-id-token',
      platform: 'android',
    );
    final foreground = <Map<String, dynamic>>[];
    final opened = <Map<String, dynamic>>[];
    final foregroundSub = service.foregroundMessages.listen(foreground.add);
    final openedSub = service.openedMessages.listen(opened.add);

    await service.start();
    await service.start();
    await Future<void>.delayed(Duration.zero);
    expect(fcm.permissionRequestCount, 1);
    expect(fcm.permissionRequested, isTrue);
    expect(fcm.presentationEnabled, isTrue);
    expect(repository.registered, ['token-1:android']);
    expect(opened, [
      {'notificationId': 'n1'}
    ]);

    fcm.refreshes.add('token-2');
    fcm.refreshes.add('token-2');
    fcm.refreshes.add('x' * 513);
    fcm.foreground.add({'title': 'Hi', 'unsafe': Object()});
    fcm.opened.add({'notificationId': 'n2'});
    await Future<void>.delayed(Duration.zero);
    expect(repository.registered, ['token-1:android', 'token-2:android']);
    expect(foreground.single, {'title': 'Hi'});
    expect(opened.last, {'notificationId': 'n2'});

    await service.stop();
    expect(repository.unregistered, ['token-1', 'token-2']);
    await foregroundSub.cancel();
    await openedSub.cancel();
    await service.dispose();
    await fcm.refreshes.close();
    await fcm.foreground.close();
    await fcm.opened.close();
  });

  test('safe payload drops non-string and oversized fields', () {
    expect(
        safePayload({
          'ok': 'yes',
          'bad': Object(),
          'large': 'x' * 2049,
          Object(): 'no',
        }),
        {'ok': 'yes'});
  });

  test('serializes token refreshes and unregisters the latest token on logout',
      () async {
    final fcm = FakeFcm()..initialMessage = null;
    final repository = FakeRepository()..token2Registration = Completer<void>();
    final service = FcmLifecycleService(
      fcm: fcm,
      repository: repository,
      getBearerToken: () async => 'firebase-id-token',
      platform: 'ios',
    );
    await service.start();
    fcm.refreshes.add('token-2');
    fcm.refreshes.add('token-3');
    await Future<void>.delayed(Duration.zero);
    expect(repository.registered, ['token-1:ios', 'token-2:ios']);

    final stopping = service.stop();
    repository.token2Registration!.complete();
    await stopping;
    expect(repository.registered, ['token-1:ios', 'token-2:ios']);
    expect(repository.unregistered, ['token-1', 'token-2']);

    await service.dispose();
    await fcm.refreshes.close();
    await fcm.foreground.close();
    await fcm.opened.close();
  });

  test('allows start to retry after permission setup fails', () async {
    final fcm = FakeFcm()..permissionFailures = 1;
    final repository = FakeRepository();
    final service = FcmLifecycleService(
      fcm: fcm,
      repository: repository,
      getBearerToken: () async => 'firebase-id-token',
      platform: 'android',
    );
    await expectLater(service.start(), throwsStateError);
    await service.start();
    expect(fcm.permissionRequestCount, 2);
    expect(repository.registered, ['token-1:android']);
    await service.dispose();
    await fcm.refreshes.close();
    await fcm.foreground.close();
    await fcm.opened.close();
  });
}
