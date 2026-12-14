import '../../../../app/theme/app_colors.dart';
import 'dart:async';
import '../widgets/passenger_ride_options.dart';
import '../../../ride_requests/ride_requests.dart';
import 'passenger_route_overlay.dart';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:maplibre/maplibre.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';

import '../../../trip_search/domain/entities/search_trips.dart';
import '../../../trip_search/presentation/pages/trip_search_page.dart';
import '../../../trip_search/domain/entities/passenger_search.dart';
import '../../../maps/domain/entities/map_location.dart';
import '../../../maps/domain/entities/place_suggestion.dart';
import '../../../maps/domain/entities/road_route.dart';
import '../../../maps/data/services/place_search_service.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../trip_search/domain/entities/trip_search_filter.dart';
import '../../../reservations/presentation/pages/ride_journey.dart';
import '../../../reservations/data/journey_api.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';

const _nearbyKm = PassengerSearch.pickupRadiusKm;

const campusSurface = AppColors.surface,
    _base = AppColors.surfaceContainerLowest,
    _card = AppColors.surfaceContainerLow,
    _raised = AppColors.surfaceContainerHigh,
    _purple = AppColors.primary,
    _accent = AppColors.secondary,
    _lavender = AppColors.inversePrimary,
    _sub = AppColors.onSurfaceVariant,
    _border = AppColors.outlineVariant;
TextStyle _title(double size, [Color color = Colors.white]) => TextStyle(
    fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1.3);
TextStyle _body(double size, [Color color = _sub]) =>
    TextStyle(fontSize: size, color: color, height: 1.35);

