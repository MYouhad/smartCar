import 'package:socket_io_client/socket_io_client.dart' as io;

import '../models/notification_model.dart';

abstract interface class NotificationSocketAdapter {
  void connect(String serverUrl, String token);
  void onNotification(void Function(Map<String, dynamic>) callback);
  void dispose();
}

class SocketIoNotificationAdapter implements NotificationSocketAdapter {
  io.Socket? _socket;

  @override
  void connect(String serverUrl, String token) {
    final socket = io.io(
      serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    _socket = socket;
    _listen();
    socket.connect();
  }

  @override
  void onNotification(void Function(Map<String, dynamic>) callback) {
    _callback = callback;
    _listen();
  }

  void Function(Map<String, dynamic>)? _callback;
  void _listen() {
    final callback = _callback;
    if (callback == null || _socket == null) return;
    _socket!.off('notification:new');
    _socket!.on('notification:new', (value) {
      if (value is Map) callback(Map<String, dynamic>.from(value));
    });
  }

  @override
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}

class NotificationSocketService {
  NotificationSocketService({
    required NotificationSocketAdapter socket,
    required Future<String?> Function() getToken,
    required String serverUrl,
    required void Function(NotificationModel) onNotification,
  })  : _socket = socket,
        _getToken = getToken,
        _serverUrl = serverUrl,
        _onNotification = onNotification;

  final NotificationSocketAdapter _socket;
  final Future<String?> Function() _getToken;
  final String _serverUrl;
  final void Function(NotificationModel) _onNotification;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    final token = await _getToken();
    if (token == null || token.isEmpty) return;
    _socket.onNotification((payload) {
      try {
        _onNotification(NotificationModel.fromJson(payload));
      } catch (_) {
        // Ignore malformed events; the REST inbox remains authoritative.
      }
    });
    _socket.connect(_serverUrl, token);
    _started = true;
  }

  void dispose() {
    _started = false;
    _socket.dispose();
  }
}
