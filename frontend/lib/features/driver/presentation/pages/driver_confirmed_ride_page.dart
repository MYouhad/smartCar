import '../../../../app/theme/app_colors.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../home/presentation/widgets/app_drawer.dart';
import '../../../messaging/domain/entities/conversation.dart';
import '../../../messaging/presentation/pages/chat_page.dart';
import '../../../messaging/presentation/providers/messaging_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../trips/domain/entities/publish_trip.dart';
import '../../../trips/domain/entities/trip.dart';
import '../../../trips/presentation/pages/trip_details_page.dart';
import '../../../trips/presentation/providers/trip_provider.dart';
import '../../../trips/presentation/trip_api_error.dart';
import '../../data/driver_reservation_repository.dart';

// Dark Purple Palette (strictly dark violet background, dark purple cards,
// luminous mauve accents, and white text).
const _bgDeep = AppColors.surface;
const _bgBase = AppColors.surfaceContainerLowest;
const _bgBottom = AppColors.surfaceDim;
const _cardDark = AppColors.surfaceContainerLow;
const _cardRaised = AppColors.surfaceContainerHigh;
const _accentPurple = AppColors.primary;
const _accentGlow = AppColors.secondary;
const _lavender = AppColors.inversePrimary;
const _mutedText = AppColors.onSurfaceVariant;
const _borderPurple = AppColors.outlineVariant;
const _verifiedGreen = Color(0xFF22C55E);

/// Driver-side "Trajet confirmé" screen shown when a passenger accepts the
/// driver's proposition or confirms a reservation.
class DriverConfirmedRidePage extends ConsumerStatefulWidget {
  const DriverConfirmedRidePage({
    super.key,
    required this.reservationId,
    this.initialReservation,
    this.repository,
    this.isPreview = false,
    this.onChat,
    this.onSendQuickMessage,
    this.onOpenTrip,
    this.onStartTrip,
  });

  final String reservationId;
  final Map<String, dynamic>? initialReservation;
  final ApiDriverReservationRepository? repository;
  final bool isPreview;
  final VoidCallback? onChat;
  final Future<void> Function(String text)? onSendQuickMessage;
  final Future<void> Function(Trip trip)? onOpenTrip;
  final Future<Trip> Function(String tripId)? onStartTrip;

  @override
  ConsumerState<DriverConfirmedRidePage> createState() =>
      _DriverConfirmedRidePageState();
}

