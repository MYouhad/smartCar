import '../../../../app/theme/app_colors.dart';
import 'dart:convert';
import '../../../ride_requests/ride_requests.dart'
    show
        MyRideRequestsPage,
        PublishRideRequestPage,
        myTripRequestsProvider,
        rideRequestApiProvider;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:maplibre/maplibre.dart' show Marker, Geographic;
import 'package:dio/dio.dart' show DioException;
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../home/presentation/pages/passenger_home.dart' show CampusMap;
import '../../../reservations/data/journey_api.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../providers/matching_controller.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../reservations/presentation/pages/ride_journey.dart';
import '../../domain/entities/passenger_search.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../domain/entities/search_trips.dart';
import '../providers/trip_search_provider.dart';

part 'passenger_search_results.dart';
part 'ride_matching.dart';

const _bg = AppColors.surface,
    _card = AppColors.surfaceContainerLow,
    _raised = AppColors.surfaceContainerHigh,
    _primary = AppColors.primary,
    _accent = AppColors.secondary,
    _lavender = AppColors.inversePrimary,
    _sub = AppColors.onSurfaceVariant;
TextStyle _type(double size,
        {Color color = Colors.white, FontWeight weight = FontWeight.w600}) =>
    TextStyle(color: color, fontSize: size, fontWeight: weight, height: 1.3);
String _money(double value) => NumberFormat('0.##', 'fr').format(value);
String _when(DateTime departure) =>
    DateFormat('dd/MM/yyyy · HH:mm').format(departure.toLocal());

Future<List<SearchTripResult>> _fetch(WidgetRef ref, PassengerSearch? search,
    {required int seats,
    double? budget,
    DateTime? departure,
    bool dateOnly = false}) async {
  final found = <String, SearchTripResult>{};
  for (var page = 1; ref.context.mounted; page++) {
    final filter = search == null
        ? TripSearchFilter(
            page: page,
            limit: 50,
            minSeats: seats,
            maxPrice: budget,
            date: departure == null
                ? null
                : DateFormat('yyyy-MM-dd').format(departure))
        : dateOnly && departure != null
            ? TripSearchFilter(
                page: page,
                limit: 50,
                originPoint: search.origin,
                destinationPoint: search.destination.location,
                destination: search.destination.name.length <= 255
                    ? search.destination.name
                    : null,
                minSeats: seats,
                maxPrice: budget,
                date: DateFormat('yyyy-MM-dd').format(departure))
            : search.filter(page,
                seats: seats, budget: budget, departure: departure);
    final response = await ref.read(tripSearchProvider(filter).future);
    for (final item in response.items) {
      if (search == null
          ? item.status == 'published' &&
              item.departureAt.isAfter(DateTime.now()) &&
              item.availableSeats >= seats &&
              item.contributionDh != null
          : search.matches(item,
              seats: seats,
              budget: budget,
              departure: dateOnly ? null : departure)) {
        found[item.id] = item;
      }
    }
    if (response.items.isEmpty || page >= response.pagination.totalPages) break;
  }
  if (kDebugMode) {
    debugPrint(
        '[trips/search] ${found.length} compatible rides for $seats seat(s)');
  }
  return found.values.toList();
}

class TripSearchPage extends ConsumerStatefulWidget {
  const TripSearchPage({super.key, required this.search});
  final PassengerSearch search;
  @override
  ConsumerState<TripSearchPage> createState() => _TripSearchPageState();
}

