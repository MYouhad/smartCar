import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme/campus_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../messaging/presentation/pages/chat_page.dart';
import '../../../messaging/presentation/providers/messaging_provider.dart';
import '../../data/journey_api.dart';
import '../providers/reservation_provider.dart';
import 'journey_map.dart';
import 'passenger_fare.dart';
import 'search_radar.dart';
import 'driver_offers.dart';
import 'confirmed_ride.dart';

const _confirmedBackground = Color(0xff10091f);
const _confirmedAccent = Color(0xffa78bfa);
const _confirmedText = Color(0xfff5f0ff);

enum _Stage {
  offer,
  waiting,
  offers,
  confirm,
  pickup,
  tracking,
  riding,
  completed,
  closed
}

const _titles = [
  'Tarification du trajet',
  'Smartcar Search Radar',
  'Driver Offers',
  'Confirm Your Ride',
  'Trajet confirmé',
  'Suivi du conducteur',
  'Trip in Progress',
  'Trip Completed',
  'Request closed'
];

class RideJourney extends ConsumerStatefulWidget {
  const RideJourney(
      {super.key,
      this.tripId,
      this.reservationId,
      this.destination,
      this.initialSeats = 1})
      : assert(destination != null
            ? tripId == null && reservationId == null
            : (tripId == null) != (reservationId == null));
  final String? tripId, reservationId, destination;
  final int initialSeats;
  @override
  ConsumerState<RideJourney> createState() => _RideJourneyState();
}

