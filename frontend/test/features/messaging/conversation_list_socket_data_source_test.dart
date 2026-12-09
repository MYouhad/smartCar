import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/data/datasources/conversation_list_socket_data_source.dart';

class _Socket implements ConversationListSocketConnection {
  void Function()? connectCallback;
  void Function(Object?)? messageCallback;
  void Function(Object?)? readCallback;
  final joins = <String>[];
  final leaves = <String>[];
  bool connected = false;
  bool disposed = false;

  @override
  void onConnect(void Function() callback) => connectCallback = callback;

  @override
  void onMessage(void Function(Object? payload) callback) =>
      messageCallback = callback;

  @override
  void onRead(void Function(Object? payload) callback) =>
      readCallback = callback;

  @override
  void connect() => connected = true;

  @override
  void join(String conversationId) => joins.add(conversationId);

  @override
  void leave(String conversationId) => leaves.add(conversationId);

  @override
  void dispose() => disposed = true;
}

void main() {
  test(
      'joins all rooms on connect and reconnect and forwards only listed events',
      () async {
    _Socket? socket;
    final source = ConversationListSocketDataSource(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')),
      getIdToken: () async => 'token',
      conversationIds: {'c1', 'c2'},
      socketFactory: (uri, token) {
        expect(uri.toString(), 'http://localhost:3000');
        expect(token, 'token');
        return socket = _Socket();
      },
    );
    final events = <ConversationListSocketEvent>[];
    final subscription = source.events.listen(events.add);

    await source.connect();
    expect(socket?.connected, isTrue);
    socket?.connectCallback?.call();
    expect(socket?.joins.toSet(), {'c1', 'c2'});
    socket?.connectCallback?.call();
    expect(socket?.joins, hasLength(4));

    socket?.messageCallback?.call({
      'id': 'message-1',
      'conversationId': 'c1',
    });
    socket?.readCallback?.call({
      'conversationId': 'c2',
      'messageIds': ['message-2'],
    });
    socket?.messageCallback?.call({
      'id': 'outside-message',
      'conversationId': 'not-joined',
    });
    await Future<void>.delayed(Duration.zero);

    expect(events.map((event) => (event.conversationId, event.type)), [
      ('c1', 'message:new'),
      ('c2', 'message:read'),
    ]);
    expect(events.first.eventId, 'message-1');

    await source.dispose();
    await subscription.cancel();
    expect(socket?.leaves.toSet(), {'c1', 'c2'});
    expect(socket?.disposed, isTrue);
  });
}