class PassengerHome extends ConsumerStatefulWidget {
  const PassengerHome(
      {super.key,
      this.displayName,
      this.unread = false,
      required this.userId,
      required this.verified});
  final String? userId, displayName;
  final bool unread;
  final bool verified;
  @override
  ConsumerState<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends ConsumerState<PassengerHome> {
  TripSearchFilter _filter = const TripSearchFilter(limit: 50, minSeats: 1);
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
  final history = <String>[];
  String get historyKey => 'passenger.destinations.${widget.userId}';
  @override
  void initState() {
    super.initState();
    focus.addListener(_refreshFocus);
    if (widget.userId != null) _loadHistory();
  }

  final _sheet = DraggableScrollableController();
  final _summaryKey = GlobalKey();
  double _rest = .43;
  void _showSummary() {
    final summary = _summaryKey.currentContext;
    if (summary != null) {
      Scrollable.ensureVisible(summary,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    }
    _moveSheet(_rest);
  }

  void _moveSheet(double size) {
    if (_sheet.isAttached) {
      _sheet.animateTo(size,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic);
    }
  }

  void _refreshFocus() {
    setState(() {});
    if (focus.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && focus.hasFocus) _moveSheet(.94);
      });
    }
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted && history.isEmpty) {
      setState(() => history.addAll(prefs.getStringList(historyKey) ?? []));
    }
  }

  Future<void> remember(PlaceSuggestion place) async {
    if (widget.userId == null) return;
    history.insert(
        0,
        jsonEncode([
          place.name,
          place.address,
          place.location.latitude,
          place.location.longitude
        ]));
    if (history.length > 30) history.removeLast();
    final key = historyKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, history);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchToken?.cancel();
    destination.dispose();
    focus.dispose();
    _sheet.dispose();
    super.dispose();
  }

  void updateQuery(String query) {
    _debounce?.cancel();
    _searchToken?.cancel('Search query changed');
    _selectedPlace = null;
    _requestId++;
    _routeOrigin = null;
    _routing = false;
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
        if (wait > Duration.zero) {
          await Future<void>.delayed(wait);
        }
      }
      if (!mounted ||
          _selectedPlace != null ||
          query.trim() != destination.text.trim()) {
        return;
      }
      final token = CancelToken();
      _searchToken = token;
      _lastSearchAt = DateTime.now();
      try {
        final near = ref.read(currentLocationProvider).valueOrNull;
        final results = await placeSearch.search(query,
            nearbyKm: _nearbyKm, near: near, cancelToken: token);
        if (!mounted ||
            token.isCancelled ||
            query.trim() != destination.text.trim()) {
          return;
        }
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

  int _requestId = 0;
  MapLocation? _routeOrigin;
  Future<void> selectPlace(PlaceSuggestion place) async {
    focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selectedPlace == place && !focus.hasFocus) {
        _showSummary();
      }
    });
    unawaited(remember(place));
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
    });
    await _loadRoute(place);
  }

  Future<void> _loadRoute(PlaceSuggestion place) async {
    final id = ++_requestId;
    bool current() => mounted && id == _requestId && _selectedPlace == place;
    setState(() {
      _routeOrigin = null;
      _route = null;
      _routing = true;
      _routeError = null;
    });
    MapLocation? start;
    try {
      // The home provider can outlive a trip. Request a fresh fix for each selection.
      final fix = await ref
          .refresh(currentLocationProvider.future)
          .timeout(const Duration(seconds: 16));
      if (!current()) return;
      if (!fix.isValid) {
        throw const FormatException('Invalid GPS position');
      }
      start = fix;
      setState(() => _routeOrigin = fix);
      final response = await ref
          .read(journeyApiProvider)
          .directions(
            startLat: start.latitude,
            startLng: start.longitude,
            endLat: place.location.latitude,
            endLng: place.location.longitude,
          )
          .timeout(const Duration(seconds: 22));
      if (!current()) return;
      final route = RoadRoute.fromJson(response);
      setState(() => _route = route);
    } catch (error) {
      if (!current()) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(() => _routeError = start == null
          ? 'Autorisez la localisation, puis réessayez.'
          : status == 401 || status == 403 || error is StateError
              ? 'Session expirée. Reconnectez-vous.'
              : status == 404
                  ? 'Aucun itinéraire routier trouvé.'
                  : error is DioException && status == null
                      ? 'Connexion au serveur impossible.'
                      : 'Service de calcul du trajet indisponible.');
    } finally {
      if (current()) setState(() => _routing = false);
    }
  }

  void _retryRoute() {
    final place = _selectedPlace;
    if (place == null) return;
    _loadRoute(place);
  }

  Widget routeSummary() {
    final route = _route;
    return Padding(
        key: _summaryKey,
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          if (_routing)
            const SizedBox.square(
                dimension: 18,
                child:
                    CircularProgressIndicator(strokeWidth: 2, color: _lavender))
          else
            Icon(
                route == null
                    ? CupertinoIcons.exclamationmark_circle
                    : CupertinoIcons.map,
                color: _lavender,
                size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(
                  _routing
                      ? 'Calcul de l’itinéraire…'
                      : _routeError ??
                          '${route!.distanceKm.toStringAsFixed(1)} km  ·  ${route.durationMinutes} min',
                  style: _title(14, _lavender))),
          if (_routeError != null)
            IconButton(
                tooltip: 'Réessayer le trajet',
                onPressed: _retryRoute,
                icon: const Icon(CupertinoIcons.refresh, color: _lavender))
        ]));
  }

  Future<void> open(Widget page) async {
    focus.unfocus();
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) {
      ref.invalidate(myReservationsProvider);
      ref.invalidate(tripSearchProvider(_filter));
    }
  }

  void openRide(SearchTripResult t) => open(RideJourney(tripId: t.id));
  void clear() {
    destination.clear();
    updateQuery('');
    focus.requestFocus();
  }

  List<PlaceSuggestion> suggestions(
      List<SearchTripResult> rides, MapLocation? gps) {
    final places = <String, PlaceSuggestion>{};
    final scores = <String, double>{};
    final query = destination.text.trim().toLowerCase();
    void add(PlaceSuggestion p, double weight) {
      final key =
          '${p.name.toLowerCase()}:${p.location.latitude.toStringAsFixed(3)}:${p.location.longitude.toStringAsFixed(3)}';
      places.putIfAbsent(key, () => p);
      scores[key] = (scores[key] ?? 0) + weight;
    }

    for (final (index, entry) in history.indexed) {
      try {
        final row = jsonDecode(entry) as List;
        final p = _place(
            row[0], MapLocation(latitude: row[2], longitude: row[3]), row[1]);
        if (p.searchText.contains(query)) add(p, 5 + 3 / (index + 1));
      } catch (_) {
        continue;
      }
    }
    for (final t in rides) {
      final end = _point(t, true);
      if (end == null || !t.destination.toLowerCase().contains(query)) continue;
      add(_place(t.destination, end, 'Trajet depuis ${t.origin}'),
          1 + 2 / (1 + _distance(t, gps)));
    }
    for (final (index, p) in _suggestions.indexed) {
      add(p, 4 - index * .35);
    }
    double score(String key) {
      final p = places[key]!;
      final campus =
          RegExp('universit|facult|campus|école|institut', caseSensitive: false)
              .hasMatch(p.name);
      return scores[key]! + (campus ? 2 : 0) + 2 / (1 + p.distanceFrom(gps));
    }

    final keys = places.keys.toList()
      ..sort((a, b) {
        final aLocal = places[a]!.distanceFrom(gps) <= _nearbyKm;
        final bLocal = places[b]!.distanceFrom(gps) <= _nearbyKm;
        if (aLocal != bLocal) return aLocal ? -1 : 1;
        return score(b).compareTo(score(a));
      });
    final shown = keys.take(5).toList();
    if (query.isNotEmpty) {
      final exact = keys
          .where((key) => places[key]!.name.toLowerCase() == query)
          .firstOrNull;
      if (exact != null && !shown.contains(exact)) shown.add(exact);
    }
    return shown.map((k) => places[k]!).toList();
  }

  Widget header() {
    final name = widget.displayName?.trim().split(RegExp(r'\s+')).first ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (name.isNotEmpty) Text(name, style: _body(14, _lavender)),
      const SizedBox(height: 4),
      Text('Where do you want to go?', style: _title(24)),
      const SizedBox(height: 6),
      Text('Find your next ride or request a driver for your journey.',
          style: _body(14)),
    ]);
  }

  Future<void> _planJourney() async {
    final published = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const PublishRideRequestPage()));
    if (published == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Request sent to drivers.'),
          action: SnackBarAction(
              label: 'My Trip Requests',
              onPressed: () => open(const MyRideRequestsPage()))));
    }
  }

  Widget mapActions() {
    Widget button(Widget child) => Material(
        color: _base,
        elevation: 5,
        shadowColor: Colors.black45,
        shape: const CircleBorder(),
        child: child);
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      button(IconButton(
          tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
          onPressed: () => Scaffold.of(context).openDrawer(),
          icon: const Icon(Icons.menu, color: Colors.white))),
      button(IconButton(
          tooltip: 'Notifications',
          onPressed: () => open(const NotificationsPage()),
          icon: Badge(
              isLabelVisible: widget.unread,
              backgroundColor: _accent,
              child: const Icon(CupertinoIcons.bell, color: Colors.white))))
    ]);
  }

  void _configureSearch() {
    final place = _selectedPlace;
    if (place == null) {
      // The trip card must remain an action even before a destination has
      // been selected. Open the general results list instead of merely
      // focusing an already-focused search field (which looked like a no-op).
      open(const PassengerSearchResults());
      return;
    }
    final start = _routeOrigin;
    final route = _route;
    if (start == null || route == null) {
      if (!_routing) _retryRoute();
      return;
    }
    open(TripSearchPage(
        search: PassengerSearch(
            origin: start,
            destination: place,
            route: route,
            userId: widget.userId)));
  }

  Widget rideAction(int? count) => Material(
      color: _card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: _routing ? null : _configureSearch,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              child: Row(children: [
                Image.asset('assets/images/passenger-car.png',
                    width: MediaQuery.sizeOf(context).width < 360 ? 78 : 96,
                    height: 48,
                    fit: BoxFit.contain,
                    cacheWidth: 320,
                    excludeFromSemantics: true),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('Rechercher un trajet', style: _title(15)),
                      const SizedBox(height: 3),
                      Text(
                          _routing
                              ? 'Calcul du trajet…'
                              : _selectedPlace != null && _route == null
                                  ? 'Réessayer le trajet'
                                  : count == null || count == 0
                                      ? 'Explorer les départs'
                                      : count == 1
                                          ? '1 trajet disponible'
                                          : '$count trajets disponibles',
                          style: _body(12, _lavender))
                    ])),
                const Icon(CupertinoIcons.chevron_right,
                    color: _lavender, size: 20)
              ]))));
  Widget searchBox(List<PlaceSuggestion> options, MapLocation? gps) {
    final show = focus.hasFocus;
    final outline = OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: _border));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
          controller: destination,
          focusNode: focus,
          onChanged: updateQuery,
          style: _title(15),
          cursorColor: _lavender,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {
            if (_selectedPlace != null) {
              selectPlace(_selectedPlace!);
            } else if (options.isNotEmpty) {
              selectPlace(options.first);
            } else {
              focus.requestFocus();
            }
          },
          decoration: InputDecoration(
              filled: true,
              fillColor: _raised,
              enabledBorder: outline,
              border: outline,
              focusedBorder: outline.copyWith(
                  borderSide: const BorderSide(color: _accent, width: 1.5)),
              prefixIcon:
                  const Icon(CupertinoIcons.search, color: _lavender, size: 26),
              hintText: 'Où souhaitez-vous aller ?',
              hintStyle: _title(15),
              hintMaxLines: 2,
              suffixIcon: destination.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer',
                      onPressed: clear,
                      icon: const Icon(CupertinoIcons.xmark_circle_fill,
                          color: _lavender, size: 20)))),
      if (show && _searching)
        const LinearProgressIndicator(color: _accent, minHeight: 2),
      if (show && options.isNotEmpty)
        TextFieldTapRegion(
            child: Container(
                margin: const EdgeInsets.only(top: 6),
                decoration: _surface(),
                child: Column(children: [
                  for (final p in options)
                    ListTile(
                        dense: true,
                        leading: const Icon(CupertinoIcons.placemark,
                            color: _lavender),
                        title: Text(p.name, style: _title(14)),
                        trailing: gps == null
                            ? null
                            : Text(
                                '${p.distanceFrom(gps).toStringAsFixed(1)} km',
                                style: _body(12, _lavender)),
                        subtitle: p.address.isEmpty
                            ? null
                            : Text(p.address, style: _body(12)),
                        onTap: () => selectPlace(p)),
                ]))),
      if (show &&
          options.isEmpty &&
          !_searching &&
          destination.text.trim().length >= 2 &&
          _selectedPlace == null)
        Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
                _searchError ?? 'Aucun lieu trouvé. Précisez votre recherche.',
                style: _body(13))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(currentLocationProvider);
    final gps = location.valueOrNull;
    final selected = _selectedPlace;
    final origin = selected == null ? gps : _routeOrigin ?? gps;
    final label =
        selected != null && selected.name.length <= 255 ? selected.name : null;
    // Keep the Riverpod family key stable while typing or animating the sheet.
    if (_filter.originPoint != origin ||
        _filter.destinationPoint != selected?.location ||
        _filter.destination != label) {
      _filter = TripSearchFilter(
          limit: 50,
          minSeats: 1,
          originPoint: origin,
          destinationPoint: selected?.location,
          destination: label);
    }
    final result = ref.watch(tripSearchProvider(_filter));
    final rides = (result.valueOrNull?.items ?? const <SearchTripResult>[])
        .where((t) =>
            t.availableSeats > 0 &&
            t.departureAt.isAfter(DateTime.now()) &&
            (widget.userId == null || t.driver.id != widget.userId))
        .toList();
    final matches = rides.where((t) =>
        selected == null || PassengerSearch.matchesDestination(t, selected));
    final nearby = matches
        .where((t) => origin == null || _distance(t, origin) <= _nearbyKm)
        .toList()
      ..sort((a, b) {
        final byDistance = _distance(a, gps).compareTo(_distance(b, gps));
        return byDistance == 0
            ? a.departureAt.compareTo(b.departureAt)
            : byDistance;
      });
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(builder: (context, box) {
      final height = box.maxHeight;
      final safe = MediaQuery.paddingOf(context);
      final rest = ((590 +
                  (selected == null ? 0 : -24) +
                  safe.bottom +
                  (location.hasError && selected == null ? 48 : 0) +
                  (MediaQuery.sizeOf(context).width < 360 ? 26 : 0)) /
              MediaQuery.sizeOf(context).height)
          .clamp(.40, .86)
          .toDouble();
      _rest = rest;
      final content =
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              focus.unfocus();
              _moveSheet(_sheet.size < rest - .02 || _sheet.size > rest + .02
                  ? rest
                  : .20);
            },
            child: Center(
                child: Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(6))))),
        if (selected != null && !focus.hasFocus) routeSummary(),
        if (!focus.hasFocus && !keyboard && selected == null) ...[
          header(),
          const SizedBox(height: 16),
          PassengerRideOptions(
              onRequest: () => _planJourney(),
              onExplore: () => open(const PassengerSearchResults())),
          TextButton.icon(
              icon: const Icon(Icons.list_alt),
              label: const Text('My Trip Requests'),
              onPressed: () => open(const MyRideRequestsPage())),
          const SizedBox(height: 14)
        ],
        KeyedSubtree(
            key: const ValueKey('destination'),
            child:
                searchBox(focus.hasFocus ? suggestions(rides, gps) : [], gps)),
        if (selected != null || focus.hasFocus || keyboard) ...[
          const SizedBox(height: 12),
          rideAction(result.hasValue ? nearby.length : null)
        ],
        if (location.hasError && selected == null)
          TextButton(
              onPressed: () => ref.invalidate(currentLocationProvider),
              child: Text('Localisation indisponible · Réessayer',
                  style: _body(13, _lavender))),
      ]);
      return Stack(fit: StackFit.expand, children: [
        ListenableBuilder(
            listenable: _sheet,
            builder: (context, child) {
              final fraction =
                  _sheet.isAttached ? _sheet.size.clamp(.20, rest) : rest;
              return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: height * (1 - fraction) + 26,
                  child: child!);
            },
            child: Listener(
                onPointerDown: (_) {
                  if (focus.hasFocus) {
                    focus.unfocus();
                    _moveSheet(rest);
                  }
                },
                child: CampusMap(
                    location: selected == null ? gps : _routeOrigin,
                    destinationName: selected?.name,
                    onDestinationTap: () {
                      focus.unfocus();
                      _showSummary();
                    },
                    trips: nearby,
                    destination: selected?.location,
                    route: _route,
                    retry: selected != null
                        ? () {
                            if (!_routing) {
                              _retryRoute();
                            }
                          }
                        : () => ref.invalidate(currentLocationProvider),
                    openRide: openRide))),
        Positioned(
            top: safe.top + 12,
            left: safe.left + 14,
            right: safe.right + 14,
            child: mapActions()),
        DraggableScrollableSheet(
            controller: _sheet,
            initialChildSize: rest,
            minChildSize: .20,
            maxChildSize: focus.hasFocus || keyboard ? .94 : rest,
            snap: true,
            snapSizes: focus.hasFocus || keyboard ? [rest] : null,
            builder: (context, scroll) => Material(
                color: campusSurface,
                elevation: 16,
                shadowColor: Colors.black87,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                clipBehavior: Clip.antiAlias,
                child: DecoratedBox(
                    decoration: const BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [_base, campusSurface],
                            stops: [0, .65])),
                    child: SingleChildScrollView(
                        controller: scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SafeArea(
                            top: false,
                            child: Center(
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 660),
                                    child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            16, 0, 16, 24),
                                        child: content)))))))),
      ]);
    });
  }
}

