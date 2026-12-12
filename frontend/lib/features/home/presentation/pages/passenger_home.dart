import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre/maplibre.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../maps/domain/entities/map_location.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../trip_search/domain/entities/search_trips.dart';
import '../../../trip_search/domain/entities/trip_search_filter.dart';
import '../../../reservations/presentation/pages/ride_journey.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';

const campusSurface = Color(0xfff4faff),
    campusInk = Color(0xff111d23),
    campusBlue = Color(0xff0061a7);
const _sky = Color(0xff0096ff),
    _mist = Color(0xffe9f6fd),
    _chip = Color(0xffddeaf2),
    _sub = Color(0xff3f4753);
TextStyle campusTitle(double size, [Color color = campusInk]) =>
    GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.32);
TextStyle _body(double size, [Color color = _sub]) =>
    GoogleFonts.inter(fontSize: size, color: color, height: 1.36);
const _defaults = [
  'Maison / CROUS',
  'Faculté Sciences',
  'Technopôle R&D',
  'Gare Centrale'
];
const _addresses = [
  'Crous Einstein • Ch. 412',
  'Amphi & Bâtiment 33',
  "Av. de l’Innovation",
  'TGV / Navette Campus'
];
const _tags = ['Favori', 'Campus', 'Stage', 'Transit'];
const _icons = [
  Icons.home_outlined,
  Icons.school_outlined,
  Icons.work_outline,
  Icons.train_outlined
];
const _venues = ['Amphi Condorcet', 'CROUS Cévennes', 'Gare Centrale'];
const _labels = [
  'Amphi Condorcet • Campus Sciences',
  'Résidence Universitaire CROUS Les Cévennes',
  'Gare Centrale TGV / Hub Tram'
];
const _notes = [
  'Bâtiment Fermat 404',
  'Allée des Lauriers',
  'Parvis Ouest • Connexion Ligne B'
];
const _symbols = [Icons.school_outlined, Icons.apartment, Icons.train_outlined];
const _filter = TripSearchFilter(page: 1, limit: 50, minSeats: 1);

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
  List<String> places = _defaults;
  String get storageKey => 'campus.places.${widget.userId}';
  @override
  void initState() {
    super.initState();
    loadPlaces();
  }

  @override
  void dispose() {
    destination.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> loadPlaces() async {
    if (widget.userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(storageKey);
      if (mounted && saved != null && saved.length == 4) {
        setState(() => places = saved);
      }
    } catch (_) {
      /* The default campus shortcuts remain usable without local storage. */
    }
  }

  void message(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> editPlaces() async {
    final changes = places.toList();
    final save = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Destinations fréquentes'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (int i = 0; i < 4; i++)
                    Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextFormField(
                            initialValue: places[i],
                            maxLength: 100,
                            decoration: InputDecoration(
                                labelText: _tags[i], counterText: ''),
                            onChanged: (v) => changes[i] = v.trim()))
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Annuler')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Enregistrer'))
                ]));
    if (save != true || !mounted) return;
    for (int i = 0; i < 4; i++) {
      if (changes[i].isEmpty) changes[i] = _defaults[i];
    }
    setState(() => places = changes);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setStringList(storageKey, changes)) {
        throw StateError('storage');
      }
    } catch (_) {
      if (mounted) {
        message('Modifications disponibles pour cette session uniquement.');
      }
    }
  }

  void choose(String value) {
    focus.unfocus();
    setState(() => destination.value = TextEditingValue(
        text: value, selection: TextSelection.collapsed(offset: value.length)));
  }

  Future<void> search() async {
    focus.unfocus();
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => RideJourney(destination: destination.text.trim())));
    if (mounted) ref.invalidate(myReservationsProvider);
  }

  Widget pill(IconData icon, String text,
          {Color fill = _chip, Color color = campusBlue}) =>
      Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: fill, borderRadius: BorderRadius.circular(40)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Flexible(
                child: Text(text,
                    style: campusTitle(
                        11, fill == Colors.white ? color : campusInk)))
          ]));
  Widget tile(
          {required Widget child,
          Color color = Colors.white,
          VoidCallback? tap,
          double padding = 10,
          bool raised = false}) =>
      DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              boxShadow: [
                BoxShadow(
                    color: raised
                        ? const Color(0x140061a7)
                        : const Color(0x10001d33),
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
  Widget bubble(IconData icon, {bool muted = false}) => CircleAvatar(
      radius: 18,
      backgroundColor: muted ? _chip : const Color(0xffd1e5ff),
      child: Icon(icon, size: 19, color: muted ? _sub : campusBlue));
  Widget suggestions(List<SearchTripResult> trips) {
    final query = destination.text.toLowerCase().trim();
    final matches = trips
        .where((t) => t.destination.toLowerCase().contains(query))
        .take(3)
        .toList();
    return tile(
        raised: true,
        padding: 8,
        child: Column(children: [
          TextField(
              controller: destination,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
              onChanged: (_) => setState(() {}),
              style: campusTitle(15),
              decoration: InputDecoration(
                  filled: true,
                  fillColor: _mist,
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: BorderSide.none),
                  hintText: 'Où souhaitez-vous aller ?',
                  hintStyle: campusTitle(14),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(40),
                      borderSide: const BorderSide(color: campusBlue)),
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
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (int i = 0; i < 3; i++)
                  InkWell(
                      onTap: () => choose(_venues[i]),
                      child: Padding(
                          padding: const EdgeInsets.only(
                              right: 6, top: 8, bottom: 8),
                          child: pill(_symbols[i], _venues[i])))
              ])),
          if (matches.isNotEmpty)
            for (final t in matches)
              row(
                  Icons.directions_car_outlined,
                  t.destination,
                  'Depuis ${t.origin}',
                  TimeOfDay.fromDateTime(t.departureAt.toLocal())
                      .format(context), () async {
                await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => RideJourney(tripId: t.id)));
                if (mounted) ref.invalidate(myReservationsProvider);
              })
          else ...[
            for (int i = 0; i < 3; i++)
              if (_labels[i].toLowerCase().contains(query) ||
                  _venues[i].toLowerCase().contains(query))
                row(_symbols[i], _labels[i], _notes[i], null,
                    () => choose(_venues[i])),
            if (query.isNotEmpty)
              row(Icons.search, destination.text, 'Rechercher ce trajet', null,
                  search)
          ]
        ]));
  }

  Widget row(IconData icon, String title, String note, String? time,
          VoidCallback tap) =>
      InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xffe3f0f8)))),
              child: Row(children: [
                bubble(icon, muted: icon == Icons.train_outlined),
                const SizedBox(width: 9),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: campusTitle(14)),
                      Text(note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _body(12))
                    ])),
                const SizedBox(width: 6),
                if (time != null)
                  Text(time, style: campusTitle(11, campusBlue))
                else
                  const Icon(Icons.north_west, size: 16, color: campusBlue)
              ])));
  Widget transport(bool car, int? price) =>
      Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
            child: tile(
                color: car ? Colors.white : _mist,
                raised: car,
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
                            backgroundColor: car ? campusBlue : _chip,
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
                                  style: _body(11, car ? campusBlue : _sub))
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
                                style: campusTitle(13, car ? campusBlue : _sub))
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
                          color: campusBlue,
                          borderRadius: BorderRadius.circular(30)),
                      child: Text('RECOMMANDÉ',
                          style: campusTitle(9, Colors.white)))))
      ]);
  Widget favorite(int i) => tile(
      tap: () {
        choose(places[i]);
        search();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          bubble(_icons[i], muted: i == 3),
          const Spacer(),
          Flexible(
              flex: 5,
              child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                      color: i == 3 ? _chip : const Color(0xffecf5ff),
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(_tags[i],
                      style: campusTitle(10, i == 3 ? _sub : campusBlue))))
        ]),
        const SizedBox(height: 20),
        Text(places[i],
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: campusTitle(14)),
        const SizedBox(height: 3),
        Text(
            places[i] == _defaults[i]
                ? _addresses[i]
                : 'Destination enregistrée',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _body(11))
      ]));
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
    final trips = rides.valueOrNull?.items ?? const <SearchTripResult>[];
    final prices = trips.map((t) => t.contributionDh).whereType<int>().toList()
      ..sort();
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
                            narrow ? 12 : 20, 4, narrow ? 12 : 20, 20),
                        children: [
                          Row(children: [
                            Expanded(
                                flex: 2,
                                child: InkWell(
                                    onTap: () =>
                                        ref.invalidate(currentLocationProvider),
                                    child: pill(
                                        Icons.gps_fixed,
                                        gps.hasValue
                                            ? 'GPS actif • Campus universitaire'
                                            : gps.isLoading
                                                ? 'Localisation en cours…'
                                                : 'Activer le GPS'))),
                            if (widget.verified) ...[
                              const SizedBox(width: 5),
                              Expanded(
                                  child: pill(
                                      Icons.verified_user, 'Étudiant Certifié',
                                      fill: Colors.white))
                            ]
                          ]),
                          const SizedBox(height: 9),
                          suggestions(trips),
                          const SizedBox(height: 10),
                          _CampusMap(
                              location: gps.valueOrNull,
                              tripCount: rides.valueOrNull?.pagination.total,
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
                          const SizedBox(height: 18),
                          Row(children: [
                            Expanded(
                                child: Text('Mode de transport',
                                    style: campusTitle(15))),
                            Text('Tarifs campus', style: _body(11, campusBlue))
                          ]),
                          const SizedBox(height: 14),
                          pair(transport(true, prices.firstOrNull),
                              transport(false, null)),
                          const SizedBox(height: 8),
                          Row(children: [
                            const Icon(Icons.bookmark_border,
                                color: campusBlue, size: 20),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text('Destinations fréquentes',
                                    style: campusTitle(narrow ? 15 : 17))),
                            TextButton(
                                onPressed: editPlaces,
                                child: Text('Gérer',
                                    style: campusTitle(11, campusBlue)))
                          ]),
                          pair(favorite(0), favorite(1)),
                          const SizedBox(height: 9),
                          pair(favorite(2), favorite(3)),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                              onPressed: search,
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: _sky,
                                  foregroundColor: Colors.white,
                                  shadowColor: _sky,
                                  elevation: 6,
                                  minimumSize: const Size.fromHeight(54),
                                  shape: const StadiumBorder(),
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
      required this.retry,
      required this.search});
  final MapLocation? location;
  final int? tripCount;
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
  }

  Widget control(String label, IconData icon, VoidCallback onTap) => Material(
      elevation: 4,
      shadowColor: Colors.black26,
      color: Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, color: campusInk, size: 20)));
  @override
  Widget build(BuildContext context) {
    final mobile = kIsWeb || Platform.isAndroid || Platform.isIOS;
    final count = widget.tripCount;
    return ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: SizedBox(
            height: 320,
            child: Stack(fit: StackFit.expand, children: [
              const CustomPaint(painter: _CampusPlan()),
              if (mobile)
                MapLibreMap(
                    key: ValueKey(alternate),
                    options: MapOptions(
                        style: MapStyle.url(
                            'https://tiles.openfreemap.org/styles/${alternate ? "liberty" : "positron"}'),
                        initCamera: CameraUpdate.position(
                            center: widget.location == null
                                ? const Geographic(lat: 30.4278, lon: -9.5981)
                                : point,
                            zoom: widget.location == null ? 12 : 15)),
                    onMapCreated: (c) => controller = c,
                    children: [
                      if (widget.location != null)
                        WidgetLayer(markers: [
                          Marker(
                              point: point,
                              size: const Size(110, 80),
                              child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const SizedBox(height: 25),
                                    const CircleAvatar(
                                        radius: 14,
                                        backgroundColor: Color(0x550061a7),
                                        child: Icon(Icons.radio_button_checked,
                                            color: campusBlue, size: 20)),
                                    Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 4, horizontal: 12),
                                        decoration: BoxDecoration(
                                            color: const Color(0xff263238),
                                            borderRadius:
                                                BorderRadius.circular(22)),
                                        child: Text('Vous êtes ici',
                                            style:
                                                campusTitle(10, Colors.white)))
                                  ]))
                        ])
                    ]),
              Positioned(
                  left: 12,
                  top: 12,
                  child: Material(
                      color: Colors.white,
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
                                    size: 12, color: campusBlue),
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
