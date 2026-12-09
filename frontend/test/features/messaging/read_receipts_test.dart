import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';
import 'package:smartcar/features/messaging/domain/entities/message.dart';
import 'package:smartcar/features/messaging/domain/entities/message_page.dart';
import 'package:smartcar/features/messaging/domain/repositories/messaging_repository.dart';
import 'package:smartcar/features/messaging/domain/usecases/get_messages.dart';
import 'package:smartcar/features/messaging/data/datasources/messaging_socket_data_source.dart';
import 'package:smartcar/features/messaging/presentation/pages/chat_page.dart';
import 'package:smartcar/features/messaging/presentation/pages/message_bubble.dart';
import 'package:smartcar/features/messaging/presentation/providers/messaging_provider.dart';

class _ReadReceiptRepository implements MessagingRepository {
  _ReadReceiptRepository(this._initialMessages);

  final List<Message> _initialMessages;
  int getMessagesCalls = 0;
  int getConversationsCalls = 0;
  int markReadCalls = 0;

  @override
  Future<List<Conversation>> getConversations() async {
    getConversationsCalls++;
    return [];
  }

  @override
  Future<MessagePage> getMessages(
    String conversationId, {
    required String otherParticipantId,
    String? cursor,
    int limit = 30,
  }) async {
    getMessagesCalls++;
    return MessagePage(messages: _initialMessages, hasMore: false);
  }

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    required String otherParticipantId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> markRead(String conversationId) async {
    markReadCalls++;
    final unreadIds = _initialMessages
        .where((message) => !message.isMine && message.readAt == null)
        .map((message) => message.id)
        .toList();
    return {
      'conversationId': conversationId,
      'readerId': 'me',
      'messageIds': unreadIds,
      'count': unreadIds.length,
      'readAt': unreadIds.isEmpty ? null : '2026-12-03T10:05:00.000Z',
    };
  }
}

void main() {
  testWidgets('MessageBubble renders Sent and Read icons only on own messages',
      (tester) async {
    final sentAt = DateTime.utc(2026, 12, 3, 10, 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MessageBubble(
                message: Message(
                  id: 'mine-unread',
                  conversationId: 'c1',
                  sender: MessageSender.passenger,
                  text: 'Hello',
                  sentAt: sentAt,
                  isMine: true,
                ),
              ),
              MessageBubble(
                message: Message(
                  id: 'mine-read',
                  conversationId: 'c1',
                  sender: MessageSender.passenger,
                  text: 'Seen one',
                  sentAt: sentAt,
                  isMine: true,
                  readAt: DateTime.utc(2026, 12, 3, 10, 1),
                ),
              ),
              MessageBubble(
                message: Message(
                  id: 'other',
                  conversationId: 'c1',
                  sender: MessageSender.driver,
                  text: 'Incoming',
                  sentAt: sentAt,
                  isMine: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.done_rounded), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Sent'), findsOneWidget);
    expect(find.bySemanticsLabel('Read'), findsOneWidget);
  });

  testWidgets(
      'ChatPage refreshes unread counts on read receipts without reloading messages',
      (tester) async {
    final conversation = Conversation(
      id: 'c1',
      otherParticipantId: 'driver-1',
      reservationId: 'b1',
      tripTitle: 'Campus Trip',
      otherParticipantName: 'Sam',
      otherParticipantRole: 'Driver',
      lastMessage: null,
      updatedAt: DateTime.utc(2026, 12, 3, 10, 0),
      isReservationAccepted: true,
    );
    final initialMessages = [
      Message(
        id: 'm1',
        conversationId: 'c1',
        sender: MessageSender.driver,
        text: 'At the gate',
        sentAt: DateTime.utc(2026, 12, 3, 10, 0),
        isMine: false,
      ),
      Message(
        id: 'm2',
        conversationId: 'c1',
        sender: MessageSender.passenger,
        text: 'Coming now',
        sentAt: DateTime.utc(2026, 12, 3, 10, 1),
        isMine: true,
      ),
    ];
    final repository = _ReadReceiptRepository(initialMessages);
    final messageEvents = StreamController<Message>();
    final receiptEvents = StreamController<Map<String, dynamic>>();
    final typingEvents = StreamController<TypingEvent>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          messagingRepositoryProvider.overrideWithValue(repository),
          getMessagesProvider.overrideWithValue(GetMessages(repository)),
          messageEventsProvider(conversation)
              .overrideWith((ref) => messageEvents.stream),
          messageReceiptEventsProvider(conversation)
              .overrideWith((ref) => receiptEvents.stream),
          typingEventsProvider(conversation)
              .overrideWith((ref) => typingEvents.stream),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(conversationsProvider);
            return MaterialApp(home: ChatPage(conversation: conversation));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.getMessagesCalls, 1);
    expect(repository.markReadCalls, 1);
    expect(repository.getConversationsCalls, 2);
    expect(find.byIcon(Icons.done_rounded), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsNothing);

    receiptEvents.add({
      'conversationId': 'c1',
      'readerId': 'driver-1',
      'messageIds': ['m2'],
      'count': 1,
      'readAt': '2026-12-03T10:06:00.000Z',
    });
    await tester.pumpAndSettle();

    expect(repository.getMessagesCalls, 1);
    expect(repository.getConversationsCalls, 3);
    expect(find.byIcon(Icons.done_rounded), findsNothing);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);

    typingEvents.add(const TypingEvent(
      conversationId: 'c1',
      senderId: 'driver-1',
      started: true,
    ));
    typingEvents.add(const TypingEvent(
      conversationId: 'c1',
      senderId: 'driver-2',
      started: true,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Typing…'), findsOneWidget);
    typingEvents.add(const TypingEvent(
      conversationId: 'c1',
      senderId: 'driver-1',
      started: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Typing…'), findsOneWidget);
    typingEvents.add(const TypingEvent(
      conversationId: 'c1',
      senderId: 'driver-2',
      started: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Typing…'), findsNothing);

    typingEvents.add(const TypingEvent(
      conversationId: 'c1',
      senderId: 'driver-3',
      started: true,
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Typing…'), findsNothing);

    await messageEvents.close();
    await receiptEvents.close();
    await typingEvents.close();
  });
}
