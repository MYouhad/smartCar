import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/domain/entities/conversation.dart';
import 'package:smartcar/features/messaging/domain/entities/message.dart';
import 'package:smartcar/features/messaging/domain/entities/message_page.dart';
import 'package:smartcar/features/messaging/domain/repositories/messaging_repository.dart';
import 'package:smartcar/features/messaging/domain/usecases/get_conversations.dart';
import 'package:smartcar/features/messaging/domain/usecases/get_messages.dart';
import 'package:smartcar/features/messaging/presentation/providers/messaging_provider.dart';

class _Repository implements MessagingRepository {
  int unreadCount = 3;
  int conversationRequests = 0;

  @override
  Future<List<Conversation>> getConversations() async {
    conversationRequests++;
    return [_conversation(unreadCount)];
  }

  @override
  Future<MessagePage> getMessages(String conversationId,
          {required String otherParticipantId,
          String? cursor,
          int limit = 30}) async =>
      MessagePage(messages: const [], hasMore: false);

  @override
  Future<Message> sendMessage(String conversationId, String text,
          {required String otherParticipantId}) async =>
      Message(
        id: 'sent-message',
        conversationId: conversationId,
        sender: MessageSender.passenger,
        text: text,
        sentAt: DateTime.utc(2026),
        senderId: 'current-user',
        isMine: true,
      );

  @override
  Future<Map<String, dynamic>> markRead(String conversationId) async => {
        'conversationId': conversationId,
        'readerId': 'current-user',
        'messageIds': <String>[],
        'count': 0,
        'readAt': null,
      };
}

Conversation _conversation(int unreadCount) => Conversation(
      id: 'conversation-1',
      otherParticipantId: 'other-user',
      reservationId: 'booking-1',
      tripTitle: 'Campus trip',
      otherParticipantName: 'Sam',
      otherParticipantRole: 'Driver',
      lastMessage: null,
      updatedAt: DateTime.utc(2026),
      isReservationAccepted: true,
      unreadCount: unreadCount,
    );

void main() {
  test('refreshes server unread count after a read receipt with no loaded ids',
      () async {
    final repository = _Repository();
    final container = ProviderContainer(overrides: [
      messagingRepositoryProvider.overrideWithValue(repository),
      getConversationsProvider.overrideWithValue(GetConversations(repository)),
      getMessagesProvider.overrideWithValue(GetMessages(repository)),
    ]);
    addTearDown(container.dispose);
    final subscription = container.listen(conversationsProvider, (_, __) {});
    addTearDown(subscription.close);

    final initial = await container.read(conversationsProvider.future);
    expect(initial.single.unreadCount, 3);
    expect(repository.conversationRequests, 1);

    repository.unreadCount = 0;
    await container.read(messageActionsProvider).markRead(_conversation(3));

    final refreshed = await container.read(conversationsProvider.future);
    expect(refreshed.single.unreadCount, 0);
    expect(repository.conversationRequests, 2);
  });

  test('sending does not locally increment server-authoritative unread count',
      () async {
    final repository = _Repository();
    final container = ProviderContainer(overrides: [
      messagingRepositoryProvider.overrideWithValue(repository),
      getConversationsProvider.overrideWithValue(GetConversations(repository)),
      getMessagesProvider.overrideWithValue(GetMessages(repository)),
    ]);
    addTearDown(container.dispose);
    final subscription = container.listen(conversationsProvider, (_, __) {});
    addTearDown(subscription.close);

    expect(
        (await container.read(conversationsProvider.future)).single.unreadCount,
        3);
    await container
        .read(messageActionsProvider)
        .send(_conversation(3), 'Hello');

    expect(
        (await container.read(conversationsProvider.future)).single.unreadCount,
        3);
  });
}
