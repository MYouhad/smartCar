part of 'trip_search_page.dart';

class PassengerSearchResults extends ConsumerStatefulWidget {
  const PassengerSearchResults(
      {super.key,
      this.search,
      this.seats = 1,
      this.budget,
      this.departure,
      this.dateOnly = false});
  final PassengerSearch? search;
  final int seats;
  final double? budget;
  final DateTime? departure;
  final bool dateOnly;
  @override
  ConsumerState<PassengerSearchResults> createState() =>
      _PassengerSearchResultsState();
}

class _PassengerSearchResultsState
    extends ConsumerState<PassengerSearchResults> {
  late Future<List<SearchTripResult>> rows;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    rows = _fetch(ref, widget.search,
        seats: widget.seats,
        budget: widget.budget,
        departure: widget.departure,
        dateOnly: widget.dateOnly);
  }

  Future<void> _open(SearchTripResult trip) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            RideJourney(tripId: trip.id, initialSeats: widget.seats)));
    if (mounted) setState(_load);
  }

  Widget _ride(SearchTripResult trip) {
    final driver = trip.driver;
    final vehicle = trip.vehicle;
    return Container(
        decoration: _panel(),
        child: Material(
            color: Colors.transparent,
            child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _open(trip),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Text(_when(trip.departureAt),
                                    style: _type(14, color: _sub)),
                                Text(
                                    '${_money(trip.contributionDh!)} DH / place',
                                    style: _type(17,
                                        color: _lavender,
                                        weight: FontWeight.w700))
                              ]),
                          const SizedBox(height: 16),
                          _Timeline(
                              origin: trip.origin,
                              destination: trip.destination),
                          const Divider(color: _raised, height: 26),
                          Row(children: [
                            _DriverPhoto(trip: trip),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Row(children: [
                                    Flexible(
                                        child: Text(
                                            driver.fullName ?? 'Conducteur',
                                            style: _type(15))),
                                    if (driver.universityVerified)
                                      const Padding(
                                          padding: EdgeInsets.only(left: 5),
                                          child: Icon(Icons.verified_rounded,
                                              color: _lavender, size: 16))
                                  ]),
                                  if (driver.rating != null)
                                    _detail(Icons.star_rounded,
                                        '${driver.rating!.toStringAsFixed(1)} / 5'),
                                  const SizedBox(height: 4),
                                  Text(
                                      [
                                        if (vehicle != null)
                                          '${vehicle.make} ${vehicle.model}',
                                        '${trip.availableSeats} place${trip.availableSeats > 1 ? "s" : ""}',
                                        if (widget.search != null)
                                          'à ${widget.search!.pickupDistance(trip).toStringAsFixed(1)} km'
                                        else if (trip.routeDistanceKm != null)
                                          '${trip.routeDistanceKm!.toStringAsFixed(1)} km'
                                      ].join(' · '),
                                      style: _type(13,
                                          color: _sub, weight: FontWeight.w400))
                                ])),
                          ]),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: _primary,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(46)),
                              onPressed: () => _open(trip),
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: const Text('Voir les détails et réserver'))
                        ])))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          actions: [
            if (widget.search == null)
              IconButton(
                  tooltip: 'Filter trips',
                  icon: const Icon(Icons.tune),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const PublishRideRequestPage(
                              exploreTrips: true)))),
            IconButton(
                tooltip: 'Actualiser les trajets',
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh_rounded))
          ],
          title: Text(
              widget.search == null ? 'Search a Trip' : 'Trajets disponibles',
              style: _type(19))),
      body: SafeArea(
          child: _Width(
              child: FutureBuilder<List<SearchTripResult>>(
                  future: rows,
                  builder: (context, snapshot) {
                    final items = snapshot.data ?? const <SearchTripResult>[];
                    final waiting =
                        snapshot.connectionState != ConnectionState.done;
                    return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          Text(
                              widget.search == null
                                  ? 'Trips published by drivers'
                                  : 'Vers ${widget.search!.destination.name}',
                              style: _type(22, weight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Text(
                              [
                                '${widget.seats} place${widget.seats > 1 ? "s" : ""}',
                                if (widget.budget != null)
                                  '${_money(widget.budget!)} DH max. par place',
                                if (widget.departure != null)
                                  _when(widget.departure!)
                              ].join(' · '),
                              style: _type(14, color: _sub)),
                          const SizedBox(height: 18),
                          if (waiting)
                            const LinearProgressIndicator(
                                color: _accent, backgroundColor: _raised)
                          else if (snapshot.hasError || items.isEmpty)
                            Container(
                                decoration: _panel(),
                                padding: const EdgeInsets.all(20),
                                child: Column(children: [
                                  const Icon(CupertinoIcons.car_fill,
                                      size: 32, color: _lavender),
                                  const SizedBox(height: 12),
                                  Text(
                                      snapshot.hasError
                                          ? 'Recherche indisponible pour le moment.'
                                          : 'Aucun trajet ne correspond à vos critères.',
                                      textAlign: TextAlign.center,
                                      style: _type(16)),
                                  const SizedBox(height: 8),
                                  TextButton(
                                      onPressed: () => setState(_load),
                                      child: Text('Actualiser',
                                          style: _type(14, color: _lavender))),
                                  TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: Text('Modifier ma recherche',
                                          style: _type(14, color: _lavender)))
                                ]))
                          else
                            for (final trip in items)
                              Padding(
                                  key: ValueKey(trip.id),
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: _ride(trip)),
                        ]);
                  }))));
}

final _photoProvider =
    FutureProvider.autoDispose.family<MemoryImage?, String>((ref, id) async {
  final RideData data = await ref
      .watch(journeyApiProvider)
      .request('/trips/search/${Uri.encodeComponent(id)}/photo');
  final photo = data['photo'];
  return photo is String && photo.isNotEmpty
      ? MemoryImage(base64Decode(photo))
      : null;
});

class _DriverPhoto extends ConsumerWidget {
  const _DriverPhoto({required this.trip});
  final SearchTripResult trip;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = ref.watch(_photoProvider(trip.id)).valueOrNull;
    return CircleAvatar(
        radius: 22,
        backgroundColor: _raised,
        foregroundImage: image,
        child: const Icon(Icons.person_outline_rounded, color: _lavender));
  }
}
