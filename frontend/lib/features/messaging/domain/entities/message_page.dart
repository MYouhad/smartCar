import 'message.dart';

class MessagePage {
  const MessagePage(
      {required this.messages, required this.hasMore, this.nextCursor});
  final List<Message> messages;
  final bool hasMore;
  final String? nextCursor;
}
