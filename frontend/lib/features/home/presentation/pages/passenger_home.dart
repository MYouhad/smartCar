import 'dart:async';
import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre/maplibre.dart';
import '../../../maps/domain/entities/map_location.dart';
import '../../../maps/domain/entities/place_suggestion.dart';
import '../../../maps/domain/entities/road_route.dart';
import '../../../maps/data/services/place_search_service.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../trip_search/domain/entities/trip_search_filter.dart';
import '../../../reservations/presentation/pages/ride_journey.dart';
import '../../../reservations/data/journey_api.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';

const _filter = TripSearchFilter(page: 1, limit: 50, minSeats: 1);

const campusSurface = Color(0xff160b24),
    campusInk = Color(0xffffffff),
    campusBlue = Color(0xff9565f0),
    _card = Color(0xff28183b),
    _raised = Color(0xff342248),
    _border = Color(0xff45325b),
    _lavender = Color(0xffc6aaff),
    _success = Color(0xff36c995);
const _sky = Color(0xff7040c8),
    _mist = Color(0xff1e1030),
    _chip = Color(0xff45325b),
    _sub = Color(0xffb9adc9);
TextStyle campusTitle(double size, [Color color = campusInk]) =>
    GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.32);
TextStyle _body(double size, [Color color = _sub]) =>
    GoogleFonts.inter(fontSize: size, color: color, height: 1.36);

class PassengerHome extends ConsumerStatefulWidget {
  const PassengerHome(
      {super.key, required this.userId, required this.verified});
  final String? userId;
  final bool verified;
  @override
  ConsumerState<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends ConsumerState<PassengerHome> {
  final destination = TextEditingController();
  final focus = FocusNode();
  final placeSearch = PlaceSearchService();
  Timer? _debounce;
  CancelToken? _searchToken;
  DateTime? _lastSearchAt;
  List<PlaceSuggestion> _suggestions = const [];
  PlaceSuggestion? _selectedPlace;
  RoadRoute? _route;
  String? _searchError, _routeError;
  bool _searching = false, _routing = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchToken?.cancel();
    destination.dispose();
    focus.dispose();
    super.dispose();
  }

