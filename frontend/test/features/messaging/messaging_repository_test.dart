import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/messaging/data/datasources/messaging_remote_datasource.dart';
import 'package:smartcar/features/messaging/data/repositories/messaging_repository_impl.dart';
import 'package:smartcar/features/messaging/domain/entities/message.dart';

void main() {
  group('Messaging REST repository', () {
    late Dio dio;
    late MessagingRepositoryImpl repository;
    late List<RequestOptions> requests;
    late List<Map<String, dynamic>> conversationResponses;

    final conversationJson = {
      'id': 'conversation-1',
      'bookingId': 'booking-1',
      'tripId': 'trip-1',
      'otherParticipant': {'id': 'other-user', 'fullName': 'Sam Driver'},
      'unreadCount': '4',
      'lastMessage': {
        'id': 'message-1',
        'conversationId': 'conversation-1',
        'senderId': 'other-user',
        'text': 'On my way',
        'sentAt': '2026-12-03T10:00:00.000Z',
      },
    };

    setUp(() {
      requests = [];
      conversationResponses = [Map<String, dynamic>.from(conversationJson)];
      dio = Dio(BaseOptions(baseUrl: 'https://api.example/api/v1'));
      dio.interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final Object data = switch ((options.method, options.path)) {
            ('GET', '/messaging/conversations') => {
                'conversations': conversationResponses,
              },
            ('GET', '/messaging/conversations/conversation-1/messages') => {
                'messages': [
                  {
                    'id': 'message-1',
                    'conversationId': 'conversation-1',
                    'senderId': 'other-user',
                    'text': 'On my way',
                    'sentAt': '2026-12-03T10:00:00.000Z',
                  },
                ],
                'hasMore': true,
                'nextCursor': 'cursor-older',
              },
            ('POST', '/messaging/conversations/conversation-1/read') => {
                'conversationId': 'conversation-1',
                'readerId': 'current-user',
                'messageIds': ['message-1'],
                'count': 1,
                'readAt': '2026-12-03T10:05:00.000Z',
              },
            _ => {
                'id': 'message-2',
                'conversationId': 'conversation-1',
                'senderId': 'current-user',
                'text': 'Thanks',
                'sentAt': '2026-12-03T10:01:00.000Z',
              },
          };
          handler.resolve(Response<dynamic>(
            requestOptions: options,
            data: data,
            statusCode: options.method == 'POST' ? 201 : 200,
          ));
        },
      ));
      repository = MessagingRepositoryImpl(
        MessagingRemoteDataSource(dio, () async => 'firebase-id-token'),
      );
    });

    tearDown(() => dio.close(force: true));

    test('parses conversation list from backend response and authenticates',
        () async {
      final conversations = await repository.getConversations();
      expect(conversations, hasLength(1));
      expect(conversations.single.id, 'conversation-1');
      expect(conversations.single.reservationId, 'booking-1');
      expect(conversations.single.otherParticipantId, 'other-user');
      expect(conversations.single.otherParticipantName, 'Sam Driver');
      expect(conversations.single.lastMessage?.text, 'On my way');
      expect(conversations.single.unreadCount, 4);
      expect(requests.single.path, '/messaging/conversations');
      expect(
          requests.single.headers['Authorization'], 'Bearer firebase-id-token');
    });

    test('defaults absent or invalid unread counts to zero', () async {
      conversationResponses = [
        Map<String, dynamic>.from(conversationJson)..remove('unreadCount'),
        {...conversationJson, 'id': 'conversation-2', 'unreadCount': null},
        {...conversationJson, 'id': 'conversation-3', 'unreadCount': '-1'},
      ];

      final conversations = await repository.getConversations();

      expect(conversations.map((conversation) => conversation.unreadCount),
          [0, 0, 0]);
    });

    test('retrieves messages and identifies the other participant bubble',
        () async {
      final messages = await repository.getMessages(
        'conversation-1',
        otherParticipantId: 'other-user',
      );
      expect(messages.messages, hasLength(1));
      expect(messages.messages.single.senderId, 'other-user');
      expect(messages.messages.single.isMine, isFalse);
      expect(messages.hasMore, isTrue);
      expect(messages.nextCursor, 'cursor-older');
      expect(requests.single.path,
          '/messaging/conversations/conversation-1/messages');
    });

    test('requests older history with cursor and page size', () async {
      await repository.getMessages('conversation-1',
          otherParticipantId: 'other-user', cursor: 'older-cursor', limit: 20);
      expect(requests.single.queryParameters,
          {'cursor': 'older-cursor', 'limit': 20});
    });

    test('sends trimmed message and parses the created response', () async {
      final message = await repository.sendMessage(
        'conversation-1',
        ' Thanks ',
        otherParticipantId: 'other-user',
      );
      expect(message.text, 'Thanks');
      expect(message.sender, MessageSender.passenger);
      expect(message.isMine, isTrue);
      expect(requests.single.method, 'POST');
      expect(requests.single.path,
          '/messaging/conversations/conversation-1/messages');
      expect(requests.single.data, {'text': 'Thanks'});
      expect(
          requests.single.headers['Authorization'], 'Bearer firebase-id-token');
    });

    test('marks conversation read and returns receipt payload', () async {
      final receipt = await repository.markRead('conversation-1');
      expect(receipt['conversationId'], 'conversation-1');
      expect(receipt['messageIds'], ['message-1']);
      expect(receipt['count'], 1);
      expect(requests.single.method, 'POST');
      expect(
          requests.single.path, '/messaging/conversations/conversation-1/read');
      expect(
          requests.single.headers['Authorization'], 'Bearer firebase-id-token');
    });

    test('fails before making a request when no Firebase token is available',
        () async {
      final unauthenticated = MessagingRepositoryImpl(
        MessagingRemoteDataSource(dio, () async => null),
      );
      await expectLater(
        unauthenticated.getConversations(),
        throwsA(isA<StateError>()),
      );
      expect(requests, isEmpty);
    });
  });
}