class _RideJourneyState extends ConsumerState<RideJourney> {
  late String? id = widget.reservationId;
  JourneyApi get api => ref.read(journeyApiProvider);
  _Stage stage = _Stage.offer;
  final comment = TextEditingController();
  final extra = <String>{};
  List<RideData> options = [], rides = [];
  RideData? initial;
  String? selected, error;
  Timer? timer;
  bool busy = false, reading = false, reviewed = false;
  int seats = 1, rating = 0;
  double? lat, lon, endLat, endLon;
  RideData get current =>
      rides.firstWhere((r) => r['id'] == selected, orElse: () => rides.first);
  bool valid(RideData r) => r['status'] == 'PENDING' && r['expired'] != true;
  bool quoted(RideData r) => valid(r) && r['driver_price'] != null;
  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (id != null &&
          !busy &&
          stage != _Stage.completed &&
          stage != _Stage.closed) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    comment.dispose();
    super.dispose();
  }

  String date(dynamic d) => DateFormat('EEE, d MMM · HH:mm')
      .format(DateTime.parse(d as String).toLocal());
  void notify(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  late String destination = widget.destination?.trim() ?? '';
  List<RideData> departures = [];
  bool get destinationMode => widget.destination != null && id == null;

  void selectDeparture(RideData trip, List<RideData> matches) {
    initial = trip;
    final d = trip['details'];
    extra.clear();
    seats = widget.initialSeats;
    options = matches
        .where((o) {
          final other = o['details'];
          return o['id'] != trip['id'] &&
              o['driver']?['id'] != trip['driver']?['id'] &&
              other['origin'] == d['origin'] &&
              other['destination'] == d['destination'] &&
              DateTime.parse(d['departureAt'])
                      .difference(DateTime.parse(other['departureAt']))
                      .abs() <=
                  const Duration(hours: 1);
        })
        .take(5)
        .toList();
  }

  Future<void> loadFare() async {
    if (destinationMode) {
      if (destination.isEmpty) return;
      final RideData results = await api.request('/trips/search',
          query: {'destination': destination, 'minSeats': 1, 'limit': 50});
      if (!mounted) return;
      departures = (results['items'] as List).cast<RideData>();
      if (departures.isNotEmpty) selectDeparture(departures.first, departures);
      return;
    }
    final RideData trip = await api.request('/trips/search/${widget.tripId}');
    final d = trip['details'];
    final RideData results = await api.request('/trips/search',
        query: {'origin': d['origin'], 'destination': d['destination']});
    if (mounted) {
      selectDeparture(trip, (results['items'] as List).cast<RideData>());
    }
  }

  Future<void> changeDestination() async {
    var text = destination;
    final value = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Destination'),
                content: TextFormField(
                    initialValue: destination,
                    autofocus: true,
                    maxLength: 255,
                    decoration: const InputDecoration(
                        hintText: 'Où souhaitez-vous aller ?'),
                    onChanged: (v) => text = v.trim(),
                    onFieldSubmitted: (v) {
                      if (v.trim().isNotEmpty) Navigator.pop(c, v.trim());
                    }),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Annuler')),
                  FilledButton(
                      onPressed: () {
                        if (text.isNotEmpty) Navigator.pop(c, text);
                      },
                      child: const Text('Valider'))
                ]));
    if (!mounted || value == null || reading) return;
    setState(() {
      destination = value;
      departures = [];
      initial = null;
      error = null;
      seats = 1;
      lat = lon = endLat = endLon = null;
    });
    await refresh();
  }

  Future<void> refresh() async {
    if (reading) return;
    reading = true;
    try {
      if (id == null) {
        await loadFare();
      } else {
        final rows = await api.group(id!);
        if (!mounted) return;
        final previous = rides;
        rides = rows;
        final confirmed = rows
            .where((r) => ['CONFIRMED', 'COMPLETED'].contains(r['status']))
            .firstOrNull;
        if (confirmed != null) {
          selected = id = confirmed['id'];
          final tripStatus = confirmed['trip']['status'];
          final arrived = confirmed['arrivedAt'] != null;
          stage =
              tripStatus == 'completed' && confirmed['status'] == 'COMPLETED'
                  ? _Stage.completed
                  : tripStatus == 'cancelled'
                      ? _Stage.closed
                      : tripStatus == 'in_progress'
                          ? _Stage.riding
                          : arrived || confirmed['location'] != null
                              ? _Stage.tracking
                              : _Stage.pickup;
          if (previous.isNotEmpty &&
              previous.first['status'] != confirmed['status']) {
            ref.invalidate(myReservationsProvider);
          }
          if (arrived &&
              stage == _Stage.tracking &&
              previous.isNotEmpty &&
              previous.first['arrivedAt'] == null) {
            HapticFeedback.heavyImpact();
          }
        } else if (!rows.any(valid)) {
          stage = _Stage.closed;
        } else if (stage == _Stage.confirm && !quoted(current)) {
          stage = _Stage.offers;
          notify('This offer is no longer available.');
        } else if (stage != _Stage.confirm && stage != _Stage.offers) {
          stage = _Stage.waiting;
        }
        if (previous.isNotEmpty &&
            rows.where(quoted).length > previous.where(quoted).length) {
          HapticFeedback.mediumImpact();
          notify('Nouvelle offre reçue');
        }
      }
      error = null;
    } catch (e) {
      error = 'Impossible de charger les trajets. Vérifiez votre connexion.';
    } finally {
      reading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> run(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
      if (!mounted) return;
      ref.invalidate(myReservationsProvider);
      while (reading && mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (mounted) await refresh();
    } catch (e) {
      if (!mounted) return;
      final conflict = e is DioException && e.response?.statusCode == 409;
      if (conflict && id != null) await refresh();
      if (mounted) {
        notify(conflict
            ? 'This action is no longer available. Check your reservations.'
            : 'Could not save changes. Please try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final RideData result =
        await api.request('/reservations', method: 'POST', body: {
      'tripId': widget.tripId ?? initial!['id'],
      'seatsBooked': seats,
      if (extra.isNotEmpty) 'alternatives': extra.toList(),
      if (lat != null) 'pickup_latitude': lat,
      if (lon != null) 'pickup_longitude': lon,
      if (endLat != null) 'destination_latitude': endLat,
      if (endLon != null) 'destination_longitude': endLon
    });
    id = result['id'];
    initial = null;
    HapticFeedback.selectionClick();
  }

  Future<void> cancel() async {
    final searching = stage == _Stage.waiting;
    final target = rides.where(valid).firstOrNull ?? current;
    if (await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                        title: Text(searching
                            ? 'Annuler la recherche ?'
                            : 'Annuler le trajet ?'),
                        content: Text(searching
                            ? 'Toutes les demandes en attente seront annulées sans frais.'
                            : 'Votre réservation sera annulée sans frais.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: Text(searching
                                  ? 'Continuer la recherche'
                                  : 'Garder la course')),
                          FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Oui, annuler'))
                        ])) ==
            true &&
        mounted &&
        (searching
            ? stage == _Stage.waiting
            : (stage == _Stage.pickup || stage == _Stage.tracking) &&
                current['canCancel'] == true)) {
      await run(() => api.patch(target['id'], 'cancel', {}));
    }
  }

  Future<void> report() async {
    var message = '';
    final result = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Report a problem'),
                content: TextField(
                    maxLength: 1000,
                    maxLines: 4,
                    onChanged: (v) => message = v.trim(),
                    decoration:
                        const InputDecoration(labelText: 'What happened?')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Back')),
                  FilledButton(
                      onPressed: () {
                        if (message.isNotEmpty) Navigator.pop(c, message);
                      },
                      child: const Text('Submit report'))
                ]));
    if (result != null && mounted) {
      await run(() async {
        await api.patch(current['id'], 'report', {'message': result});
        if (mounted) notify('Report saved with your reservation.');
      });
    }
  }

  Future<void> quickMessage(String text) async {
    final bookingId = current['id'];
    final items = await ref.refresh(conversationsProvider.future);
    if (!mounted ||
        current['id'] != bookingId ||
        current['status'] != 'CONFIRMED') {
      throw StateError('Ride unavailable');
    }
    final thread = items.firstWhere((item) => item.reservationId == bookingId);
    await ref.read(messageActionsProvider).send(thread, text);
  }

  Future<void> chat() async {
    try {
      final items = await ref.refresh(conversationsProvider.future);
      final thread =
          items.firstWhere((item) => item.reservationId == current['id']);
      if (mounted) {
        Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => ChatPage(conversation: thread)));
      }
    } catch (_) {
      if (mounted) notify('La messagerie est indisponible pour le moment.');
    }
  }

  Widget title(String text) => Text(text,
      style: const TextStyle(
          fontWeight: FontWeight.w800, fontSize: 21, letterSpacing: -.45));
  Widget panel(List<Widget> children) => Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: children)));
  Widget action(String name, VoidCallback? onTap) =>
      FilledButton(onPressed: busy ? null : onTap, child: Text(name));
  Widget line(IconData icon, String text) => Row(children: [
        Icon(icon, size: 21),
        const SizedBox(width: 12),
        Expanded(child: Text(text))
      ]);
  Widget route(RideData t) => panel([
        line(Icons.trip_origin, t['origin']),
        line(Icons.location_on_outlined, t['destination']),
        const Divider(height: 1),
        line(Icons.calendar_today_outlined, date(t['departureAt']))
      ]);
  Widget total(num? fare, int count, [RideData? trip]) {
    if (fare == null) {
      final contribution = (trip?['contributionDh'] as num?)?.toDouble();
      final totalCost = (trip?['estimatedTotalCostDh'] as num?)?.toDouble();
      return panel([
        Text(
            'Estimated contribution · ${contribution?.toStringAsFixed(2) ?? '—'} DH per person'),
        title(
            'Estimated fuel cost · ${totalCost?.toStringAsFixed(2) ?? '—'} DH'),
        Text(
            '${trip?['confirmedPassengerCount'] ?? 0} confirmed passengers · ${trip?['totalOccupants'] ?? 1} occupants including driver'),
      ]);
    }
    final amount = fare.toDouble();
    return panel([
      Text(
          '${amount.toStringAsFixed(2)} MAD × $count passenger${count == 1 ? "" : "s"}'),
      title('${(amount * count).toStringAsFixed(2)} MAD total · Cash')
    ]);
  }

  Widget profile(RideData r) {
    final t = r['trip'], d = t['driver'], v = t['vehicle'];
    final String name = d?['fullName'] ?? 'Driver';
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(children: [
            CircleAvatar(
                radius: 24,
                child: Text(name.isEmpty ? '–' : name.characters.first)),
            const SizedBox(width: 12),
            Expanded(child: title(name)),
            if (d?['universityVerified'] == true)
              const Tooltip(
                  message: 'University verified',
                  child: Icon(Icons.verified, color: Color(0xff0096ff)))
          ]),
          if (r['trips'] != null)
            Text(
                '${r["rating"] == null ? "No ratings yet" : "★ ${r["rating"]}"} · ${r["trips"]} completed trips'),
          if (v != null)
            line(
                Icons.directions_car_outlined,
                [v['color'], v['make'], v['model'], v['registrationNumber']]
                    .whereType<String>()
                    .join(' '))
        ]);
  }

  void detail(String name, Widget child) => showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (c) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                title(name),
                child,
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Close'))
              ])));
  List<Widget> offer() {
    final RideData? t = initial?['details'];
    final vehicle = initial?['vehicle'];
    return [
      if (destinationMode)
        if (departures.length > 1)
          DropdownButtonFormField<String>(
              key: ValueKey(destination),
              isExpanded: true,
              initialValue: initial?['id'],
              decoration: const InputDecoration(
                  labelText: 'Départ du trajet', border: OutlineInputBorder()),
              items: [
                for (final item in departures)
                  DropdownMenuItem(
                      value: item['id'] as String,
                      child: Text(
                          '${item["details"]["origin"]} · ${DateFormat("dd/MM HH:mm").format(DateTime.parse(item["details"]["departureAt"]).toLocal())}',
                          overflow: TextOverflow.ellipsis))
              ],
              onChanged: (value) => setState(() {
                    lat = lon = endLat = endLon = null;
                    selectDeparture(
                        departures.firstWhere((e) => e['id'] == value),
                        departures);
                  }))
        else if (t == null && !reading)
          Wrap(alignment: WrapAlignment.spaceBetween, children: [
            TextButton.icon(
                onPressed: changeDestination,
                icon: const Icon(Icons.edit_location_alt_outlined),
                label: Text(destination.isEmpty
                    ? 'Choisir une destination'
                    : 'Modifier la destination')),
            if (destination.isNotEmpty && error == null)
              TextButton.icon(
                  onPressed: () {
                    setState(() {});
                    refresh();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Actualiser'))
          ]),
      PassengerFare(
          origin: t?['origin'] ?? 'Départ à définir',
          destination: t?['destination'] ??
              (destination.isEmpty ? 'Destination à définir' : destination),
          departure: t != null
              ? DateFormat('dd/MM/yyyy · HH:mm')
                  .format(DateTime.parse(t['departureAt']).toLocal())
              : reading
                  ? 'Recherche des départs…'
                  : error != null
                      ? 'Départs indisponibles'
                      : destination.isEmpty
                          ? 'Choisissez votre destination.'
                          : 'Aucun départ disponible pour le moment.',
          available: t?['seats'] ?? 0,
          seats: seats,
          contribution: (t?['contributionDh'] as num?)?.toDouble(),
          totalCost: (t?['estimatedTotalCostDh'] as num?)?.toDouble(),
          confirmedPassengers:
              (t?['confirmedPassengerCount'] as num?)?.toInt() ?? 0,
          totalOccupants: (t?['totalOccupants'] as num?)?.toInt() ?? 1,
          routeDistanceKm: (t?['routeDistanceKm'] as num?)?.toDouble(),
          vehicleCategory: t?['vehicleCategory'] as String?,
          fuelType: t?['fuelType'] as String?,
          fuelPriceDh: (t?['fuelPriceDh'] as num?)?.toDouble(),
          fuelConsumption: (t?['fuelConsumptionLPer100Km'] as num?)?.toDouble(),
          driver: initial?['driver']?['fullName'],
          vehicle: vehicle == null
              ? null
              : [vehicle['color'], vehicle['make'], vehicle['model']]
                  .whereType<String>()
                  .join(' '),
          onSeats: (value) => setState(() {
                seats = value;
                extra.removeWhere((id) => options.any(
                    (o) => o['id'] == id && o['details']['seats'] < value));
              }),
          onSend: () => run(send),
          options: [
            if (options.isNotEmpty)
              ExpansionTile(
                  title: const Text('Autres conducteurs'),
                  subtitle: Text(
                      '${extra.length} sélection(s) · Même trajet à 1 h près'),
                  children: [
                    for (final o in options)
                      CheckboxListTile(
                          value: extra.contains(o['id']),
                          title: Text(o['driver']['fullName'] ?? 'Driver'),
                          subtitle: Text(date(o['details']['departureAt'])),
                          onChanged: o['details']['seats'] < seats
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      extra.add(o['id']);
                                    } else {
                                      extra.remove(o['id']);
                                    }
                                  }))
                  ]),
            if (rideMapsAvailable)
              TextButton.icon(
                  onPressed: () async {
                    final pins = await Navigator.push<List<double>>(context,
                        MaterialPageRoute(builder: (_) => const PinPicker()));
                    if (mounted && pins != null) {
                      setState(() {
                        lat = pins[0];
                        lon = pins[1];
                        endLat = pins[2];
                        endLon = pins[3];
                      });
                    }
                  },
                  icon: const Icon(Icons.map_outlined),
                  label: Text(lat == null
                      ? 'Placer les points sur la carte'
                      : 'Modifier les points sur la carte')),
          ])
    ];
  }

  String status(RideData r) => r['status'] == 'REJECTED'
      ? 'Refusée'
      : r['status'] == 'CANCELLED'
          ? 'Annulée'
          : r['expired'] == true
              ? 'Expirée'
              : quoted(r)
                  ? 'Offre reçue'
                  : 'En attente';
  Widget waiting() {
    final r = rides.firstWhere(valid);
    final replies = rides.where(quoted).length;
    return SearchRadar(
        ride: r,
        requests: rides.length,
        responses: replies,
        online: error == null,
        onDrivers: () => detail(
            'Conducteurs sollicités',
            Column(children: [
              for (final row in rides)
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.directions_car_outlined),
                    title: Text(
                        row['trip']['driver']?['fullName'] ?? 'Conducteur'),
                    subtitle: Text(status(row)))
            ])),
        onView: () {
          ScaffoldMessenger.of(context).removeCurrentSnackBar();
          setState(() => stage = _Stage.offers);
        },
        onCancel: cancel,
        onPrice: r['offered_price'] == null ||
                busy ||
                error != null ||
                rides.any((row) =>
                    row['status'] == 'PENDING' && row['driver_price'] != null)
            ? null
            : (value) => run(() async {
                  await api.patch(r['id'], 'fare',
                      {'price': value, 'previous': r['offered_price']});
                  HapticFeedback.selectionClick();
                }));
  }

  Widget offers() => DriverOffers(
        rows: rides,
        available: quoted,
        status: status,
        online: error == null,
        onRadar: back,
        onProfile: (r) => detail(
            'Profil du conducteur',
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              profile(r),
              Text(r['trip']['driver']?['university'] ?? ''),
              const SizedBox(height: 12),
              route(r['trip'])
            ])),
        onChoose: (r) => setState(() {
          selected = r['id'];
          stage = _Stage.confirm;
        }),
      );

  List<Widget> confirm() {
    final r = current;
    final num quote = r['driver_price'];
    return [
      panel([profile(r)]),
      route(r['trip']),
      panel([
        Text('Your original offer · ${r["offered_price"]} MAD'),
        Text('Driver proposal · $quote MAD'),
        title('Agreed fare · $quote MAD per seat')
      ]),
      total(quote, r['seatsBooked']),
      const Text(
          'By accepting this offer, you agree to the displayed price and ride details. Other offers in this request will close.'),
      action(
          'Accept & Confirm Ride',
          quoted(r)
              ? () => run(() async {
                    await api.patch(r['id'], 'confirm', {'price': quote});
                    id = r['id'];
                    HapticFeedback.heavyImpact();
                  })
              : null),
      TextButton(onPressed: back, child: const Text('Go Back'))
    ];
  }

  List<Widget> travel() {
    final r = current;
    final t = r['trip'];
    return [
      title('On the Way'),
      if (r['startedAt'] != null) Text('Started · ${date(r["startedAt"])}'),
      JourneyMap(ride: r, moving: true),
      panel([
        profile(r),
        Wrap(children: [
          TextButton.icon(
              onPressed: chat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Message Driver')),
          TextButton.icon(
              onPressed: null,
              icon: const Icon(Icons.phone_outlined),
              label: const Text('Phone unavailable'))
        ])
      ]),
      route(t),
      total(r['accepted_price'] as num?, r['seatsBooked'], t),
      if (r['canCancel'] == true)
        TextButton(onPressed: cancel, child: const Text('Cancel Request'))
    ];
  }

  List<Widget> completed() {
    final r = current;
    return [
      const Icon(Icons.check_circle, size: 56, color: Color(0xff0096ff)),
      title("You've arrived at your destination!"),
      profile(r),
      if (r['startedAt'] != null && r['completedAt'] != null)
        Text(
            'Trip duration · ${DateTime.parse(r["completedAt"]).difference(DateTime.parse(r["startedAt"])).inMinutes} min'),
      route(r['trip']),
      total(r['accepted_price'] as num?, r['seatsBooked'], r['trip']),
      if (reviewed || r['hasReviewed'] == true)
        const Text('Review submitted')
      else if (r['canReview'] == true) ...[
        title('How was your ride?'),
        Wrap(children: [
          for (int i = 1; i <= 5; i++)
            IconButton(
                tooltip: '$i stars',
                onPressed: () => setState(() => rating = i),
                icon: Icon(i <= rating ? Icons.star : Icons.star_outline))
        ]),
        TextField(
            controller: comment,
            maxLength: 1000,
            decoration:
                const InputDecoration(labelText: 'Feedback (optional)')),
        action(
            'Submit Review',
            rating == 0
                ? null
                : () => run(() async {
                      await api.request('/reviews', method: 'POST', body: {
                        'tripId': r['tripId'],
                        'revieweeId': r['trip']['driverId'],
                        'rating': rating,
                        'comment': comment.text.trim()
                      });
                      reviewed = true;
                    }))
      ],
      TextButton(
          onPressed: () => detail('Trip details', route(r['trip'])),
          child: const Text('View Trip Details')),
      TextButton(onPressed: report, child: const Text('Report a Problem')),
      TextButton(
          onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
          child: const Text('Back to Home'))
    ];
  }

  void back() {
    if (busy) return;
    if (stage == _Stage.confirm) {
      setState(() => stage = _Stage.offers);
    } else if (stage == _Stage.offers) {
      setState(() => stage = _Stage.waiting);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pickup = stage == _Stage.pickup || stage == _Stage.tracking;
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final theme = CampusTheme.theme(dark ? Brightness.dark : Brightness.light);
    /* color system is shared with the passenger home */
    final rideTheme = theme.copyWith(
        scaffoldBackgroundColor: pickup
            ? _confirmedBackground
            : dark
                ? null
                : stage == _Stage.offer
                    ? const Color(0xfff4faff)
                    : const Color(0xfff5f8fa),
        colorScheme: pickup
            ? theme.colorScheme.copyWith(
                primary: _confirmedAccent,
                secondary: _confirmedAccent,
                surface: _confirmedBackground,
                onSurface: _confirmedText)
            : theme.colorScheme,
        appBarTheme: pickup
            ? theme.appBarTheme.copyWith(
                backgroundColor: _confirmedBackground,
                foregroundColor: _confirmedText,
                surfaceTintColor: Colors.transparent)
            : theme.appBarTheme,
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor:
                    pickup ? _confirmedAccent : const Color(0xff0061a7),
                foregroundColor: pickup ? _confirmedBackground : Colors.white,
                minimumSize: const Size(48, 54),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)))));
    final radar = stage == _Stage.waiting;
    final comparing = stage == _Stage.offers;
    final ready = rides.isNotEmpty || initial != null || destinationMode;
    return Theme(
        data: rideTheme,
        child: PopScope(
            canPop: !busy && stage != _Stage.confirm && stage != _Stage.offers,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) back();
            },
            child: Scaffold(
                drawer: const AppDrawer(),
                appBar: AppBar(
                    leadingWidth: 96,
                    leading: DrawerNavigation(onBack: back),
                    backgroundColor: pickup
                        ? _confirmedBackground
                        : (comparing ||
                                    radar ||
                                    stage == _Stage.offer) &&
                                !dark
                            ? const Color(0xfff4faff)
                            : null,
                    centerTitle:
                        pickup || comparing || radar || stage == _Stage.offer
                            ? false
                            : null,
                    titleSpacing:
                        pickup || comparing || radar || stage == _Stage.offer
                            ? 0
                            : null,
                    toolbarHeight: comparing ? 78 : null,
                    title: comparing
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                const Text('Available Drivers',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700)),
                                Text('Choisissez votre conducteur',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)
                              ])
                        : Text(
                            ready || (widget.tripId != null && id == null)
                                ? _titles[stage.index]
                                : 'Ride details',
                            style: pickup ||
                                    comparing ||
                                    radar ||
                                    stage == _Stage.offer
                                ? const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w600)
                                : null),
                    actions: [
                      if (radar)
                        IconButton(
                            tooltip: 'Annuler la recherche',
                            onPressed: busy ? null : cancel,
                            icon: const Icon(Icons.close)),
                      if (stage == _Stage.offer && initial != null)
                        IconButton(
                            tooltip: 'Détails du conducteur',
                            onPressed: () => detail(
                                'Conducteur',
                                profile({
                                  'trip': {
                                    ...initial!['details'],
                                    'driver': initial!['driver'],
                                    'vehicle': initial!['vehicle']
                                  }
                                })),
                            icon: const CircleAvatar(
                                backgroundColor: Color(0xff0061a7),
                                radius: 17,
                                child: Icon(Icons.person_outline,
                                    color: Colors.white, size: 19))),
                      if (rides.isNotEmpty)
                        IconButton(
                            onPressed: busy ? null : report,
                            tooltip: 'Help · Report a problem',
                            icon: const Icon(Icons.help_outline))
                    ]),
                body: SafeArea(
                    child: Column(children: [
                  if (busy ||
                      destinationMode && reading ||
                      !ready && error == null)
                    const LinearProgressIndicator(),
                  if (error != null)
                    ListTile(
                        title: Text(error!),
                        trailing: TextButton(
                            onPressed: refresh,
                            child: const Text('Réessayer'))),
                  if (pickup)
                    Expanded(
                        child: AbsorbPointer(
                            absorbing: busy,
                            child: ConfirmedRide(
                                key: ValueKey(current['id']),
                                ride: current,
                                online: error == null,
                                onChat: chat,
                                onSend: quickMessage,
                                onCancel: cancel)))
                  else if (comparing)
                    Expanded(
                        child: AbsorbPointer(absorbing: busy, child: offers()))
                  else if (radar)
                    Expanded(
                        child: AbsorbPointer(absorbing: busy, child: waiting()))
                  else if (ready)
                    Expanded(
                        child: AbsorbPointer(
                            absorbing: busy,
                            child: DefaultTextStyle(
                                style: theme.textTheme.bodyLarge!.copyWith(
                                    fontSize: 16,
                                    color: dark
                                        ? Colors.white
                                        : const Color(0xff263238)),
                                child: ListView(
                                    key: ValueKey(stage),
                                    padding: const EdgeInsets.all(16),
                                    children: [
                                      for (final w in switch (stage) {
                                        _Stage.offer => offer(),
                                        _Stage.waiting => const <Widget>[],
                                        _Stage.offers => const <Widget>[],
                                        _Stage.confirm => confirm(),
                                        _Stage.completed => completed(),
                                        _Stage.closed => [
                                            title('No active offers'),
                                            for (final r in rides)
                                              Text(
                                                  '${r["trip"]["driver"]?["fullName"] ?? "Driver"} · ${status(r)}'),
                                            action('Back to trips', back)
                                          ],
                                        _ => travel()
                                      })
                                        Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 16),
                                            child: w)
                                    ]))))
                ])))));
  }
}
