import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/network/dio_client.dart';
import '../../data/datasources/conversation_list_socket_data_source.dart';
import '../../data/datasources/messaging_remote_datasource.dart';
import '../../data/datasources/messaging_socket_data_source.dart';
import '../../data/repositories/messaging_repository_impl.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_page.dart';
import '../../domain/repositories/messaging_repository.dart';
import '../../domain/usecases/get_conversations.dart';
import '../../domain/usecases/get_messages.dart';
import '../../domain/usecases/send_message.dart';

final messagingDataSourceProvider = Provider<MessagingRemoteDataSource>(
  (ref) => MessagingRemoteDataSource(
    ref.watch(driverApiDioProvider),
    () async => FirebaseAuth.instance.currentUser?.getIdToken(),
  ),
);

final messagingRepositoryProvider = Provider<MessagingRepository>(
  (ref) => MessagingRepositoryImpl(ref.watch(messagingDataSourceProvider)),
);

final getConversationsProvider = Provider<GetConversations>(
  (ref) => GetConversations(ref.watch(messagingRepositoryProvider)),
);

final getMessagesProvider = Provider<GetMessages>(
  (ref) => GetMessages(ref.watch(messagingRepositoryProvider)),
);

final sendMessageProvider = Provider<SendMessage>(
  (ref) => SendMessage(ref.watch(messagingRepositoryProvider)),
);

final conversationsProvider = FutureProvider<List<Conversation>>(
  (ref) => ref.watch(getConversationsProvider).call(),
);

String conversationListSocketKey(List<Conversation> conversations) =>
    (conversations.map((conversation) => conversation.id).toList()..sort())
        .join('|');

final conversationListEventsProvider = StreamProvider.autoDispose
    .family<ConversationListSocketEvent, String>((ref, conversationIdsKey) {
  final ids =
      conversationIdsKey.split('|').where((id) => id.isNotEmpty).toSet();
  final source = ConversationListSocketDataSource(
    dio: ref.watch(driverApiDioProvider),
    getIdToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
    conversationIds: ids,
  );
  ref.onDispose(source.dispose);
  source.connect();
  return source.events;
});

final messagesProvider = StateNotifierProvider.autoDispose.family<
    ConversationMessagesController, AsyncValue<List<Message>>, Conversation>(
  (ref, conversation) => ConversationMessagesController(
      ref.watch(getMessagesProvider), conversation),
);

final messagingSocketDataSourceProvider = Provider.autoDispose
    .family<MessagingSocketDataSource, Conversation>((ref, conversation) {
  final source = MessagingSocketDataSource(
    dio: ref.watch(driverApiDioProvider),
    getIdToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
    currentUserId: FirebaseAuth.instance.currentUser?.uid,
    conversation: conversation,
  );
  ref.onDispose(source.dispose);
  return source;
});

final messageEventsProvider = StreamProvider.autoDispose
    .family<Message, Conversation>((ref, conversation) {
  final source = ref.watch(messagingSocketDataSourceProvider(conversation));
  source.connect();
  return source.messages;
});

final messageReceiptEventsProvider = StreamProvider.autoDispose
    .family<Map<String, dynamic>, Conversation>((ref, conversation) =>
        ref.watch(messagingSocketDataSourceProvider(conversation)).receipts);
final typingEventsProvider = StreamProvider.autoDispose
    .family<TypingEvent, Conversation>((ref, conversation) =>
        ref.watch(messagingSocketDataSourceProvider(conversation)).typing);

final messageActionsProvider = Provider<MessageActions>(
  (ref) => MessageActions(ref),
);

class MessageActions {
  const MessageActions(this._ref);

  final Ref _ref;

  Future<void> send(Conversation conversation, String text) async {
    final message = await _ref.read(sendMessageProvider).call(
          conversation.id,
          text,
          otherParticipantId: conversation.otherParticipantId,
        );
    _ref.read(messagesProvider(conversation).notifier).upsert(message);
    _ref.invalidate(conversationsProvider);
  }

  Future<void> markRead(Conversation conversation) async {
    final receipt =
        await _ref.read(messagingRepositoryProvider).markRead(conversation.id);
    _ref
        .read(messagesProvider(conversation).notifier)
        .applyReceiptPayload(receipt);
    // The backend count is authoritative; refreshing even when this page did
    // not hold the affected message keeps other devices' reads in sync.
    _ref.invalidate(conversationsProvider);
  }

