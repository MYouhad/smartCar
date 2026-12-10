import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/notifications/data/services/notification_socket_service.dart';
import 'package:smartcar/features/notifications/data/models/notification_model.dart';

class _Socket implements NotificationSocketAdapter {
  void Function(Map<String, dynamic>)? listener;
  int connections = 0;
  int disposals = 0;
  String? url;
  String? token;

  @override
  void connect(String serverUrl, String authToken) {
    connections++;
    url = serverUrl;
    token = authToken;
  }

  @override
  void onNotification(void Function(Map<String, dynamic>) callback) =>
      listener = callback;

  @override
  void dispose() => disposals++;
}

void main() {
  test('starts once, parses recipient events and disposes the socket',
      () async {
    final socket = _Socket();
    final received = <NotificationModel>[];
    final service = NotificationSocketService(
      socket: socket,
      getToken: () async => 'firebase-token',
      serverUrl: 'http://localhost:3000',
      onNotification: received.add,
    );
    await service.start();
    await service.start();
    expect(socket.connections, 1);
    expect(socket.url, 'http://localhost:3000');
    expect(socket.token, 'firebase-token');

    socket.listener!({
      'id': 'n1',
      'title': 'Trip started',
      'body': 'Driver is on the way',
      'data': {'tripId': 't1'},
      'createdAt': '2026-12-08T08:00:00Z',
      'readAt': null,
    });
    expect(received.single.id, 'n1');
    expect(received.single.data['tripId'], 't1');
    service.dispose();
    expect(socket.disposals, 1);
  });
}
