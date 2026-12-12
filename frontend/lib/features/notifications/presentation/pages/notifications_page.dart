import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/notifications_provider.dart';
import 'notification_tile.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(notificationsProvider);
    ref.listen(notificationTapProvider, (_, next) {
      if (next.hasValue) {
        unawaited(ref.read(notificationsProvider.notifier).refresh());
      }
    });
    ref.listen(foregroundNotificationProvider, (_, next) {
      final payload = next.valueOrNull;
      if (payload == null) return;
      unawaited(ref.read(notificationsProvider.notifier).refresh());
      final title = payload['title']?.toString();
      final body = payload['body']?.toString();
      if (title != null || body != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text([title, body].whereType<String>().join('\n'))),
        );
      }
    });

    final unreadCount = inbox.valueOrNull?.unreadCount;
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leadingWidth: 96,
        leading: const DrawerNavigation(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Notifications'),
            if (unreadCount != null)
              Text(
                '$unreadCount unread',
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
      ),
      body: inbox.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: TextButton(
            onPressed: () => ref.read(notificationsProvider.notifier).refresh(),
            child: const Text('Could not load notifications. Tap to retry.'),
          ),
        ),
        data: (state) => _inboxBody(context, ref, state),
      ),
    );
  }

  Widget _inboxBody(
    BuildContext context,
    WidgetRef ref,
    NotificationInboxState state,
  ) {
    final showFooter =
        state.hasMore || state.isLoadingMore || state.loadMoreError != null;
    final itemCount =
        (state.notifications.isEmpty ? 1 : state.notifications.length) +
            (showFooter ? 1 : 0);

    return Column(
      children: [
        if (state.refreshError != null)
          MaterialBanner(
            content: const Text('Could not refresh notifications.'),
            actions: [
              TextButton(
                onPressed: () =>
                    ref.read(notificationsProvider.notifier).refresh(),
                child: const Text('Retry'),
              ),
            ],
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: ref.read(notificationsProvider.notifier).refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollUpdateNotification &&
                    notification.metrics.extentAfter < 160 &&
                    state.hasMore) {
                  unawaited(
                    ref.read(notificationsProvider.notifier).loadMore(),
                  );
                }
                return false;
              },
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: itemCount,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  if (state.notifications.isEmpty && index == 0) {
                    return const SizedBox(
                      height: 300,
                      child: Center(child: Text('No notifications yet.')),
                    );
                  }
                  if (index >= state.notifications.length) {
                    return _loadMoreFooter(ref, state);
                  }
                  final notification = state.notifications[index];
                  return NotificationTile(
                    notification: notification,
                    onTap: () async {
                      if (notification.isRead) return;
                      try {
                        await ref
                            .read(notificationsProvider.notifier)
                            .markRead(notification.id);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Could not mark this notification read.'),
                            ),
                          );
                        }
                      }
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _loadMoreFooter(WidgetRef ref, NotificationInboxState state) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.loadMoreError != null) {
      return Center(
        child: TextButton(
          onPressed: () => ref.read(notificationsProvider.notifier).loadMore(),
          child: const Text('Could not load more. Tap to retry.'),
        ),
      );
    }
    if (state.hasMore) {
      return Center(
        child: TextButton(
          onPressed: () => ref.read(notificationsProvider.notifier).loadMore(),
          child: const Text('Load more'),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
