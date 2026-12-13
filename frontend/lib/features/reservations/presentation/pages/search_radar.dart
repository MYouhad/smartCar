import '../../../../app/theme/app_colors.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre/maplibre.dart';
import '../../../maps/domain/entities/road_route.dart';
import '../../data/journey_api.dart';

const _background = AppColors.surface,
    _surface = AppColors.surfaceContainerLow,
    _accent = AppColors.inversePrimary,
    _primaryText = AppColors.onSurface,
    _secondaryText = AppColors.onSurfaceVariant,
    _routeColor = Color(0xff8b6cf6),
    _mapStyle =
        'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';
TextStyle _type(double size, Color color, {bool bold = false}) =>
    GoogleFonts.plusJakartaSans(
        fontSize: size,
        height: 1.36,
        color: color,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500);

class SearchRadar extends StatelessWidget {
  const SearchRadar(
      {super.key,
      required this.ride,
      required this.requests,
      required this.responses,
      required this.onPrice,
      required this.onCancel,
      required this.onView,
      required this.online,
      required this.onDrivers});
  final RideData ride;
  final int requests, responses;
  final bool online;
  final ValueChanged<num>? onPrice;
  final VoidCallback onCancel, onView, onDrivers;

  @override
  Widget build(BuildContext context) {
    final ink = _primaryText;
    const blue = _accent;
    const paper = _background;
    const pale = _surface;
    const soft = AppColors.surfaceContainerHigh;
    final narrow = MediaQuery.sizeOf(context).width < 365;
    final trip = ride['trip'];
    final negotiatedPrice = ride['offered_price'] as num?;
    final num price =
        negotiatedPrice ?? ((trip['contributionDh'] as num?)?.ceil() ?? 0);
    final int seats = (ride['seatsBooked'] as num).toInt();
    final String origin = trip['origin'], destination = trip['destination'];
    final time =
        TimeOfDay.fromDateTime(DateTime.parse(trip['departureAt']).toLocal())
            .format(context);
    final hasReply = responses > 0;
    Widget stop(Color color, String text) => Row(children: [
          Icon(Icons.circle, color: color, size: 11),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: _type(14, ink, bold: true)))
        ]);
    Widget step(bool up) => IconButton.filled(
        tooltip: up ? 'Augmenter l’offre' : 'Diminuer l’offre',
        style: IconButton.styleFrom(
            backgroundColor: up ? _accent : soft,
            foregroundColor: up ? Colors.white : ink,
            minimumSize: const Size.square(46)),
        onPressed: negotiatedPrice == null ||
                onPrice == null ||
                (up ? price >= 999999 : price <= 1)
            ? null
            : () => onPrice!(
                up ? math.min(999999, price + 5) : math.max(1, price - 5)),
        icon: Icon(up ? Icons.add : Icons.remove));
    return ColoredBox(
        color: paper,
        child: ListView(
            key: const PageStorageKey('radar'),
            padding: EdgeInsets.zero,
            children: [
              SizedBox(
                  height: MediaQuery.sizeOf(context).height * .43,
                  child: _SearchRadarMap(
                    ride: ride,
                    origin: origin,
                    destination: destination,
                    online: online,
                    hasReply: hasReply,
                  )),
              Padding(
                  padding: EdgeInsets.fromLTRB(
                      narrow ? 14 : 20, 10, narrow ? 14 : 20, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Semantics(
                                        liveRegion: true,
                                        child: Text(
                                            hasReply
                                                ? 'Offres disponibles'
                                                : 'Recherche de votre trajet…',
                                            style: _type(18, ink, bold: true))),
                                    const SizedBox(height: 5),
                                    Text(
                                        hasReply
                                            ? 'Comparez les réponses avant de confirmer votre trajet.'
                                            : 'Votre offre a été envoyée. En attente des réponses des conducteurs.',
                                        style: _type(13, ink))
                                  ])),
                              const SizedBox(width: 10),
                              Material(
                                  color: pale,
                                  borderRadius: BorderRadius.circular(16),
                                  child: IconButton(
                                      tooltip: 'Conducteurs sollicités',
                                      onPressed: onDrivers,
                                      icon: Icon(Icons.radar,
                                          color: blue, size: 26)))
                            ]),
                        const SizedBox(height: 16),
                        Material(
                            color: pale,
                            borderRadius: BorderRadius.circular(22),
                            child: InkWell(
                                onTap: onDrivers,
                                borderRadius: BorderRadius.circular(22),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 11),
                                    child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        spacing: 8,
                                        children: [
                                          Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.sensors,
                                                    color: blue, size: 16),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                    child: Text(
                                                        '$responses réponse${responses == 1 ? "" : "s"}',
                                                        style: _type(12, blue,
                                                            bold: true)))
                                              ]),
                                          Text(
                                              '$requests demande${requests == 1 ? "" : "s"} envoyée${requests == 1 ? "" : "s"}',
                                              style: _type(12, ink))
                                        ])))),
                        if (hasReply) ...[
                          const SizedBox(height: 14),
                          FilledButton(
                              onPressed: onView,
                              child: Text('Voir les offres ($responses)'))
                        ],
                        const SizedBox(height: 16),
                        Container(
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                                color: pale,
                                border:
                                    Border.all(color: _accent.withAlpha(55)),
                                borderRadius: BorderRadius.circular(18)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                            negotiatedPrice == null
                                                ? 'Part estimée automatiquement'
                                                : 'Votre offre',
                                            style: _type(16, ink, bold: true)),
                                        Text(
                                            negotiatedPrice == null
                                                ? 'Part par personne'
                                                : 'Prix proposé par siège',
                                            style: _type(12, ink))
                                      ]),
                                  const SizedBox(height: 10),
                                  Container(
                                      decoration: BoxDecoration(
                                          color: paper,
                                          borderRadius:
                                              BorderRadius.circular(36)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      child: Row(children: [
                                        if (negotiatedPrice != null)
                                          step(false),
                                        Expanded(
                                            child: Column(children: [
                                          Semantics(
                                              liveRegion: true,
                                              child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                      negotiatedPrice == null
                                                          ? '${(trip['contributionDh'] as num?)?.toDouble().toStringAsFixed(2) ?? '—'} DH'
                                                          : '$price DH',
                                                      style: _type(26, blue,
                                                          bold: true)))),
                                          Text(
                                              negotiatedPrice == null
                                                  ? 'par personne'
                                                  : 'par place',
                                              style: _type(11, ink))
                                        ])),
                                        if (negotiatedPrice != null) step(true)
                                      ])),
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    Icon(
                                        hasReply
                                            ? Icons.lock_outline
                                            : Icons.bolt,
                                        color: blue,
                                        size: 18),
                                    const SizedBox(width: 5),
                                    Expanded(
                                        child: Text(
                                            negotiatedPrice == null
                                                ? '${trip['estimatedTotalCostDh'] ?? '—'} DH de carburant estimés • ${trip['confirmedPassengerCount'] ?? 0} passagers confirmés • ${trip['totalOccupants'] ?? 1} occupants avec conducteur. La contribution évolue avec les confirmations et annulations.'
                                                : '$seats place${seats == 1 ? "" : "s"} • ${price * seats} DH au total\n${hasReply ? "Tarif fixé après la première réponse." : "Chaque modification est envoyée aux conducteurs."}',
                                            style: _type(12, ink)))
                                  ])
                                ])),
                        const SizedBox(height: 22),
                        Container(
                            decoration: BoxDecoration(
                                color: soft,
                                borderRadius: BorderRadius.circular(18)),
                            padding: const EdgeInsets.all(16),
                            child: Column(children: [
                              stop(_accent, origin),
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(children: [
                                    Icon(Icons.south, size: 14, color: ink),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text('Départ prévu à $time',
                                            style: _type(12, ink)))
                                  ])),
                              stop(const Color(0xffe79ab5), destination)
                            ])),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                            style: FilledButton.styleFrom(
                                shape: const StadiumBorder(),
                                backgroundColor: _accent,
                                foregroundColor: _background),
                            onPressed: onCancel,
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('Annuler la recherche'))
                      ]))
            ]));
  }
}