  void message(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void choose(String value) {
    focus.unfocus();
    setState(() {
      destination.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length));
      _selectedPlace = null;
      _route = null;
      _routeError = null;
      _routing = false;
      _suggestions = const [];
      _searchError = null;
    });
  }

  void updateQuery(String query) {
    _debounce?.cancel();
    _searchToken?.cancel('Search query changed');
    _selectedPlace = null;
    _route = null;
    _routeError = null;
    if (query.trim().length < 2) {
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _suggestions = const [];
      _searching = true;
      _searchError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      final last = _lastSearchAt;
      if (last != null) {
        final wait =
            const Duration(seconds: 1) - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      if (!mounted || query.trim() != destination.text.trim()) return;
      final token = CancelToken();
      _searchToken = token;
      _lastSearchAt = DateTime.now();
      try {
        final near = ref.read(currentLocationProvider).valueOrNull;
        final results =
            await placeSearch.search(query, near: near, cancelToken: token);
        if (!mounted ||
            token.isCancelled ||
            query.trim() != destination.text.trim()) return;
        setState(() {
          _suggestions = results;
          _searching = false;
        });
      } on DioException catch (error) {
        if (!mounted || CancelToken.isCancel(error)) return;
        setState(() {
          _searching = false;
          _searchError = 'Suggestions indisponibles. Vérifiez votre connexion.';
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _searching = false;
          _searchError = 'Suggestions indisponibles. Réessayez.';
        });
      }
    });
  }

  Future<void> selectPlace(PlaceSuggestion place) async {
    focus.unfocus();
    _debounce?.cancel();
    _searchToken?.cancel('Place selected');
    setState(() {
      _selectedPlace = place;
      destination.value = TextEditingValue(
        text: place.name,
        selection: TextSelection.collapsed(offset: place.name.length),
      );
      _suggestions = const [];
      _searching = false;
      _searchError = null;
      _route = null;
      _routeError = null;
      _routing = true;
    });
    try {
      final origin = await ref.read(currentLocationProvider.future);
      final response = await ref.read(journeyApiProvider).directions(
            startLat: origin.latitude,
            startLng: origin.longitude,
            endLat: place.location.latitude,
            endLng: place.location.longitude,
          );
      if (!mounted || _selectedPlace != place) return;
      setState(() => _route = RoadRoute.fromJson(response));
    } catch (_) {
      if (!mounted || _selectedPlace != place) return;
      setState(() => _routeError =
          'Itinéraire indisponible. Vérifiez la localisation et réessayez.');
    } finally {
      if (mounted && _selectedPlace == place) setState(() => _routing = false);
    }
  }

  Future<void> search() async {
    focus.unfocus();
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => RideJourney(destination: destination.text.trim())));
    if (mounted) ref.invalidate(myReservationsProvider);
  }

  Widget tile(
          {required Widget child,
          Color color = _card,
          VoidCallback? tap,
          double padding = 10,
          bool raised = false,
          bool selected = false}) =>
      DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: selected ? campusBlue : _border),
              boxShadow: [
                BoxShadow(
                    color: raised
                        ? const Color(0x407040c8)
                        : const Color(0x30000000),
                    offset: Offset(0, raised ? 6 : 1),
                    blurRadius: raised ? 20 : 3)
              ]),
          child: Material(
              color: color,
              borderRadius: BorderRadius.circular(17),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: tap,
                  child: Padding(
                      padding: EdgeInsets.all(padding), child: child))));
  Widget destinationSearch() {
    return tile(
        raised: true,
        padding: 8,
        child: Column(children: [
          TextField(
              controller: destination,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
              onChanged: updateQuery,
              style: campusTitle(15),
              decoration: InputDecoration(
                  filled: true,
                  fillColor: _raised,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: const BorderSide(color: _border)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: const BorderSide(color: _border)),
                  hintText: 'Où souhaitez-vous aller ?',
                  hintStyle: campusTitle(14),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: const BorderSide(color: _lavender)),
                  prefixIcon: IconButton(
                      tooltip: 'Rechercher',
                      onPressed: search,
                      icon: const Icon(Icons.search,
                          size: 19, color: campusBlue)),
                  suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        tooltip: 'Effacer',
                        onPressed:
                            destination.text.isEmpty ? null : () => choose(''),
                        icon: const Icon(Icons.cancel_outlined, size: 18),
                        color: campusBlue,
                        disabledColor: const Color(0xffbfc7d5)),
                    IconButton(
                        tooltip: 'Dictée du clavier',
                        onPressed: () {
                          focus.requestFocus();
                          message(
                              'Utilisez le micro de votre clavier pour dicter la destination.');
                        },
                        icon: const Icon(Icons.mic_none,
                            size: 19, color: campusBlue))
                  ]))),
          if (_searching ||
              _searchError != null ||
              _suggestions.isNotEmpty ||
              destination.text.trim().length >= 2)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x10001d33),
                    offset: Offset(0, 2),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _suggestionResults(),
                  if (_suggestions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 2, 10, 7),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text('© OpenStreetMap contributors · Photon',
                            style: _body(9)),
                      ),
                    ),
                ],
              ),
            ),
          if (_selectedPlace != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
              child: Row(children: [
                const Icon(Icons.alt_route, size: 16, color: campusBlue),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _routing
                        ? 'Calcul de l’itinéraire…'
                        : _route != null
                            ? '${_route!.distanceKm.toStringAsFixed(1)} km · ${_route!.durationMinutes} min estimées'
                            : _routeError ?? 'Destination sélectionnée',
                    style: _body(11),
                  ),
                ),
                if (_routeError != null)
                  IconButton(
                    tooltip: 'Réessayer',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => selectPlace(_selectedPlace!),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
              ]),
            ),
        ]));
  }

  IconData _placeIcon(PlaceSuggestion place) {
    final category = place.category;
    if (category.contains('education') || category.contains('university')) {
      return Icons.school_outlined;
    }
    if (category.contains('beach')) return Icons.beach_access_outlined;
    if (category.contains('shop') || category.contains('market')) {
      return Icons.storefront_outlined;
    }
    if (category.contains('railway') || category.contains('station')) {
      return Icons.train_outlined;
    }
    if (category.contains('amenity')) return Icons.place_outlined;
    return Icons.location_on_outlined;
  }

  Widget _suggestionResults() {
    if (_searching) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Text('Recherche de lieux…'),
        ]),
      );
    }
    if (_searchError != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(_searchError!, style: _body(12)),
      );
    }
    if (_suggestions.isEmpty && destination.text.trim().length >= 2) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Aucun lieu correspondant.'),
      );
    }
    if (_suggestions.isEmpty) return const SizedBox.shrink();
    final origin = ref.watch(currentLocationProvider).valueOrNull;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 250),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.only(top: 6),
        itemCount: _suggestions.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 48),
        itemBuilder: (context, index) {
          final place = _suggestions[index];
          final distance = place.distanceFrom(origin);
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => selectPlace(place),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              child: Row(children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: _mist,
                  child: Icon(_placeIcon(place), size: 18, color: campusBlue),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: campusTitle(13)),
                      if (place.address.isNotEmpty)
                        Text(place.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _body(11)),
                    ],
                  ),
                ),
                if (distance.isFinite)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      distance < 1
                          ? '${(distance * 1000).round()} m'
                          : '${distance.toStringAsFixed(1)} km',
                      style: _body(10),
                    ),
                  ),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget transport(bool car, int? price) =>
      Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
            child: tile(
                color: car ? _card : _mist,
                raised: car,
                selected: car,
                tap: car
                    ? search
                    : () => message(
                        'Les trajets à moto ne sont pas encore disponibles.'),
                padding: 0,
                child: const SizedBox.expand())),
        IgnorePointer(
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        CircleAvatar(
                            radius: 19,
                            backgroundColor: car ? _sky : _chip,
                            child: Icon(
                                car
                                    ? Icons.directions_car_outlined
                                    : Icons.two_wheeler_outlined,
                                color: car ? Colors.white : _sub,
                                size: 21)),
                        const SizedBox(width: 7),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(car ? 'Voiture' : 'Moto',
                                  style: campusTitle(15)),
                              Text(car ? '1–4 places' : '1 place',
                                  style: _body(11, car ? _lavender : _sub))
                            ]))
                      ]),
                      const SizedBox(height: 14),
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 5,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(car ? 'Confort & Partage' : 'Rapide & Solo',
                                style: _body(11)),
                            Text(
                                car
                                    ? (price == null
                                        ? 'Sur offre'
                                        : 'Dès $price DH')
                                    : 'Indisponible',
                                style: campusTitle(13, car ? _success : _sub))
                          ])
                    ]))),
        if (car)
          Positioned(
              right: 8,
              top: -10,
              child: IgnorePointer(
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                          color: _sky, borderRadius: BorderRadius.circular(30)),
                      child: Text('RECOMMANDÉ',
                          style: campusTitle(9, Colors.white)))))
      ]);
  Widget pair(Widget left, Widget right) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: left),
        const SizedBox(width: 9),
        Expanded(child: right)
      ]));
  @override
  Widget build(BuildContext context) {
    final gps = ref.watch(currentLocationProvider);
    final rides = ref.watch(tripSearchProvider(_filter));
    final active =
        (ref.watch(myReservationsProvider).valueOrNull ?? const <Reservation>[])
            .where((r) =>
                !r.expired &&
                (r.status == ReservationStatus.confirmed ||
                    r.status == ReservationStatus.pending));
    final narrow = MediaQuery.sizeOf(context).width < 370;
    return ColoredBox(
        color: campusSurface,
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(myReservationsProvider);
                      try {
                        ref.invalidate(tripSearchProvider(_filter));
                        await ref.read(tripSearchProvider(_filter).future);
                      } catch (_) {
                        if (mounted) {
                          message(
                              'Trajets indisponibles. Réessayez plus tard.');
                        }
                      }
                    },
                    child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                            narrow ? 12 : 20, 4, narrow ? 12 : 20, 10),
                        children: [
                          destinationSearch(),
                          const SizedBox(height: 10),
                          _CampusMap(
                              location: gps.valueOrNull,
                              tripCount: rides.valueOrNull?.pagination.total,
                              destination: _selectedPlace?.location,
                              route: _route,
                              retry: () =>
                                  ref.invalidate(currentLocationProvider),
                              search: search),
                          if (active.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            tile(
                                tap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const MyReservationsPage())),
                                child: Row(children: [
                                  const Icon(Icons.event_seat_outlined,
                                      color: campusBlue),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(
                                          'Mes réservations (${active.length})',
                                          style: campusTitle(14))),
                                  const Icon(Icons.chevron_right,
                                      color: campusBlue)
                                ]))
                          ],
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                                child: Text('Mode de transport',
                                    style: campusTitle(15))),
                            Text('Tarifs campus', style: _body(11, campusBlue))
                          ]),
                          const SizedBox(height: 9),
                          pair(transport(true, null), transport(false, null)),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                              onPressed: search,
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: _sky,
                                  foregroundColor: Colors.white,
                                  shadowColor: _sky,
                                  elevation: 5,
                                  minimumSize: const Size.fromHeight(52),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(19),
                                      side: const BorderSide(color: _lavender)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 12)),
                              icon: const Icon(Icons.navigation_outlined),
                              label: Text('Trouver un trajet immédiat',
                                  textAlign: TextAlign.center,
                                  style: campusTitle(
                                      narrow ? 15 : 17, Colors.white)))
                        ])))));
  }
}

