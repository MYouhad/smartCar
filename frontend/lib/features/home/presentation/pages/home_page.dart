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
      padding: const EdgeInsets.all(20),
      children: [
        Text('Find a campus ride', style: AppTypography.headlineLg),
        const SizedBox(height: 8),
        Text(
          'Browse trips, reserve seats and manage your ride history.',
          style: AppTypography.bodyMd,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const PassengerActiveTripsPage(),
          )),
          icon: const Icon(Icons.location_on_outlined),
          label: const Text('Track an active booked trip'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const MyReservationsPage(),
                )),
                icon: const Icon(Icons.bookmark_border_rounded),
                label: const Text('My reservations'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const ConversationsPage(),
                )),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Messages'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.route_rounded, color: AppColors.brandIndigo),
              const SizedBox(height: 12),
              const Text(
                  'Search published campus trips by route, date, time and seats.'),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const TripSearchPage()),
                  );
                },
                icon: const Icon(Icons.search_rounded),
                label: const Text('Find a trip'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
