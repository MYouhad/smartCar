import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'smartcar_sidebar.dart';

/// The signed-in dashboard owns verification, vehicle selection and mode changes.
/// Nested routes share the same handler within their app's ProviderScope.
final dashboardMenuProvider = Provider((ref) => DashboardMenu());

class DashboardMenu {
  VoidCallback? switchMode;
}

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, this.selectedLabel = ''});
  final String selectedLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.read(dashboardMenuProvider);
    return SmartCarSidebar(
      selectedLabel: selectedLabel,
      onSwitchMode: () => menu.switchMode?.call(),
    );
  }
}

class DrawerNavigation extends StatelessWidget {
  const DrawerNavigation({super.key, this.onBack});
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const DrawerButton(),
          if (onBack != null || Navigator.canPop(context))
            BackButton(onPressed: onBack),
        ],
      );
}
