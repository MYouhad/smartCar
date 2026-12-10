import 'message.dart';

class Conversation {
  const Conversation({
    required this.id,
    required this.otherParticipantId,
    required this.reservationId,
    required this.tripTitle,
    required this.otherParticipantName,
    required this.otherParticipantRole,
    required this.lastMessage,
    required this.updatedAt,
    required this.isReservationAccepted,
    this.unreadCount = 0,
  });

  final String id;
  final String otherParticipantId;
  final String reservationId;
  final String tripTitle;
  final String otherParticipantName;
  final String otherParticipantRole;
  final Message? lastMessage;
  final DateTime updatedAt;
  final bool isReservationAccepted;
  final int unreadCount;
}
