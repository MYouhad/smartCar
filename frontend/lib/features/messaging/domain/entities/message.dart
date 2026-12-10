enum MessageSender { driver, passenger }

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.sender,
    required this.text,
    required this.sentAt,
    this.senderId,
    this.isMine = false,
    this.readAt,
  });

  final String id;
  final String conversationId;
  final MessageSender sender;
  final String text;
  final DateTime sentAt;
  final String? senderId;
  final bool isMine;
  final DateTime? readAt;
}
