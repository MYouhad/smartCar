import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/data/datasources/messaging_socket_data_source.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';
import 'package:smartcar/features/messaging/domain/entities/message.dart';
import 'package:smartcar/features/messaging/domain/entities/message_page.dart';
import 'package:smartcar/features/messaging/domain/repositories/messaging_repository.dart';
import 'package:smartcar/features/messaging/domain/usecases/get_messages.dart';
import 'package:smartcar/features/messaging/presentation/pages/chat_page.dart';
import 'package:smartcar/features/messaging/presentation/providers/messaging_provider.dart';

class _Repository implements MessagingRepository {
  @override
  Future<List<Conversation>> getConversations() async => [];

  @override
  Future<MessagePage> getMessages(String conversationId,
          {required String otherParticipantId,
          String? cursor,
          int limit = 30}) async =>
      MessagePage(messages: const [], hasMore: false);

  @override
  Future<Message> sendMessage(String conversationId, String text,
          {required String otherParticipantId}) =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> markRead(String conversationId) async => {};
}

class _Socket implements MessagingSocketConnection {
  void Function()? onConnectCallback;
  final typingEvents = <({String conversationId, bool started})>[];
  final leaves = <String>[];

  @override
  void onConnect(void Function() callback) => onConnectCallback = callback;

  @override
  void onConnectError(void Function(Object? error) callback) {}

  @override
  void onMessage(void Function(Object? payload) callback) {}

  @override
  void onRead(void Function(Object? payload) callback) {}

  @override
  void onTyping(void Function(Object? payload) callback) {}

  @override
  void connect() => onConnectCallback?.call();

  @override
  void dispose() {}

  @override
  void join(
      String conversationId, void Function(Object? response) acknowledge) {
    acknowledge({'ok': true});
  }

  @override
  void leave(String conversationId) => leaves.add(conversationId);

  @override
  void typing(String conversationId, bool started) => typingEvents.add((
        conversationId: conversationId,
        started: started,
      ));
}

void main() {
  testWidgets('sends typing, stops on idle and clear, and cleans up on leave',
      (tester) async {
    final conversation = Conversation(
      id: 'conversation-1',
      otherParticipantId: 'other-user',
      reservationId: 'booking-1',
      tripTitle: 'Campus Trip',
      otherParticipantName: 'Sam',
      otherParticipantRole: 'Driver',
      lastMessage: null,
      updatedAt: DateTime.utc(2026),
      isReservationAccepted: true,
    );
    final repository = _Repository();
    final socket = _Socket();
    final source = MessagingSocketDataSource(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')),
      getIdToken: () async => 'token',
      currentUserId: 'current-user',
      conversation: conversation,
      socketFactory: (_, __) => socket,
    );
    await source.connect();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        messagingRepositoryProvider.overrideWithValue(repository),
        getMessagesProvider.overrideWithValue(GetMessages(repository)),
        messagingSocketDataSourceProvider(conversation)
            .overrideWithValue(source),
        messageEventsProvider(conversation)
            .overrideWith((ref) => const Stream.empty()),
      ],
      child: MaterialApp(home: ChatPage(conversation: conversation)),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Hello');
    expect(socket.typingEvents,
        [(conversationId: 'conversation-1', started: true)]);
    await tester.pump(const Duration(seconds: 2));
    expect(socket.typingEvents.last,
        (conversationId: 'conversation-1', started: false));

    await tester.enterText(find.byType(TextField), 'Again');
    await tester.enterText(find.byType(TextField), '');
    expect(socket.typingEvents.last,
        (conversationId: 'conversation-1', started: false));

    await tester.enterText(find.byType(TextField), 'Send this');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(socket.typingEvents.last,
        (conversationId: 'conversation-1', started: false));

    await tester.pumpWidget(const SizedBox.shrink());
    await source.dispose();
    expect(socket.leaves, ['conversation-1']);
  });
}
