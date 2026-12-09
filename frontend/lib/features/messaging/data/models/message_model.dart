import '../../domain/entities/message.dart';

class MessageModel extends Message {
  const MessageModel({
    required super.id,
    required super.conversationId,
    required super.sender,
    required super.text,
    required super.sentAt,
    super.senderId,
    super.isMine,
    super.readAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json,
          {String? otherParticipantId}) =>
      MessageModel(
        id: json['id'] as String,
        conversationId: json['conversationId'] as String,
        sender: json['senderId'] == otherParticipantId
            ? MessageSender.driver
            : MessageSender.passenger,
        senderId: json['senderId']?.toString(),
        isMine: json['senderId'] == null
            ? (json['sender'] == MessageSender.passenger.name)
            : json['senderId'] != otherParticipantId,
        text: json['text'] as String,
        sentAt: DateTime.parse((json['sentAt'] ?? json['createdAt']) as String),
        readAt: json['readAt'] == null
            ? null
            : DateTime.parse(json['readAt'].toString()),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'conversationId': conversationId,
        'sender': sender.name,
        'text': text,
        'sentAt': sentAt.toIso8601String(),
        'senderId': senderId,
        'isMine': isMine,
        'readAt': readAt?.toIso8601String(),
      };
}