class _DriverConfirmedRidePageState
    extends ConsumerState<DriverConfirmedRidePage> {
  final _quickMessageController = TextEditingController(
    text: 'Bonjour, votre trajet est confirmé !',
  );

  Map<String, dynamic>? _reservation;
  ({double averageRating, int reviewCount})? _reviewSummary;
  bool _loading = true;
  bool _refreshing = false;
  bool _openingChat = false;
  bool _sendingMessage = false;
  bool _startingTrip = false;
  bool _openingTrip = false;
  String? _error;
  Timer? _pollTimer;
  Timer? _departureTimer;
  bool _isCurrentRoute = true;

  ApiDriverReservationRepository? get _apiRepo {
    if (widget.repository != null) return widget.repository;
    if (widget.isPreview) return null;
    final repo = ref.read(apiDriverReservationRepositoryProvider);
    return repo is ApiDriverReservationRepository ? repo : null;
  }

  @override
  void initState() {
    super.initState();
    _reservation = widget.initialReservation;
    _loading = _reservation == null;
    if (_reservation != null) {
      _scheduleDepartureRefresh();
    }
    if (!widget.isPreview) {
      unawaited(_load(initial: _reservation == null));
      _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (_isCurrentRoute && !_refreshing && !_startingTrip) {
          unawaited(_load(silent: true));
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasCurrent = _isCurrentRoute;
    _isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    if (!wasCurrent && _isCurrentRoute && !widget.isPreview) {
      unawaited(_load(silent: true));
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _departureTimer?.cancel();
    _quickMessageController.dispose();
    super.dispose();
  }

  void _scheduleDepartureRefresh() {
    _departureTimer?.cancel();
    final departureAt = _departureDateTime;
    if (departureAt == null) return;
    final now = DateTime.now();
    if (departureAt.isAfter(now)) {
      _departureTimer =
          Timer(departureAt.difference(now) + const Duration(seconds: 1), () {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _load({bool initial = false, bool silent = false}) async {
    final repo = _apiRepo;
    if (repo == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (_refreshing) return;
    _refreshing = true;
    if (initial && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final latest = await repo.getReservation(widget.reservationId);
      if (!mounted) return;
      final passengerId = (latest['passenger'] as Map?)?['id']?.toString() ??
          latest['passengerId']?.toString();
      ({double averageRating, int reviewCount})? summary = _reviewSummary;
      if (passengerId != null && passengerId.isNotEmpty) {
        summary = await repo.getUserReviewSummary(passengerId) ?? summary;
      }
      if (!mounted) return;
      setState(() {
        _reservation = latest;
        _reviewSummary = summary;
        _loading = false;
        _error = null;
      });
      _scheduleDepartureRefresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent || _reservation == null) {
          _error =
              'Impossible de charger les détails du trajet confirmé. Vérifiez votre connexion.';
        }
      });
    } finally {
      _refreshing = false;
    }
  }

  Map<String, dynamic> get _r => _reservation ?? const {};
  Map<String, dynamic> get _trip =>
      (_r['trip'] as Map?)?.cast<String, dynamic>() ?? const {};
  Map<String, dynamic> get _passenger =>
      (_r['passenger'] as Map?)?.cast<String, dynamic>() ?? const {};
  Map<String, dynamic>? get _vehicle =>
      (_trip['vehicle'] as Map?)?.cast<String, dynamic>();

  String get _passengerName {
    final raw = (_passenger['fullName'] as String?)?.trim() ?? '';
    return raw.isEmpty ? 'Passager' : raw;
  }

  String? get _passengerPhoto {
    for (final key in const ['photoUrl', 'profilePhotoUrl', 'photo']) {
      final value = _passenger[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  String? get _passengerUniversity {
    final raw = (_passenger['university'] as String?)?.trim();
    return raw == null || raw.isEmpty ? null : raw;
  }

  bool get _passengerVerified => _passenger['universityVerified'] == true;

  String? get _passengerPhone {
    for (final key in const ['phone', 'phoneNumber']) {
      final value = _passenger[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  String get _pickup =>
      (_r['pickup_address'] as String?)?.trim().isNotEmpty == true
          ? (_r['pickup_address'] as String).trim()
          : (_trip['origin'] as String? ?? 'Point de départ');

  String get _destination =>
      (_r['destination_address'] as String?)?.trim().isNotEmpty == true
          ? (_r['destination_address'] as String).trim()
          : (_trip['destination'] as String? ?? 'Destination');

  DateTime? get _departureDateTime {
    final raw = _trip['departureAt']?.toString();
    return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
  }

  String get _departureLabel {
    final dt = _departureDateTime;
    if (dt == null) return 'Horaire non précisé';
    return DateFormat('dd/MM/yyyy · HH:mm').format(dt);
  }

  int get _seatsBooked => (_r['seatsBooked'] as num?)?.toInt() ?? 1;

  double? get _acceptedPerSeat => (_r['accepted_price'] as num?)?.toDouble();

  double get _effectivePerSeat =>
      _acceptedPerSeat ?? ((_trip['contributionDh'] as num?)?.toDouble() ?? 0);

  double get _totalContribution => _effectivePerSeat * _seatsBooked;

  String get _reference {
    final id = _r['id']?.toString() ?? widget.reservationId;
    return id.split('-').first.toUpperCase();
  }

  String get _tripStatusRaw =>
      (_trip['status'] as String? ?? 'published').toLowerCase();

  bool get _canStartTrip {
    final dt = _departureDateTime;
    return _tripStatusRaw == 'published' &&
        (dt == null || !dt.isAfter(DateTime.now()));
  }

  bool get _isProposalAccepted =>
      _acceptedPerSeat != null || _r['driver_price'] != null;

  TextStyle _type(double size, {bool bold = false, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        height: 1.35,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        color: color ?? Colors.white,
      );

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          backgroundColor: _cardRaised,
          content: Text(text, style: const TextStyle(color: Colors.white)),
        ),
      );
  }

  Trip _fallbackTripEntity() {
    final status = switch (_tripStatusRaw) {
      'in_progress' => TripStatus.inProgress,
      'completed' => TripStatus.completed,
      'cancelled' => TripStatus.cancelled,
      _ => TripStatus.published,
    };
    return Trip(
      id: _trip['id']?.toString() ?? _r['tripId']?.toString() ?? '',
      status: status,
      confirmedPassengerNames: [_passengerName],
      availableSeats: (_trip['availableSeats'] as num?)?.toInt(),
      details: PublishTrip(
        origin: _trip['origin']?.toString() ?? _pickup,
        destination: _trip['destination']?.toString() ?? _destination,
        departureAt: _departureDateTime ?? DateTime.now(),
        vehicleId: _vehicle?['id']?.toString() ?? '',
        seats: (_trip['seats'] as num?)?.toInt() ?? _seatsBooked,
        contributionDh: (_trip['contributionDh'] as num?)?.toDouble(),
        routeDistanceKm: (_trip['routeDistanceKm'] as num?)?.toDouble(),
        vehicleCategory: _trip['vehicleCategory']?.toString(),
        fuelType: _trip['fuelType']?.toString(),
        fuelPriceDh: (_trip['fuelPriceDh'] as num?)?.toDouble(),
        fuelConsumptionLPer100Km:
            (_trip['fuelConsumptionLPer100Km'] as num?)?.toDouble(),
        estimatedTotalCostDh:
            (_trip['estimatedTotalCostDh'] as num?)?.toDouble(),
        confirmedPassengerCount:
            (_trip['confirmedPassengerCount'] as num?)?.toInt() ?? 1,
        totalOccupants: (_trip['totalOccupants'] as num?)?.toInt() ?? 2,
        pricingHistory: (_trip['pricingHistory'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            const [],
      ),
    );
  }

  Future<Conversation> _resolveConversation() async {
    final bookingId = _r['id']?.toString() ?? widget.reservationId;
    final items = await ref.refresh(conversationsProvider.future);
    return items.firstWhere(
      (item) => item.reservationId == bookingId,
    );
  }

  Future<void> _openChat() async {
    if (widget.onChat != null) {
      widget.onChat!();
      return;
    }
    if (_openingChat) return;
    setState(() => _openingChat = true);
    try {
      final thread = await _resolveConversation();
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(conversation: thread),
        ),
      );
    } catch (_) {
      _toast('La messagerie est indisponible pour le moment.');
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _sendQuickMessage() async {
    final text = _quickMessageController.text.trim();
    if (_sendingMessage || text.isEmpty) return;
    setState(() => _sendingMessage = true);
    try {
      if (widget.onSendQuickMessage != null) {
        await widget.onSendQuickMessage!(text);
      } else {
        final thread = await _resolveConversation();
        if (!mounted) return;
        await ref.read(messageActionsProvider).send(thread, text);
      }
      if (mounted) {
        _quickMessageController.clear();
        _toast('Message envoyé à $_passengerName.');
      }
    } catch (_) {
      _toast('Envoi impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _sendingMessage = false);
    }
  }

  Future<void> _callPassenger() async {
    final phone = _passengerPhone;
    if (phone == null) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _cardDark,
        title: Text('Contacter $_passengerName', style: _type(18, bold: true)),
        content: SelectableText(phone,
            style: _type(17, bold: true, color: _lavender)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Fermer', style: TextStyle(color: _mutedText)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _accentPurple),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: phone));
              if (c.mounted) Navigator.pop(c);
              _toast('Numéro copié.');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copier le numéro'),
          ),
        ],
      ),
    );
  }

  Future<void> _openTripDetails() async {
    if (_openingTrip) return;
    final tripId = _trip['id']?.toString() ?? _r['tripId']?.toString();
    if (tripId == null || tripId.isEmpty) return;
    setState(() => _openingTrip = true);
    try {
      Trip tripEntity;
      if (widget.isPreview) {
        tripEntity = _fallbackTripEntity();
      } else {
        try {
          tripEntity = await ref.read(tripRepositoryProvider).getById(tripId);
        } catch (_) {
          tripEntity = _fallbackTripEntity();
        }
      }
      if (!mounted) return;
      if (widget.onOpenTrip != null) {
        await widget.onOpenTrip!(tripEntity);
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => TripDetailsPage(
              trip: tripEntity,
              isPreview: widget.isPreview,
              backTooltip: 'Retour au trajet confirmé',
            ),
          ),
        );
      }
      if (mounted && !widget.isPreview) {
        unawaited(_load(silent: true));
      }
    } finally {
      if (mounted) setState(() => _openingTrip = false);
    }
  }

  Future<void> _startTrip() async {
    if (_startingTrip) return;
    final tripId = _trip['id']?.toString() ?? _r['tripId']?.toString();
    if (tripId == null || tripId.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _cardDark,
        title: Text('Démarrer le trajet ?', style: _type(18, bold: true)),
        content: Text(
          'Les passagers confirmés seront notifiés que le trajet est en cours.',
          style: _type(13.5, color: _mutedText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Retour', style: TextStyle(color: _mutedText)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accentPurple),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirmer le départ'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _startingTrip = true);
    try {
      final updatedTrip = widget.onStartTrip != null
          ? await widget.onStartTrip!(tripId)
          : await ref.read(tripRepositoryProvider).start(tripId);
      if (!mounted) return;
      ref.invalidate(myTripsProvider);
      await _load(silent: true);
      if (!mounted) return;
      if (widget.onOpenTrip != null) {
        await widget.onOpenTrip!(updatedTrip);
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => TripDetailsPage(
              trip: updatedTrip,
              isPreview: widget.isPreview,
              backTooltip: 'Retour au trajet confirmé',
            ),
          ),
        );
      }
    } catch (error) {
      _toast(tripApiErrorMessage(
        error,
        'Impossible de démarrer le trajet pour le moment.',
      ));
    } finally {
      if (mounted) setState(() => _startingTrip = false);
    }
  }

  Future<void> _shareSummary() async {
    final summary =
        'SmartCar · Trajet #$_reference\nPassager : $_passengerName\n$_pickup → $_destination\n$_departureLabel\n$_seatsBooked place(s) · ${_totalContribution.toStringAsFixed(2)} DH';
    final copied = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _cardDark,
        title: Text('Résumé du trajet confirmé', style: _type(18, bold: true)),
        content: SelectableText(summary, style: _type(13.5, color: _mutedText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Fermer', style: TextStyle(color: _mutedText)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accentPurple),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Copier'),
          ),
        ],
      ),
    );
    if (copied == true) {
      await Clipboard.setData(ClipboardData(text: summary));
      _toast('Résumé copié.');
    }
  }

  Widget _card(Widget child, {EdgeInsetsGeometry? padding}) => Container(
        padding: padding ?? const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _cardDark,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _borderPurple),
          boxShadow: [
            BoxShadow(
              color: _accentPurple.withValues(alpha: 0.14),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: child,
      );

  Widget _innerBox(Widget child, {EdgeInsetsGeometry? padding}) => Container(
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _bgBase,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _borderPurple.withValues(alpha: 0.75)),
        ),
        child: child,
      );

  Widget _passengerAvatar() {
    final photo = _passengerPhoto;
    final initial = _passengerName.characters.first.toUpperCase();
    ImageProvider? imageProvider;
    if (photo != null) {
      if (photo.startsWith('data:')) {
        try {
          final Uint8List bytes = base64Decode(photo.split(',').last);
          imageProvider = MemoryImage(bytes);
        } catch (_) {}
      } else {
        final uri = Uri.tryParse(photo);
        if (uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.isNotEmpty) {
          imageProvider = NetworkImage(photo);
        }
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _cardRaised,
            border: Border.all(color: _accentGlow, width: 1.8),
            image: imageProvider != null
                ? DecorationImage(image: imageProvider, fit: BoxFit.cover)
                : null,
          ),
          alignment: Alignment.center,
          child: imageProvider == null
              ? Text(initial, style: _type(22, bold: true, color: _lavender))
              : null,
        ),
        if (_passengerVerified)
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              decoration: const BoxDecoration(
                color: _cardDark,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(1.5),
              child: const Icon(
                Icons.verified,
                size: 20,
                color: _lavender,
                semanticLabel: 'Passager vérifié',
              ),
            ),
          ),
      ],
    );
  }

  Widget _headerSection() {
    final badgeText = _isProposalAccepted
        ? 'Proposition acceptée par le passager'
        : 'Réservation confirmée';
    final subtitle = _isProposalAccepted
        ? '$_passengerName a accepté votre proposition de ${_acceptedPerSeat != null ? _acceptedPerSeat!.toStringAsFixed(2) : _effectivePerSeat.toStringAsFixed(2)} DH / place.'
        : '$_passengerName a confirmé sa place pour ce trajet.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: _cardDark,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _accentGlow.withValues(alpha: 0.55)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_rounded,
                  size: 16, color: _lavender),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  badgeText,
                  style: _type(12, bold: true, color: _lavender),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            'Votre trajet est confirmé !',
            style: _type(23, bold: true),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: _type(13.5, color: _mutedText),
        ),
      ],
    );
  }

  Widget _passengerCard() {
    final summary = _reviewSummary;
    final ratingLabel = summary != null && summary.reviewCount > 0
        ? '★ ${summary.averageRating.toStringAsFixed(1)} (${summary.reviewCount} avis)'
        : 'Pas encore noté';
    final vehicle = _vehicle;
    final vehicleTitle = vehicle == null
        ? null
        : [vehicle['make'], vehicle['model'], vehicle['color']]
            .whereType<String>()
            .where((s) => s.trim().isNotEmpty)
            .join(' • ');
    final plate = vehicle?['registrationNumber']?.toString();
    final phone = _passengerPhone;

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _passengerAvatar(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_passengerName, style: _type(18, bold: true)),
                    const SizedBox(height: 2),
                    Text(
                      ratingLabel,
                      style: _type(12.5, bold: true, color: _lavender),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _passengerUniversity ?? 'Université non renseignée',
                      style: _type(12.5, color: _mutedText),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _passengerVerified
                              ? Icons.verified_user_outlined
                              : Icons.info_outline,
                          size: 14,
                          color: _passengerVerified ? _lavender : _mutedText,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            _passengerVerified
                                ? 'Université vérifiée'
                                : 'Statut non vérifié',
                            style: _type(
                              11.5,
                              bold: _passengerVerified,
                              color:
                                  _passengerVerified ? _lavender : _mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _innerBox(
            Row(
              children: [
                Icon(
                  vehicle != null
                      ? Icons.directions_car_outlined
                      : Icons.airline_seat_recline_normal_outlined,
                  color: _lavender,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vehicleTitle?.isNotEmpty == true
                            ? vehicleTitle!
                            : 'Places confirmées pour ce passager',
                        style: _type(13, bold: true),
                      ),
                      if (plate != null && plate.isNotEmpty)
                        SelectableText(
                          plate,
                          style: _type(13.5, bold: true, color: _lavender),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _accentPurple.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                    border:
                        Border.all(color: _accentGlow.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    '$_seatsBooked place${_seatsBooked > 1 ? 's' : ''}',
                    style: _type(12, bold: true, color: _lavender),
                  ),
                ),
              ],
            ),
            padding: const EdgeInsets.all(12),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: phone != null ? Colors.white : _mutedText,
                    disabledForegroundColor: _mutedText.withValues(alpha: 0.55),
                    backgroundColor: _cardRaised.withValues(alpha: 0.45),
                    side: BorderSide(
                      color: phone != null ? _accentGlow : _borderPurple,
                    ),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: phone != null ? _callPassenger : null,
                  icon: const Icon(Icons.phone_outlined, size: 18),
                  label: const Text('Appeler'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accentGlow, _accentPurple],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: _accentGlow.withValues(alpha: 0.32),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _openingChat ? null : _openChat,
                    icon: _openingChat
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text('Message'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            phone ?? 'Numéro non communiqué',
            style: _type(11.5, color: _mutedText),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _quickMessageController,
            style: _type(13.5),
            enabled: !_sendingMessage,
            maxLength: 500,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Message au passager',
              hintStyle: _type(13, color: _mutedText),
              filled: true,
              fillColor: _bgBase,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: _borderPurple),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: _accentGlow, width: 1.4),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: _borderPurple),
              ),
              prefixIcon: const Icon(
                Icons.quickreply_outlined,
                color: _lavender,
                size: 19,
              ),
              suffixIcon: IconButton(
                onPressed: _sendingMessage ? null : _sendQuickMessage,
                tooltip: 'Envoyer au passager',
                icon: _sendingMessage
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _lavender,
                        ),
                      )
                    : const Icon(
                        Icons.send_outlined,
                        color: _lavender,
                        size: 20,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    final pricingHistory =
        (_trip['pricingHistory'] as List<dynamic>?) ?? const [];

    Widget stop(String title, String place, Color dotColor) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Icon(Icons.circle, size: 11, color: dotColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _type(11.5, color: _mutedText)),
                  const SizedBox(height: 1),
                  Text(place, style: _type(15.5, bold: true)),
                ],
              ),
            ),
          ],
        );

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Détails de la course réservée',
                  style: _type(15, bold: true)),
              Text('Trajet #$_reference',
                  style: _type(12.5, bold: true, color: _lavender)),
            ],
          ),
          const SizedBox(height: 16),
          stop('Prise en charge', _pickup, _verifiedGreen),
          Padding(
            padding: const EdgeInsets.only(left: 4.5, top: 2, bottom: 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 2,
                height: 16,
                color: _borderPurple,
              ),
            ),
          ),
          stop('Dépose', _destination, _lavender),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.schedule_outlined, size: 16, color: _lavender),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Départ prévu • $_departureLabel',
                  style: _type(13, color: _mutedText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.airline_seat_recline_normal_outlined,
                  size: 16, color: _lavender),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Places réservées • $_seatsBooked place${_seatsBooked > 1 ? 's' : ''}'
                  '${_trip['availableSeats'] != null ? ' (${_trip['availableSeats']} disponible${(_trip['availableSeats'] as num).toInt() > 1 ? 's' : ''})' : ''}',
                  style: _type(13, color: _mutedText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _innerBox(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.payments_outlined,
                        color: _lavender, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _acceptedPerSeat != null
                            ? 'Contribution convenue'
                            : 'Contribution réelle estimée',
                        style: _type(13, bold: true),
                      ),
                    ),
                    Text(
                      '${_totalContribution.toStringAsFixed(2)} DH',
                      style: _type(19, bold: true, color: _lavender),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_acceptedPerSeat != null)
                  Text(
                    '$_seatsBooked place${_seatsBooked > 1 ? 's' : ''} × ${_acceptedPerSeat!.toStringAsFixed(2)} DH • Paiement en espèces',
                    style: _type(12, color: _mutedText),
                  )
                else ...[
                  Text(
                    _effectivePerSeat > 0
                        ? '$_seatsBooked place${_seatsBooked > 1 ? 's' : ''} × ${_effectivePerSeat.toStringAsFixed(2)} DH / personne • Paiement en espèces'
                        : 'Trajet solidaire gratuit',
                    style: _type(12, color: _mutedText),
                  ),
                  if (_trip['routeDistanceKm'] != null)
                    Text(
                      'Distance réelle · ${(_trip['routeDistanceKm'] as num).toDouble().toStringAsFixed(2)} km',
                      style: _type(12, color: _mutedText),
                    ),
                  if (_trip['vehicleCategory'] != null ||
                      _trip['fuelType'] != null)
                    Text(
                      'Véhicule · ${_trip['vehicleCategory'] ?? '—'} · ${_trip['fuelType'] ?? '—'}',
                      style: _type(12, color: _mutedText),
                    ),
                  if (_trip['estimatedTotalCostDh'] != null)
                    Text(
                      'Coût total estimé · ${(_trip['estimatedTotalCostDh'] as num).toDouble().toStringAsFixed(2)} DH',
                      style: _type(12, color: _mutedText),
                    ),
                  if (_trip['confirmedPassengerCount'] != null)
                    Text(
                      '${_trip['confirmedPassengerCount']} passager(s) confirmé(s) · ${_trip['totalOccupants'] ?? 1} occupant(s) avec conducteur',
                      style: _type(12, color: _mutedText),
                    ),
                ],
                if (pricingHistory.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Historique des ajustements',
                      style: _type(12, bold: true)),
                  for (final item in pricingHistory.reversed.take(3))
                    if (item is Map)
                      Text(
                        '${item['reason']} · ${item['previousContributionDh'] == null ? 'estimation initiale' : '${(item['previousContributionDh'] as num).toDouble().toStringAsFixed(2)} → ${(item['contributionDh'] as num).toDouble().toStringAsFixed(2)} DH / personne'}',
                        style: _type(11, color: _mutedText),
                      ),
                ],
              ],
            ),
            padding: const EdgeInsets.all(14),
          ),
        ],
      ),
    );
  }

  Widget _tripActionBar() {
    final statusLabel = switch (_tripStatusRaw) {
      'in_progress' => 'Trajet en cours',
      'completed' => 'Trajet terminé',
      'cancelled' => 'Trajet annulé',
      _ => _canStartTrip ? 'Prêt à démarrer' : 'Trajet planifié',
    };

    final primaryLabel = switch (_tripStatusRaw) {
      'in_progress' => 'Consulter le trajet en cours',
      'completed' || 'cancelled' => 'Consulter le trajet',
      _ => _canStartTrip ? 'Démarrer le trajet' : 'Consulter le trajet',
    };

    final primaryIcon = switch (_tripStatusRaw) {
      'in_progress' => Icons.navigation_outlined,
      'completed' || 'cancelled' => Icons.visibility_outlined,
      _ => _canStartTrip ? Icons.play_arrow_rounded : Icons.visibility_outlined,
    };

    final VoidCallback? primaryAction = _startingTrip || _openingTrip
        ? null
        : (_canStartTrip ? _startTrip : _openTripDetails);

    return Container(
      decoration: const BoxDecoration(
        color: _bgBase,
        border: Border(top: BorderSide(color: _borderPurple)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.route_outlined,
                            size: 16, color: _lavender),
                        const SizedBox(width: 6),
                        Text('Statut du trajet',
                            style: _type(12.5, color: _mutedText)),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: _cardRaised,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _borderPurple),
                      ),
                      child: Text(
                        statusLabel,
                        style: _type(11.5, bold: true, color: _lavender),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_canStartTrip) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _lavender,
                            side: const BorderSide(color: _borderPurple),
                            minimumSize: const Size(0, 50),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _openingTrip ? null : _openTripDetails,
                          icon: const Icon(Icons.visibility_outlined, size: 18),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Consulter',
                              style: _type(13.5, bold: true, color: _lavender),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_accentGlow, _accentPurple],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: _accentGlow.withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 50),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: primaryAction,
                          icon: (_startingTrip || _openingTrip)
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(primaryIcon, size: 20),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              primaryLabel,
                              style: _type(14.5, bold: true),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPreview) {
      ref.listen<({String notificationId, String? reservationId})?>(
        confirmedRideSignalProvider,
        (previous, next) {
          if (next == null) return;
          if (next.reservationId == null ||
              next.reservationId == widget.reservationId) {
            unawaited(_load(silent: true));
          }
        },
      );
    }

    return Scaffold(
      backgroundColor: _bgDeep,
      drawer: const AppDrawer(),
      bottomNavigationBar: _reservation == null ? null : _tripActionBar(),
      appBar: AppBar(
        backgroundColor: _bgDeep,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leadingWidth: 96,
        leading: const DrawerNavigation(),
        title: Text('Trajet confirmé', style: _type(18, bold: true)),
        actions: [
          if (!widget.isPreview)
            IconButton(
              tooltip: 'Actualiser',
              onPressed: _loading ? null : () => _load(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          IconButton(
            tooltip: 'Résumé du trajet',
            onPressed: _reservation == null ? null : _shareSummary,
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgBase, _bgDeep, _bgBottom],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: _lavender),
                    )
                  : _error != null && _reservation == null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: _card(
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.cloud_off_outlined,
                                    color: _lavender, size: 40),
                                const SizedBox(height: 12),
                                Text(_error!,
                                    textAlign: TextAlign.center,
                                    style: _type(14, color: _mutedText)),
                                const SizedBox(height: 12),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: _accentPurple),
                                  onPressed: () => _load(initial: true),
                                  child: const Text('Réessayer'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          color: _lavender,
                          backgroundColor: _cardDark,
                          onRefresh: () => _load(),
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                            children: [
                              _headerSection(),
                              const SizedBox(height: 18),
                              _passengerCard(),
                              const SizedBox(height: 16),
                              _detailsCard(),
                            ],
                          ),
                        ),
            ),
          ),
        ),
      ),
    );
  }
}
