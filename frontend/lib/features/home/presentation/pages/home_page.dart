import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../university_verification/presentation/pages/university_verification_page.dart';
import '../../../driver/presentation/pages/driver_home_page.dart';
import '../../../maps/presentation/pages/passenger_active_trips_page.dart';
import '../../../messaging/presentation/pages/conversations_page.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../vehicles/domain/vehicle.dart';
import '../../../vehicles/presentation/vehicle_form_page.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../trip_search/presentation/pages/trip_search_page.dart';
import '../../../driver/data/driver_reservation_repository.dart';
import '../widgets/smartcar_sidebar.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _gateDialogOpen = false;
  bool _openingDriver = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(authProvider.notifier).refreshProfile();
      if (mounted) _checkVerificationGate();
    });
  }

  Future<void> _disconnect() async {
    await ref.read(authProvider.notifier).signOut();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const OnboardingPage()),
      (_) => false,
    );
  }

  Future<void> _checkVerificationGate() async {
    final user = ref.read(authProvider).user;
    if (!mounted ||
        user == null ||
        user.isUniversityVerified ||
        _gateDialogOpen) {
      return;
    }
    _gateDialogOpen = true;
    final status = user.verificationStatus.toUpperCase();
    final isPending = status == 'PENDING';
    final isRejected = status == 'REJECTED' || status == 'DECLINED';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(
            isPending
                ? 'Account under review'
                : isRejected
                    ? 'Verification declined'
                    : 'Verification required',
          ),
          content: Text(
            isPending
                ? 'Your verification request has been submitted. Our support team is reviewing it. You will be able to access SmartCar after approval.'
                : isRejected
                    ? 'Your verification request was declined. Update your information and submit a new request.'
                    : 'Verify your university identity to access SmartCar features.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _disconnect();
              },
              child: const Text('Sign out'),
            ),
            if (isPending)
              FilledButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await ref.read(authProvider.notifier).refreshProfile();
                  _gateDialogOpen = false;
                  if (mounted) _checkVerificationGate();
                },
                child: const Text('Refresh'),
              )
            else
              FilledButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await _verifyUniversity();
                  await ref.read(authProvider.notifier).refreshProfile();
                  _gateDialogOpen = false;
                  if (mounted) _checkVerificationGate();
                },
                child: Text(
                    isRejected ? 'Update my information' : 'Verify my account'),
              ),
          ],
        ),
      ),
    );
    _gateDialogOpen = false;
  }

  Future<void> _verifyUniversity() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const UniversityVerificationPage(),
      ),
    );
  }

  Future<void> _applyMode(String mode, String successMessage) async {
    final success = await ref.read(authProvider.notifier).switchMode(mode);
    if (!mounted) return;
    final message = success
        ? successMessage
        : ref.read(authProvider).errorMessage ?? 'Unable to switch mode.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? null : AppColors.error,
      ),
    );
  }

  Future<void> _switchMode() async {
    final user = ref.read(authProvider).user;
    if (user == null || _openingDriver) return;

    if (user.activeMode == 'DRIVER') {
      await _applyMode('PASSENGER', 'Passenger Mode activated');
      return;
    }

    if (!user.isUniversityVerified) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('University verification required'),
          content: const Text(
            'Verify your university email before activating Driver Mode.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _verifyUniversity();
              },
              child: const Text('Verify university'),
            ),
          ],
        ),
      );
      return;
    }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    bool sameAccount() => mounted && ref.read(authProvider).user?.id == user.id;
    setState(() => _openingDriver = true);
    try {
      final vehicles = await ref.read(vehicleRepositoryProvider).list();
      if (!sameAccount()) return;
      final vehicle = vehicles.firstOrNull ??
          await navigator.push<Vehicle>(MaterialPageRoute(
            builder: (_) => VehicleFormPage(documentAccountCheck: sameAccount),
          ));
      if (!sameAccount() || vehicle == null) return;
      if (user.role == 'DRIVER' && user.driverProfile != null) {
        await _applyMode('DRIVER', 'Driver Mode activated');
        return;
      }
      final success = await ref.read(authProvider.notifier).activateDriver({
        'vehicleId': vehicle.id,
      });
      if (sameAccount() && !success) {
        messenger.showSnackBar(SnackBar(
          content: Text(ref.read(authProvider).errorMessage ??
              'Could not activate this feature. Please try again.'),
        ));
      }
    } catch (_) {
      if (sameAccount()) {
        messenger.showSnackBar(const SnackBar(
          content: Text('Could not check your vehicles. Please try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _openingDriver = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final isVerified = user?.isUniversityVerified == true;
    final isDriver = user?.activeMode == 'DRIVER';
    final isWideScreen = MediaQuery.sizeOf(context).width >= 900;
    final bodyContent = !isVerified
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded,
                            size: 48, color: AppColors.primary),
                        const SizedBox(height: 16),
                        Text(
                          user?.verificationStatus == 'PENDING'
                              ? 'Account awaiting verification'
                              : 'University verification required',
                          style: AppTypography.headlineSm,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          user?.verificationStatus == 'PENDING'
                              ? 'Our support team is reviewing your application. SmartCar features will be available after approval.'
                              : 'Verify your account to access SmartCar features.',
                          style: AppTypography.bodyMd,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        if (user?.verificationStatus != 'PENDING')
                          FilledButton.icon(
                            onPressed: _verifyUniversity,
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text('Verify my account'),
                          ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _disconnect,
                          icon: const Icon(Icons.logout),
                          label: const Text('Sign out'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          )
        : isDriver
            ? DriverHomePage(
                key: ValueKey(user!.id),
                driverName: user.displayName,
                driverPhotoUrl: user.photoUrl,
                reservationRepository:
                    ref.watch(apiDriverReservationRepositoryProvider),
              )
            : const _PassengerDashboard();

    return Scaffold(
      backgroundColor: const Color(0xFF090710),
      extendBodyBehindAppBar: true,
      drawer: (!isVerified || isWideScreen)
          ? null
          : SmartCarSidebar(
              selectedLabel: 'profile',
              onSwitchMode: _switchMode,
            ),
      appBar: AppBar(
        bottom: _openingDriver
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
        automaticallyImplyLeading: !isWideScreen,
        centerTitle: true,
        foregroundColor: Colors.white,
        title: Text(
          isDriver ? 'Driver Dashboard' : 'Passenger Dashboard',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
        actions: [
          if (isVerified)
            IconButton(
              tooltip: 'Notifications',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsPage(),
                  ),
                );
              },
              icon: const Icon(Icons.notifications_outlined),
            ),
        ],
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF241142),
              Color(0xFF090710),
              Color(0xFF090710),
              Color(0xFF2E1459),
            ],
            stops: [0.0, 0.28, 0.72, 1.0],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: isWideScreen
              ? Row(
                  children: [
                    SmartCarSidebar(
                      selectedLabel: 'profile',
                      isPersistent: true,
                      onSwitchMode: _switchMode,
                    ),
                    Expanded(child: bodyContent),
                  ],
                )
              : bodyContent,
        ),
      ),
    );
  }
}