class _SearchRadarMap extends ConsumerStatefulWidget {
  const _SearchRadarMap({
    required this.ride,
    required this.origin,
    required this.destination,
    required this.online,
    required this.hasReply,
  });

  final RideData ride;
  final String origin;
  final String destination;
  final bool online;
  final bool hasReply;

  @override
  ConsumerState<_SearchRadarMap> createState() => _SearchRadarMapState();
}

class _SearchRadarMapState extends ConsumerState<_SearchRadarMap> {
  MapController? _controller;
  RoadRoute? _route;
  Object? _error;
  bool _loading = false;
  int _requestId = 0;

  double? get _pickupLatitude => _number(widget.ride['pickup_latitude']);
  double? get _pickupLongitude => _number(widget.ride['pickup_longitude']);
  double? get _destinationLatitude =>
      _number(widget.ride['destination_latitude']);
  double? get _destinationLongitude =>
      _number(widget.ride['destination_longitude']);
  bool get _hasCoordinates =>
      _pickupLatitude != null &&
      _pickupLongitude != null &&
      _destinationLatitude != null &&
      _destinationLongitude != null;

  static double? _number(Object? value) =>
      value is num && value.toDouble().isFinite ? value.toDouble() : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
  }

  @override
  void didUpdateWidget(covariant _SearchRadarMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ride['pickup_latitude'] != widget.ride['pickup_latitude'] ||
        oldWidget.ride['pickup_longitude'] != widget.ride['pickup_longitude'] ||
        oldWidget.ride['destination_latitude'] !=
            widget.ride['destination_latitude'] ||
        oldWidget.ride['destination_longitude'] !=
            widget.ride['destination_longitude']) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
    }
  }

  Future<void> _loadRoute() async {
    final requestId = ++_requestId;
    if (!_hasCoordinates) {
      setState(() {
        _loading = false;
        _route = null;
        _error =
            StateError('Les points de prise en charge sont indisponibles.');
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _route = null;
    });
    try {
      final response = await ref.read(journeyApiProvider).directions(
            startLat: _pickupLatitude!,
            startLng: _pickupLongitude!,
            endLat: _destinationLatitude!,
            endLng: _destinationLongitude!,
          );
      final route = RoadRoute.fromJson(response);
      if (!mounted || requestId != _requestId) return;
      if (route.points.length < 2) {
        throw const FormatException('Le calcul de l’itinéraire est incomplet.');
      }
      setState(() {
        _route = route;
        _loading = false;
      });
      _fitRoute(route);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _route = null;
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _fitRoute(RoadRoute route) async {
    final controller = _controller;
    if (controller == null) return;
    final points = [
      Geographic(lat: _pickupLatitude!, lon: _pickupLongitude!),
      ...route.points.map(
          (point) => Geographic(lat: point.latitude, lon: point.longitude)),
      Geographic(lat: _destinationLatitude!, lon: _destinationLongitude!),
    ];
    await controller.animateCamera(CameraUpdate.points(
      points,
      padding: const EdgeInsets.fromLTRB(34, 78, 34, 56),
    ));
  }

  Widget _statusPill(String text, Color color) => Material(
        color: _background.withAlpha(230),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 9, color: color),
            const SizedBox(width: 8),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _type(12, _primaryText, bold: true)),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final status = !widget.online
        ? 'Connexion interrompue'
        : widget.hasReply
            ? 'Réponse reçue'
            : 'Radar actif • Recherche en cours';
    final center = _hasCoordinates
        ? Geographic(
            lat: (_pickupLatitude! + _destinationLatitude!) / 2,
            lon: (_pickupLongitude! + _destinationLongitude!) / 2)
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(fit: StackFit.expand, children: [
        if (center != null)
          MapLibreMap(
            options: MapOptions(
              style: MapStyle.url(_mapStyle),
              initCamera: CameraUpdate.position(center: center, zoom: 12),
            ),
            onMapCreated: (controller) {
              _controller = controller;
              final route = _route;
              if (route != null) _fitRoute(route);
            },
            layers: [
              if (_route != null)
                PolylineLayer(
                  id: 'search-radar-road-route',
                  polylines: [
                    Feature<LineString>(
                      id: 'search-radar-road-route',
                      geometry: LineString.from(_route!.points.map((point) =>
                          Geographic(
                              lon: point.longitude, lat: point.latitude))),
                    ),
                  ],
                  color: const Expression<Color>.literal(_routeColor),
                  width: const Expression<num>.literal(5),
                ),
            ],
            children: [
              if (_hasCoordinates)
                WidgetLayer(
                  markers: [
                    Marker(
                      point: Geographic(
                          lat: _pickupLatitude!, lon: _pickupLongitude!),
                      size: const Size(48, 48),
                      child: const _RadarMarker(
                          icon: Icons.trip_origin, color: _accent),
                    ),
                    Marker(
                      point: Geographic(
                          lat: _destinationLatitude!,
                          lon: _destinationLongitude!),
                      size: const Size(48, 48),
                      child: const _RadarMarker(
                          icon: Icons.flag_rounded, color: Color(0xffe79ab5)),
                    ),
                  ],
                ),
            ],
          )
        else
          const ColoredBox(color: _surface),
        Positioned(
          top: 14,
          left: 14,
          right: 14,
          child: Align(
            alignment: Alignment.topLeft,
            child:
                _statusPill(status, widget.online ? _accent : _secondaryText),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 14,
          child: Row(children: [
            Expanded(child: _statusPill(widget.origin, _accent)),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded,
                color: _primaryText, size: 18),
            const SizedBox(width: 8),
            Expanded(
                child:
                    _statusPill(widget.destination, const Color(0xffe79ab5))),
          ]),
        ),
        if (_loading || _error != null)
          Positioned.fill(
            child: ColoredBox(
              color: _background.withAlpha(205),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: _loading
                      ? const CircularProgressIndicator(color: _accent)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _hasCoordinates
                                  ? 'Impossible de calculer l’itinéraire routier.'
                                  : 'Les coordonnées des points sont indisponibles.',
                              textAlign: TextAlign.center,
                              style: _type(14, _primaryText, bold: true),
                            ),
                            if (_hasCoordinates) ...[
                              const SizedBox(height: 10),
                              TextButton.icon(
                                onPressed: _loadRoute,
                                icon: const Icon(Icons.refresh, color: _accent),
                                label: Text('Réessayer',
                                    style: _type(13, _accent, bold: true)),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _RadarMarker extends StatelessWidget {
  const _RadarMarker({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: _primaryText, width: 2.5),
          boxShadow: [
            BoxShadow(
                color: color.withAlpha(100), blurRadius: 15, spreadRadius: 2),
          ],
        ),
        child: Icon(icon, color: _background, size: 23),
      );
}