class _CampusMap extends StatefulWidget {
  const _CampusMap(
      {required this.location,
      required this.tripCount,
      required this.destination,
      required this.route,
      required this.retry,
      required this.search});
  final MapLocation? location;
  final int? tripCount;
  final MapLocation? destination;
  final RoadRoute? route;
  final VoidCallback retry, search;
  @override
  State<_CampusMap> createState() => _CampusMapState();
}

class _CampusMapState extends State<_CampusMap> {
  MapController? controller;
  bool alternate = false;
  Geographic get point => Geographic(
      lat: widget.location!.latitude, lon: widget.location!.longitude);
  void center() {
    if (widget.location == null) {
      widget.retry();
      return;
    }
    controller?.animateCamera(CameraUpdate.position(center: point, zoom: 15));
  }

  @override
  void didUpdateWidget(_CampusMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location == null && widget.location != null) center();
    if (widget.destination != null &&
        (oldWidget.destination?.latitude != widget.destination!.latitude ||
            oldWidget.destination?.longitude !=
                widget.destination!.longitude)) {
      controller?.animateCamera(CameraUpdate.position(
          center: Geographic(
              lat: widget.destination!.latitude,
              lon: widget.destination!.longitude),
          zoom: 14));
    }
    if (widget.route != null && oldWidget.route != widget.route) {
      final route = widget.route!;
      controller?.animateCamera(CameraUpdate.points([
        ...route.points.map(
            (point) => Geographic(lat: point.latitude, lon: point.longitude)),
      ], padding: const EdgeInsets.all(48)));
    }
  }

  Widget control(String label, IconData icon, VoidCallback onTap) => Material(
      elevation: 4,
      shadowColor: Colors.black26,
      color: _raised,
      shape: const CircleBorder(),
      child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, color: _lavender, size: 20)));
  @override
  Widget build(BuildContext context) {
    final mobile = kIsWeb || Platform.isAndroid || Platform.isIOS;
    final count = widget.tripCount;
    final mapHeight =
        (MediaQuery.sizeOf(context).height * .34).clamp(220.0, 310.0);
    return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
            height: mapHeight,
            child: Stack(fit: StackFit.expand, children: [
              const CustomPaint(painter: _CampusPlan()),
              if (mobile)
                MapLibreMap(
                    key: ValueKey(alternate),
                    options: MapOptions(
                        style: MapStyle.url(
                            'https://tiles.openfreemap.org/styles/${alternate ? "liberty" : "dark"}'),
                        initCamera: CameraUpdate.position(
                            center: widget.location == null
                                ? const Geographic(lat: 30.4278, lon: -9.5981)
                                : point,
                            zoom: widget.location == null ? 12 : 15)),
                    onMapCreated: (c) => controller = c,
                    layers: [
                      if (widget.route != null)
                        PolylineLayer(
                          id: 'destination-route',
                          polylines: [
                            Feature<LineString>(
                              id: 'destination-route-line',
                              geometry: LineString.from(widget.route!.points
                                  .map((point) => Geographic(
                                      lat: point.latitude,
                                      lon: point.longitude))
                                  .toList()),
                            ),
                          ],
                          color: const Expression<Color>.literal(_lavender),
                          width: const Expression<num>.literal(5),
                        ),
                    ],
                    children: [
                      if (widget.location != null || widget.destination != null)
                        WidgetLayer(markers: [
                          if (widget.location != null)
                            Marker(
                                point: point,
                                size: const Size(110, 80),
                                child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(height: 25),
                                      const CircleAvatar(
                                          radius: 14,
                                          backgroundColor: Color(0x667040c8),
                                          child: Icon(
                                              Icons.radio_button_checked,
                                              color: _lavender,
                                              size: 20)),
                                      Container(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 4, horizontal: 12),
                                          decoration: BoxDecoration(
                                              color: _raised,
                                              borderRadius:
                                                  BorderRadius.circular(22)),
                                          child: Text('Vous êtes ici',
                                              style: campusTitle(
                                                  10, Colors.white)))
                                    ])),
                          if (widget.destination != null)
                            Marker(
                              point: Geographic(
                                  lat: widget.destination!.latitude,
                                  lon: widget.destination!.longitude),
                              size: const Size(40, 48),
                              child: const Icon(Icons.location_on,
                                  color: _lavender, size: 36),
                            ),
                        ])
                    ]),
              Positioned(
                  left: 12,
                  top: 12,
                  child: Material(
                      color: _raised,
                      borderRadius: BorderRadius.circular(24),
                      elevation: 2,
                      shadowColor: Colors.black26,
                      child: InkWell(
                          onTap: widget.search,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              child: Row(children: [
                                const Icon(Icons.circle,
                                    size: 12, color: _success),
                                const SizedBox(width: 7),
                                Text(
                                    count == null
                                        ? 'Voir les trajets'
                                        : '$count trajet${count == 1 ? "" : "s"} disponible${count == 1 ? "" : "s"}',
                                    style: campusTitle(11))
                              ]))))),
              if (mobile)
                Positioned(
                    bottom: 28,
                    right: 12,
                    child: Column(children: [
                      control('Recentrer', Icons.my_location, center),
                      const SizedBox(height: 7),
                      control('Changer le fond de carte', Icons.layers_outlined,
                          () => setState(() => alternate = !alternate))
                    ]))
              else
                Center(
                    child: Text('Plan du campus • Illustration',
                        style: campusTitle(13)))
            ])));
  }
}

