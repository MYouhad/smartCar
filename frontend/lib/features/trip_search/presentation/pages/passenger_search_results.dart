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
  bool _requesting = false;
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

  Future<void> _requestRide() async {
    final search = widget.search;
    if (search == null || _requesting) return;
    final draft = await showDialog<_RideRequestDraft>(
        context: context,
        builder: (_) => _NoRideRequestDialog(
            search: search,
            initialSeats: widget.seats,
            initialDeparture: widget.departure));
    if (!mounted || draft == null) return;
    if (draft.editJourney) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _requesting = true);
    try {
      final response =
          await ref.read(rideRequestApiProvider).send('POST', data: {
        'origin': 'Current location',
        'destination': search.destination.name,
        'originAddress': 'Current location',
        'destinationAddress': search.destination.address,
        'originLatitude': search.origin.latitude,
        'originLongitude': search.origin.longitude,
        'destinationLatitude': search.destination.location.latitude,
        'destinationLongitude': search.destination.location.longitude,
        'departureAt': draft.departure!.toUtc().toIso8601String(),
        'seats': draft.seats,
        'notes': draft.notes,
      });
      final body = Map<String, dynamic>.from(response.data as Map);
      final duplicate = body['duplicate'] == true;
      ref.invalidate(myTripRequestsProvider);
      if (!mounted) return;
      setState(() => _requesting = false);
      final viewRequests = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                backgroundColor: _card,
                title: Text(
                    duplicate
                        ? 'A request is already active'
                        : 'Request Sent Successfully!',
                    style: _type(20)),
                content: Text(
                    duplicate
                        ? 'An active request already matches this journey. You can view it and track driver responses.'
                        : 'Your trip request is now visible to available drivers. You’ll be notified when a driver responds.',
                    style: _type(15, color: _sub)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Close')),
                  FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _primary),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(duplicate
                          ? 'View Existing Request'
                          : 'View My Requests'))
                ],
              ));
      if (mounted && viewRequests == true) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const MyRideRequestsPage()));
      }
    } catch (error) {
      if (!mounted) return;
      final data = error is DioException ? error.response?.data : null;
      final message = data is Map && data['error'] is String
          ? data['error'] as String
          : error is StateError
              ? 'Sign in again before sending a trip request.'
              : 'Your request could not be sent. Please retry.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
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
                                          style: _type(14, color: _lavender))),
                                  if (!snapshot.hasError &&
                                      widget.search != null) ...[
                                    const SizedBox(height: 8),
                                    SizedBox(
                                        width: double.infinity,
                                        child: FilledButton(
                                            style: FilledButton.styleFrom(
                                                backgroundColor: _primary),
                                            onPressed: _requesting
                                                ? null
                                                : _requestRide,
                                            child: _requesting
                                                ? const SizedBox.square(
                                                    dimension: 20,
                                                    child:
                                                        CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color:
                                                                Colors.white))
                                                : const Text(
                                                    'Send Request to Drivers')))
                                  ]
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

class _RideRequestDraft {
  const _RideRequestDraft.editJourney()
      : editJourney = true,
        departure = null,
        seats = 0,
        notes = '';

  const _RideRequestDraft({
    required this.departure,
    required this.seats,
    required this.notes,
  }) : editJourney = false;

  final bool editJourney;
  final DateTime? departure;
  final int seats;
  final String notes;
}

class _NoRideRequestDialog extends StatefulWidget {
  const _NoRideRequestDialog({
    required this.search,
    required this.initialSeats,
    required this.initialDeparture,
  });

  final PassengerSearch search;
  final int initialSeats;
  final DateTime? initialDeparture;

  @override
  State<_NoRideRequestDialog> createState() => _NoRideRequestDialogState();
}

class _NoRideRequestDialogState extends State<_NoRideRequestDialog> {
  late final TextEditingController _seats =
      TextEditingController(text: '${widget.initialSeats.clamp(1, 4)}');
  late final TextEditingController _notes = TextEditingController();
  DateTime? _departure;
  String? _error;

  @override
  void initState() {
    super.initState();
    final selected = widget.initialDeparture;
    if (selected != null && selected.isAfter(DateTime.now())) {
      _departure = selected;
    }
  }