BoxDecoration _surface() => BoxDecoration(
        gradient: const LinearGradient(
            colors: [_card, _base],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 5))
        ]);
MapLocation? _point(SearchTripResult trip, bool end) {
  final lat = end ? trip.destinationLatitude : trip.originLatitude;
  final lon = end ? trip.destinationLongitude : trip.originLongitude;
  if (lat == null || lon == null) return null;
  final p = MapLocation(latitude: lat, longitude: lon);
  return p.isValid ? p : null;
}

PlaceSuggestion _place(String name, MapLocation location, String address) =>
    PlaceSuggestion(
        name: name,
        address: address,
        location: location,
        category: '',
        importance: 0,
        searchText: '$name $address'.toLowerCase());
double _distance(SearchTripResult trip, MapLocation? gps) {
  final start = _point(trip, false);
  return start == null
      ? double.infinity
      : _place(trip.origin, start, '').distanceFrom(gps);
}

class CampusMap extends StatefulWidget {
  const CampusMap(
      {super.key,
      this.extraMarkers = const [],
      required this.location,
      required this.destinationName,
      required this.onDestinationTap,
      required this.trips,
      required this.destination,
      required this.route,
      required this.retry,
      required this.openRide});
  final MapLocation? location;
  final String? destinationName;
  final VoidCallback onDestinationTap;
  final List<SearchTripResult> trips;
  final MapLocation? destination;
  final RoadRoute? route;
  final VoidCallback retry;
  final ValueChanged<SearchTripResult> openRide;
  @override
  State<CampusMap> createState() => _CampusMapState();
  final List<Marker> extraMarkers;
}

