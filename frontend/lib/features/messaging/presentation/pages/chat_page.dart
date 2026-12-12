import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../data/datasources/messaging_socket_data_source.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../providers/messaging_provider.dart';
import 'message_bubble.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({required this.conversation, super.key});

  final Conversation conversation;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isSending = false;
  bool _loadingOlder = false;
  bool _markReadInFlight = false;
  final Set<String> _attemptedReadIds = {};
  Timer? _typingTimer;
  final Set<String> _typingSenders = {};
  final Map<String, Timer> _typingExpiryTimers = {};
  bool _isTyping = false;
  VoidCallback? _stopTypingCallback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final items = ref.read(messagesProvider(widget.conversation)).valueOrNull;
      if (items != null) _markUnreadIfNeeded(items);
    });
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    for (final timer in _typingExpiryTimers.values) {
      timer.cancel();
    }
    _typingExpiryTimers.clear();
    if (_isTyping) {
      _isTyping = false;
      _stopTypingCallback?.call();
    }
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;
    _stopTyping();
    setState(() => _isSending = true);
    try {
      await ref.read(messageActionsProvider).send(widget.conversation, text);
      _messageController.clear();
      if (_scrollController.hasClients) {
        await _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send this message.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(messagesProvider(widget.conversation));
    ref.listen<AsyncValue<List<Message>>>(
      messagesProvider(widget.conversation),
      (_, next) {
        final items = next.valueOrNull;
        if (items != null) _markUnreadIfNeeded(items);
      },
    );
    ref.listen(messageEventsProvider(widget.conversation), (previous, next) {
      if (next.hasValue) {
        ref
            .read(messagesProvider(widget.conversation).notifier)
            .upsert(next.value!);
        ref.invalidate(conversationsProvider);
      }
    });
    ref.listen(messageReceiptEventsProvider(widget.conversation), (_, next) {
      final receipt = next.valueOrNull;
      if (receipt == null) return;
      ref
          .read(messagesProvider(widget.conversation).notifier)
          .applyReceiptPayload(receipt);
      ref.invalidate(conversationsProvider);
    });
    ref.listen(typingEventsProvider(widget.conversation), (_, next) {
      final event = next.valueOrNull;
      if (event != null) _applyTypingEvent(event);
    });
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: const AppDrawer(selectedLabel: 'Messages'),
      appBar: AppBar(
        leadingWidth: 96,
        leading: const DrawerNavigation(),
        titleSpacing: 0,
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.conversation.otherParticipantName,
                style: AppTypography.headlineSm),
            Text(
              '${widget.conversation.otherParticipantRole} · ${widget.conversation.tripTitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_typingSenders.isNotEmpty)
            const Padding(
                padding: EdgeInsets.all(6),
                child: Align(
                    alignment: Alignment.centerLeft, child: Text('Typing…'))),
          Expanded(
            child: messages.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                  child: TextButton(
                onPressed: () => ref
                    .read(messagesProvider(widget.conversation).notifier)
                    .loadInitial(),
                child: const Text('Could not load messages. Retry'),
              )),
              data: (items) => items.isEmpty
                  ? const Center(child: Text('Send a message to get started.'))
                  : NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (!_loadingOlder &&
                            n.metrics.pixels >=
                                n.metrics.maxScrollExtent - 120) {
                          _loadOlder();
                        }
                        return false;
                      },
                      child: ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        itemCount: items.length + 1,
                        itemBuilder: (context, index) => index == items.length
                            ? _olderHistoryControl()
                            : MessageBubble(
                                message: items[items.length - index - 1],
                              ),
                      )),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _sendMessage(),
                      onChanged: (value) {
                        _typingTimer?.cancel();
                        if (value.trim().isEmpty) {
                          _stopTyping();
                          return;
                        }
                        final actions = ref.read(messageActionsProvider);
                        final socket = ref.read(
                            messagingSocketDataSourceProvider(
                                widget.conversation));
                        _isTyping = true;
                        _stopTypingCallback ??= () => socket.setTyping(false);
                        actions.setTyping(widget.conversation, true);
                        _typingTimer =
                            Timer(const Duration(seconds: 2), _stopTyping);
                      },
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _isSending ? null : _sendMessage,
                    icon: _isSending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    tooltip: 'Send message',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _markUnreadIfNeeded(List<Message> items) {
    if (_markReadInFlight) return;
    final unreadIds = items
        .where((message) =>
            !message.isMine &&
            message.readAt == null &&
            !_attemptedReadIds.contains(message.id))
        .map((message) => message.id)
        .toList();
    if (unreadIds.isEmpty) return;
    _markReadInFlight = true;
    _attemptedReadIds.addAll(unreadIds);
    unawaited(
      ref.read(messageActionsProvider).markRead(widget.conversation).catchError(
        (_) {
          if (mounted) _attemptedReadIds.removeAll(unreadIds);
        },
      ).whenComplete(() {
        _markReadInFlight = false;
        if (!mounted) return;
        final latest =
            ref.read(messagesProvider(widget.conversation)).valueOrNull;
        if (latest != null) _markUnreadIfNeeded(latest);
      }),
    );
  }

  void _stopTyping() {
    _typingTimer?.cancel();
    if (_isTyping) {
      _isTyping = false;
      _stopTypingCallback?.call();
    }
  }

  void _applyTypingEvent(TypingEvent event) {
    final wasTyping = _typingSenders.isNotEmpty;
    _typingExpiryTimers.remove(event.senderId)?.cancel();
    if (event.started) {
      _typingSenders.add(event.senderId);
      _typingExpiryTimers[event.senderId] = Timer(
        const Duration(seconds: 4),
        () => _removeTypingSender(event.senderId),
      );
    } else {
      _typingSenders.remove(event.senderId);
    }
    final isTyping = _typingSenders.isNotEmpty;
    if (mounted && wasTyping != isTyping) setState(() {});
  }

  void _removeTypingSender(String senderId) {
    _typingExpiryTimers.remove(senderId);
    if (_typingSenders.remove(senderId) && _typingSenders.isEmpty && mounted) {
      setState(() {});
    }
  }

  Widget _olderHistoryControl() {
    final controller = ref.read(messagesProvider(widget.conversation).notifier);
    if (controller.olderError != null) {
      return TextButton(
          onPressed: _loadOlder,
          child: const Text('Could not load older messages. Retry'));
    }
    if (!controller.hasMore) {
      return const SizedBox.shrink();
    }
    if (!controller.loadingOlder) {
      return TextButton(
          onPressed: _loadOlder, child: const Text('Load older messages'));
    }
    return const Center(
        child: Padding(
            padding: EdgeInsets.all(12), child: CircularProgressIndicator()));
  }

  Future<void> _loadOlder() async {
    final controller = ref.read(messagesProvider(widget.conversation).notifier);
    if (_loadingOlder || controller.loadingOlder || !controller.hasMore) return;
    _loadingOlder = true;
    final before =
        _scrollController.hasClients ? _scrollController.position.pixels : 0.0;
    await controller.loadOlder();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(
            before.clamp(0, _scrollController.position.maxScrollExtent));
      }
      _loadingOlder = false;
      if (mounted) setState(() {});
    });
  }
}