class _PassengerDashboard extends StatelessWidget {
  const _PassengerDashboard();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'Where are you going?',
          style: AppTypography.headlineLg.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 6),
        Text(
          'Smart-matched campus rides with direct cash payment.',
          style: AppTypography.bodyMd.copyWith(color: const Color(0xFFBDB8D9)),
        ),
        const SizedBox(height: 18),

        // inDrive-inspired "Where to?" search entry card
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const TripSearchPage(),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF17132B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF342D5C)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Pickup point or campus',
                      style: AppTypography.bodyMd
                          .copyWith(color: const Color(0xFFD6D2EE)),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 4, bottom: 4),
                  child: SizedBox(
                    height: 14,
                    child: VerticalDivider(
                      width: 2,
                      thickness: 1.5,
                      color: Color(0xFF4B437A),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Search destination & date...',
                        style: AppTypography.labelMd
                            .copyWith(color: Colors.white),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFB4F14E),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_rounded,
                              size: 16, color: Color(0xFF090710)),
                          const SizedBox(width: 4),
                          Text(
                            'Find',
                            style: AppTypography.labelSm.copyWith(
                              color: const Color(0xFF090710),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Active trip live tracking banner
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const PassengerActiveTripsPage(),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF282058), Color(0xFF1A1538)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF42387A)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0x2622C55E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.my_location_rounded,
                      color: Color(0xFF22C55E)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live Ride Tracking',
                        style:
                            AppTypography.labelMd.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Track your driver in real time on the map',
                        style: AppTypography.bodySm
                            .copyWith(color: const Color(0xFFBDB8D9)),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white70),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Quick action tiles
        Row(
          children: [
            Expanded(
              child: _PassengerQuickTile(
                icon: Icons.confirmation_number_outlined,
                title: 'My Rides',
                subtitle: 'Upcoming & history',
                accent: const Color(0xFF8C8CF5),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const MyReservationsPage(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PassengerQuickTile(
                icon: Icons.forum_outlined,
                title: 'Messages',
                subtitle: 'Chat with drivers',
                accent: const Color(0xFFB4F14E),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ConversationsPage(),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF141122),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF2A2447)),
          ),
          child: Row(
            children: [
              const Icon(Icons.payments_outlined,
                  size: 18, color: Color(0xFFB4F14E)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Cash-only rides · Pay your driver directly after the trip.',
                  style: AppTypography.bodySm
                      .copyWith(color: const Color(0xFFD6D2EE)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PassengerQuickTile extends StatelessWidget {
  const _PassengerQuickTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF17132B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF2E284D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 22),
            ),
            const SizedBox(height: 12),
            Text(title,
                style: AppTypography.labelMd.copyWith(color: Colors.white)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: AppTypography.bodySm
                    .copyWith(color: const Color(0xFFA7A1C4))),
          ],
        ),
      ),
    );
  }
}
