import 'package:dio/dio.dart';

import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_page.dart';
import '../models/message_model.dart';

class MessagingRemoteDataSource {
  MessagingRemoteDataSource(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Reconnectez-vous pour accéder à vos messages.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<List<Conversation>> getConversations() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/messaging/conversations',
      options: await _authorization(),
    );
    final values =
        response.data?['conversations'] as List<dynamic>? ?? const [];
    return values
        .map((value) => _conversation(Map<String, dynamic>.from(value as Map)))
        .toList();
  }

  Future<MessagePage> getMessages(String conversationId,
      {required String otherParticipantId,
      String? cursor,
      int limit = 30}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/messaging/conversations/${Uri.encodeComponent(conversationId)}/messages',
      queryParameters: {if (cursor != null) 'cursor': cursor, 'limit': limit},
      options: await _authorization(),
    );
    final values = response.data?['messages'] as List<dynamic>? ?? const [];
    final messages = values
        .map((value) => MessageModel.fromJson(
              Map<String, dynamic>.from(value as Map),
              otherParticipantId: otherParticipantId,
            ))
        .toList();
    return MessagePage(
        messages: messages,
        hasMore: response.data?['hasMore'] as bool? ?? false,
        nextCursor: response.data?['nextCursor'] as String?);
  }

  Future<Message> sendMessage(String conversationId, String text,
      {required String otherParticipantId}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/messaging/conversations/${Uri.encodeComponent(conversationId)}/messages',
      data: {'text': text.trim()},
      options: await _authorization(),
    );
    return MessageModel.fromJson(
      response.data!,
      otherParticipantId: otherParticipantId,
    );
  }

  Future<Map<String, dynamic>> markRead(String conversationId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/messaging/conversations/${Uri.encodeComponent(conversationId)}/read',
      options: await _authorization(),
    );
    return response.data ?? const {};
  }

  Conversation _conversation(Map<String, dynamic> json) {
    final other = Map<String, dynamic>.from(json['otherParticipant'] as Map);
    final lastMessage = json['lastMessage'];
    final updatedAt = DateTime.tryParse(
      (lastMessage is Map
                  ? lastMessage['sentAt'] ?? lastMessage['createdAt']
                  : null)
              ?.toString() ??
          '',
    );
    return Conversation(
      id: json['id'] as String,
      otherParticipantId: other['id'] as String,
      reservationId: json['bookingId'] as String,
      tripTitle: (json['tripTitle'] ?? json['tripId'] ?? '').toString(),
      otherParticipantName: (other['fullName'] ?? '').toString(),
      otherParticipantRole:
          (other['role'] ?? other['activeMode'] ?? 'Trip participant')
              .toString(),
      lastMessage: lastMessage is Map
          ? MessageModel.fromJson(
              Map<String, dynamic>.from(lastMessage),
              otherParticipantId: other['id'] as String,
            )
          : null,
      updatedAt: updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      isReservationAccepted: true,
      unreadCount: _parseUnreadCount(json['unreadCount']),
    );
  }

  int _parseUnreadCount(Object? value) {
    final count = value is int ? value : int.tryParse(value?.toString() ?? '');
    return count != null && count > 0 ? count : 0;
  }
}
