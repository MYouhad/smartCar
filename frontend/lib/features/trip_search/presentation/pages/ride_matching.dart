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
  String? previousError;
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
    if (model.error == MatchingController.unavailable &&
        previousError != model.error) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
            const SnackBar(content: Text(MatchingController.unavailable)));
    }
    previousError = model.error;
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

  Future<void> _decide([RideData? selected]) async {
    if (dialog || model.busy || model.done) return;
    dialog = true;
    final offer = selected == null ? null : await model.preview(selected);
    if (!mounted || (selected != null && offer == null)) {
      dialog = false;
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => ListenableBuilder(
            listenable: model,
            builder: (context, _) {
              final withdrawn = offer != null &&
                  !model.offers.any((o) =>
                      o['id'] == offer['id'] && o['price'] == offer['price']);
              return AlertDialog(
                  scrollable: true,
                  backgroundColor: _card,
                  title: Text(
                      offer == null ? 'Cancel request?' : 'Confirm Booking',
                      style: _type(21)),
                  content: Text(
                      withdrawn
                          ? MatchingController.unavailable
                          : model.offline && offer != null
                              ? 'Connection interrupted. Reconnecting...'
                              : offer == null
                                  ? 'This will stop matching and close all pending offers.'
                                  : '${offer["driver"]["fullName"]}\n${offer["origin"]} → ${offer["destination"]}\n${_when(DateTime.parse(offer["departure"]))}\n${offer["vehicle"]["make"]} ${offer["vehicle"]["model"]} · ${offer["vehicle"]["color"]}\n${offer["requestedSeats"]} × ${offer["price"]} DH · ${_money((offer["total"] as num).toDouble())} DH total',
                      style: _type(16)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: Text(offer == null ? 'Keep looking' : 'Back',
                            style: _type(14, color: _lavender))),
                    FilledButton(
                        style:
                            FilledButton.styleFrom(backgroundColor: _primary),
                        onPressed: withdrawn ||
                                model.done ||
                                (model.offline && offer != null)
                            ? null
                            : () => Navigator.pop(c, true),
                        child:
                            Text(offer == null ? 'Cancel request' : 'Confirm'))
                  ]);
            }));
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
    final count = model.accepted.length;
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
          count == 1
              ? 'One driver accepted your offer.'
              : '$count drivers accepted your offer!',
          count == 1 ? '' : 'Several drivers are interested in your trip.',
          Icons.check_circle_rounded
        ),
      _ => (
          'Looking for drivers...',
          'Still waiting for drivers to accept your offer.',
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
                  Text('${_money(model.proposedPrice)} DH',
                      style:
                          _type(26, color: _lavender, weight: FontWeight.w800))
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      '${model.seats} ${model.seats == 1 ? "seat" : "seats"} · Total',
                      style: _type(12, color: _sub)),
                  Text('${_money(model.proposedTotal)} DH', style: _type(20))
                ])
              ]),
          const Divider(color: AppColors.outlineVariant, height: 26),
          if (model.offers.isEmpty)
            _Timeline(origin: 'Ma position', destination: s.destination.name)
          else
            Text('Ma position → ${s.destination.name}', style: _type(15)),
          const SizedBox(height: 14),
          Wrap(spacing: 16, runSpacing: 8, children: [
            _detail(Icons.route_rounded, '${_money(s.route.distanceKm)} km'),
            _detail(Icons.schedule, '${s.route.durationMinutes} min'),
            _detail(
                Icons.calendar_month_outlined,
                q.departure == null
                    ? 'Flexible departure'
                    : _when(q.departure!))
          ])
        ]));
  }

  Widget _offer(RideData o, [VoidCallback? close]) {
    final d = o['driver'], v = o['vehicle'];
    final price = (o['price'] as num).toDouble();
    final accepted = price == model.proposedPrice;
    final bike = v['vehicleType'] == 'MOTORCYCLE';
    final profile = Row(children: [
      CircleAvatar(
          radius: 23,
          backgroundColor: _raised,
          foregroundImage: o['photo'] == null
              ? null
              : photos.putIfAbsent(
                  o['id'], () => MemoryImage(base64Decode(o['photo']))),
          child: const Icon(Icons.person, color: _lavender)),
      const SizedBox(width: 10),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(
              child: Text(d['fullName'],
                  style: _type(16, weight: FontWeight.w800))),
          if (d['universityVerified'] == true)
            const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Tooltip(
                    message: 'University verified',
                    child: Icon(Icons.verified, color: _lavender, size: 17)))
        ]),
        const SizedBox(height: 3),
        _detail(
            Icons.star_rounded,
            o['rating'] == null
                ? 'No reviews yet'
                : '${o["rating"]} · ${o["reviews"]} reviews')
      ]))
    ]);
    final fare = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text('${_money(price)} DH',
          style: _type(21, color: _lavender, weight: FontWeight.w800)),
      Text('per seat', style: _type(12, color: _sub))
    ]);
    return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(15),
        decoration: _panel(),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LayoutBuilder(
              builder: (context, box) => box.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(16) > 18
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [profile, const SizedBox(height: 8), fare])
                  : Row(children: [
                      Expanded(child: profile),
                      const SizedBox(width: 8),
                      fare
                    ])),
          const SizedBox(height: 12),
          _detail(bike ? Icons.two_wheeler : Icons.directions_car_rounded,
              '${v["make"]} ${v["model"]} · ${v["color"]}'),
          const SizedBox(height: 6),
          Wrap(spacing: 14, runSpacing: 6, children: [
            _detail(Icons.event_seat_outlined, '${o["seats"]} seats available'),
            if (v['verificationStatus'] == 'APPROVED')
              _detail(Icons.verified_outlined, 'Verified vehicle')
          ]),
          const Divider(height: 22, color: AppColors.outlineVariant),
          Text('${o["origin"]} → ${o["destination"]}', style: _type(14)),
          const SizedBox(height: 6),
          Wrap(spacing: 14, runSpacing: 6, children: [
            _detail(Icons.schedule, _when(DateTime.parse(o['departure']))),
            if (o['pickupKm'] != null)
              _detail(Icons.near_me_outlined,
                  '${o["pickupKm"].toStringAsFixed(1)} km from pickup')
          ]),
          const SizedBox(height: 12),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 6,
              children: [
                Text(accepted ? '✓ Accepted' : 'Counteroffer',
                    style: _type(14, color: _lavender)),
                Text('${_money((o["total"] as num).toDouble())} DH total',
                    style: _type(15, weight: FontWeight.w800))
              ]),
          const SizedBox(height: 12),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
              onPressed: model.busy || model.offline || model.error != null
                  ? null
                  : () {
                      close?.call();
                      _decide(o);
                    },
              child: const Text('Choose this driver'))
        ]));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(matchSignalProvider, (_, next) {
      if (next != null) model.refresh();
    });
    final comparing = model.offers.isNotEmpty;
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
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              comparing
                                  ? 'Drivers interested in your trip'
                                  : 'Ride Matching',
                              style: _type(20, weight: FontWeight.w800))),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              comparing
                                  ? 'Choose the driver that best suits you'
                                  : 'Finding drivers for your trip',
                              style: _type(13, color: _sub)))
                    ])),
            body: SafeArea(
                top: false,
                child: LayoutBuilder(builder: (context, box) {
                  final map = _map();
                  final compact = comparing || box.maxHeight < 500;
                  final details = ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      children: [
                        if (comparing) _Width(child: _status()),
                        if (comparing) const SizedBox(height: 12),
                        if (compact)
                          _Width(
                              child: SizedBox(
                                  height: comparing ? 216 : 235, child: map)),
                        if (compact) const SizedBox(height: 12),
                        if (!comparing) _Width(child: _status()),
                        if (!comparing) const SizedBox(height: 16),
                        _Width(child: _summary()),
                        if (comparing) const SizedBox(height: 16),
                        for (final offer in model.accepted)
                          _Width(child: _offer(offer)),
                        if (model.counters.isNotEmpty)
                          _Width(
                              child: Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text('Counteroffers',
                                      style: _type(17, color: _lavender)))),
                        for (final offer in model.counters)
                          _Width(child: _offer(offer)),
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
