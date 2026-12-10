import '../entities/message_page.dart';
import '../repositories/messaging_repository.dart';

class GetMessages {
  const GetMessages(this._repository);

  final MessagingRepository _repository;

  Future<MessagePage> call(String conversationId,
          {required String otherParticipantId,
          String? cursor,
          int limit = 30}) =>
      _repository.getMessages(conversationId,
          otherParticipantId: otherParticipantId, cursor: cursor, limit: limit);
}
