import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../authentication/presentation/pages/login_page.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../profile/presentation/pages/edit_profile_page.dart';
import '../../../trips/presentation/pages/my_trips_page.dart';
import '../../../trips/presentation/providers/trip_provider.dart';
import '../../../messaging/presentation/pages/conversations_page.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../university_verification/presentation/pages/university_verification_page.dart';

class SmartCarSidebar extends ConsumerStatefulWidget {
  const SmartCarSidebar({
    super.key,
    required this.selectedLabel,
    this.isPersistent = false,
    required this.onSwitchMode,
  });

  final String selectedLabel;
  final bool isPersistent;
  final VoidCallback onSwitchMode;

  @override
  ConsumerState<SmartCarSidebar> createState() => _SmartCarSidebarState();
}

class _SmartCarSidebarState extends ConsumerState<SmartCarSidebar> {
  String? _hoveredLabel;

  bool get isPersistent => widget.isPersistent;
  String get selectedLabel => _hoveredLabel ?? widget.selectedLabel;

  void _navigateTo(BuildContext context, Widget page) {
    if (!isPersistent) {
      Navigator.of(context).pop();
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  void _showPlaceholder(BuildContext context, String title) {
    if (!isPersistent) {
      Navigator.of(context).pop();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$title is coming soon.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final shouldDisconnect = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        title: const Text('Sign out'),
        content: const Text(
          'Are you sure you want to disconnect from your SmartCar account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay Connected'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );

    if (shouldDisconnect != true || !context.mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final authNotifier = ref.read(authProvider.notifier);
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (_) => false,
    );
    try {
      await authNotifier.signOut();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    final rawName = user?.displayName?.trim() ?? '';
    final firstName =
        rawName.isNotEmpty ? rawName.split(RegExp(r'\s+')).first : 'Student';
    final photoUrl = (user?.photoUrl?.trim().isNotEmpty == true)
        ? user!.photoUrl!.trim()
        : null;
    final isVerified = (user?.isUniversityVerified ?? false) ||
        (user?.isVerifiedStudent ?? false);
    final isDriver = user?.activeMode == 'DRIVER';

    final content = SafeArea(
      child: Column(
        children: [
          // Header: User Info Card + Close Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          _navigateTo(context, const EditProfilePage()),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor:
                                  AppColors.primary.withValues(alpha: 0.12),
                              backgroundImage:
                                  (photoUrl != null && photoUrl.isNotEmpty)
                                      ? (photoUrl.startsWith('data:')
                                          ? MemoryImage(
                                              base64Decode(
                                                photoUrl.split(',').last,
                                              ),
                                            ) as ImageProvider
                                          : NetworkImage(photoUrl))
                                      : null,
                              child: (photoUrl == null || photoUrl.isEmpty)
                                  ? Text(
                                      firstName.isNotEmpty
                                          ? firstName[0].toUpperCase()
                                          : 'S',
                                      style: AppTypography.bodyLg.copyWith(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      firstName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyLg.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (isVerified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 16,
                                      color: Color(0xFF10B981),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (!isPersistent) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    color: Colors.white,
                    tooltip: 'Close',
                  ),
                ],
              ],
            ),
          ),

          const Divider(height: 1, color: Color(0xFF2F2854)),
          const SizedBox(height: 8),

          // Navigation Items (exact required order)
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: [
                _SidebarItem(
                  icon: Icons.person_outline_rounded,
                  label: 'Profile',
                  selected:
                      selectedLabel == 'Profile' || selectedLabel == 'profile',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'Profile' : null),
                  onTap: () => _navigateTo(context, const EditProfilePage()),
                ),
                _SidebarItem(
                  icon: Icons.history_rounded,
                  label: 'History',
                  selected: selectedLabel == 'History',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'History' : null),
                  onTap: () {
                    if (isDriver && user?.isUniversityVerified == true) {
                      ref.invalidate(myTripsProvider);
                      _navigateTo(
                          context,
                          const MyTripsPage(
                            showHistory: true,
                          ));
                    } else if (user?.isUniversityVerified == true) {
                      _navigateTo(
                          context,
                          const MyReservationsPage(
                            initialTab: 1,
                          ));
                    } else {
                      _showPlaceholder(context, 'History');
                    }
                  },
                ),
                _SidebarItem(
                  icon: Icons.forum_outlined,
                  label: 'Messages',
                  selected: selectedLabel == 'Messages',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'Messages' : null),
                  onTap: () => _navigateTo(context, const ConversationsPage()),
                ),
                _SidebarItem(
                  icon: Icons.support_agent_rounded,
                  label: 'Support',
                  selected: selectedLabel == 'Support',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'Support' : null),
                  onTap: () => _showPlaceholder(context, 'Support'),
                ),
                _SidebarItem(
                  icon: Icons.help_outline_rounded,
                  label: 'FAQ',
                  selected: selectedLabel == 'FAQ',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'FAQ' : null),
                  onTap: () => _showPlaceholder(context, 'FAQ'),
                ),
                _SidebarItem(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  selected: selectedLabel == 'Settings',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'Settings' : null),
                  onTap: () => _showPlaceholder(context, 'Settings'),
                ),
                _SidebarItem(
                  icon: Icons.school_rounded,
                  label: 'Edu',
                  selected: selectedLabel == 'Edu',
                  onHoverChanged: (h) =>
                      setState(() => _hoveredLabel = h ? 'Edu' : null),
                  onTap: () => _navigateTo(
                    context,
                    const UniversityVerificationPage(),
                  ),
                ),
              ],
            ),
          ),

          // Dedicated Passenger / Driver Mode Switch button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton(
                onPressed: authState.isLoading
                    ? null
                    : () {
                        if (!isPersistent) {
                          Navigator.of(context).pop();
                        }
                        widget.onSwitchMode();
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  isDriver
                      ? 'Switch to Passenger Mode'
                      : 'Switch to Driver Mode',
                  style: AppTypography.bodySm.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),

          // Disconnect button under Passenger / Driver Mode
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: authState.isLoading
                    ? null
                    : () => _confirmDisconnect(context, ref),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFB7185),
                  side: BorderSide(
                    color: const Color(0xFFFB7185).withValues(alpha: 0.55),
                  ),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  'Disconnect',
                  style: AppTypography.bodySm.copyWith(
                    color: const Color(0xFFFB7185),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final decoratedContent = Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/welcome_background.jpg'),
          fit: BoxFit.cover,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.surfaceContainerLow.withValues(alpha: 0.94),
              AppColors.surface.withValues(alpha: 0.88),
              AppColors.surfaceContainerLow.withValues(alpha: 0.96),
            ],
            stops: const [0.0, 0.48, 1.0],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: content,
      ),
    );

    if (isPersistent) {
      return Container(
        width: 300,
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(color: AppColors.surfaceStroke),
          ),
        ),
        child: decoratedContent,
      );
    }

    return Drawer(
      width: 292,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(24)),
        child: decoratedContent,
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onHoverChanged,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        onEnter: (_) => onHoverChanged(true),
        onExit: (_) => onHoverChanged(false),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: selected
                    ? LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.05),
                          AppColors.primary.withValues(alpha: 0.22),
                          AppColors.secondary.withValues(alpha: 0.55),
                        ],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      )
                    : null,
                color: selected ? null : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: selected
                    ? Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      )
                    : null,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.secondary.withValues(alpha: 0.25),
                          blurRadius: 14,
                          offset: const Offset(4, 0),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: AppTypography.bodyMd.copyWith(
                        color: Colors.white,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
