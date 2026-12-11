import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart'
    show Geolocator, PermissionDeniedException;
import 'package:maplibre/maplibre.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../university_verification/presentation/pages/university_verification_page.dart';
import '../../../driver/presentation/pages/driver_home_page.dart';
import '../../../maps/data/datasources/maps_remote_datasource.dart';
import '../../../maps/domain/entities/map_location.dart';
import '../../../maps/domain/entities/passenger_map_selection.dart';
import '../../../maps/presentation/pages/passenger_active_trips_page.dart';
import '../../../maps/presentation/pages/passenger_trip_discovery_map.dart';
import '../../../messaging/presentation/pages/conversations_page.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../vehicles/domain/vehicle.dart';
import '../../../vehicles/presentation/vehicle_form_page.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../trip_search/domain/entities/search_trips.dart';
import '../../../trip_search/domain/entities/trip_search_filter.dart';
import '../../../trip_search/presentation/pages/passenger_trip_details_page.dart';
import '../../../trip_search/presentation/pages/trip_search_page.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';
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
    final isVerified = user == null || user.isUniversityVerified == true;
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

class _PassengerDashboard extends ConsumerStatefulWidget {
  const _PassengerDashboard();

  @override
  ConsumerState<_PassengerDashboard> createState() =>
      _PassengerDashboardState();
}

class _PassengerDashboardState extends ConsumerState<_PassengerDashboard> {
  final _departureController = TextEditingController();
  final _destinationController = TextEditingController();

  MapController? _mapController;
  bool _hasInteractedWithMap = false;
  bool _departureManuallyEdited = false;
  MapLocation? _departureLocation;
  MapLocation? _destinationLocation;

  DateTime _selectedDate = DateTime.now();
  TimeOfDay? _selectedTime;
  int _passengers = 1;
  int _offerMad = 15;

  List<SearchTripResult> _recommendedTrips = const [];
  bool _loadingTrips = true;