  @override
  void dispose() {
    _seats.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _selectDeparture() async {
    final now = DateTime.now();
    final current = _departure;
    final day = await showDatePicker(
      context: context,
      initialDate: current != null && current.isAfter(now) ? current : now,
      firstDate: DateUtils.dateOnly(now),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay.fromDateTime(now)
          : TimeOfDay.fromDateTime(current),
    );
    if (!mounted || time == null) return;
    setState(() {
      _departure =
          DateTime(day.year, day.month, day.day, time.hour, time.minute);
      _error = null;
    });
  }

  void _submit() {
    final seats = int.tryParse(_seats.text.trim());
    final departure = _departure;
    if (departure == null || !departure.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a future departure date and time.');
      return;
    }
    if (seats == null || seats < 1 || seats > 4) {
      setState(() => _error = 'Choose between 1 and 4 seats.');
      return;
    }
    Navigator.of(context).pop(_RideRequestDraft(
      departure: departure,
      seats: seats,
      notes: _notes.text.trim(),
    ));
  }

  InputDecoration _inputDecoration({String? hint, String? helper}) =>
      InputDecoration(
        hintText: hint,
        helperText: helper,
        hintStyle: _type(14, color: _sub, weight: FontWeight.w400),
        helperStyle: _type(12, color: _sub, weight: FontWeight.w400),
        counterStyle: _type(12, color: _sub, weight: FontWeight.w400),
        filled: true,
        fillColor: _raised,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.outlineVariant)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.outlineVariant)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _accent, width: 1.5)),
      );

  @override
  Widget build(BuildContext context) {
    final departure = _departure;
    return Dialog(
      backgroundColor: _card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
              child: Row(children: [
                Expanded(
                    child: Text('No rides available yet',
                        style: _type(20, weight: FontWeight.w700))),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: _sub, size: 20)),
              ])),
          Flexible(
              child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      "We couldn't find a matching ride. Send your journey to available drivers instead.",
                      style: _type(14, color: _sub, weight: FontWeight.w400)),
                  const SizedBox(height: 20),
                  Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: _bg, borderRadius: BorderRadius.circular(16)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Pickup', style: _type(12, color: _sub)),
                            const SizedBox(height: 4),
                            Text('Current location', style: _type(14)),
                            const SizedBox(height: 12),
                            Text('Destination', style: _type(12, color: _sub)),
                            const SizedBox(height: 4),
                            Text(widget.search.destination.name,
                                style: _type(14)),
                          ])),
                  const SizedBox(height: 20),
                  OutlinedButton(
                      onPressed: _selectDeparture,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: _lavender,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          minimumSize: const Size.fromHeight(64),
                          side:
                              const BorderSide(color: AppColors.outlineVariant),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14))),
                      child: Row(children: [
                        const Icon(Icons.schedule_rounded, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text('Departure date and time',
                                  style: _type(12, color: _sub)),
                              const SizedBox(height: 4),
                              Text(
                                  departure == null
                                      ? 'Select date and time'
                                      : DateFormat('dd MMM yyyy · HH:mm')
                                          .format(departure),
                                  style: _type(14, color: _lavender)),
                            ])),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right, size: 20)
                      ])),
                  const SizedBox(height: 20),
                  Text('Number of seats', style: _type(14)),
                  const SizedBox(height: 8),
                  TextField(
                      controller: _seats,
                      keyboardType: TextInputType.number,
                      style: _type(16),
                      cursorColor: _lavender,
                      decoration: _inputDecoration(helper: '1–4 seats'),
                      onChanged: (_) => setState(() => _error = null)),
                  const SizedBox(height: 16),
                  Text('Additional notes (optional)', style: _type(14)),
                  const SizedBox(height: 8),
                  TextField(
                      controller: _notes,
                      maxLength: 1000,
                      minLines: 2,
                      maxLines: 3,
                      style: _type(14, weight: FontWeight.w400),
                      cursorColor: _lavender,
                      decoration: _inputDecoration(
                          hint: 'Pickup instructions or luggage details')),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: _type(13, color: Colors.redAccent))
                  ],
                ]),
          )),
          Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                        onPressed: _submit,
                        style: FilledButton.styleFrom(
                            backgroundColor: _primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14)),
                        child: const Text('Send Request to Drivers',
                            textAlign: TextAlign.center)),
                    const SizedBox(height: 4),
                    TextButton(
                        onPressed: () => Navigator.of(context)
                            .pop(const _RideRequestDraft.editJourney()),
                        style: TextButton.styleFrom(
                            foregroundColor: _lavender,
                            minimumSize: const Size.fromHeight(44)),
                        child: const Text('Edit Journey')),
                  ])),
        ]),
      ),
    );
  }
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
