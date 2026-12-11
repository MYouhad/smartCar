import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../messaging/presentation/pages/chat_page.dart';
import '../../../messaging/presentation/providers/messaging_provider.dart';
import '../../data/journey_api.dart';
import '../providers/reservation_provider.dart';
import 'journey_map.dart';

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
  'Set Your Offer',
  'Waiting for Offers',
  'Driver Offers',
  'Confirm Your Ride',
  'Your Ride',
  'Track Driver',
  'Trip in Progress',
  'Trip Completed',
  'Request closed'
];

class RideJourney extends ConsumerStatefulWidget {
  const RideJourney({super.key, this.tripId, this.reservationId})
      : assert((tripId == null) != (reservationId == null));
  final String? tripId, reservationId;
  @override
  ConsumerState<RideJourney> createState() => _RideJourneyState();
}

class _RideJourneyState extends ConsumerState<RideJourney> {
  late String? id = widget.reservationId;
  JourneyApi get api => ref.read(journeyApiProvider);
  _Stage stage = _Stage.offer;
  final amount = TextEditingController(), comment = TextEditingController();
  final extra = <String>{};
  List<RideData> options = [], rides = [];
  RideData? initial;
  String? selected, error;
  Timer? timer;
  bool busy = false, reading = false, reviewed = false;
  int seats = 1, rating = 0;
  double? lat, lon, endLat, endLon;
  int get price => int.tryParse(amount.text) ?? 0;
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
    amount.dispose();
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