class _TripSearchPageState extends ConsumerState<TripSearchPage> {
  bool submitting = false;
  MatchRequest? retry;
  Future<void> _submit() async {
    if (submitting) return;
    final price = amount(adjustmentDh);
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choisissez un budget supérieur à zéro.')));
      return;
    }
    final request = retry != null &&
            retry!.search == widget.search &&
            retry!.price == price &&
            retry!.seats == seats &&
            retry!.departure == departure
        ? retry!
        : MatchRequest(widget.search, price, seats, departure);
    final approved = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                scrollable: true,
                backgroundColor: _card,
                title: Text('Envoyer la demande ?', style: _type(21)),
                content: Text(
                    '${request.search.destination.name}\n${request.seats} × ${_money(price)} DH · ${_money(price * request.seats)} DH au total\nVotre position de départ et votre destination seront partagées avec les conducteurs compatibles.',
                    style: _type(15, color: _sub)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Retour')),
                  FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _primary),
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Envoyer'))
                ]));
    if (!mounted || approved != true || submitting) return;
    setState(() => submitting = true);
    retry = request;
    try {
      final response = await request.submit(ref.read(journeyApiProvider));
      if (!mounted) return;
      retry = null;
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) =>
                  RideMatching(request: request, initial: response)));
      if (mounted) setState(_reload);
    } catch (e) {
      if (!mounted) return;
      final code = e is DioException ? e.response?.statusCode : null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (code) {
        401 || 403 => 'Connectez-vous avec un compte universitaire vérifié.',
        400 => 'Vérifiez le prix et le trajet.',
        _ => 'Envoi impossible. Réessayez.'
      })));
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  int seats = 1;
  int adjustmentDh = 0;
  int get baseCents => (estimate * 100).round();
  int get minimumAdjustment => -estimate.ceil().clamp(0, 5).toInt();
  static const maximumAdjustment = 10;
  double amount(int adjustment) =>
      (baseCents + adjustment * 100)
          .clamp(0, baseCents + maximumAdjustment * 100) /
      100;
  double get estimate => widget.search.estimatedFuelCostDh;
  @override
  void didUpdateWidget(TripSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.search != oldWidget.search) {
      adjustmentDh = 0;
      departure = widget.search.departureAt;
      _reload();
    }
  }

  late DateTime? departure = widget.search.departureAt;
  late Future<List<SearchTripResult>> offers;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    offers = _fetch(ref, widget.search, seats: 1, departure: departure);
  }

  Future<void> _schedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate:
            departure != null && departure!.isAfter(now) ? departure : now,
        firstDate: now,
        lastDate: DateTime(now.year + 2, 12, 31));
    if (!mounted || date == null) return;
    final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(departure ?? now),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!));
    if (!mounted || time == null) return;
    final chosen =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!chosen.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choisissez une heure de départ à venir.')));
      return;
    }
    setState(() {
      departure = chosen;
      _reload();
    });
  }

  Widget _step(String label, bool plus, VoidCallback? action,
      {bool large = false}) {
    final size = large ? 54.0 : 44.0;
    return IconButton(
        tooltip: label,
        onPressed: action,
        style: IconButton.styleFrom(
            fixedSize: Size.square(size),
            minimumSize: Size.square(size),
            shape: const CircleBorder(),
            side: large
                ? BorderSide(
                    color: action == null ? _raised : _accent, width: 1.7)
                : null,
            backgroundColor: large ? Colors.transparent : _raised,
            foregroundColor: _lavender,
            disabledForegroundColor: _sub.withValues(alpha: .4),
            disabledBackgroundColor:
                large ? Colors.transparent : _raised.withValues(alpha: .5)),
        icon: Icon(plus ? CupertinoIcons.plus : CupertinoIcons.minus,
            size: large ? 28 : 20));
  }

  Widget _price(bool loading, bool error, bool hasOffers) {
    final selected = amount(adjustmentDh);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Votre budget par place', style: _type(26, weight: FontWeight.w800)),
      const SizedBox(height: 24),
      Row(children: [
        _step(
            'Diminuer le budget',
            false,
            adjustmentDh > minimumAdjustment
                ? () => setState(() => adjustmentDh--)
                : null,
            large: true),
        Expanded(
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(TextSpan(children: [
                          TextSpan(
                              text: _money(selected),
                              style: _type(72, weight: FontWeight.w800)
                                  .copyWith(height: 1, letterSpacing: -2)),
                          TextSpan(
                              text: ' DH',
                              style: _type(24,
                                  color: _lavender, weight: FontWeight.w700))
                        ])))))),
        _step(
            'Augmenter le budget',
            true,
            adjustmentDh < maximumAdjustment
                ? () => setState(() => adjustmentDh++)
                : null,
            large: true),
      ]),
      const SizedBox(height: 20),
      Center(
          child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                  color: _raised, borderRadius: BorderRadius.circular(14)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Prix recommandé par SmartCar · ${_money(estimate)} DH',
                    textAlign: TextAlign.center,
                    style: _type(13, color: _lavender)),
                const SizedBox(height: 3),
                Text('Essence', style: _type(12, color: _sub)),
              ]))),
      const SizedBox(height: 9),
      Text(
          'Budget par place : ${_money(amount(minimumAdjustment))} à ${_money(amount(maximumAdjustment))} DH',
          textAlign: TextAlign.center,
          style: _type(13, color: _sub, weight: FontWeight.w400)),
      const SizedBox(height: 5),
      if (loading)
        const LinearProgressIndicator(color: _accent, backgroundColor: _raised)
      else if (error)
        TextButton.icon(
            onPressed: () => setState(_reload),
            icon: const Icon(Icons.refresh, color: _lavender),
            label: Text('Trajets indisponibles · Réessayer',
                style: _type(14, color: _lavender)))
      else if (!hasOffers)
        Text('Aucun trajet disponible pour cette sélection.',
            textAlign: TextAlign.center,
            style: _type(13, color: _sub, weight: FontWeight.w400)),
    ]);
  }

  Widget _seats() {
    void change(int next) => setState(() => seats = next);

    return Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: _panel(),
        child: Row(children: [
          Expanded(
              child: Text('Nombre de places',
                  style: _type(16, weight: FontWeight.w700))),
          const SizedBox(width: 6),
          _step('Retirer une place', false,
              seats > 1 ? () => change(seats - 1) : null),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Text('$seats', style: _type(21, weight: FontWeight.w700))),
          _step('Ajouter une place', true,
              seats < 4 ? () => change(seats + 1) : null)
        ]));
  }

  Widget _summary() {
    final search = widget.search;
    final route = search.route;
    return Container(
        decoration: _panel(),
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Timeline(
              origin: 'Ma position', destination: search.destination.name),
          const SizedBox(height: 16),
          Wrap(spacing: 22, runSpacing: 8, children: [
            _detail(CupertinoIcons.map,
                '${route.distanceKm.toStringAsFixed(1)} km'),
            _detail(CupertinoIcons.clock, '${route.durationMinutes} min'),
          ]),
          const Divider(height: 26, color: _raised),
          Row(children: [
            Expanded(
                child: InkWell(
                    onTap: _schedule,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          const Icon(CupertinoIcons.calendar,
                              color: _lavender, size: 21),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text(
                                  departure == null
                                      ? 'Choisir une date et une heure'
                                      : _when(departure!),
                                  style: _type(14, color: _lavender))),
                          if (departure == null)
                            const Icon(CupertinoIcons.chevron_right,
                                color: _lavender, size: 16)
                        ])))),
            if (departure != null)
              IconButton(
                  tooltip: 'Départ flexible',
                  onPressed: () => setState(() {
                        departure = null;
                        _reload();
                      }),
                  icon:
                      const Icon(CupertinoIcons.xmark_circle, color: _lavender))
          ])
        ]));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SearchTripResult>>(
      future: offers,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final rides = loading
            ? const <SearchTripResult>[]
            : snapshot.data ?? const <SearchTripResult>[];
        final ceiling = amount(adjustmentDh);
        return Scaffold(
            backgroundColor: _bg,
            appBar: AppBar(
                backgroundColor: _bg,
                foregroundColor: _lavender,
                surfaceTintColor: Colors.transparent,
                leading: const BackButton()),
            body: SafeArea(
                top: false,
                bottom: false,
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
                    child: _Width(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          _price(
                              loading,
                              snapshot.hasError,
                              rides.any((ride) =>
                                  ride.availableSeats >= seats &&
                                  ride.contributionDh! <= ceiling)),
                          const SizedBox(height: 24),
                          _seats(),
                          const SizedBox(height: 22),
                          Text('Votre trajet',
                              style: _type(19, weight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          _summary(),
                        ])))),
            bottomNavigationBar: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: _Width(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _raised,
                          disabledForegroundColor: _sub,
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16))),
                      onPressed: submitting
                          ? null
                          : () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) => PassengerSearchResults(
                                          search: widget.search,
                                          seats: seats,
                                          budget: ceiling,
                                          departure: departure)));
                              if (mounted) setState(_reload);
                            },
                      child: Text('Trouver des trajets',
                          style: _type(17, weight: FontWeight.w700),
                          textAlign: TextAlign.center)),
                  TextButton(
                      onPressed: submitting ? null : _submit,
                      child: Text(
                          submitting
                              ? 'Envoi…'
                              : 'Envoyer ma demande aux conducteurs',
                          style: _type(14, color: _lavender),
                          textAlign: TextAlign.center))
                ]))));
      });
}

class _Width extends StatelessWidget {
  const _Width({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580), child: child));
}

BoxDecoration _panel() => BoxDecoration(
    gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_card, Color(0xff231435)]),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _raised));
Widget _detail(IconData icon, String text) =>
    Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 18, color: _lavender),
      const SizedBox(width: 7),
      Flexible(child: Text(text, style: _type(14, color: _sub)))
    ]);

class _Timeline extends StatelessWidget {
  const _Timeline({required this.origin, required this.destination});
  final String origin, destination;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          const SizedBox(height: 4),
          Container(
              height: 13,
              width: 13,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _lavender, width: 3))),
          Expanded(child: Container(color: _accent, width: 2)),
          const Icon(Icons.location_on_rounded, color: _accent, size: 21),
          const SizedBox(height: 2),
        ]),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(origin, style: _type(15)),
          const SizedBox(height: 22),
          Text(destination, style: _type(16, weight: FontWeight.w700))
        ]))
      ]));
}
