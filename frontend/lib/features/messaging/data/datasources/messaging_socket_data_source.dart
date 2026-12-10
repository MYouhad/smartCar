import 'dart:async';

import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../models/message_model.dart';

class MessagingSocketDataSource {
  MessagingSocketDataSource({
    required Dio dio,
    required Future<String?> Function() getIdToken,
    required String? currentUserId,
    required Conversation conversation,
    MessagingSocketConnection Function(Uri serverUri, String token)?
        socketFactory,
  })  : _dio = dio,
        _getIdToken = getIdToken,
        _currentUserId = currentUserId,
        _conversation = conversation,
        _socketFactory = socketFactory ?? _createSocket;

  final Dio _dio;
  final Future<String?> Function() _getIdToken;
  final String? _currentUserId;
  final Conversation _conversation;
  final MessagingSocketConnection Function(Uri, String) _socketFactory;
  final _messages = StreamController<Message>.broadcast();
  final _receipts = StreamController<Map<String, dynamic>>.broadcast();
  final _typing = StreamController<TypingEvent>.broadcast();
  MessagingSocketConnection? _socket;
  Future<void>? _connecting;
  bool _joined = false;
  bool _typingRequested = false;
  bool _disposed = false;

  Stream<Message> get messages => _messages.stream;
  Stream<Map<String, dynamic>> get receipts => _receipts.stream;
  Stream<TypingEvent> get typing => _typing.stream;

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
    if (_socket != null || _disposed) return;
    final token = await _getIdToken();
    if (_disposed) return;
    if (token == null || token.isEmpty) {
      if (!_messages.isClosed) {
        _messages.addError(
            StateError('Reconnectez-vous pour accéder à vos messages.'));
      }
      return;
    }

    final serverUri = Uri.parse(_dio.options.baseUrl).replace(path: '');
    final socket = _socketFactory(serverUri, token);
    _socket = socket;
    socket.onConnect(() {
      _joined = false;
      socket.join(_conversation.id, (response) {
        if (response is! Map || response['ok'] != true) {
          _messages.addError(StateError(
            response is Map
                ? response['error']?.toString() ?? 'Conversation access denied'
                : 'Conversation access denied',
          ));
          return;
        }
        _joined = true;
        if (_typingRequested) {
          socket.typing(_conversation.id, true);
        }
      });
    });
    socket.onMessage((payload) {
      if (payload is! Map) return;
      try {
        final message = MessageModel.fromJson(
          Map<String, dynamic>.from(payload),
          otherParticipantId: _conversation.otherParticipantId,
        );
        if (!_messages.isClosed) _messages.add(message);
      } catch (error, stackTrace) {
        if (!_messages.isClosed) _messages.addError(error, stackTrace);
      }
    });
    socket.onRead((payload) {
      if (payload is Map && !_receipts.isClosed) {
        _receipts.add(Map<String, dynamic>.from(payload));
      }
    });
    socket.onTyping((payload) {
      if (_typing.isClosed || payload is! Map) return;
      final conversationId = payload['conversationId']?.toString();
      final senderId = payload['senderId']?.toString();
      if (conversationId != _conversation.id ||
          senderId == null ||
          senderId.isEmpty ||
          senderId == _currentUserId) {
        return;
      }
      final started = payload['event'] == 'typing:start';
      if (payload['event'] != 'typing:start' &&
          payload['event'] != 'typing:stop') {
        return;
      }
      _typing.add(TypingEvent(
        conversationId: conversationId!,
        senderId: senderId,
        started: started,
      ));
    });
    socket.onConnectError((error) {
      if (!_messages.isClosed) {
        _messages.addError(StateError('Messaging connection failed: $error'));
      }
    });
    socket.connect();
  }

  void setTyping(bool value) {
    if (_disposed) return;
    _typingRequested = value;
    if (_joined) _socket?.typing(_conversation.id, value);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _typingRequested = false;
    final socket = _socket;
    if (socket != null) {
      if (_joined) socket.typing(_conversation.id, false);
      _joined = false;
      socket.leave(_conversation.id);
      socket.dispose();
      _socket = null;
    }
    await _messages.close();
    await _receipts.close();
    await _typing.close();
  }

  static MessagingSocketConnection _createSocket(Uri serverUri, String token) {
    final socket = io.io(
      serverUri.toString(),
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    return _IoMessagingSocketConnection(socket);
  }
}

abstract interface class MessagingSocketConnection {
  void onConnect(void Function() callback);
  void onMessage(void Function(Object? payload) callback);
  void onConnectError(void Function(Object? error) callback);
  void onRead(void Function(Object? payload) callback);
  void onTyping(void Function(Object? payload) callback);
  void typing(String conversationId, bool started);
  void connect();
  void join(String conversationId, void Function(Object? response) acknowledge);
  void leave(String conversationId);
  void dispose();
}

class TypingEvent {
  const TypingEvent({
    required this.conversationId,
    required this.senderId,
    required this.started,
  });

  final String conversationId;
  final String senderId;
  final bool started;
}

class _IoMessagingSocketConnection implements MessagingSocketConnection {
  _IoMessagingSocketConnection(this._socket);
  final io.Socket _socket;

  @override
  void onConnect(void Function() callback) =>
      _socket.onConnect((_) => callback());

  @override
  void onMessage(void Function(Object? payload) callback) =>
      _socket.on('message:new', callback);

  @override
  void onConnectError(void Function(Object? error) callback) =>
      _socket.onConnectError(callback);

  @override
  void onRead(void Function(Object? payload) callback) =>
      _socket.on('message:read', callback);

  @override
  void onTyping(void Function(Object? payload) callback) {
    _socket.on(
        'typing:start',
        (payload) => callback({
              if (payload is Map) ...Map<String, dynamic>.from(payload),
              'event': 'typing:start',
            }));
    _socket.on(
        'typing:stop',
        (payload) => callback({
              if (payload is Map) ...Map<String, dynamic>.from(payload),
              'event': 'typing:stop',
            }));
  }

  @override
  void typing(String conversationId, bool started) => _socket.emit(
      started ? 'typing:start' : 'typing:stop',
      {'conversationId': conversationId});

  @override
  void connect() => _socket.connect();

  @override
  void join(
      String conversationId, void Function(Object? response) acknowledge) {
    _socket.emitWithAck(
      'conversation:join',
      {'conversationId': conversationId},
      ack: acknowledge,
    );
  }

  @override
  void leave(String conversationId) =>
      _socket.emit('conversation:leave', {'conversationId': conversationId});

  @override
  void dispose() {
    _socket.disconnect();
    _socket.dispose();
  }
}
