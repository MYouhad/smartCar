import '../entities/conversation.dart';
import '../entities/message.dart';
import '../entities/message_page.dart';

abstract interface class MessagingRepository {
  Future<List<Conversation>> getConversations();
  Future<MessagePage> getMessages(String conversationId,
      {required String otherParticipantId, String? cursor, int limit = 30});
  Future<Message> sendMessage(String conversationId, String text,
      {required String otherParticipantId});
  Future<Map<String, dynamic>> markRead(String conversationId);
}
