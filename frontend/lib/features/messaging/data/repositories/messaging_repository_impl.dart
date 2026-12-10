import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_page.dart';
import '../../domain/repositories/messaging_repository.dart';
import '../datasources/messaging_remote_datasource.dart';

class MessagingRepositoryImpl implements MessagingRepository {
  const MessagingRepositoryImpl(this._dataSource);

  final MessagingRemoteDataSource _dataSource;

  @override
  Future<List<Conversation>> getConversations() =>
      _dataSource.getConversations();

  @override
  Future<MessagePage> getMessages(String conversationId,
          {required String otherParticipantId,
          String? cursor,
          int limit = 30}) =>
      _dataSource.getMessages(conversationId,
          otherParticipantId: otherParticipantId, cursor: cursor, limit: limit);

  @override
  Future<Message> sendMessage(String conversationId, String text,
          {required String otherParticipantId}) =>
      _dataSource.sendMessage(conversationId, text,
          otherParticipantId: otherParticipantId);

  @override
  Future<Map<String, dynamic>> markRead(String conversationId) =>
      _dataSource.markRead(conversationId);
}
