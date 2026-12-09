import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';
import 'package:smartcar/features/messaging/domain/entities/message.dart';
import 'package:smartcar/features/messaging/domain/entities/message_page.dart';
import 'package:smartcar/features/messaging/domain/repositories/messaging_repository.dart';
import 'package:smartcar/features/messaging/domain/usecases/get_messages.dart';
import 'package:smartcar/features/messaging/presentation/pages/chat_page.dart';
import 'package:smartcar/features/messaging/presentation/providers/messaging_provider.dart';

class _Repository implements MessagingRepository {
  int olderPageRequests = 0;
  final olderPage = Completer<MessagePage>();

  @override
  Future<MessagePage> getMessages(String conversationId,
      {required String otherParticipantId,
      String? cursor,
      int limit = 30}) async {
    if (cursor == null) {
      return MessagePage(
        messages: List.generate(30, (i) => _message(i)),
        hasMore: true,
        nextCursor: 'older',
      );
    }
    olderPageRequests++;
    return olderPage.future;
  }

  MessagePage createOlderPage() => MessagePage(
        messages: [
          ...List.generate(10, (i) => _message(i - 10)),
          _message(0), // Simulate an overlapping boundary row.
        ],
        hasMore: false,
      );

  @override
  Future<List<Conversation>> getConversations() async => [];

  @override
  Future<Message> sendMessage(String conversationId, String text,
          {required String otherParticipantId}) async =>
      _message(30);

  @override
  Future<Map<String, dynamic>> markRead(String conversationId) async => {};
}

Message _message(int number) => Message(
      id: 'message-$number',
      conversationId: 'conversation-1',
      sender: MessageSender.driver,
      text: 'Message $number',
      sentAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: number)),
    );

void main() {
  testWidgets(
      'keeps the previous history edge visible when older messages load',
      (tester) async {
    final repository = _Repository();
    final conversation = Conversation(
      id: 'conversation-1',
      otherParticipantId: 'user-2',
      reservationId: 'booking-1',
      tripTitle: 'Trip',
      otherParticipantName: 'Driver',
      otherParticipantRole: 'Driver',
      lastMessage: null,
      updatedAt: DateTime.utc(2026),
      isReservationAccepted: true,
    );
    final events = StreamController<Message>();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        messagingRepositoryProvider.overrideWithValue(repository),
        getMessagesProvider.overrideWithValue(GetMessages(repository)),
        messageEventsProvider(conversation)
            .overrideWith((ref) => events.stream),
      ],
      child: MaterialApp(home: ChatPage(conversation: conversation)),
    ));
    await tester.pumpAndSettle();

    final scrollable = tester.state<ScrollableState>(find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    ));
    final position = scrollable.position;
    position.jumpTo(position.maxScrollExtent - 120);
    await tester.pump();
    expect(repository.olderPageRequests, 1);
    final anchor = find.text('Message 0');
    expect(anchor, findsOneWidget);
    final before = tester.getTopLeft(anchor).dy;
    repository.olderPage.complete(repository.createOlderPage());
    await tester.pumpAndSettle();

    expect(anchor, findsOneWidget);
    final after = tester.getTopLeft(anchor).dy;
    expect(after, closeTo(before, 2));

    await events.close();
  });
}
