import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/notifications_provider.dart';

/// Mount above the app's route tree to start FCM registration and forward
/// foreground/opened/initial payloads to app-owned presentation/navigation.
class NotificationsLifecycleHost extends ConsumerWidget {
  const NotificationsLifecycleHost({
    required this.child,
    this.onNotificationTap,
    this.onForegroundMessage,
    super.key,
  });

  final Widget child;
  final ValueChanged<Map<String, dynamic>>? onNotificationTap;
  final ValueChanged<Map<String, dynamic>>? onForegroundMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(notificationLifecycleProvider);
    ref.listen(notificationTapProvider, (_, next) {
      final payload = next.valueOrNull;
      if (payload != null) onNotificationTap?.call(payload);
    });
    ref.listen(foregroundNotificationProvider, (_, next) {
      final payload = next.valueOrNull;
      if (payload != null) onForegroundMessage?.call(payload);
    });
    return child;
  }
}