  Future<void> refresh() async {
    if (reading) return;
    reading = true;
    try {
      if (id == null) {
        final RideData trip =
            await api.request('/trips/search/${widget.tripId}');
        final d = trip['details'];
        final RideData results = await api.request('/trips/search',
            query: {'origin': d['origin'], 'destination': d['destination']});
        if (!mounted) return;
        initial = trip;
        amount.text = d['contributionDh'] == null
            ? ''
            : '${(d['contributionDh'] as num).ceil()}';
        options = (results['items'] as List)
            .cast<RideData>()
            .where((o) {
              final other = o['details'];
              return o['id'] != trip['id'] &&
                  o['driver']['id'] != trip['driver']['id'] &&
                  other['origin'] == d['origin'] &&
                  other['destination'] == d['destination'] &&
                  DateTime.parse(d['departureAt'])
                          .difference(DateTime.parse(other['departureAt']))
                          .abs() <=
                      const Duration(hours: 1);
            })
            .take(5)
            .toList();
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
            notify('Driver has arrived');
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
          notify('New driver offer received');
        }
      }
      error = null;
    } catch (e) {
      error = 'Could not load ride details. Check your connection and retry.';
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
      'tripId': widget.tripId,
      'seatsBooked': seats,
      'offered_price': price,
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
    final target = rides.where(valid).firstOrNull ?? current;
    if (await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                        title: const Text('Cancel request?'),
                        content: const Text(
                            'This closes all pending offers for this request. No cancellation fee will be charged.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Keep ride')),
                          FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Cancel request'))
                        ])) ==
            true &&
        mounted) {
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
      if (mounted) notify('Driver chat is currently unavailable.');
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
  Widget total(int fare, int count) => panel([
        Text('$fare MAD × $count passenger${count == 1 ? "" : "s"}'),
        title('${fare * count} MAD total · Cash')
      ]);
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
    final RideData t = initial!['details'];
    final max = t['seats'] as int;
    void change(int v) => setState(() => amount.text = '$v');
    return [
      const Text("Choose how much you're willing to pay for this ride."),
      route(t),
      if (initial!['driver']?['fullName'] != null)
        line(Icons.person_outline, initial!['driver']['fullName']),
      if (initial!['vehicle'] != null)
        line(
            Icons.directions_car_outlined,
            [
              initial!['vehicle']['color'],
              initial!['vehicle']['make'],
              initial!['vehicle']['model']
            ].whereType<String>().join(' ')),
      Row(children: [
        Expanded(child: Text('Passengers\n$max available seats')),
        IconButton(
            tooltip: 'Remove passenger',
            onPressed: seats > 1 ? () => setState(() => seats--) : null,
            icon: const Icon(Icons.remove)),
        title('$seats'),
        IconButton(
            tooltip: 'Add passenger',
            onPressed: seats < max
                ? () => setState(() {
                      seats++;
                      extra.clear();
                    })
                : null,
            icon: const Icon(Icons.add))
      ]),
      panel([
        title('Your Offer Price'),
        const Text('Per passenger · MAD'),
        Row(children: [
          IconButton.filledTonal(
              tooltip: 'Decrease fare',
              onPressed: price > 1 ? () => change(price - 1) : null,
              icon: const Icon(Icons.remove)),
          Expanded(
              child: TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6)
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 34, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(hintText: 'MAD'),
                  onChanged: (_) => setState(() {}))),
          IconButton.filledTonal(
              tooltip: 'Increase fare',
              onPressed: price < 999999 ? () => change(price + 1) : null,
              icon: const Icon(Icons.add))
        ]),
        if (t['contributionDh'] != null)
          Text('Listed fare · ${t["contributionDh"]} MAD per seat'),
        if (price < 1) const Text('Enter a fare greater than zero.'),
        title('Total offer · ${price * seats} MAD')
      ]),
      if (options.isNotEmpty)
        ExpansionTile(
            title: const Text('Include other drivers'),
            subtitle:
                Text('${extra.length} selected · Same route within 1 hour'),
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
                ? 'Add pickup and destination pins'
                : 'Edit route pins')),
      const Text(
          'Your offer will be sent to the selected drivers. You must confirm a reply to reserve your seats.'),
      action('Send Offer',
          price > 0 && price <= 999999 && seats <= max ? () => run(send) : null)
    ];
  }

  String status(RideData r) => r['status'] == 'REJECTED'
      ? 'Declined'
      : r['status'] == 'CANCELLED'
          ? 'Cancelled'
          : r['expired'] == true
              ? 'Expired'
              : quoted(r)
                  ? 'Waiting for passenger'
                  : 'Awaiting reply';
  List<Widget> waiting() {
    final r = rides.first;
    final n = rides.where(quoted).length;
    return [
      title('Your offer has been sent'),
      if (n == 0) ...[
        const LinearProgressIndicator(),
        const Text('Waiting for drivers to respond to your request.'),
        title('No offers yet'),
        const Text('This screen updates when a driver responds.')
      ],
      total(r['offered_price'], r['seatsBooked']),
      route(r['trip']),
      for (final row in rides)
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(row['trip']['driver']?['fullName'] ?? 'Driver'),
            subtitle: Text(status(row))),
      action(
          'View Responses ($n)',
          n == 0
              ? null
              : () {
                  ScaffoldMessenger.of(context).removeCurrentSnackBar();
                  setState(() => stage = _Stage.offers);
                }),
      TextButton(onPressed: cancel, child: const Text('Cancel Request'))
    ];
  }

  List<Widget> offers() {
    final first = rides.first;
    return [
      title('${rides.where(quoted).length} available offers'),
      Text(
          '${first["trip"]["origin"]} → ${first["trip"]["destination"]} · ${date(first["trip"]["departureAt"])}'),
      Text(
          'You offered ${first["offered_price"]} MAD × ${first["seatsBooked"]}'),
      for (final r in rides)
        if (r['driver_price'] != null)
          panel([
            profile(r),
            Text(status(r)),
            Text(
                '${date(r["trip"]["departureAt"])} · ${r["trip"]["availableSeats"]} available seats'),
            title('${r["driver_price"]} MAD per seat'),
            Text(
                '${r["driver_price"] * r["seatsBooked"]} MAD total · ${difference(r)}'),
            Wrap(children: [
              TextButton(
                  onPressed: () => detail(
                      'Driver profile',
                      Column(children: [
                        profile(r),
                        Text(r['trip']['driver']?['university'] ?? '')
                      ])),
                  child: const Text('View Profile')),
              TextButton(
                  onPressed: () => detail('Driver route', route(r['trip'])),
                  child: const Text('View Route'))
            ]),
            action(
                'Accept Offer',
                quoted(r)
                    ? () => setState(() {
                          selected = r['id'];
                          stage = _Stage.confirm;
                        })
                    : null)
          ])
    ];
  }

  String difference(RideData r) {
    final int delta = r['driver_price'] - r['offered_price'];
    return delta == 0
        ? 'Matches your offer'
        : '${delta.abs()} MAD ${delta < 0 ? "below" : "above"} your offer per seat';
  }

  List<Widget> confirm() {
    final r = current;
    final int quote = r['driver_price'];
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
    final moving = stage == _Stage.riding;
    final arrived = r['arrivedAt'] != null;
    return [
      title(moving
          ? 'On the Way'
          : arrived
              ? 'Driver has arrived'
              : stage == _Stage.pickup
                  ? 'Your ride is confirmed!'
                  : 'Driver location shared'),
      if (arrived && !moving) Text(date(r['arrivedAt'])),
      if (moving && r['startedAt'] != null)
        Text('Started · ${date(r["startedAt"])}'),
      JourneyMap(ride: r, moving: moving),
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
      total(r['accepted_price'], r['seatsBooked']),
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
      total(r['accepted_price'], r['seatsBooked']),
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
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final theme = ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: const Color(0xff0096ff),
        scaffoldBackgroundColor: dark ? null : const Color(0xfff5f8fa),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xff0061a7),
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 54),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)))));
    final ready = rides.isNotEmpty || initial != null;
    return Theme(
        data: theme,
        child: PopScope(
            canPop: !busy && stage != _Stage.confirm && stage != _Stage.offers,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) back();
            },
            child: Scaffold(
                appBar: AppBar(
                    leading: BackButton(onPressed: back),
                    title: Text(ready ? _titles[stage.index] : 'Ride details'),
                    actions: [
                      if (rides.isNotEmpty)
                        IconButton(
                            onPressed: busy ? null : report,
                            tooltip: 'Help · Report a problem',
                            icon: const Icon(Icons.help_outline))
                    ]),
                body: SafeArea(
                    child: Column(children: [
                  if (busy || !ready && error == null)
                    const LinearProgressIndicator(),
                  if (error != null)
                    ListTile(
                        title: Text(error!),
                        trailing: TextButton(
                            onPressed: refresh, child: const Text('Retry'))),
                  if (ready)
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
                                        _Stage.waiting => waiting(),
                                        _Stage.offers => offers(),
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
