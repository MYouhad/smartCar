import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../maps/data/datasources/maps_remote_datasource.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../trips/presentation/providers/trip_provider.dart';
import '../../../vehicles/presentation/vehicle_theme.dart';
import '../../data/driver_reservation_repository.dart';
import '../widgets/driver_avatar.dart';
import '../widgets/driver_confirmed_ride_banner.dart';
import 'driver_confirmed_ride_page.dart';

class DriverReservationRequestsPage extends StatelessWidget {
  const DriverReservationRequestsPage({
    super.key,
    this.repository,
    this.isPreview = false,
  });

  final DriverReservationRepository? repository;
  final bool isPreview;

  @override
  Widget build(BuildContext context) => Theme(
        data: driverTheme(),
        child: _RequestsScreen(repository: repository, isPreview: isPreview),
      );
}

class _RequestsScreen extends ConsumerStatefulWidget {
  const _RequestsScreen({required this.repository, required this.isPreview});

  final DriverReservationRepository? repository;
  final bool isPreview;

  @override
  ConsumerState<_RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<_RequestsScreen> {
  List<DriverReservationRequest> _pending = [];
  List<Map<String, dynamic>> _confirmed = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _processing = false;
  bool _dragging = false;
  bool _leaving = false;
  double _offset = 0;
  String? _message;

  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;
  bool _isCurrentRoute = true;
  bool _checkingConfirmed = false;
  Set<String>? _knownConfirmedIds;
  final Set<String> _quotedIds = {};
  final Set<String> _autoOpenedConfirmedIds = {};

  static const _swipeThreshold = 90.0;
  static const _exitDuration = Duration(milliseconds: 350);

  bool get _supportsLiveConfirmed =>
      !widget.isPreview && widget.repository is ApiDriverReservationRepository;

  @override
  void initState() {
    super.initState();
    if (widget.repository != null) _load();
    if (_supportsLiveConfirmed) {
      unawaited(_checkConfirmed(initial: true));
      _lifecycle = AppLifecycleListener(
        onResume: () {
          if (_isCurrentRoute && !_processing) {
            unawaited(_checkConfirmed());
          }
        },
      );
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_isCurrentRoute && !_processing) {
          unawaited(_checkConfirmed());
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasCurrent = _isCurrentRoute;
    _isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    if (!wasCurrent && _isCurrentRoute && _supportsLiveConfirmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_checkConfirmed());
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repository = widget.repository;
    if (repository == null) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final pending = await repository.listPending();
      if (mounted) setState(() => _pending = pending);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkConfirmed({
    bool initial = false,
    String? forceOpenReservationId,
  }) async {
    final repository = widget.repository;
    if (!_supportsLiveConfirmed ||
        repository is! ApiDriverReservationRepository ||
        _checkingConfirmed) {
      return;
    }
    _checkingConfirmed = true;
    try {
      final confirmedList = await repository.listConfirmed();
      if (!mounted) return;
      final ids = confirmedList
          .map((row) => row['id']?.toString())
          .whereType<String>()
          .toSet();
      final previousKnown = _knownConfirmedIds;
      _knownConfirmedIds = ids;

      Map<String, dynamic>? newlyConfirmed;
      if (forceOpenReservationId != null) {
        newlyConfirmed = confirmedList
            .where((row) => row['id']?.toString() == forceOpenReservationId)
            .firstOrNull;
      }
      newlyConfirmed ??= confirmedList.where((row) {
        final id = row['id']?.toString();
        if (id == null || _autoOpenedConfirmedIds.contains(id)) return false;
        if (_quotedIds.contains(id)) return true;
        return !initial &&
            previousKnown != null &&
            !previousKnown.contains(id);
      }).firstOrNull;

      setState(() => _confirmed = confirmedList);

      if (newlyConfirmed != null && _isCurrentRoute && mounted) {
        final id = newlyConfirmed['id'].toString();
        if (_autoOpenedConfirmedIds.add(id)) {
          _quotedIds.remove(id);
          ref.invalidate(myTripsProvider);
          await _openConfirmedRide(newlyConfirmed);
        }
      }
    } catch (_) {
      // Confirmed polling is best-effort and must not disrupt pending requests UI.
    } finally {
      _checkingConfirmed = false;
    }
  }

  Future<void> _openConfirmedRide(Map<String, dynamic> reservation) async {
    final repository = widget.repository;
    final id = reservation['id']?.toString();
    if (id == null || !mounted) return;
    _autoOpenedConfirmedIds.add(id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DriverConfirmedRidePage(
          reservationId: id,
          initialReservation: reservation,
          repository: repository is ApiDriverReservationRepository
              ? repository
              : null,
          isPreview: widget.isPreview,
        ),
      ),
    );
    if (mounted && _supportsLiveConfirmed) {
      unawaited(_load());
      unawaited(_checkConfirmed());
    }
  }

  void _resetDrag() {
    setState(() {
      _offset = 0;
      _dragging = false;
    });
  }

  void _finishDrag() {
    if (_processing) return;
    if (_offset.abs() < _swipeThreshold) {
      _resetDrag();
      return;
    }
    _decide(accept: _offset > 0);
  }

  Future<void> _decide({required bool accept}) async {
    final repository = widget.repository;
    if (repository == null || _processing || _pending.isEmpty) return;
    final request = _pending.first;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final exitDistance = MediaQuery.sizeOf(context).width + 120;
    setState(() {
      _processing = true;
      _dragging = false;
      _message = null;
      if (!accept) _offset = 0;
    });

    try {
      if (!accept) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Decline this request?'),
            content: Text('Request from ${request.passengerName}'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirm decline'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }

      if (accept &&
          request.offeredPrice != null &&
          repository is ApiDriverReservationRepository) {
        var quote = request.offeredPrice!;
        bool share = false;
        final price = await showDialog<num>(
            context: context,
            builder: (c) => StatefulBuilder(
                builder: (c, update) => AlertDialog(
                        scrollable: true,
                        title: const Text('Reply with a fare'),
                        content:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                              'Passenger offered ${request.offeredPrice} MAD per seat. They must confirm your reply.'),
                          TextFormField(
                              initialValue: '${request.offeredPrice}',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'Your price · MAD per seat'),
                              onChanged: (v) => update(() => quote =
                                  num.tryParse(v.replaceAll(',', '.')) ?? 0)),
                          CheckboxListTile(
                              value: share,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                  'Share my current position with this passenger for 1 minute'),
                              onChanged: (value) =>
                                  update(() => share = value == true)),
                        ]),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Back')),
                          FilledButton(
                              onPressed: quote > 0 &&
                                      quote <= 999999 &&
                                      quote ==
                                          num.parse(quote.toStringAsFixed(2))
                                  ? () => Navigator.pop(c, quote)
                                  : null,
                              child: const Text('Send offer'))
                        ])));
        if (price == null || !mounted) {
          if (mounted) setState(() => _offset = 0);
          return;
        }
        Map<String, double>? location;
        if (share) {
          final p = await MapsRemoteDataSource().getCurrentLocation();
          location = {'latitude': p.latitude, 'longitude': p.longitude};
        }
        await repository.quote(request.id, price, location: location);
        _quotedIds.add(request.id);
      } else {
        await repository.decide(
          request.id,
          accept
              ? DriverReservationStatus.accepted
              : DriverReservationStatus.rejected,
        );
      }
      if (!mounted) return;
      setState(() {
        _leaving = true;
        _offset = accept ? exitDistance : -exitDistance;
      });
      if (!reducedMotion) await Future<void>.delayed(_exitDuration);
      if (!mounted) return;
      setState(() {
        _pending = _pending.where((item) => item.id != request.id).toList();
        _message = accept
            ? '${request.passengerName} · offer sent'
            : '${request.passengerName} · request declined';
      });
      await _load();
      if (accept && _supportsLiveConfirmed) {
        unawaited(_checkConfirmed());
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            _message = 'Could not complete the action. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
          _leaving = false;
          _offset = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_supportsLiveConfirmed) {
      ref.listen<({String notificationId, String? reservationId})?>(
        confirmedRideSignalProvider,
        (previous, next) {
          if (next != null) {
            unawaited(_checkConfirmed(
              forceOpenReservationId: next.reservationId,
            ));
          }
        },
      );
    }
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      drawer: const AppDrawer(),
      backgroundColor: driverSurface,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  driverPageMargin, 24, driverPageMargin, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                          width: 42,
                          child: Navigator.canPop(context)
                              ? const BackButton(color: driverText)
                              : null),
                      Expanded(
                          child: Center(
                              child: DriverSectionHeader(
                        widget.repository != null &&
                                !_loading &&
                                !_loadFailed &&
                                _pending.isNotEmpty
                            ? 'Demandes (${_pending.length})'
                            : 'Demandes',
                      ))),
                      const SizedBox(width: 42, child: DrawerButton()),
                    ],
                  ),
                  if (widget.isPreview) const Text('Local preview · demo data'),
                  const SizedBox(height: 6),
                  if (_confirmed.isNotEmpty) ...[
                    DriverConfirmedRideBanner(
                      reservation: _confirmed.first,
                      totalConfirmed: _confirmed.length,
                      onTap: () => _openConfirmedRide(_confirmed.first),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_pending.isNotEmpty)
                    const DriverCard(
                      color: driverHighlight,
                      padding: 12,
                      child: Text('Swipe right to reply or left to decline'),
                    ),
                  const SizedBox(height: 18),
                  if (widget.repository == null)
                    const DriverCard(
                      child: Text(
                          'Requests will be available when reservations are connected.'),
                    )
                  else if (_loading || _loadFailed || _pending.isEmpty)
                    SizedBox(
                      height: 330,
                      child: Center(child: _placeholder(context)),
                    )
                  else ...[
                    _buildStack(reduced),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: _processing ? null : _showDetails,
                        child: const Text('View details'),
                      ),
                    ),
                  ],
                  if (_message case final message?) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(message, textAlign: TextAlign.center),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showDetails() {
    final request = _pending.first;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: AppColors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            driverPageMargin, 0, driverPageMargin, driverSectionGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Close details',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            _RequestCard(request: request, offset: 0, showFullDetails: true),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    if (_loading) return const CircularProgressIndicator();
    if (_loadFailed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DriverIconTile(Icons.cloud_off_outlined, size: 48),
          const SizedBox(height: 12),
          const Text('Demandes indisponibles'),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const DriverIconTile(Icons.inbox_outlined, size: 48),
        const SizedBox(height: 12),
        Text('You’re all caught up',
            style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 12),
        const Text('No pending requests'),
      ],
    );
  }

  Widget _buildStack(bool reduced) {
    final lastIndex = math.min(_pending.length, 3) - 1;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
            offset: Offset(0, 16 * (1 - progress)), child: child),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          for (var index = lastIndex; index >= 0; index--)
            if (index == 0)
              ConstrainedBox(
                key: ValueKey(_pending.first.id),
                constraints: const BoxConstraints(minHeight: 216),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: _processing
                      ? null
                      : (_) => setState(() => _dragging = true),
                  onHorizontalDragUpdate: _processing
                      ? null
                      : (event) => setState(() => _offset += event.delta.dx),
                  onHorizontalDragEnd:
                      _processing ? null : (_) => _finishDrag(),
                  onHorizontalDragCancel: _processing ? null : _resetDrag,
                  child: AnimatedContainer(
                    duration:
                        reduced || _dragging ? Duration.zero : _exitDuration,
                    curve: Curves.easeOutCubic,
                    transformAlignment: Alignment.center,
                    transform: Matrix4.translationValues(_offset, 0, 0)
                      ..rotateZ((_offset / 920).clamp(-.42, .42).toDouble()),
                    child: AnimatedOpacity(
                      duration: reduced ? Duration.zero : _exitDuration,
                      opacity: _leaving ? 0 : 1,
                      child: _RequestCard(
                        request: _pending.first,
                        offset: _offset,
                        actions: Row(children: [
                          Expanded(child: _actionButton(accept: false)),
                          const SizedBox(width: 12),
                          Expanded(child: _actionButton(accept: true)),
                        ]),
                      ),
                    ),
                  ),
                ),
              )
            else
              Positioned.fill(
                key: ValueKey(_pending[index].id),
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Transform.translate(
                      offset: Offset(0, index * 14.0),
                      child: Transform.scale(
                        scale: 1 - index * .05,
                        child: const _CardSurface(),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _actionButton({required bool accept}) {
    final onPressed = _processing ? null : () => _decide(accept: accept);
    return accept
        ? Tooltip(
            message: 'Accept request',
            child: FilledButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Reply'),
            ),
          )
        : Tooltip(
            message: 'Decline request',
            child: OutlinedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.close, size: 18),
              label: const Text('Decline'),
            ),
          );
  }
}