class _CampusPlan extends CustomPainter {
  const _CampusPlan();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 400, size.height / 320);
    final paint = Paint()..color = const Color(0xffedf3f8);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 400, 320), paint);
    paint.color = const Color(0xffdef0df);
    for (final p in [
      const Offset(0, 0),
      const Offset(390, -52),
      const Offset(-35, 345),
      const Offset(205, 215)
    ]) {
      canvas.drawCircle(p, p.dx == 205 ? 64 : 112, paint);
    }
    canvas.drawOval(const Rect.fromLTWH(35, 248, 70, 44),
        paint..color = const Color(0xffb1d4fc));
    void road(Path path, double width) {
      paint.style = PaintingStyle.stroke;
      canvas.drawPath(
          path,
          paint
            ..color = Colors.white
            ..strokeWidth = width + 5);
      canvas.drawPath(
          path,
          paint
            ..color = const Color(0xffd5e2ed)
            ..strokeWidth = width);
    }

    road(
        Path()
          ..moveTo(-20, 150)
          ..quadraticBezierTo(150, 130, 220, 110)
          ..lineTo(420, 80),
        20);
    road(
        Path()
          ..moveTo(210, -20)
          ..lineTo(205, 340),
        16);
    road(
        Path()
          ..moveTo(50, 0)
          ..quadraticBezierTo(80, 120, 180, 180)
          ..quadraticBezierTo(280, 240, 400, 240),
        9);
  }

  @override
  bool shouldRepaint(_CampusPlan oldDelegate) => false;
}
