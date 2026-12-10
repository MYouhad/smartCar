import 'dart:async';

import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

class ConversationListSocketEvent {
  const ConversationListSocketEvent({
    required this.conversationId,
    required this.type,
    this.eventId,
  });

  final String conversationId;
  final String type;
  final String? eventId;
}

class ConversationListSocketDataSource {
  ConversationListSocketDataSource({
    required Dio dio,
    required Future<String?> Function() getIdToken,
    required Set<String> conversationIds,
    ConversationListSocketConnection Function(Uri, String)? socketFactory,
  })  : _dio = dio,
        _getIdToken = getIdToken,
        _conversationIds = conversationIds,
        _socketFactory = socketFactory ?? _createSocket;

  final Dio _dio;
  final Future<String?> Function() _getIdToken;
  final Set<String> _conversationIds;
  final ConversationListSocketConnection Function(Uri, String) _socketFactory;
  final _events = StreamController<ConversationListSocketEvent>.broadcast();
  ConversationListSocketConnection? _socket;
  Future<void>? _connecting;
  bool _disposed = false;

  Stream<ConversationListSocketEvent> get events => _events.stream;

  Future<void> connect() {
    if (_disposed) return Future<void>.value();
    final inFlight = _connecting;
    if (inFlight != null) return inFlight;
    final future = _connect();
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<void> _connect() async {
    if (_disposed || _socket != null || _conversationIds.isEmpty) return;
    final token = await _getIdToken();
    if (_disposed || token == null || token.isEmpty) return;

    final serverUri = Uri.parse(_dio.options.baseUrl).replace(path: '');
    final socket = _socketFactory(serverUri, token);
    _socket = socket;
    socket.onConnect(() {
      for (final conversationId in _conversationIds) {
        socket.join(conversationId);
      }
    });
    socket.onMessage((payload) => _forward('message:new', payload));
    socket.onRead((payload) => _forward('message:read', payload));
    socket.connect();
  }

  void _forward(String type, Object? payload) {
    if (_events.isClosed || payload is! Map) return;
    final conversationId = payload['conversationId']?.toString();
    if (conversationId == null || !_conversationIds.contains(conversationId)) {
      return;
    }
    _events.add(ConversationListSocketEvent(
      conversationId: conversationId,
      type: type,
      eventId: payload['id']?.toString(),
    ));
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final socket = _socket;
    if (socket != null) {
      for (final conversationId in _conversationIds) {
        socket.leave(conversationId);
      }
      socket.dispose();
      _socket = null;
    }
    await _events.close();
  }

  static ConversationListSocketConnection _createSocket(
    Uri serverUri,
    String token,
  ) {
    final socket = io.io(
      serverUri.toString(),
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    return _IoConversationListSocketConnection(socket);
  }
}

abstract interface class ConversationListSocketConnection {
  void onConnect(void Function() callback);
  void onMessage(void Function(Object? payload) callback);
  void onRead(void Function(Object? payload) callback);
  void connect();
  void join(String conversationId);
  void leave(String conversationId);
  void dispose();
}

class _IoConversationListSocketConnection
    implements ConversationListSocketConnection {
  _IoConversationListSocketConnection(this._socket);
  final io.Socket _socket;

  @override
  void onConnect(void Function() callback) =>
      _socket.onConnect((_) => callback());

  @override
  void onMessage(void Function(Object? payload) callback) =>
      _socket.on('message:new', callback);

  @override
  void onRead(void Function(Object? payload) callback) =>
      _socket.on('message:read', callback);

  @override
  void connect() => _socket.connect();

  @override
  void join(String conversationId) => _socket.emit(
        'conversation:join',
        {'conversationId': conversationId},
      );

  @override
  void leave(String conversationId) => _socket.emit(
        'conversation:leave',
        {'conversationId': conversationId},
      );

  @override
  void dispose() {
    _socket.disconnect();
    _socket.dispose();
  }
}