  void setTyping(Conversation conversation, bool value) {
    _ref.read(messagingSocketDataSourceProvider(conversation)).setTyping(value);
  }
}

class ConversationMessagesController
    extends StateNotifier<AsyncValue<List<Message>>> {
  ConversationMessagesController(this._getMessages, this._conversation)
      : super(const AsyncLoading()) {
    loadInitial();
  }
  final GetMessages _getMessages;
  final Conversation _conversation;
  String? _cursor;
  bool hasMore = true;
  bool loadingOlder = false;
  Object? olderError;
  final Map<String, Message> _pendingEvents = {};
  final Map<String, DateTime> _pendingReceipts = {};

  Future<void> loadInitial() async {
    state = const AsyncLoading();
    try {
      final page = await _fetch();
      _cursor = page.nextCursor;
      hasMore = page.hasMore;
      state = AsyncData(_unique([...page.messages, ..._pendingEvents.values]));
      _pendingEvents.clear();
    } catch (error, stack) {
      state = AsyncError(error, stack);
    }
  }

  Future<void> loadOlder() async {
    if (loadingOlder || !hasMore || _cursor == null || !state.hasValue) return;
    loadingOlder = true;
    olderError = null;
    try {
      final page = await _fetch(cursor: _cursor);
      _cursor = page.nextCursor;
      hasMore = page.hasMore;
      state = AsyncData(_unique([...page.messages, ...state.value!]));
    } catch (error) {
      olderError = error;
    } finally {
      loadingOlder = false;
    }
  }

  void upsert(Message message) {
    if (!state.hasValue) {
      _pendingEvents[message.id] = message;
      return;
    }
    state = AsyncData(_unique([...state.value!, message]));
  }

  bool applyReceiptPayload(Map<String, dynamic> receipt) {
    final receiptConversationId = receipt['conversationId']?.toString();
    if (receiptConversationId != null &&
        receiptConversationId.isNotEmpty &&
        receiptConversationId != _conversation.id) {
      return false;
    }
    final ids = (receipt['messageIds'] as List? ?? const [])
        .map((id) => id.toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    final readAt = DateTime.tryParse(receipt['readAt']?.toString() ?? '');
    if (ids.isEmpty || readAt == null) return false;
    return applyReceipt(ids, readAt);
  }

  bool applyReceipt(Set<String> ids, DateTime readAt) {
    if (ids.isEmpty) return false;
    if (!state.hasValue) {
      for (final id in ids) {
        _pendingReceipts.putIfAbsent(id, () => readAt);
      }
      return false;
    }
    final presentIds = <String>{};
    var changed = false;
    final updated = state.value!.map((message) {
      presentIds.add(message.id);
      if (!ids.contains(message.id) || message.readAt != null) return message;
      changed = true;
      return _withReadAt(message, readAt);
    }).toList();
    for (final id in ids) {
      if (!presentIds.contains(id)) {
        _pendingReceipts.putIfAbsent(id, () => readAt);
      }
    }
    if (changed) state = AsyncData(updated);
    return changed;
  }

  Future<MessagePage> _fetch({String? cursor}) => _getMessages(_conversation.id,
      otherParticipantId: _conversation.otherParticipantId, cursor: cursor);

  Message _withReadAt(Message message, DateTime readAt) => Message(
        id: message.id,
        conversationId: message.conversationId,
        sender: message.sender,
        text: message.text,
        sentAt: message.sentAt,
        senderId: message.senderId,
        isMine: message.isMine,
        readAt: readAt,
      );

  List<Message> _unique(List<Message> source) {
    final byId = <String, Message>{};
    for (final message in source) {
      final existing = byId[message.id];
      final pendingReadAt = _pendingReceipts.remove(message.id);
      var merged = message;
      if (existing != null &&
          existing.readAt != null &&
          merged.readAt == null) {
        merged = _withReadAt(merged, existing.readAt!);
      } else if (merged.readAt == null && pendingReadAt != null) {
        merged = _withReadAt(merged, pendingReadAt);
      }
      byId[message.id] = merged;
    }
    final values = byId.values.toList()
      ..sort((a, b) {
        final byTime = a.sentAt.compareTo(b.sentAt);
        return byTime == 0 ? a.id.compareTo(b.id) : byTime;
      });
    return values;
  }
}