  @override
  void initState() {
    super.initState();
    _loadRecommendedTrips();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final loc = ref.read(currentLocationProvider).valueOrNull;
      if (loc != null) {
        _syncDepartureWithGps(loc);
      }
    });
  }

  @override
  void dispose() {
    _departureController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _loadRecommendedTrips() async {
    try {
      final result = await ref
          .read(tripSearchRepositoryProvider)
          .search(const TripSearchFilter(page: 1, limit: 6));
      if (!mounted) return;
      setState(() {
        _recommendedTrips = result.items;
        _loadingTrips = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingTrips = false);
    }
  }

  void _syncDepartureWithGps(MapLocation location) {
    if (!_departureManuallyEdited) {
      _departureLocation = location;
      final formatted =
          '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}';
      if (_departureController.text != formatted) {
        _departureController.text = formatted;
      }
    }
    if (_mapController != null && !_hasInteractedWithMap) {
      _centerOnLocation(location);
    }
  }

  Future<void> _centerOnLocation(MapLocation location) async {
    await _mapController?.moveCamera(
      CameraUpdate.position(
        center: Geographic(lon: location.longitude, lat: location.latitude),
        zoom: 14.5,
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  void _swapLocations() {
    final temp = _departureController.text;
    setState(() {
      _departureManuallyEdited = true;
      _departureController.text = _destinationController.text;
      _destinationController.text = temp;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  void _openTripSearch({String? destinationOverride}) {
    if (destinationOverride != null) {
      _destinationController.text = destinationOverride;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TripSearchPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final rawName = user?.displayName?.trim() ?? '';
    final firstName =
        rawName.isNotEmpty ? rawName.split(RegExp(r'\s+')).first : 'Student';
    final initials = firstName.isNotEmpty ? firstName[0].toUpperCase() : 'S';

    final gps = ref.watch(currentLocationProvider);
    ref.listen<AsyncValue<MapLocation>>(currentLocationProvider, (_, next) {
      final loc = next.valueOrNull;
      if (loc != null) {
        _syncDepartureWithGps(loc);
      }
    });

    final reservationsAsync = ref.watch(myReservationsProvider);
    final reservations = reservationsAsync.valueOrNull ?? const <Reservation>[];
    final upcomingReservations = reservations
        .where((r) =>
            (r.status == ReservationStatus.pending && !r.expired) ||
            r.status == ReservationStatus.confirmed)
        .toList();

    final quickDestinations = <String>{
      for (final r in reservations)
        if (r.trip != null && r.trip!.destination.trim().isNotEmpty)
          r.trip!.destination.trim(),
      for (final t in _recommendedTrips)
        if (t.destination.trim().isNotEmpty) t.destination.trim(),
    }.take(6).toList();

    final recentSearches = reservations
        .where((r) => r.trip != null)
        .take(3)
        .map((r) => '${r.trip!.origin} → ${r.trip!.destination}')
        .toSet()
        .toList();

    final formattedDate =
        '${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        // 1. Header
        Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.primary.withValues(alpha: 0.30),
              backgroundImage: (user?.photoUrl?.trim().isNotEmpty ?? false)
                  ? NetworkImage(user!.photoUrl!.trim())
                  : null,
              child: (user?.photoUrl?.trim().isNotEmpty ?? false)
                  ? null
                  : Text(
                      initials,
                      style: AppTypography.headlineSm.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_greeting()}, $firstName',
                    style: AppTypography.headlineSm.copyWith(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Where are you heading today?',
                    style: AppTypography.bodySm.copyWith(
                      color: AppColors.inversePrimary.withValues(alpha: 0.80),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationsPage(),
                ),
              ),
              icon: Badge(
                isLabelVisible: upcomingReservations.isNotEmpty,
                label: Text('${upcomingReservations.length}'),
                child: const Icon(
                  Icons.notifications_outlined,
                  color: Colors.white,
                ),
              ),
              tooltip: 'Notifications',
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. Main Map Section (Priority Section)
        if (kIsWeb || Platform.isAndroid || Platform.isIOS)
          _buildMainMapSection(gps),
        const SizedBox(height: 16),

        Text('Find a campus ride',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        // 3. Ride Search Section
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF141026),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _HomeInputField(
                          controller: _departureController,
                          icon: Icons.my_location_rounded,
                          hint: 'Departure (GPS or enter address)',
                          onChanged: (_) => _departureManuallyEdited = true,
                        ),
                        const SizedBox(height: 10),
                        _HomeInputField(
                          controller: _destinationController,
                          icon: Icons.location_on_outlined,
                          hint: 'Destination',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: _swapLocations,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.10),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.swap_vert_rounded),
                    tooltip: 'Swap departure & destination',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _HomeFilterPill(
                      icon: Icons.calendar_today_outlined,
                      label: formattedDate,
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HomeFilterPill(
                      icon: Icons.access_time_rounded,
                      label: _selectedTime != null
                          ? _selectedTime!.format(context)
                          : 'Anytime',
                      onTap: _pickTime,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StepperPill(
                    icon: Icons.person_outline,
                    value: '$_passengers',
                    onDecrement: _passengers > 1
                        ? () => setState(() => _passengers--)
                        : null,
                    onIncrement: _passengers < 4
                        ? () => setState(() => _passengers++)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Proposed offer per passenger',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySm.copyWith(
                        color: AppColors.inversePrimary.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StepperPill(
                    icon: Icons.payments_outlined,
                    value: '$_offerMad MAD',
                    onDecrement: _offerMad > 5
                        ? () => setState(() => _offerMad--)
                        : null,
                    onIncrement: () => setState(() => _offerMad++),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton.icon(
                  onPressed: () => _openTripSearch(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: Text(
                    'Search Rides',
                    style: AppTypography.bodyMd.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 4. Quick Destinations (from real user/backend data)
        if (quickDestinations.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'Quick Destinations',
            style: AppTypography.headlineSm.copyWith(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: quickDestinations
                  .map(
                    (dest) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        avatar: const Icon(
                          Icons.place_outlined,
                          size: 16,
                          color: AppColors.inversePrimary,
                        ),
                        label: Text(
                          dest,
                          style: AppTypography.bodySm.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () =>
                            _openTripSearch(destinationOverride: dest),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],

        // 5. Upcoming Reservation (only when available)
        if (upcomingReservations.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'Upcoming Reservation',
            style: AppTypography.headlineSm.copyWith(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _UpcomingReservationCard(reservation: upcomingReservations.first),
        ],

        // 6. Recommended Rides (real trips from backend)
        const SizedBox(height: 18),
        Text(
          'Recommended Rides',
          style: AppTypography.headlineSm.copyWith(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (_loadingTrips)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_recommendedTrips.isEmpty)
          Text(
            'No upcoming rides available right now.',
            style: AppTypography.bodySm.copyWith(
              color: Colors.white.withValues(alpha: 0.70),
            ),
          )
        else
          ..._recommendedTrips.take(3).map(
                (trip) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RecommendedRideCard(
                    trip: trip,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PassengerTripDetailsPage(trip: trip),
                      ),
                    ),
                  ),
                ),
              ),

        // 7. Recent Searches & Popular Destinations (from backend data)
        if (recentSearches.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Recent Searches',
            style: AppTypography.headlineSm.copyWith(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...recentSearches.map(
            (route) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.history_rounded,
                color: AppColors.inversePrimary,
                size: 18,
              ),
              title: Text(
                route,
                style: AppTypography.bodySm.copyWith(color: Colors.white),
              ),
              onTap: () => _openTripSearch(),
            ),
          ),
        ],
        if (quickDestinations.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Popular Destinations',
            style: AppTypography.headlineSm.copyWith(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: quickDestinations
                .map(
                  (dest) => ActionChip(
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                    label: Text(
                      dest,
                      style: AppTypography.bodySm.copyWith(color: Colors.white),
                    ),
                    onPressed: () =>
                        _openTripSearch(destinationOverride: dest),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildMainMapSection(AsyncValue<MapLocation> gps) {
    final currentLocation = gps.valueOrNull;
    final initialCenter = currentLocation != null
        ? Geographic(
            lon: currentLocation.longitude,
            lat: currentLocation.latitude,
          )
        : const Geographic(lon: -9.5981, lat: 30.4278);

    return Container(
      height: 290,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Stack(
          children: [
            MapLibreMap(
              options: MapOptions(
                style: MapStyle.url(
                  'https://tiles.openfreemap.org/styles/liberty',
                ),
                initCamera: CameraUpdate.position(
                  center: initialCenter,
                  zoom: currentLocation != null ? 14.5 : 12.0,
                ),
              ),
              onMapCreated: (controller) {
                _mapController = controller;
                if (currentLocation != null && !_hasInteractedWithMap) {
                  _centerOnLocation(currentLocation);
                }
              },
              children: [
                if (_departureLocation != null || currentLocation != null)
                  WidgetLayer(
                    markers: [
                      if (_departureLocation != null || currentLocation != null)
                        Marker(
                          point: Geographic(
                            lon: (_departureLocation ?? currentLocation)!
                                .longitude,
                            lat: (_departureLocation ?? currentLocation)!
                                .latitude,
                          ),
                          size: const Size(44, 44),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF1D4ED8),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 2.5),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black38,
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.my_location,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      if (_destinationLocation != null)
                        Marker(
                          point: Geographic(
                            lon: _destinationLocation!.longitude,
                            lat: _destinationLocation!.latitude,
                          ),
                          size: const Size(44, 44),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFC3474D),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 2.5),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black38,
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.flag,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: FloatingActionButton.small(
                heroTag: 'home_recenter_gps',
                backgroundColor: const Color(0xFF141026),
                foregroundColor: Colors.white,
                onPressed: () {
                  _hasInteractedWithMap = false;
                  _departureManuallyEdited = false;
                  final loc = ref.read(currentLocationProvider).valueOrNull;
                  if (loc != null) {
                    _syncDepartureWithGps(loc);
                  } else {
                    ref.invalidate(currentLocationProvider);
                  }
                },
                tooltip: 'Recenter on my location',
                child: const Icon(Icons.my_location_rounded),
              ),
            ),
            if (gps.hasError)
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: Material(
                  color: const Color(0xFF141026).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_off_outlined,
                          color: Colors.amberAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            gps.error is LocationPermissionPermanentlyDeniedException
                                ? 'Location permission permanently denied. Enable it in settings.'
                                : gps.error is LocationServiceDisabledException
                                    ? 'GPS is off. Enable location services.'
                                    : 'Location unavailable. You can still search manually.',
                            style: AppTypography.bodySm.copyWith(
                              color: Colors.white,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            if (gps.error
                                is LocationPermissionPermanentlyDeniedException) {
                              await Geolocator.openAppSettings();
                            } else {
                              ref.invalidate(currentLocationProvider);
                            }
                          },
                          child: Text(
                            gps.error
                                    is LocationPermissionPermanentlyDeniedException
                                ? 'Settings'
                                : 'Retry',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
    );
  }
}

class _HomeInputField extends StatelessWidget {
  const _HomeInputField({
    required this.controller,
    required this.icon,
    required this.hint,
    this.onChanged,
  });

  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: AppTypography.bodyMd.copyWith(
          color: Colors.white,
          fontSize: 13.5,
        ),
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.transparent,
          hintText: hint,
          hintStyle: AppTypography.bodyMd.copyWith(
            color: AppColors.inversePrimary.withValues(alpha: 0.65),
            fontSize: 13.5,
          ),
          prefixIcon: Icon(icon, size: 18, color: AppColors.inversePrimary),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
        ),
      ),
    );
  }
}

class _HomeFilterPill extends StatelessWidget {
  const _HomeFilterPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: AppColors.inversePrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySm.copyWith(
                  color: Colors.white,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperPill extends StatelessWidget {
  const _StepperPill({
    required this.icon,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  final IconData icon;
  final String value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onDecrement,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.remove_rounded, size: 16, color: Colors.white),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              value,
              style: AppTypography.bodySm.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          InkWell(
            onTap: onIncrement,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.add_rounded, size: 16, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingReservationCard extends StatelessWidget {
  const _UpcomingReservationCard({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final trip = reservation.trip;
    final driverName = trip?.driver?.fullName?.trim() ?? 'Driver';
    final route = trip != null
        ? '${trip.origin} → ${trip.destination}'
        : 'Booked campus ride';
    final statusLabel = reservation.status.name.toUpperCase();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141026),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.directions_car_filled_rounded,
                color: AppColors.inversePrimary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  route,
                  style: AppTypography.bodyMd.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: AppTypography.bodySm.copyWith(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Driver: $driverName • ${reservation.seatsBooked} seat(s)',
            style: AppTypography.bodySm.copyWith(
              color: AppColors.inversePrimary.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MyReservationsPage(),
                ),
              ),
              child: const Text('View Details'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendedRideCard extends StatelessWidget {
  const _RecommendedRideCard({
    required this.trip,
    required this.onTap,
  });

  final SearchTripResult trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = trip.contributionDh != null
        ? '${trip.contributionDh} MAD'
        : 'Free';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF141026),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.route_rounded,
              color: AppColors.inversePrimary,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${trip.origin} → ${trip.destination}',
                    style: AppTypography.bodyMd.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${trip.availableSeats} seats left',
                    style: AppTypography.bodySm.copyWith(
                      color: AppColors.inversePrimary.withValues(alpha: 0.80),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              price,
              style: AppTypography.bodyMd.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
