import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/splash/presentation/pages/splash_page.dart';
import '../features/notifications/presentation/pages/notifications_page.dart';
import '../features/notifications/presentation/widgets/notifications_lifecycle_host.dart';
import 'theme/app_theme.dart';

final _appNavigatorKey = GlobalKey<NavigatorState>();

class SmartCarApp extends StatelessWidget {
  const SmartCarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: NotificationsLifecycleHost(
        onNotificationTap: (_) {
          _appNavigatorKey.currentState?.push(MaterialPageRoute<void>(
            builder: (_) => const NotificationsPage(),
          ));
        },
        child: MaterialApp(
          navigatorKey: _appNavigatorKey,
          title: 'SmartCar',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const SplashPage(),
        ),
      ),
    );
  }
}