class _CardSurface extends StatelessWidget {
  const _CardSurface({this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(
      {required this.request,
      required this.offset,
      this.showFullDetails = false,
      this.actions});

  final Widget? actions;

  final DriverReservationRequest request;
  final double offset;
  final bool showFullDetails;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final departure = request.departureAt.toLocal();
    final date = localizations.formatCompactDate(departure);
    final time = localizations.formatTimeOfDay(
        TimeOfDay.fromDateTime(departure),
        alwaysUse24HourFormat: true);
    final contribution = request.contributionDh;
    final totalContribution = request.totalContributionDh;
    final name = request.passengerName.trim();
    final rating = request.rating;
    return _CardSurface(
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    DriverAvatar(
                      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      photoUrl: request.photoUrl,
                      size: 40,
                      background: driverHighlight,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: Theme.of(context).textTheme.titleMedium),
                        if (rating != null)
                          Text(NumberFormat('0.0', 'en_US').format(rating),
                              style: Theme.of(context).textTheme.bodySmall),
                      ],
                    )),
                  ],
                ),
                const Divider(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: _RequestField('Pickup', request.pickup,
                            showFullDetails: showFullDetails)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _RequestField('Departure', '$date · $time')),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _RequestField('Seats', '${request.seats}')),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _RequestField(
                        'Cash contribution total',
                        switch (totalContribution) {
                          null => 'Calculating',
                          0 => 'Free',
                          _ =>
                            '${totalContribution.toStringAsFixed(2)} DH estimated\n${contribution!.toStringAsFixed(2)} DH / person',
                        },
                      ),
                    ),
                  ],
                ),
                if (request.isUniversityVerified) ...[
                  const SizedBox(height: 8),
                  const _RequestBadge('University account verified',
                      verified: true),
                ],
                if (actions case final buttons?) ...[
                  const SizedBox(height: 8),
                  buttons,
                ],
              ],
            ),
          ),
          if (offset != 0)
            Positioned(
              left: offset > 0 ? 18 : null,
              right: offset < 0 ? 18 : null,
              top: 18,
              child: Opacity(
                opacity: (offset.abs() / 90).clamp(0, 1).toDouble(),
                child: Transform.rotate(
                  angle: offset > 0 ? -.17 : .17,
                  child: _RequestBadge(
                    offset > 0 ? 'Accept' : 'Decline',
                    color: offset > 0 ? driverAccent : driverError,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RequestField extends StatelessWidget {
  const _RequestField(this.label, this.value, {this.showFullDetails = false});

  final bool showFullDetails;

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(value,
              maxLines: showFullDetails ? null : 2,
              overflow: showFullDetails ? null : TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge),
        ],
      );
}

class _RequestBadge extends StatelessWidget {
  const _RequestBadge(this.label,
      {this.color = driverAccent, this.verified = false});

  final String label;
  final Color color;
  final bool verified;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color == driverAccent
              ? AppColors.primaryFixed
              : AppColors.errorContainer,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: color == driverAccent ? driverHighlight : color),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (verified)
              const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.check, size: 14, color: driverAccent)),
            Flexible(
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: color))),
          ]),
        ),
      );
}
