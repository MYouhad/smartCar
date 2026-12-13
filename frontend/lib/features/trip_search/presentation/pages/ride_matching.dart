part of 'trip_search_page.dart';

class RideMatching extends ConsumerStatefulWidget {
  const RideMatching({super.key, required this.request, required this.initial});
  final MatchRequest request;
  final RideData initial;
  @override
  ConsumerState<RideMatching> createState() => _RideMatchingState();
}

class _RideMatchingState extends ConsumerState<RideMatching>
    with WidgetsBindingObserver {
  late final MatchingController model;
  final seen = <String>{};
  bool dialog = false;
  final photos = <String, MemoryImage>{};
  MatchRequest get q => widget.request;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    model = MatchingController(ref.read(journeyApiProvider), q, widget.initial)
      ..addListener(_changed);
    model.refresh();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (model.done) ref.invalidate(myReservationsProvider);
    photos.removeWhere(
        (id, _) => !model.offers.any((offer) => offer['id'] == id));
    final fresh = model.offers.where((o) => seen.add(o['id'])).toList();
    if (fresh.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: _raised,
          content: Text(
              fresh.length == 1
                  ? '${fresh.first["driver"]["fullName"]} sent an offer.'
                  : '${fresh.length} new driver offers.',
              style: _type(14))));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      model.pause(state != AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    model.dispose();
    super.dispose();
  }

  Future<void> _decide([RideData? offer]) async {
    if (dialog || model.busy || model.done) return;
    dialog = true;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                scrollable: true,
                backgroundColor: _card,
                title: Text(
                    offer == null ? 'Cancel request?' : 'Confirm reservation?',
                    style: _type(21)),
                content: Text(
                    offer == null
                        ? 'This will stop matching and close all pending offers.'
                        : '${offer["driver"]["fullName"]}\n${offer["origin"]} → ${offer["destination"]}\n${_when(DateTime.parse(offer["departure"]))}\n${q.seats} × ${offer["price"]} DH · ${_money(offer["price"] * 1.0 * q.seats)} DH total',
                    style: _type(16)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: Text(offer == null ? 'Keep looking' : 'Back',
                          style: _type(14, color: _lavender))),
                  FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _primary),
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(offer == null ? 'Cancel request' : 'Confirm'))
                ]));
    dialog = false;
    if (mounted && ok == true) await model.act(offer);
  }

  Widget _map() {
    final s = q.search;
    return ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: CampusMap(
            location: s.origin,
            destination: s.destination.location,
            destinationName: s.destination.name,
            trips: const [],
            route: s.route,
            retry: () {},
            openRide: (_) {},
            onDestinationTap: () {},
            extraMarkers: [
              for (final o in model.offers)
                if (!model.offline && o['location'] != null)
                  if (o['location'] case final Map p
                      when DateTime.now().millisecondsSinceEpoch - p['at'] <
                          60000)
                    Marker(
                        point:
                            Geographic(lat: p['latitude'], lon: p['longitude']),
                        size: const Size.square(46),
                        child: Material(
                            color: _primary,
                            shape: const CircleBorder(
                                side: BorderSide(color: _lavender)),
                            child: IconButton(
                                tooltip: o['driver']['fullName'],
                                icon: const Icon(Icons.directions_car_rounded,
                                    color: Colors.white),
                                onPressed: () => showModalBottomSheet<void>(
                                    context: context,
                                    backgroundColor: _bg,
                                    builder: (c) => SafeArea(
                                        child: SingleChildScrollView(
                                            padding: const EdgeInsets.all(16),
                                            child: _offer(
                                                o, () => Navigator.pop(c))))))))
            ]));
  }

  Widget _status() {
    final count = model.offers.length;
    final (title, detail, icon) = switch (model.status) {
      'accepted' => (
          'Reservation confirmed',
          'Your driver is booked.',
          Icons.check_circle_outline
        ),
      'cancelled' => (
          'Request closed',
          'Your ride request has been cancelled.',
          Icons.cancel_outlined
        ),
      'expired' => (
          'Request expired',
          'Your request has expired. You can submit a new request.',
          Icons.schedule
        ),
      _ when model.offline => (
          'Connection interrupted. Reconnecting...',
          '',
          Icons.wifi_off_rounded
        ),
      _ when model.error != null => (
          'Unable to update',
          model.error!,
          Icons.error_outline
        ),
      'pending' => (
          'Request submitted',
          'Checking your route…',
          Icons.schedule
        ),
      'offers_received' when count > 0 => (
          '$count ${count == 1 ? "offer" : "offers"}',
          count > 1
              ? 'Multiple drivers are interested in your trip.'
              : model.offers.first['price'] == q.price
                  ? 'Great news! A driver has accepted your offer.'
                  : 'A driver proposed a different fare.',
          Icons.local_offer_outlined
        ),
      _ => (
          'Looking for drivers...',
          model.snapshot['invited'] == 0
              ? 'No available drivers found yet. Your request is still active.'
              : "We're finding drivers who can accept your offer.",
          Icons.directions_car_filled_rounded
        )
    };
    return Row(children: [
      if (model.status == 'searching' &&
          !model.offline &&
          model.error == null &&
          !MediaQuery.disableAnimationsOf(context))
        const _Pulse()
      else
        Icon(icon, color: _lavender, size: 34),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: _type(18, weight: FontWeight.w800)),
        if (detail.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(detail, style: _type(13, color: _sub)))
      ])),
      if (model.offline || model.error != null)
        IconButton(
            tooltip: 'Retry',
            onPressed: model.refresh,
            icon: const Icon(Icons.refresh, color: _lavender))
    ]);
  }

  Widget _summary() {
    final s = q.search;
    return Container(
        decoration: _panel(),
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 6,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Your offer per seat', style: _type(12, color: _sub)),
                  Text('${_money(q.price)} DH',
                      style:
                          _type(26, color: _lavender, weight: FontWeight.w800))
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${q.seats} ${q.seats == 1 ? "seat" : "seats"} · Total',
                      style: _type(12, color: _sub)),
                  Text('${_money(q.price * q.seats)} DH', style: _type(20))
                ])
              ]),
          const Divider(color: Color(0xff45325B), height: 26),
          _Timeline(origin: 'Ma position', destination: s.destination.name),
          const SizedBox(height: 14),
          Wrap(spacing: 16, runSpacing: 8, children: [
            _detail(Icons.route_rounded, '${_money(s.route.distanceKm)} km'),
            _detail(Icons.schedule, '${s.route.durationMinutes} min'),
            if (q.departure != null)
              _detail(Icons.calendar_month_outlined, _when(q.departure!))
          ])
        ]));
  }

  Widget _offer(RideData o, [VoidCallback? close]) {
    final d = o['driver'], v = o['vehicle'];
    final price = (o['price'] as num).toDouble();
    return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: _panel(),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
                radius: 23,
                backgroundColor: _raised,
                foregroundImage: o['photo'] == null
                    ? null
                    : photos.putIfAbsent(
                        o['id'], () => MemoryImage(base64Decode(o['photo']))),
                child: const Icon(Icons.person, color: _lavender)),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(d['fullName'],
                      style: _type(17, weight: FontWeight.w800)),
                  _detail(
                      Icons.star_rounded,
                      o['rating'] == null
                          ? 'No reviews yet'
                          : '${o["rating"]} · ${o["reviews"]} reviews')
                ])),
            if (d['universityVerified'] == true)
              const Tooltip(
                  message: 'University verified',
                  child: Icon(Icons.verified, color: _lavender))
          ]),
          const SizedBox(height: 14),
          _detail(Icons.directions_car_rounded,
              '${v["make"]} ${v["model"]} · ${v["color"]} · ${o["seats"]} available'),
          if (v['verificationStatus'] == 'APPROVED')
            _detail(Icons.verified_outlined, 'Vehicle verified'),
          const Divider(height: 24, color: _raised),
          _Timeline(origin: o['origin'], destination: o['destination']),
          const SizedBox(height: 12),
          _detail(Icons.route,
              'Matching destination · ${o["pickupKm"].toStringAsFixed(1)} km to pickup'),
          _detail(Icons.schedule, _when(DateTime.parse(o['departure']))),
          const SizedBox(height: 12),
          Text(
              '${price == q.price ? "Accepted" : "Counteroffer"} · ${_money(price)} DH / seat',
              style: _type(16, color: _lavender)),
          const SizedBox(height: 10),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48)),
              onPressed: model.busy || model.offline || model.error != null
                  ? null
                  : () {
                      close?.call();
                      _decide(o);
                    },
              child: const Text('Choose Driver'))
        ]));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(matchSignalProvider, (_, next) {
      if (next != null) model.refresh();
    });
    return PopScope(
        canPop: model.done,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _decide();
        },
        child: Scaffold(
            backgroundColor: _bg,
            appBar: AppBar(
                backgroundColor: _bg,
                foregroundColor: _lavender,
                surfaceTintColor: Colors.transparent,
                centerTitle: false,
                toolbarHeight: 72,
                titleSpacing: 0,
                title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ride Matching',
                          style: _type(21, weight: FontWeight.w800)),
                      Text('Finding drivers for your trip',
                          style: _type(13, color: _sub))
                    ])),
            body: SafeArea(
                top: false,
                child: LayoutBuilder(builder: (context, box) {
                  final map = _map();
                  final compact =
                      box.maxHeight < (model.offers.isEmpty ? 500 : 640);
                  final details = ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      children: [
                        if (compact) SizedBox(height: 235, child: map),
                        if (compact) const SizedBox(height: 16),
                        _Width(child: _status()),
                        const SizedBox(height: 16),
                        for (final offer in model.offers)
                          _Width(child: _offer(offer)),
                        _Width(child: _summary())
                      ]);
                  return Column(children: [
                    if (!compact)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: SizedBox(
                              height: box.maxHeight *
                                  (model.offers.isEmpty ? .43 : .34),
                              child: map)),
                    Expanded(child: details),
                    if (model.busy)
                      const LinearProgressIndicator(color: _lavender)
                    else if (model.status == 'accepted')
                      FilledButton(
                          onPressed: () => Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => RideJourney(
                                      reservationId:
                                          model.snapshot['bookingId']))),
                          child: const Text('View reservation'))
                    else
                      TextButton(
                          onPressed: model.done
                              ? () => Navigator.pop(context)
                              : () => _decide(),
                          child: Text(
                              model.done ? 'Back to pricing' : 'Cancel request',
                              style: _type(15, color: _lavender)))
                  ]);
                }))));
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();
  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: 62,
      child: AnimatedBuilder(
          animation: pulse,
          builder: (_, child) => Stack(alignment: Alignment.center, children: [
                for (int i = 0; i < 3; i++)
                  Transform.scale(
                      scale: .48 + .52 * ((pulse.value + i / 3) % 1),
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _accent.withValues(
                                  alpha:
                                      .22 * (1 - (pulse.value + i / 3) % 1))),
                          child: const SizedBox.expand())),
                child!
              ]),
          child: const CircleAvatar(
              radius: 16,
              backgroundColor: _primary,
              child: Icon(Icons.directions_car_rounded,
                  size: 20, color: Colors.white))));
}
