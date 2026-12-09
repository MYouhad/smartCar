import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/data/datasources/messaging_socket_data_source.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';

class FakeSocketConnection implements MessagingSocketConnection {
  void Function()? connectCallback;
  void Function(Object?)? messageCallback;
  void Function(Object?)? connectErrorCallback;
  void Function(Object?)? readCallback;
  void Function(Object?)? typingCallback;
  final joins = <String>[];
  final leaves = <String>[];
  final typingEvents = <({String conversationId, bool started})>[];
  var connected = false;
  var disposed = false;

  @override
  void onConnect(void Function() callback) => connectCallback = callback;

  @override
  void onMessage(void Function(Object? payload) callback) =>
      messageCallback = callback;

  @override
  void onConnectError(void Function(Object? error) callback) =>
      connectErrorCallback = callback;

  @override
  void onRead(void Function(Object? payload) callback) =>
      readCallback = callback;

  @override
  void onTyping(void Function(Object? payload) callback) =>
      typingCallback = callback;

  @override
  void typing(String conversationId, bool started) =>
      typingEvents.add((conversationId: conversationId, started: started));

  @override
  void connect() => connected = true;

  @override
  void join(
    String conversationId,
    void Function(Object? response) acknowledge,
  ) {
    joins.add(conversationId);
    acknowledge({'ok': true});
  }

  @override
  void leave(String conversationId) => leaves.add(conversationId);

  @override
  void dispose() => disposed = true;
}

void main() {
  final conversation = Conversation(
    id: 'conversation-1',
    otherParticipantId: 'other-user',
    reservationId: 'booking-1',
    tripTitle: 'trip-1',
    otherParticipantName: 'Other User',
    otherParticipantRole: 'Trip participant',
    lastMessage: null,
    updatedAt: DateTime.utc(1970),
    isReservationAccepted: true,
  );

  test(
      'rejoins after reconnect, forwards events, and leaves/disposes on cleanup',
      () async {
    FakeSocketConnection? fakeSocket;
    final source = MessagingSocketDataSource(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')),
      getIdToken: () async => 'firebase-token',
      currentUserId: 'current-user',
      conversation: conversation,
      socketFactory: (uri, token) {
        expect(uri.toString(), 'http://localhost:3000');
        expect(token, 'firebase-token');
        return fakeSocket = FakeSocketConnection();
      },
    );
    final messages = <dynamic>[];
    final receipts = <Map<String, dynamic>>[];
    final typing = <TypingEvent>[];
    final subscription = source.messages.listen(messages.add);
    final receiptSubscription = source.receipts.listen(receipts.add);
    final typingSubscription = source.typing.listen(typing.add);

    await source.connect();
    expect(fakeSocket?.connected, isTrue);
    fakeSocket?.connectCallback?.call();
    fakeSocket?.connectCallback?.call();
    expect(fakeSocket?.joins, ['conversation-1', 'conversation-1']);

    fakeSocket?.messageCallback?.call({
      'id': 'message-1',
      'conversationId': 'conversation-1',
      'senderId': 'other-user',
      'text': 'Hello',
      'sentAt': '2026-12-03T10:00:00.000Z',
    });
    fakeSocket?.readCallback?.call({
      'conversationId': 'conversation-1',
      'readerId': 'other-user',
      'messageIds': ['message-0'],
      'count': 1,
      'readAt': '2026-12-03T10:05:00.000Z',
    });
    fakeSocket?.typingCallback?.call({
      'event': 'typing:start',
      'conversationId': 'conversation-1',
      'senderId': 'other-user',
    });
    fakeSocket?.typingCallback?.call({
      'event': 'typing:start',
      'conversationId': 'conversation-1',
      'senderId': 'current-user',
    });
    fakeSocket?.typingCallback?.call({
      'event': 'typing:stop',
      'conversationId': 'another-conversation',
      'senderId': 'other-user',
    });
    await Future<void>.delayed(Duration.zero);
    expect(messages.single.text, 'Hello');
    expect(messages.single.isMine, isFalse);
    expect(receipts.single['messageIds'], ['message-0']);
    expect(typing.map((event) => (event.senderId, event.started)), [
      ('other-user', true),
    ]);

    source.setTyping(true);
    source.setTyping(false);
    expect(fakeSocket?.typingEvents, [
      (conversationId: 'conversation-1', started: true),
      (conversationId: 'conversation-1', started: false),
    ]);

    await source.dispose();
    await subscription.cancel();
    await receiptSubscription.cancel();
    await typingSubscription.cancel();
    expect(fakeSocket?.leaves, ['conversation-1']);
    expect(fakeSocket?.disposed, isTrue);
  });

  test('does not create a socket without a Firebase token', () async {
    var factoryCalled = false;
    final source = MessagingSocketDataSource(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')),
      getIdToken: () async => null,
      currentUserId: null,
      conversation: conversation,
      socketFactory: (_, __) {
        factoryCalled = true;
        return FakeSocketConnection();
      },
    );
    final subscription = source.messages.listen((_) {}, onError: (_) {});

    await source.connect();
    expect(factoryCalled, isFalse);
    await source.dispose();
    await subscription.cancel();
  });

  test(
      'queues typing until join, restores it after reconnect, and stops on dispose',
      () async {
    FakeSocketConnection? fakeSocket;
    final source = MessagingSocketDataSource(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')),
      getIdToken: () async => 'firebase-token',
      currentUserId: 'current-user',
      conversation: conversation,
      socketFactory: (_, __) => fakeSocket = FakeSocketConnection(),
    );
    await source.connect();
    source.setTyping(true);
    expect(fakeSocket?.typingEvents, isEmpty);

    fakeSocket?.connectCallback?.call();
    expect(fakeSocket?.typingEvents, [
      (conversationId: 'conversation-1', started: true),
    ]);
    fakeSocket?.connectCallback?.call();
    expect(fakeSocket?.joins, ['conversation-1', 'conversation-1']);
    expect(fakeSocket?.typingEvents, [
      (conversationId: 'conversation-1', started: true),
      (conversationId: 'conversation-1', started: true),
    ]);

    source.setTyping(false);
    await source.dispose();
    expect(fakeSocket?.typingEvents.last, (
      conversationId: 'conversation-1',
      started: false,
    ));
    expect(fakeSocket?.leaves, ['conversation-1']);
    expect(fakeSocket?.disposed, isTrue);
  });
}