class _CampusMapState extends State<CampusMap> {
  MapController? controller;
  bool alternate = false;
  Geographic get point => Geographic(
      lat: widget.location!.latitude, lon: widget.location!.longitude);
  Timer? _pendingFit;
  void _scheduleFit() {
    _pendingFit?.cancel();
    _pendingFit = Timer(const Duration(milliseconds: 120), () {
      if (mounted && controller != null) _fit();
    });
  }

  @override
  void dispose() {
    _pendingFit?.cancel();
    super.dispose();
  }

  void _fit() {
    final end = widget.destination;
    if (end == null) {
      final pickups = [
        for (final trip in widget.trips)
          if (_point(trip, false) case final p?)
            Geographic(lat: p.latitude, lon: p.longitude)
      ];
      if (pickups.isEmpty) return;
      final visible = [if (widget.location != null) point, ...pickups.take(5)];
      if (visible.length == 1) {
        controller?.animateCamera(
            CameraUpdate.position(center: visible.first, zoom: 14));
      } else {
        controller?.animateCamera(
            CameraUpdate.points(visible, padding: const EdgeInsets.all(54)));
      }
      return;
    }
    final points = [
      if (widget.location != null) point,
      for (final p in widget.route?.points ?? <MapLocation>[])
        Geographic(lat: p.latitude, lon: p.longitude),
      Geographic(lat: end.latitude, lon: end.longitude)
    ];
    // The map extends under the sheet's rounded corners and floating controls.
    final size = context.size;
    if (size == null || size.isEmpty) {
      return;
    }
    final top =
        (MediaQuery.paddingOf(context).top + 100).clamp(0.0, size.height * .40);
    final bottom = 64.0.clamp(0.0, size.height * .25);
    final right = 90.0.clamp(0.0, size.width * .30);
    final left = 42.0.clamp(0.0, size.width * .2);
    controller?.moveCamera(points.length == 1
        ? CameraUpdate.position(center: points.last, zoom: 14)
        : CameraUpdate.points(points,
            maxZoom: 15,
            bearing: 0,
            pitch: 0,
            padding: EdgeInsets.fromLTRB(left, top, right, bottom)));
  }

