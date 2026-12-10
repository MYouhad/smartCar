import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/data/datasources/conversation_list_socket_data_source.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';
import 'package:smartcar/features/messaging/presentation/pages/conversations_page.dart';
import 'package:smartcar/features/messaging/presentation/providers/messaging_provider.dart';

Conversation _conversation(String id, String name, int unreadCount) =>
    Conversation(
      id: id,
      otherParticipantId: 'other-$id',
      reservationId: 'booking-$id',
      tripTitle: 'Campus trip',
      otherParticipantName: name,
      otherParticipantRole: 'Driver',
      lastMessage: null,
      updatedAt: DateTime.utc(2026),
      isReservationAccepted: true,
      unreadCount: unreadCount,
    );

void main() {
  testWidgets('shows badges and refreshes counts for message and read events',
      (tester) async {
    var fetchCount = 0;
    var serverUnreadCount = 2;
    final socketEvents = StreamController<ConversationListSocketEvent>();
    final initialConversations = [
      _conversation('c1', 'Sam', 2),
      _conversation('c2', 'Alex', 0),
      _conversation('c3', 'Mina', 120),
    ];
    final socketKey = conversationListSocketKey(initialConversations);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        conversationsProvider.overrideWith((ref) async {
          fetchCount++;
          return [
            _conversation('c1', 'Sam', serverUnreadCount),
            _conversation('c2', 'Alex', 0),
            _conversation('c3', 'Mina', 120),
          ];
        }),
        conversationListEventsProvider(socketKey)
            .overrideWith((ref) => socketEvents.stream),
      ],
      child: const MaterialApp(home: ConversationsPage()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.bySemanticsLabel('0 unread messages'), findsNothing);

    serverUnreadCount = 3;
    socketEvents.add(const ConversationListSocketEvent(
      conversationId: 'c1',
      type: 'message:new',
      eventId: 'message-1',
    ));
    await tester.pumpAndSettle();
    expect(fetchCount, 2);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    socketEvents.add(const ConversationListSocketEvent(
      conversationId: 'c1',
      type: 'message:new',
      eventId: 'message-1',
    ));
    await tester.pumpAndSettle();
    expect(fetchCount, 3);
    expect(find.text('3'), findsOneWidget);

    serverUnreadCount = 0;
    socketEvents.add(const ConversationListSocketEvent(
      conversationId: 'c1',
      type: 'message:read',
      eventId: 'message-1',
    ));
    await tester.pumpAndSettle();
    expect(fetchCount, 4);
    expect(find.text('3'), findsNothing);
  });
}