  void center() {
    if (widget.location == null) {
      widget.retry();
      return;
    }
    _pendingFit?.cancel();
    controller?.animateCamera(CameraUpdate.position(center: point, zoom: 15));
  }

  @override
  void didUpdateWidget(CampusMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.destination == null &&
            oldWidget.trips.firstOrNull?.id != widget.trips.firstOrNull?.id) ||
        oldWidget.destination != widget.destination ||
        oldWidget.route != widget.route ||
        oldWidget.location != widget.location) {
      if (widget.destination != null || widget.trips.isNotEmpty) {
        _scheduleFit();
      } else if (widget.location != null) {
        center();
      }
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
    return NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          if (widget.destination != null) _scheduleFit();
          return false;
        },
        child: SizeChangedLayoutNotifier(
            child: SizedBox.expand(
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: _base),
            if (mobile)
              MapLibreMap(
                  key: ValueKey(alternate),
                  options: MapOptions(
                      style: MapStyle.url(alternate
                          ? 'https://tiles.openfreemap.org/styles/liberty'
                          : 'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json'),
                      initCamera: widget.location == null
                          ? null
                          : CameraUpdate.position(center: point, zoom: 15)),
                  onMapCreated: (c) {
                    controller = c;
                    _scheduleFit();
                  },
                  onStyleLoaded: (_) => _scheduleFit(),
                  layers: [
                    if (widget.route != null)
                      PolylineLayer(
                        id: 'destination-route',
                        polylines: [
                          Feature<LineString>(
                            id: 'destination-route-line',
                            geometry: LineString.from(widget.route!.points
                                .map((point) => Geographic(
                                    lat: point.latitude, lon: point.longitude))
                                .toList()),
                          ),
                        ],
                        color: const Expression<Color>.literal(_accent),
                        width: const Expression<num>.literal(6),
                      ),
                  ],
                  children: [
                    if (kIsWeb && widget.route != null)
                      PassengerRouteOverlay(route: widget.route!),
                    WidgetLayer(allowInteraction: true, markers: [
                      for (final trip in widget.trips)
                        if (_point(trip, false) case final pickup?)
                          Marker(
                              point: Geographic(
                                  lat: pickup.latitude, lon: pickup.longitude),
                              size: const Size(44, 44),
                              child: Material(
                                  color: _purple,
                                  shape: const CircleBorder(
                                      side: BorderSide(color: _lavender)),
                                  child: IconButton(
                                      tooltip:
                                          '${trip.origin} → ${trip.destination}',
                                      onPressed: () => widget.openRide(trip),
                                      icon: const Icon(CupertinoIcons.car_fill,
                                          color: Colors.white, size: 20)))),
                      if (widget.location != null)
                        Marker(
                            point: point,
                            size: const Size(48, 48),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(
                                        color: Color(0x449565F0),
                                        shape: BoxShape.circle)),
                                Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                        color: _accent,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.white, width: 3),
                                        boxShadow: const [
                                          BoxShadow(
                                              color: Colors.black38,
                                              blurRadius: 6)
                                        ])),
                              ],
                            )),
                      if (widget.destination != null)
                        Marker(
                          point: Geographic(
                              lat: widget.destination!.latitude,
                              lon: widget.destination!.longitude),
                          // The Material pin tip sits two units above its 24-unit icon box.
                          alignment: const Alignment(0, 20 / 24),
                          size: const Size(46, 46),
                          child: Tooltip(
                              message: widget.destinationName ?? 'Destination',
                              child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    widget.onDestinationTap();
                                    _fit();
                                  },
                                  child: const Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Icon(Icons.location_on,
                                            color: Colors.white,
                                            size: 46,
                                            shadows: [
                                              Shadow(
                                                  color: Colors.black54,
                                                  blurRadius: 6,
                                                  offset: Offset(0, 2))
                                            ]),
                                        Icon(Icons.location_on,
                                            color: _purple, size: 39),
                                      ]))),
                        ),
                      ...widget.extraMarkers,
                    ])
                  ]),
            if (mobile && MediaQuery.sizeOf(context).height > 490)
              Positioned(
                  right: 16,
                  bottom: 42,
                  child: Column(children: [
                    if (widget.destination != null) ...[
                      control('Voir tout le trajet', CupertinoIcons.map, _fit),
                      const SizedBox(height: 7)
                    ],
                    control('Recentrer', CupertinoIcons.location_fill, center),
                    const SizedBox(height: 7),
                    control('Changer le fond de carte', CupertinoIcons.layers,
                        () {
                      _pendingFit?.cancel();
                      controller = null;
                      setState(() => alternate = !alternate);
                    })
                  ])),
            if (!mobile)
              Center(
                  child: Text('Carte disponible sur Android, iOS et Web',
                      style: _body(13)))
          ]),
        )));
  }
}
